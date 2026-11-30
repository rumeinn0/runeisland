import AppKit
import ApplicationServices
import SwiftUI

struct IslandNotification: Identifiable, Equatable {
    var id = UUID()
    var appName: String
    var title: String
    var body: String
    var icon: NSImage?
    /// Uygulama simgesinin ana rengi (afişteki parıltı için).
    var tint: Color? = nil
    var date = Date()
    /// Kaynak uygulamanın konumu: geçmiş diske kaydedilip yüklenince simge buradan bulunur, tıklayınca açılır.
    var appPath: String? = nil

    static func == (a: IslandNotification, b: IslandNotification) -> Bool { a.id == b.id }
}

/// macOS diğer uygulamaların bildirimlerini okumak için herkese açık bir API sunmaz.
/// Bu yüzden Bildirim Merkezi'nin ekrandaki afişlerini Erişilebilirlik (AX) API'si ile okuruz.
/// Erişilebilirlik izni gerekir (Sistem Ayarları › Gizlilik ve Güvenlik › Erişilebilirlik).
final class NotificationWatcher: ObservableObject {
    @Published private(set) var isTrusted = AXIsProcessTrusted()
    @Published private(set) var history: [IslandNotification] = []
    var onNotification: ((IslandNotification) -> Void)?

    private var timer: Timer?
    private var seen: [String] = []
    private var seeded = false
    /// Erişilebilirlik sorguları başka bir sürece yapılır ve yavaş olabilir: ana iş parçacığında DEĞİL.
    private let queue = DispatchQueue(label: "island.notifications.ax", qos: .utility)
    private var busy = false
    /// Kilit ekranında bildirim gösterilmez; tarama durur.
    var paused = false

    private static let bannerSubroles: Set<String> = [
        "AXNotificationCenterBanner", "AXNotificationCenterAlert", "AXNotificationCenterAlertStack"
    ]

    /// Bildirim Merkezi yeni bir afiş penceresi açınca haber veren gözlemci: sürekli taramaya gerek kalmaz.
    private var observer: AXObserver?
    private var observedPID: pid_t = 0
    private var lastAttempt = Date.distantPast

    static var persistenceDisabled = false

    init() {
        if !Self.persistenceDisabled { loadHistory() }
        // Bildirim Merkezi takılırsa AX çağrıları saniyelerce beklemesin (tarama kuyruğu kilitlenmesin).
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.5)
        // Gözlemci varsa seyrek yedek tarama (2 sn), yoksa eskisi gibi 0,5 sn.
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.heartbeat() }
        queue.async { AppDirectory.warm() }
    }

    private var beats = 0
    private func heartbeat() {
        ensureObserver()
        beats += 1
        // Gözlemci varken 2 sn'de bir yedek tarama; yoksa 1 sn'de bir.
        if beats % (observer == nil ? 2 : 4) == 0 { poll() }
    }

    private func ensureObserver() {
        guard isTrusted || AXIsProcessTrusted(),
              let nc = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first
        else { return }
        let pid = nc.processIdentifier
        guard pid != observedPID else { return }
        // Başarısız denemeyi her nabızda tekrarlama: 5 sn'de bir dene.
        if observer == nil, Date().timeIntervalSince(lastAttempt) < 5 { return }
        lastAttempt = Date()
        if let old = observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(old), .commonModes)
        }
        observer = nil
        observedPID = 0
        var obs: AXObserver?
        let callback: AXObserverCallback = { _, _, _, refcon in
            guard let refcon else { return }
            let me = Unmanaged<NotificationWatcher>.fromOpaque(refcon).takeUnretainedValue()
            me.bannerAppeared()
        }
        guard AXObserverCreate(pid, callback, &obs) == .success, let obs else { return }
        let app = AXUIElementCreateApplication(pid)
        let ref = Unmanaged.passUnretained(self).toOpaque()
        var ok = false
        for n in [kAXWindowCreatedNotification, kAXCreatedNotification] {
            if AXObserverAddNotification(obs, app, n as CFString, ref) == .success { ok = true }
        }
        guard ok else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(obs), .commonModes)
        observer = obs
        observedPID = pid
    }

    /// Yeni afiş: hemen ve içerik dolarken birkaç kez daha tara (afiş ekranda belirmeden yakalansın).
    private func bannerAppeared() {
        poll()
        for t in [0.05, 0.12, 0.25, 0.45] {
            DispatchQueue.main.asyncAfter(deadline: .now() + t) { [weak self] in self?.poll() }
        }
    }

    func requestPermission() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func clearHistory() { history.removeAll(); saveHistory() }

    func remove(_ n: IslandNotification) {
        history.removeAll { $0.id == n.id }
        saveHistory()
    }

    // MARK: Kalıcı geçmiş (30 gün, en fazla 500)

    static let maxHistory = 500
    private static var historyURL: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("RuneIsland", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d.appendingPathComponent("notifications.json")
    }
    private struct Record: Codable {
        var id: UUID; var appName: String; var title: String; var body: String; var date: Date; var appPath: String?
    }
    private var saveWork: DispatchWorkItem?

    private func loadHistory() {
        guard let data = try? Data(contentsOf: Self.historyURL),
              let recs = try? JSONDecoder().decode([Record].self, from: data) else { return }
        let cutoff = Date().addingTimeInterval(-30 * 86400)
        var icons: [String: NSImage] = [:]
        history = recs.filter { $0.date > cutoff }.prefix(Self.maxHistory).map { r in
            var icon: NSImage?
            if let p = r.appPath {
                icon = icons[p] ?? NSWorkspace.shared.icon(forFile: p)
                icons[p] = icon
            }
            return IslandNotification(id: r.id, appName: r.appName, title: r.title, body: r.body, icon: icon,
                                      date: r.date, appPath: r.appPath)
        }
    }

    /// Görüntü testleri için örnek geçmiş.
    func injectDemo(_ items: [IslandNotification]) { history = items; isTrusted = true }

    private func saveHistory() {
        guard !Self.persistenceDisabled else { return }
        saveWork?.cancel()
        let recs = history.map { Record(id: $0.id, appName: $0.appName, title: $0.title, body: $0.body,
                                        date: $0.date, appPath: $0.appPath) }
        let url = Self.historyURL
        let w = DispatchWorkItem {
            DispatchQueue.global(qos: .utility).async { try? JSONEncoder().encode(recs).write(to: url, options: .atomic) }
        }
        saveWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: w)
    }

    private var pollAgain = false

    private func poll() {
        guard !paused else { return }
        // Tarama sürerken gelen istek kaybolmasın: bitince bir kez daha taranır.
        guard !busy else { pollAgain = true; return }
        busy = true
        // Yeni afişler arka kuyrukta bulunur bulunmaz gizlenir (ana iş parçacığına dönmeyi beklemeden).
        let hideNew = seeded && dismissSystemBanners
        let known = Set(seen)
        queue.async { [weak self] in
            let trusted = AXIsProcessTrusted()
            var banners: [Banner] = []
            var panelOpen = false
            if trusted,
               let nc = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first,
               case let state = Self.windowState(pid: nc.processIdentifier), state != .none {
                let big = state == .panel
                let app = AXUIElementCreateApplication(nc.processIdentifier)
                AXUIElementSetMessagingTimeout(app, 0.25)
                var listItems = 0
                for window in Self.children(app, attribute: kAXWindowsAttribute) {
                    var budget = 600
                    let before = banners.count
                    Self.findBanners(in: window, depth: 0, budget: &budget, into: &banners, listItems: &listItems)
                    for i in before..<banners.count { banners[i].window = window }
                }
                // macOS 27'de tek bir afiş de ekranı kaplayan pencerede, kaydırma alanının içinde gelir.
                // Panel (Bildirim Merkezi açık) ancak listede birden çok öğe varsa sayılır.
                panelOpen = big && (listItems > 2 || banners.count > 1)
                // İsteğe bağlı: afişin "Kapat" eylemi (macOS bunu Bildirim Merkezi'nden de siler).
                if hideNew, !panelOpen, banners.count <= 3 {
                    for b in banners where !known.contains(Self.key(b.texts)) {
                        if let el = b.element { Self.close(el) }
                    }
                }
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.busy = false
                if self.pollAgain { self.pollAgain = false; DispatchQueue.main.async { self.poll() } }
                if trusted != self.isTrusted { self.isTrusted = trusted }
                if trusted { self.handle(banners, panelOpen: panelOpen) }
            }
        }
    }

    private func handle(_ banners: [Banner], panelOpen: Bool) {
        // Bildirim Merkezi paneli açıkken listedekiler eski bildirimlerdir: hatırla ama gösterme.
        // Aynı anda çok sayıda "yeni" görünmesi de panelin açıldığı anlamına gelir.
        let quiet = panelOpen || banners.count > 3
        for banner in banners {
            let texts = banner.texts
            let key = Self.key(texts)
            guard !key.isEmpty, !seen.contains(key) else { continue }
            seen.append(key)
            if seen.count > 400 { seen.removeFirst(seen.count - 400) }
            // İlk turda ekranda zaten olanları gösterme.
            if seeded, !quiet, let n = Self.makeNotification(from: texts, description: banner.description) {
                history.insert(n, at: 0)
                if history.count > Self.maxHistory { history.removeLast(history.count - Self.maxHistory) }
                saveHistory()
                onNotification?(n)
            }
        }
        seeded = true
    }

    /// Bildirimin kimliği: zaman yazıları ("şimdi", "5 dk önce", "14:32") ve yığın sayaçları ("+2") hariç.
    /// Yoksa afişte "şimdi" görünen bildirim, panelde "5 dk önce" olunca yeni sanılıyordu.
    static func key(_ texts: [String]) -> String {
        texts.filter { !isVolatile($0) }.prefix(4).joined(separator: "|")
    }

    static func isVolatile(_ t: String) -> Bool {
        let l = t.lowercased().trimmingCharacters(in: .whitespaces)
        if ["now", "şimdi", "dün", "yesterday", "bugün", "today"].contains(l) { return true }
        if l.hasSuffix(" önce") || l.hasSuffix(" ago") { return true }
        let patterns = [#"^\d{1,2}[:.]\d{2}( ?(am|pm|öö|ös))?$"#,              // 14:32
                        #"^\d+ ?(sn|s|dk|d|m|min|sa|h|g|gün|w|hf)\.?$"#,      // 5 dk, 2h
                        #"^\+?\d+( (more|tane|bildirim)( daha)?)?$"#,          // +2, 3 more
                        #"^\d+ (more|tane|bildirim|notifications?)\b.*$"#]
        return patterns.contains { l.range(of: $0, options: .regularExpression) != nil }
    }

    enum WindowState { case none, banner, panel }

    /// Bildirim Merkezi penceresi: yok / küçük afiş / ekranı kaplayan panel (bildirim listesi açık).
    private static func windowState(pid: pid_t) -> WindowState {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return .banner }
        var state = WindowState.none
        let screenH = NSScreen.screens.map(\.frame.height).max() ?? 900
        for w in list where (w[kCGWindowOwnerPID as String] as? Int32) == pid {
            let layer = w[kCGWindowLayer as String] as? Int ?? 0
            guard layer >= 0, let b = w[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: b as CFDictionary), r.width > 60, r.height > 30 else { continue }
            if r.height > screenH * 0.6 { return .panel }
            state = .banner
        }
        return state
    }

    // MARK: - AX gezinme

    private static func attribute(_ el: AXUIElement, _ name: String) -> AnyObject? {
        var value: AnyObject?
        return AXUIElementCopyAttributeValue(el, name as CFString, &value) == .success ? value : nil
    }

    private static func children(_ el: AXUIElement, attribute name: String = kAXChildrenAttribute) -> [AXUIElement] {
        (attribute(el, name) as? [AXUIElement]) ?? []
    }

    struct Banner {
        var texts: [String]
        var description: String?
        var element: AXUIElement? = nil
        var window: AXUIElement? = nil
    }

    /// true: ada bir bildirimi gösterince macOS'un kendi afişi hemen kapatılır (Bildirim Merkezi'nde kalır).
    var dismissSystemBanners: Bool {
        let d = UserDefaults.standard
        return d.bool(forKey: "hideSystemBanners") && d.bool(forKey: "showNotifications")
    }

    /// Afişin "Kapat" eylemi. Pencere taşınmaz: macOS 27 afiş penceresini yeniden kullanır, taşınırsa sonraki afişler kaybolur.
    private static func close(_ el: AXUIElement) {
        var names: CFArray?
        guard AXUIElementCopyActionNames(el, &names) == .success, let list = names as? [String] else { return }
        if let pick = list.first(where: { $0.lowercased().contains("close") || $0.lowercased().contains("kapat") }) {
            AXUIElementPerformAction(el, pick as CFString)
        }
    }

    private static func findBanners(in el: AXUIElement, depth: Int, budget: inout Int, into result: inout [Banner],
                                    listItems: inout Int) {
        guard depth < 14, budget > 0 else { return }
        budget -= 1
        if (attribute(el, kAXRoleAttribute) as? String) == kAXScrollAreaRole {
            // Kaydırma alanının doğrudan içeriği (afiş, yığın, başlıklar…)
            listItems = max(listItems, children(el).count)
        }
        if let sub = attribute(el, kAXSubroleAttribute) as? String, bannerSubroles.contains(sub) {
            var texts: [String] = []
            var b = 120
            collectTexts(el, depth: 0, budget: &b, into: &texts)
            let desc = attribute(el, kAXDescriptionAttribute) as? String
            if texts.isEmpty, let desc {
                texts = desc.components(separatedBy: ", ")
            }
            if !texts.isEmpty { result.append(Banner(texts: texts, description: desc, element: el)) }
            return
        }
        for child in children(el) {
            findBanners(in: child, depth: depth + 1, budget: &budget, into: &result, listItems: &listItems)
        }
    }

    private static func collectTexts(_ el: AXUIElement, depth: Int, budget: inout Int, into texts: inout [String]) {
        guard depth < 10, budget > 0 else { return }
        budget -= 1
        if (attribute(el, kAXRoleAttribute) as? String) == kAXStaticTextRole,
           let v = attribute(el, kAXValueAttribute) as? String {
            let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty, !texts.contains(t) { texts.append(t) }
        }
        for child in children(el) { collectTexts(child, depth: depth + 1, budget: &budget, into: &texts) }
    }

    // MARK: - Ayrıştırma

    static func makeNotification(from texts: [String], description: String? = nil) -> IslandNotification? {
        var parts = texts
        var appName = ""
        var appURL: URL?
        var icon: NSImage?

        // 1) Metinlerden biri bir uygulamanın adıysa (Türkçe adı dahil) onu kaynak uygulama say.
        if let idx = parts.firstIndex(where: { AppDirectory.lookup($0) != nil }) {
            appName = parts.remove(at: idx)
            appURL = AppDirectory.lookup(appName)
        }
        // 2) Yeni macOS'ta uygulama adı çoğunlukla afişin açıklamasında: "Mesajlar, Ece, Merhaba".
        if appURL == nil, let description {
            for candidate in description.components(separatedBy: ", ").prefix(3) {
                let c = candidate.trimmingCharacters(in: .whitespaces)
                if let url = AppDirectory.lookup(c) {
                    appName = c
                    appURL = url
                    parts.removeAll { $0 == c }
                    break
                }
            }
        }
        if let appURL {
            if let running = NSWorkspace.shared.runningApplications.first(where: { $0.bundleURL == appURL }), let i = running.icon {
                icon = i
            } else {
                icon = NSWorkspace.shared.icon(forFile: appURL.path)
            }
            icon?.size = NSSize(width: 128, height: 128)
            if appName.isEmpty { appName = FileManager.default.displayName(atPath: appURL.path) }
        }
        // Zaman damgaları ("şimdi", "now", "2 dk önce") gövdede gösterilmesin.
        parts.removeAll { t in
            let l = t.lowercased()
            return l == "now" || l == "şimdi" || l.hasSuffix(" önce") || l.hasSuffix(" ago")
        }
        guard let title = parts.first else { return nil }
        let body = parts.dropFirst().joined(separator: " · ")
        let tint = icon.flatMap { MediaController.vibrantAverageColor(of: $0) }
        return IslandNotification(appName: appName.isEmpty ? "Bildirim" : appName, title: title, body: body,
                                  icon: icon, tint: tint, appPath: appURL?.path)
    }
}

/// Kurulu uygulamaların adları (dosya adı ve Türkçe görünen adı) → konumları.
/// Bir kez arka planda taranır; böylece kapalı uygulamaların bildirimlerinde de doğru simge çıkar.
enum AppDirectory {
    private static var map: [String: URL] = [:]
    private static var built = false
    private static let lock = NSLock()

    static func warm() { lock.lock(); defer { lock.unlock() }; buildIfNeeded() }

    static func lookup(_ name: String) -> URL? {
        let key = name.trimmingCharacters(in: .whitespaces).lowercased()
        guard key.count >= 2, key.count <= 40 else { return nil }
        lock.lock(); defer { lock.unlock() }
        buildIfNeeded()
        if let u = map[key] { return u }
        // Çalışan ama standart klasörlerde olmayan uygulamalar.
        if let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName?.lowercased() == key }),
           let url = app.bundleURL {
            map[key] = url
            return url
        }
        return nil
    }

    /// Uygulamanın görünen adları: Info.plist'teki ad ve Türkçe / İngilizce / sistem dilindeki yerelleştirilmiş adlar.
    private static func names(of url: URL) -> Set<String> {
        var out = Set<String>()
        func add(_ v: Any?) {
            if let s = v as? String, !s.isEmpty { out.insert(s.replacingOccurrences(of: ".app", with: "").lowercased()) }
        }
        add(FileManager.default.displayName(atPath: url.path))
        let res = url.appendingPathComponent("Contents/Resources")
        if let info = NSDictionary(contentsOf: url.appendingPathComponent("Contents/Info.plist")) {
            add(info["CFBundleDisplayName"]); add(info["CFBundleName"])
        }
        var langs = ["tr", "en"]
        langs += Locale.preferredLanguages.map { String($0.prefix(2)) }
        if let table = NSDictionary(contentsOf: res.appendingPathComponent("InfoPlist.loctable")) {
            for l in Set(langs) {
                let d = (table[l] ?? table[l == "en" ? "en_US" : l]) as? [String: Any]
                add(d?["CFBundleDisplayName"]); add(d?["CFBundleName"])
            }
        }
        for l in Set(langs) {
            for folder in ["\(l).lproj", l == "en" ? "English.lproj" : "\(l)_TR.lproj"] {
                if let d = NSDictionary(contentsOf: res.appendingPathComponent(folder).appendingPathComponent("InfoPlist.strings")) {
                    add(d["CFBundleDisplayName"]); add(d["CFBundleName"])
                }
            }
        }
        return out
    }

    private static func buildIfNeeded() {
        guard !built else { return }
        built = true
        let fm = FileManager.default
        let dirs = ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
                    "/System/Library/CoreServices", fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path]
        for dir in dirs {
            guard let items = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for item in items where item.hasSuffix(".app") {
                let url = URL(fileURLWithPath: dir).appendingPathComponent(item)
                let fileName = String(item.dropLast(4)).lowercased()
                if map[fileName] == nil { map[fileName] = url }
                for name in names(of: url) where map[name] == nil { map[name] = url }
            }
        }
    }
}
