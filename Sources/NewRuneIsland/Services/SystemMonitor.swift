import AppKit
import CoreGraphics

/// Ekran penceresi listesine bakarak iki şeyi izler:
/// 1. Öndeki uygulama tam ekranda mı? (menü çubuğu gizli + pencere ekranı kaplıyor)
/// 2. macOS ekran kaydı (⌘⇧5 / QuickTime) açık mı? (menü çubuğundaki "durdur" düğmesi)
final class SystemMonitor: ObservableObject {
    @Published private(set) var isFullscreen = false
    @Published private(set) var isRecording = false
    @Published private(set) var recordingStart: Date?

    /// Adanın bulunduğu ekran.
    var screenProvider: () -> NSScreen? = { NSScreen.main }

    private var timer: Timer?

    init() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.7, repeats: true) { [weak self] _ in self?.evaluate() }
        let wnc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            wnc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.evaluate()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self?.evaluate() }
            }
        }
        evaluate()
    }

    /// Pencere listesi arka planda okunur: ana iş parçacığı (animasyonlar) hiç beklemez.
    private let queue = DispatchQueue(label: "island.system.windows", qos: .utility)
    private var busy = false
    /// Kilitliyken tam ekran / kayıt denetimine gerek yok.
    var paused = false

    func evaluate() {
        guard !paused, !busy, let screen = screenProvider() else { return }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
        let sf = screen.frame
        let cgScreen = CGRect(x: sf.minX, y: primaryHeight - sf.maxY, width: sf.width, height: sf.height)
        let safeTop = screen.safeAreaInsets.top
        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        busy = true
        queue.async { [weak self] in
            let result = Self.scan(cgScreen: cgScreen, safeTop: safeTop, frontPID: frontPID)
            DispatchQueue.main.async {
                guard let self else { return }
                self.busy = false
                guard let (full, recording) = result else { return }
                if full != self.isFullscreen { self.isFullscreen = full }
                if recording != self.isRecording {
                    self.isRecording = recording
                    self.recordingStart = recording ? Date() : nil
                }
            }
        }
    }

    private static func scan(cgScreen: CGRect, safeTop: CGFloat, frontPID: pid_t?) -> (Bool, Bool)? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return nil }

        let ownPID = ProcessInfo.processInfo.processIdentifier
        let menuLevel = Int(CGWindowLevelForKey(.mainMenuWindow))
        let statusLevel = Int(CGWindowLevelForKey(.statusWindow))

        var menubarVisible = false
        var covering = false
        var recording = false
        // macOS 27: kayıt sürerken "Screenshot" uygulamasının yalnızca tam ekran katmanı durur
        // (seçim katmanı ve araç çubuğu kapanmıştır). Küçük durdur penceresi artık yok.
        var captureOverlay = false
        var captureToolbar = false
        var captureSelecting = false

        for w in list {
            let layer = w[kCGWindowLayer as String] as? Int ?? 0
            let owner = w[kCGWindowOwnerName as String] as? String ?? ""
            let pid = w[kCGWindowOwnerPID as String] as? Int32
            guard let dict = w[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: dict as CFDictionary) else { continue }

            if layer == menuLevel, owner == "Window Server",
               rect.intersects(cgScreen), abs(rect.minY - cgScreen.minY) < 2 {
                menubarVisible = true
            }
            if layer == 0, let pid, pid == frontPID, pid != ownPID,
               rect.intersects(cgScreen),
               rect.width >= cgScreen.width - 1,
               rect.height >= cgScreen.height - safeTop - 1 {
                covering = true
            }
            if layer == statusLevel, owner == "screencaptureui", rect.width < 90 {
                recording = true
            }
            if owner == "Screenshot" || owner == "screencaptureui" {
                if rect.height < 140 { captureToolbar = true }
                else if rect.width >= cgScreen.width * 0.9, rect.height >= cgScreen.height * 0.9 { captureOverlay = true }
            }
            if owner == "screencapture" { captureSelecting = true }
        }
        if !recording, captureOverlay, !captureToolbar, !captureSelecting,
           Date().timeIntervalSince(ScreenshotWatcher.lastStillCapture) > 12,
           !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.screencaptureui").isEmpty {
            recording = true
        }

        // Yeni macOS'ta durdur düğmesi ayrı bir pencere değil, screencaptureui'nin menü çubuğu öğesi.
        if !recording { recording = recordingStatusItemVisible() }
        return (!menubarVisible && covering, recording)
    }

    /// screencaptureui menü çubuğuna bir öğe (■ durdur) koyduysa kayıt sürüyor demektir.
    private static func recordingStatusItemVisible() -> Bool {
        guard AXIsProcessTrusted(),
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.screencaptureui").first
        else { return false }
        let el = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(el, 0.2)
        var bar: AnyObject?
        guard AXUIElementCopyAttributeValue(el, "AXExtrasMenuBar" as CFString, &bar) == .success, let bar else { return false }
        var kids: AnyObject?
        AXUIElementCopyAttributeValue(bar as! AXUIElement, kAXChildrenAttribute as CFString, &kids)
        return ((kids as? [AXUIElement])?.count ?? 0) > 0
    }
}
