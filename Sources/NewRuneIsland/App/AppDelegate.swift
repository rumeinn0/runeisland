import AppKit
import SwiftUI

/// Menü çubuğunda simge yok: ayarlara adadaki ⚙︎ düğmesinden, adaya sağ tıklayarak
/// ya da uygulamayı Finder'dan yeniden açarak ulaşılır.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettings.shared
    private var model: IslandViewModel!
    private var islandController: IslandWindowController!
    private var settingsController: SettingsWindowController!
    private var onboardingController: OnboardingWindowController!
    private var lyricsController: LyricsWindowController!
    private var sideHUDController: SideHUDController!
    private var mediaKeys: MediaKeyInterceptor!
    private var mediaKeysSub: Any?
    private var lockScreen: LockScreenManager!

    func applicationDidFinishLaunching(_ notification: Notification) {
        model = IslandViewModel(settings: settings,
                                media: MediaController(settings: settings),
                                volume: VolumeController(),
                                brightness: BrightnessController(),
                                battery: BatteryMonitor(),
                                notifications: NotificationWatcher(),
                                stopwatch: Stopwatch(),
                                system: SystemMonitor())
        islandController = IslandWindowController(model: model)
        settingsController = SettingsWindowController(model: model)
        onboardingController = OnboardingWindowController(model: model)
        lyricsController = LyricsWindowController(model: model)
        mediaKeys = MediaKeyInterceptor()
        mediaKeys.handler = { [weak self] key, fine in self?.model.handleMediaKey(key, fine: fine) ?? false }
        mediaKeysSub = settings.$hideSystemHUD.sink { [weak self] on in self?.mediaKeys.enabled = on }
        sideHUDController = SideHUDController(hud: model.sideHUD, settings: settings) { [weak self] in
            self?.islandController.currentScreen
        }
        lockScreen = LockScreenManager(model: model)
        lockScreen.islandWindow = { [weak self] in self?.islandController.window }
        model.openSettings = { [weak self] in self?.settingsController.show() }
        model.openOnboarding = { [weak self] in self?.onboardingController.show() }
        model.openLyrics = { [weak self] in self?.lyricsController.show() }
        model.previewLockScreen = { [weak self] in self?.lockScreen.preview() }

        islandController.show()
        // Geliştirme: ölçüm için söz penceresini doğrudan aç.
        if CommandLine.arguments.contains("--open-lyrics") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.lyricsController.show() }
        }
        model.bluetooth.start()
        model.focus.start()
        UpdateService.shared.startAutoCheck(settings: settings)

        // İlk açılışta hoş geldin ve kurulum penceresini göster.
        if CommandLine.arguments.contains("--onboarding") || !UserDefaults.standard.bool(forKey: "didOnboard") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                self?.onboardingController.show()
            }
        }
    }

    /// Uygulama zaten açıkken tekrar açılırsa (Finder / Spotlight) ayarları göster.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if lyricsController.handleReopen() { return true }
        settingsController.show()
        return true
    }

    /// Söz ekranı açıkken ⌘Q yalnızca sözleri kapatır; ada kapanmaz.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if (lyricsController.isOpen || lyricsController.isMinimized), NSApp.currentEvent?.type == .keyDown {
            lyricsController.close()
            return .terminateCancel
        }
        return .terminateNow
    }
}
