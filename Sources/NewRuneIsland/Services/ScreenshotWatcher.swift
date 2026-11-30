import AppKit
import QuickLookThumbnailing

struct CapturedShot: Equatable {
    let url: URL
    let thumbnail: NSImage
    let pixelSize: CGSize
    let isVideo: Bool
    /// Ekran görüntüsü panoya alındıysa (dosya yok; önizleme için geçici kopyası var).
    var fromClipboard = false
    let date = Date()
    static func == (a: CapturedShot, b: CapturedShot) -> Bool { a.url == b.url && a.date == b.date }
}

/// Yeni ekran görüntülerini / kayıtlarını Spotlight'ın "ekran yakalama" işaretiyle izler (klasör nerede olursa olsun).
final class ScreenshotWatcher {
    var onCapture: ((CapturedShot) -> Void)?
    private let query = NSMetadataQuery()
    private let started = Date()
    private var seen = Set<String>()

    /// Son durağan ekran görüntüsü anı: ⌘⇧5 ile görüntü alınınca kalan katman kayıt sanılmasın.
    static var lastStillCapture = Date.distantPast
    /// macOS 27'de dosyalar "ekran yakalama" diye işaretlenmiyor: yakalama klasöründeki yeni dosyalar da izlenir.
    private let fileQuery = NSMetadataQuery()
    private var pendingMovies = Set<String>()

    private var changeCount = NSPasteboard.general.changeCount
    private var lastCaptureProcess = Date.distantPast
    private var timer: Timer?

    init() {
        // Panoya alınan ekran görüntüleri (⌃⌘⇧3 / ⌃⌘⇧4 ya da "Panoya" ayarı): dosya oluşmaz, panoyu izleriz.
        timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in self?.pollPasteboard() }
        timer?.tolerance = 0.1
        // Bir günden eski geçici önizlemeleri temizle.
        DispatchQueue.global(qos: .background).async {
            let fm = FileManager.default
            let dir = fm.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("RuneIsland/Captures")
            for u in (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.creationDateKey])) ?? [] {
                let d = (try? u.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date()
                if Date().timeIntervalSince(d) > 86_400 { try? fm.removeItem(at: u) }
            }
        }
        query.predicate = NSPredicate(format: "kMDItemIsScreenCapture == 1")
        query.searchScopes = [NSMetadataQueryLocalComputerScope]
        NotificationCenter.default.addObserver(self, selector: #selector(updated(_:)),
                                               name: .NSMetadataQueryDidUpdate, object: query)
        query.start()

        fileQuery.predicate = NSPredicate(format: "(kMDItemContentTypeTree == 'public.movie' || kMDItemContentTypeTree == 'public.image') && kMDItemFSCreationDate >= %@",
                                          started as NSDate)
        fileQuery.searchScopes = Self.captureFolders()
        NotificationCenter.default.addObserver(self, selector: #selector(updated(_:)),
                                               name: .NSMetadataQueryDidUpdate, object: fileQuery)
        fileQuery.start()
    }

    /// Ekran görüntülerinin kaydedildiği klasör (Ekran Görüntüsü ayarı) ve Masaüstü.
    private static func captureFolders() -> [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        var out = [home.appendingPathComponent("Desktop")]
        if let loc = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location") {
            let u = URL(fileURLWithPath: (loc as NSString).expandingTildeInPath)
            if u.path != out[0].path { out.append(u) }
        }
        return out
    }

    @objc private func updated(_ note: Notification) {
        let items = (note.userInfo?[NSMetadataQueryUpdateAddedItemsKey] as? [NSMetadataItem] ?? [])
            + (note.userInfo?[NSMetadataQueryUpdateChangedItemsKey] as? [NSMetadataItem] ?? [])
        let flagged = (note.object as? NSMetadataQuery) === query
        for item in items {
            guard let path = item.value(forAttribute: NSMetadataItemPathKey) as? String, !seen.contains(path) else { continue }
            let created = item.value(forAttribute: NSMetadataItemFSCreationDateKey) as? Date ?? .distantPast
            let changed = item.value(forAttribute: NSMetadataItemFSContentChangeDateKey) as? Date ?? created
            // Yalnızca az önce çekilenler (eski dosyalar yeniden indekslenince gösterme).
            // Uzun kayıtlarda dosya kaydın başında oluşur: son değişiklik anına bakılır.
            guard created > started, Date().timeIntervalSince(changed) < 40 else { continue }
            // İşaretsiz dosya: yalnızca ekran yakalama arayüzü az önce çalıştıysa (indirilen resimler sayılmaz).
            if !flagged {
                if captureProcessRecentlyRunning() == false { continue }
            }
            let url = URL(fileURLWithPath: path)
            if ["mov", "mp4"].contains(url.pathExtension.lowercased()) {
                waitForMovie(url)
                continue
            }
            seen.insert(path)
            Self.lastStillCapture = Date()
            load(url)
        }
    }

    private func captureProcessRecentlyRunning() -> Bool {
        if !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.screencaptureui").isEmpty {
            lastCaptureProcess = Date()
        }
        return Date().timeIntervalSince(lastCaptureProcess) < 20 || Self.captureProcessRunning()
    }

    /// Kayıt dosyası kayıt sürerken büyür: boyutu 1,5 sn sabit kalınca (kayıt bitince) gösterilir.
    private func waitForMovie(_ url: URL, lastSize: Int64 = -1, tries: Int = 0) {
        let path = url.path
        guard !seen.contains(path), tries < 2400 else { return }    // en fazla ~1 saat bekle
        if tries == 0 { guard pendingMovies.insert(path).inserted else { return } }
        let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)?.int64Value ?? -1
        if size > 0, size == lastSize {
            pendingMovies.remove(path)
            seen.insert(path)
            load(url)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.waitForMovie(url, lastSize: size, tries: tries + 1)
        }
    }

    private func pollPasteboard() {
        // Ucuz denetim her turda; süreç listesi taraması yalnızca pano değişince.
        if !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.screencaptureui").isEmpty {
            lastCaptureProcess = Date()
        }
        let pb = NSPasteboard.general
        guard pb.changeCount != changeCount else { return }
        changeCount = pb.changeCount
        if Self.captureProcessRunning() { lastCaptureProcess = Date() }
        // Yalnızca ekran yakalama aracı az önce çalıştıysa ve panoda sadece resim varsa.
        guard Date().timeIntervalSince(lastCaptureProcess) < 3 else { return }
        let types = pb.types ?? []
        guard !types.contains(.string), !types.contains(.fileURL),
              types.contains(.png) || types.contains(.tiff),
              let img = NSImage(pasteboard: pb), let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil)
        else { return }
        let px = CGSize(width: cg.width, height: cg.height)
        Self.lastStillCapture = Date()
        DispatchQueue.global(qos: .utility).async { [weak self] in
            // Rafa ekleme / sürükleme için geçici PNG.
            let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("RuneIsland/Captures", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd 'saat' HH.mm.ss"
            let url = dir.appendingPathComponent("Ekran Resmi \(f.string(from: Date())).png")
            if let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) { try? png.write(to: url) }
            DispatchQueue.main.async {
                self?.onCapture?(CapturedShot(url: url, thumbnail: img, pixelSize: px, isVideo: false, fromClipboard: true))
            }
        }
    }

    /// screencaptureui (⌘⇧4 / ⌘⇧5 arayüzü) ya da screencapture (⌘⇧3) şu an çalışıyor mu?
    private static func captureProcessRunning() -> Bool {
        if !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.screencaptureui").isEmpty { return true }
        var pids = [pid_t](repeating: 0, count: 4096)
        let n = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        guard n > 0 else { return false }
        var name = [CChar](repeating: 0, count: 64)
        for pid in pids.prefix(Int(n)) where pid > 0 {
            if proc_name(pid, &name, UInt32(name.count)) > 0, String(cString: name) == "screencapture" { return true }
        }
        return false
    }

    private func load(_ url: URL) {
        let isVideo = ["mov", "mp4"].contains(url.pathExtension.lowercased())
        let px: CGSize = {
            guard !isVideo, let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
                  let w = p[kCGImagePropertyPixelWidth] as? Int, let h = p[kCGImagePropertyPixelHeight] as? Int
            else { return .zero }
            return CGSize(width: w, height: h)
        }()
        let req = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 240, height: 160),
                                               scale: NSScreen.main?.backingScaleFactor ?? 2, representationTypes: .thumbnail)
        QLThumbnailGenerator.shared.generateBestRepresentation(for: req) { [weak self] rep, _ in
            guard let img = rep?.nsImage else { return }
            DispatchQueue.main.async {
                self?.onCapture?(CapturedShot(url: url, thumbnail: img, pixelSize: px, isVideo: isVideo))
            }
        }
    }
}
