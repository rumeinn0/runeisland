import AppKit
import CryptoKit
import Foundation

/// GitHub Releases üzerinden sürüm denetimi ve otomatik güncelleme servisi.
@MainActor
final class UpdateService: NSObject, ObservableObject {
    static let shared = UpdateService()

    struct ReleaseInfo: Equatable {
        let version: String
        let tagName: String
        let dmgURL: URL
        let shaURL: URL?
        let releaseNotes: String?
    }

    enum UpdateStatus: Equatable {
        case idle
        case checking
        case upToDate
        case available(ReleaseInfo)
        case downloading(Double)
        case installing
        case failed(String)

        var isBusy: Bool {
            switch self {
            case .checking, .downloading, .installing: return true
            default: return false
            }
        }
    }

    @Published private(set) var status: UpdateStatus = .idle
    @Published private(set) var lastChecked: Date?

    private let repo = "rumeinn0/runeisland"
    private var periodicTimer: Timer?
    private var downloadContinuation: CheckedContinuation<URL, Error>?
    private var activeDownloadTask: URLSessionDownloadTask?

    var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "3.0"
    }

    var currentBuild: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }

    var availableRelease: ReleaseInfo? {
        if case .available(let info) = status { return info }
        return nil
    }

    /// Uygulama açılışında arka plan denetimini başlatır.
    func startAutoCheck(settings: AppSettings) {
        periodicTimer?.invalidate()
        periodicTimer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard AppSettings.shared.autoCheckUpdates else { return }
                await self?.checkForUpdates(userInitiated: false)
            }
        }

        guard settings.autoCheckUpdates else { return }
        Task {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard AppSettings.shared.autoCheckUpdates else { return }
            await checkForUpdates(userInitiated: false)
        }
    }

    /// GitHub'daki son sürümü kontrol eder.
    func checkForUpdates(userInitiated: Bool) async {
        guard !status.isBusy else { return }
        if userInitiated || status == .idle || status == .upToDate {
            status = .checking
        }

        do {
            let release = try await fetchLatestRelease()
            lastChecked = Date()

            if Self.isRemoteVersion(release.version, newerThan: currentVersion) {
                status = .available(release)
                if !userInitiated && AppSettings.shared.autoInstallUpdates {
                    await installUpdate(release)
                }
            } else {
                status = .upToDate
            }
        } catch {
            if userInitiated {
                status = .failed(error.localizedDescription)
            } else if case .checking = status {
                status = .idle
            }
        }
    }

    /// Mevcut güncellemeyi indirir, doğrular, kurar ve uygulamayı yeniden başlatır.
    func installAvailableUpdate() async {
        guard let release = availableRelease else { return }
        await installUpdate(release)
    }

    func installUpdate(_ release: ReleaseInfo) async {
        guard !isInstallingOrDownloading else { return }
        status = .downloading(0)

        let workDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("RuneIslandUpdate-\(UUID().uuidString)", isDirectory: true)

        do {
            try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
            let dmgLocalURL = try await downloadFile(from: release.dmgURL)
            let dmgPath = workDir.appendingPathComponent("RuneIsland.dmg")
            try FileManager.default.moveItem(at: dmgLocalURL, to: dmgPath)

            if let shaURL = release.shaURL {
                try await verifySHA256(dmgPath: dmgPath, shaURL: shaURL, expectedName: release.dmgURL.lastPathComponent)
            }

            status = .installing
            let targetApp = resolvedTargetAppURL()
            let currentBundle = Bundle.main.bundleURL

            let stagedApp = try await Task.detached(priority: .userInitiated) {
                try Self.extractAndPrepareApp(dmgPath: dmgPath, workDir: workDir, currentBundle: currentBundle)
            }.value

            try Self.launchReplacementHelper(stagedApp: stagedApp, targetApp: targetApp, workDir: workDir)
            NSApp.terminate(nil)
        } catch {
            try? FileManager.default.removeItem(at: workDir)
            status = .failed(error.localizedDescription)
        }
    }

    private var isInstallingOrDownloading: Bool {
        switch status {
        case .downloading, .installing: return true
        default: return false
        }
    }

    // MARK: - GitHub API

    private func fetchLatestRelease() async throws -> ReleaseInfo {
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else {
            throw UpdateError.invalidURL
        }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("RuneIsland/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else { throw UpdateError.invalidResponse }
        guard (200...299).contains(http.statusCode) else {
            throw UpdateError.httpStatus(http.statusCode)
        }

        let decoded = try JSONDecoder().decode(GitHubRelease.self, from: data)
        guard let dmgAsset = decoded.assets.first(where: { $0.name.lowercased().hasSuffix(".dmg") }),
              let dmgURL = URL(string: dmgAsset.browserDownloadURL) else {
            throw UpdateError.missingAsset
        }
        let shaURL = decoded.assets
            .first(where: { $0.name == "SHA256SUMS.txt" })
            .flatMap { URL(string: $0.browserDownloadURL) }

        let cleanVersion = Self.normalizedVersion(decoded.tagName)
        return ReleaseInfo(
            version: cleanVersion,
            tagName: decoded.tagName,
            dmgURL: dmgURL,
            shaURL: shaURL,
            releaseNotes: decoded.body
        )
    }

    // MARK: - İndirme ve SHA-256 doğrulama

    private func downloadFile(from url: URL) async throws -> URL {
        let config = URLSessionConfiguration.ephemeral
        let session = URLSession(configuration: config, delegate: self, delegateQueue: .main)
        defer { session.finishTasksAndInvalidate() }

        return try await withCheckedThrowingContinuation { cont in
            self.downloadContinuation = cont
            let task = session.downloadTask(with: url)
            self.activeDownloadTask = task
            task.resume()
        }
    }

    private func verifySHA256(dmgPath: URL, shaURL: URL, expectedName: String) async throws {
        var req = URLRequest(url: shaURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        req.setValue("RuneIsland/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let text = String(data: data, encoding: .utf8) else {
            return
        }

        let expectedHash = text
            .split(whereSeparator: \.isNewline)
            .compactMap { line -> String? in
                let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
                guard parts.count >= 2 else { return nil }
                let file = String(parts.last!).trimmingCharacters(in: CharacterSet(charactersIn: "*"))
                if file == expectedName || file.hasSuffix(".dmg") {
                    return String(parts[0]).lowercased()
                }
                return nil
            }
            .first

        guard let expectedHash else { return }

        let actualHash = try await Task.detached(priority: .utility) {
            let fileData = try Data(contentsOf: dmgPath, options: .mappedIfSafe)
            let digest = SHA256.hash(data: fileData)
            return digest.map { String(format: "%02x", $0) }.joined()
        }.value

        guard actualHash == expectedHash else {
            throw UpdateError.checksumMismatch
        }
    }

    // MARK: - DMG açma, imza koruma ve kurulum

    private func resolvedTargetAppURL() -> URL {
        let bundle = Bundle.main.bundleURL
        let path = bundle.path
        if path.hasSuffix(".app"),
           !path.hasPrefix("/Volumes/"),
           !path.contains("/build/app.noindex/") {
            return bundle
        }
        return URL(fileURLWithPath: "/Applications/RuneIsland.app")
    }

    nonisolated private static func extractAndPrepareApp(dmgPath: URL, workDir: URL, currentBundle: URL) throws -> URL {
        let mountPoint = workDir.appendingPathComponent("mount", isDirectory: true)
        try FileManager.default.createDirectory(at: mountPoint, withIntermediateDirectories: true)

        try runProcess("/usr/bin/hdiutil", args: [
            "attach", dmgPath.path,
            "-nobrowse", "-readonly",
            "-mountpoint", mountPoint.path
        ])
        defer {
            _ = try? runProcess("/usr/bin/hdiutil", args: ["detach", mountPoint.path, "-force"])
        }

        let contents = try FileManager.default.contentsOfDirectory(at: mountPoint, includingPropertiesForKeys: nil)
        guard let mountedApp = contents.first(where: { $0.pathExtension == "app" }) else {
            throw UpdateError.appNotFoundInDMG
        }

        let stagedApp = workDir.appendingPathComponent("RuneIsland.app", isDirectory: true)
        try runProcess("/usr/bin/ditto", args: [mountedApp.path, stagedApp.path])
        _ = try? runProcess("/usr/bin/xattr", args: ["-dr", "com.apple.quarantine", stagedApp.path])

        // İndirilen paket geçici (ad-hoc) imzalıysa ve bu Mac'te sabit bir geliştirici sertifikası varsa
        // aynı sertifikayla yeniden imzala; böylece macOS Erişilebilirlik/Otomasyon izinleri sıfırlanmaz.
        if isAdHocSigned(appURL: stagedApp), let identity = preferredLocalSigningIdentity(matching: currentBundle) {
            _ = try? runProcess("/usr/bin/codesign", args: ["--force", "--deep", "--sign", identity, stagedApp.path])
        }

        return stagedApp
    }

    nonisolated private static func isAdHocSigned(appURL: URL) -> Bool {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        proc.arguments = ["-dvv", appURL.path]
        let pipe = Pipe()
        proc.standardError = pipe
        proc.standardOutput = Pipe()
        guard (try? proc.run()) != nil else { return false }
        proc.waitUntilExit()
        let info = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return info.contains("Signature=adhoc") || !info.contains("TeamIdentifier=")
    }

    nonisolated private static func preferredLocalSigningIdentity(matching currentBundle: URL) -> String? {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        proc.arguments = ["find-identity", "-v", "-p", "codesigning"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = Pipe()
        guard (try? proc.run()) != nil else { return nil }
        proc.waitUntilExit()
        let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""

        for line in out.split(whereSeparator: \.isNewline) {
            let s = String(line)
            guard s.contains("Apple Development") || s.contains("Developer ID Application") else { continue }
            let parts = s.trimmingCharacters(in: .whitespaces).split(separator: " ")
            if parts.count >= 2 {
                return String(parts[1])
            }
        }
        return nil
    }

    private static func launchReplacementHelper(stagedApp: URL, targetApp: URL, workDir: URL) throws {
        let pid = ProcessInfo.processInfo.processIdentifier
        let lsregister = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
        let script = """
        while kill -0 \(pid) 2>/dev/null; do sleep 0.2; done
        rm -rf "$TARGET_APP"
        /usr/bin/ditto "$STAGED_APP" "$TARGET_APP"
        /usr/bin/xattr -dr com.apple.quarantine "$TARGET_APP" 2>/dev/null || true
        "\(lsregister)" -f "$TARGET_APP" >/dev/null 2>&1 || true
        /usr/bin/open -n "$TARGET_APP"
        rm -rf "$WORK_DIR"
        """

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/sh")
        proc.arguments = ["-c", script]
        var env = ProcessInfo.processInfo.environment
        env["STAGED_APP"] = stagedApp.path
        env["TARGET_APP"] = targetApp.path
        env["WORK_DIR"] = workDir.path
        proc.environment = env
        try proc.run()
    }

    nonisolated private static func runProcess(_ path: String, args: [String]) throws {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: path)
        proc.arguments = args
        let errPipe = Pipe()
        proc.standardError = errPipe
        proc.standardOutput = Pipe()
        try proc.run()
        proc.waitUntilExit()
        if proc.terminationStatus != 0 {
            let msg = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw UpdateError.processFailed(msg.isEmpty ? "Kod \(proc.terminationStatus)" : msg)
        }
    }

    // MARK: - Sürüm karşılaştırma

    static func normalizedVersion(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("v") || s.hasPrefix("V") { s.removeFirst() }
        return s
    }

    static func isRemoteVersion(_ remote: String, newerThan local: String) -> Bool {
        let r = parseVersion(remote)
        let l = parseVersion(local)
        let maxCount = max(r.parts.count, l.parts.count)
        for i in 0..<maxCount {
            let rv = i < r.parts.count ? r.parts[i] : 0
            let lv = i < l.parts.count ? l.parts[i] : 0
            if rv != lv { return rv > lv }
        }
        return r.revision > l.revision
    }

    private static func parseVersion(_ raw: String) -> (parts: [Int], revision: Int) {
        let clean = normalizedVersion(raw)
        let pieces = clean.split(separator: "-", maxSplits: 1)
        let base = pieces.first.map(String.init) ?? clean
        let parts = base.split(separator: ".").map { Int($0) ?? 0 }
        var rev = 0
        if pieces.count > 1 {
            let suffix = String(pieces[1])
            if suffix.hasPrefix("r"), let n = Int(suffix.dropFirst()) {
                rev = n
            }
        }
        return (parts, rev)
    }

    // MARK: - Modeller ve Hatalar

    private struct GitHubRelease: Decodable {
        let tagName: String
        let body: String?
        let assets: [Asset]

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case body
            case assets
        }

        struct Asset: Decodable {
            let name: String
            let browserDownloadURL: String

            enum CodingKeys: String, CodingKey {
                case name
                case browserDownloadURL = "browser_download_url"
            }
        }
    }

    enum UpdateError: LocalizedError {
        case invalidURL
        case invalidResponse
        case httpStatus(Int)
        case missingAsset
        case checksumMismatch
        case appNotFoundInDMG
        case processFailed(String)

        var errorDescription: String? {
            switch self {
            case .invalidURL: return "Geçersiz güncelleme adresi."
            case .invalidResponse: return "GitHub yanıtı okunamadı."
            case .httpStatus(let code): return "GitHub hatası (HTTP \(code))."
            case .missingAsset: return "Sürümde DMG dosyası bulunamadı."
            case .checksumMismatch: return "İndirilen dosyanın SHA-256 doğrulaması başarısız."
            case .appNotFoundInDMG: return "DMG içinde RuneIsland.app bulunamadı."
            case .processFailed(let msg): return "Kurulum hatası: \(msg)"
            }
        }
    }
}

extension UpdateService: URLSessionDownloadDelegate {
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let progress = min(1, max(0, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)))
        Task { @MainActor in
            if case .downloading = self.status {
                self.status = .downloading(progress)
            }
        }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let tempCopy = FileManager.default.temporaryDirectory.appendingPathComponent("dl-\(UUID().uuidString).dmg")
        do {
            try FileManager.default.copyItem(at: location, to: tempCopy)
            Task { @MainActor in
                self.downloadContinuation?.resume(returning: tempCopy)
                self.downloadContinuation = nil
                self.activeDownloadTask = nil
            }
        } catch {
            Task { @MainActor in
                self.downloadContinuation?.resume(throwing: error)
                self.downloadContinuation = nil
                self.activeDownloadTask = nil
            }
        }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        Task { @MainActor in
            self.downloadContinuation?.resume(throwing: error)
            self.downloadContinuation = nil
            self.activeDownloadTask = nil
        }
    }
}
