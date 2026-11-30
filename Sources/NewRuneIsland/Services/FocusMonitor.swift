import AppKit
import ApplicationServices
import Intents

/// "Rahatsız Etme" / Odak durumunu izler. Tüm okumalar ARKA PLANDA yapılır
/// (sistem sorguları onlarca ms sürebilir; ana iş parçacığında yapılırsa animasyonlar takılır).
/// 1) İzin verildiyse Apple'ın Odak API'si (INFocusStatusCenter).
/// 2) Erişilebilirlik izniyle menü çubuğundaki Odak simgesi.
/// 3) İzin gerektirmeyen yol: Denetim Merkezi'nin Odak simgesini gösterip göstermediği tercihi.
final class FocusMonitor: ObservableObject {
    @Published private(set) var isFocused = false
    /// Durum değişince (ilk okuma hariç) çağrılır.
    var onChange: ((Bool) -> Void)?

    private var timer: Timer?
    private var primed = false
    private let queue = DispatchQueue(label: "island.focus", qos: .utility)
    private var busy = false
    private var intentsAuthorized = false
    private var lastAuthCheck = Date.distantPast
    private var lastLogLine = ""

    private static func log(_ s: String) {
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/RuneIsland")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("focus.log")
        let entry = "\(ISO8601DateFormatter().string(from: Date())) \(s)\n"
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile(); h.write(entry.data(using: .utf8)!); try? h.close()
        } else {
            try? entry.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    func start() {
        guard timer == nil else { return }
        queue.async {
            if #available(macOS 12.0, *) {
                let c = INFocusStatusCenter.default
                if c.authorizationStatus == .notDetermined { c.requestAuthorization { _ in } }
            }
        }
        poll()
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in self?.poll() }
        t.tolerance = 0.3
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func poll() {
        guard !busy else { return }
        busy = true
        queue.async { [weak self] in
            guard let self else { return }
            // İzin durumunu seyrek kontrol et.
            if Date().timeIntervalSince(self.lastAuthCheck) > 30 {
                self.lastAuthCheck = Date()
                if #available(macOS 12.0, *) {
                    self.intentsAuthorized = INFocusStatusCenter.default.authorizationStatus == .authorized
                }
            }
            let a = self.intentsAuthorized ? Self.intentsFocused() : nil
            let b = Self.menuBarFocused()
            let c = Self.controlCenterShowsFocus()
            let d = Self.assertionsFocused()
            // Kaynaklardan biri "açık" diyorsa açıktır (Odak API'si paylaşım kapalıyken hep "kapalı" der).
            let v = [a, b, c, d].contains(true)
            // Tanılama: kaynaklardan biri değişince günlüğe yaz (~/Library/Logs/RuneIsland/focus.log).
            let line = "intents=\(String(describing: a)) auth=\(self.intentsAuthorized) menubar=\(String(describing: b)) cc=\(String(describing: c)) file=\(String(describing: d)) → \(v)"
            if line != self.lastLogLine {
                self.lastLogLine = line
                Self.log(line)
            }
            DispatchQueue.main.async {
                self.busy = false
                guard self.primed else { self.isFocused = v; self.primed = true; return }
                if v != self.isFocused {
                    self.isFocused = v
                    self.onChange?(v)
                }
            }
        }
    }

    /// Denetim Merkezi, Odak simgesini menü çubuğunda gösterirken bunu tercihlerine yazar
    /// (varsayılan ayarda simge yalnızca Odak açıkken görünür). İzin gerektirmez.
    static func controlCenterShowsFocus() -> Bool? {
        let domain = "com.apple.controlcenter" as CFString
        CFPreferencesAppSynchronize(domain)
        for key in ["NSStatusItem VisibleCC FocusModes", "NSStatusItem Visible FocusModes",
                    "NSStatusItem VisibleCC Focus", "NSStatusItem Visible Focus"] {
            if let v = CFPreferencesCopyAppValue(key as CFString, domain) {
                return (v as? Bool) ?? ((v as? NSNumber)?.boolValue ?? false)
            }
        }
        return nil
    }

    private static var assertionsURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/DoNotDisturb/DB/Assertions.json")
    }

    /// Tam Disk Erişimi verildi mi (Odak kayıt dosyası okunabiliyor mu)?
    static var hasFileAccess: Bool { (try? Data(contentsOf: assertionsURL)) != nil }

    /// macOS'un Odak kayıt dosyası: elle açılan her Odak (Rahatsız Etme dahil) burada bir kayıt olarak durur.
    /// Tam Disk Erişimi gerektirir; yoksa nil döner.
    static func assertionsFocused() -> Bool? {
        guard let data = try? Data(contentsOf: assertionsURL),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let entries = json["data"] as? [[String: Any]] ?? []
        for e in entries {
            if let records = e["storeAssertionRecords"] as? [Any], !records.isEmpty { return true }
        }
        return false
    }

    /// Apple'ın resmi Odak API'si (yalnızca izin verildiyse).
    static func intentsFocused() -> Bool? {
        guard #available(macOS 12.0, *) else { return nil }
        let c = INFocusStatusCenter.default
        guard c.authorizationStatus == .authorized else { return nil }
        return c.focusStatus.isFocused
    }

    /// Menü çubuğundaki Odak (ay) simgesi. Varsayılan ayarda yalnızca Odak açıkken görünür.
    /// Simge bulunamazsa nil döner (başka yöntem denensin).
    static func menuBarFocused() -> Bool? {
        guard AXIsProcessTrusted(),
              let cc = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.controlcenter").first
        else { return nil }
        let app = AXUIElementCreateApplication(cc.processIdentifier)
        var bar: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, "AXExtrasMenuBar" as CFString, &bar) == .success,
              let barEl = bar else { return nil }
        var kids: CFTypeRef?
        guard AXUIElementCopyAttributeValue(barEl as! AXUIElement, kAXChildrenAttribute as CFString, &kids) == .success,
              let items = kids as? [AXUIElement] else { return nil }
        for item in items {
            let id = string(item, "AXIdentifier") ?? ""
            if id.lowercased().contains("focus") || id.lowercased().contains("donotdisturb") {
                // "Her zaman göster" seçiliyse simge hep vardır; o zaman açıklamadan anlamaya çalış.
                let desc = (string(item, kAXDescriptionAttribute) ?? "") + " " + (string(item, kAXValueAttribute) ?? "")
                let d = desc.lowercased()
                if d.contains("off") || d.contains("kapalı") || d.contains("kapali") { return false }
                return true
            }
        }
        return nil
    }

    private static func string(_ el: AXUIElement, _ attr: String) -> String? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &v) == .success else { return nil }
        return v as? String
    }

    /// Geliştirme: menü çubuğu öğelerini dosyaya yazar.
    static func probe(to path: String) {
        var out = "trusted=\(AXIsProcessTrusted())\n"
        if #available(macOS 12.0, *) {
            out += "intentsAuth=\(INFocusStatusCenter.default.authorizationStatus.rawValue)\n"
            out += "intentsIsFocused=\(String(describing: INFocusStatusCenter.default.focusStatus.isFocused))\n"
        }
        if let cc = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.controlcenter").first {
            let app = AXUIElementCreateApplication(cc.processIdentifier)
            var bar: CFTypeRef?
            if AXUIElementCopyAttributeValue(app, "AXExtrasMenuBar" as CFString, &bar) == .success, let b = bar {
                var kids: CFTypeRef?
                AXUIElementCopyAttributeValue(b as! AXUIElement, kAXChildrenAttribute as CFString, &kids)
                for item in (kids as? [AXUIElement]) ?? [] {
                    out += "id=\(string(item, "AXIdentifier") ?? "-") desc=\(string(item, kAXDescriptionAttribute) ?? "-") value=\(string(item, kAXValueAttribute) ?? "-") title=\(string(item, kAXTitleAttribute) ?? "-")\n"
                }
            } else { out += "no extras bar\n" }
        }
        out += "menuBarFocused=\(String(describing: menuBarFocused()))\n"
        out += "controlCenterShowsFocus=\(String(describing: controlCenterShowsFocus()))\n"
        out += "assertionsFocused=\(String(describing: assertionsFocused()))\n"
        try? out.write(toFile: path, atomically: true, encoding: .utf8)
    }
}
