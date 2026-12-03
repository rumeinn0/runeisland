import SwiftUI
import ServiceManagement

enum IslandStyle: String, CaseIterable, Identifiable {
    case island, notch
    var id: String { rawValue }
    var title: String {
        switch self {
        case .island: return L10n.t(.styleIsland)
        case .notch: return L10n.t(.styleNotch)
        }
    }
}

enum MediaSourcePreference: String, CaseIterable, Identifiable {
    case automatic, spotify, music
    var id: String { rawValue }
    var title: String {
        switch self {
        case .automatic: return L10n.t(.mediaAuto)
        case .spotify: return L10n.t(.mediaSpotify)
        case .music: return L10n.t(.mediaMusic)
        }
    }
}

enum DisplayChoice: String, CaseIterable, Identifiable {
    case automatic, main, builtin
    var id: String { rawValue }
    var title: String {
        switch self {
        case .automatic: return L10n.t(.displayAuto)
        case .main: return L10n.t(.displayMain)
        case .builtin: return L10n.t(.displayBuiltin)
        }
    }
}

/// Ses / parlaklık çubuğunun ekrandaki yeri (her zaman o kenarın tam ortasında).
enum HUDEdge: String, CaseIterable, Identifiable {
    case left, right, top, bottom
    var id: String { rawValue }
    var title: String {
        switch self {
        case .left: return L10n.t(.edgeLeft)
        case .right: return L10n.t(.edgeRight)
        case .top: return L10n.t(.edgeTop)
        case .bottom: return L10n.t(.edgeBottom)
        }
    }
    var isVertical: Bool { self == .left || self == .right }
}

enum AccentTheme: String, CaseIterable, Identifiable {
    case album, white, blue, purple, pink, orange, green, teal
    var id: String { rawValue }
    var title: String {
        switch self {
        case .album: return L10n.t(.themeAlbum)
        case .white: return L10n.t(.themeWhite)
        case .blue: return L10n.t(.themeBlue)
        case .purple: return L10n.t(.themePurple)
        case .pink: return L10n.t(.themePink)
        case .orange: return L10n.t(.themeOrange)
        case .green: return L10n.t(.themeGreen)
        case .teal: return L10n.t(.themeTeal)
        }
    }
    /// .album için nil: albüm rengi kullanılır.
    var color: Color? {
        switch self {
        case .album: return nil
        case .white: return .white
        case .blue: return Color(red: 0.25, green: 0.6, blue: 1)
        case .purple: return Color(red: 0.69, green: 0.45, blue: 1)
        case .pink: return Color(red: 1, green: 0.38, blue: 0.62)
        case .orange: return Color(red: 1, green: 0.62, blue: 0.2)
        case .green: return Color(red: 0.3, green: 0.88, blue: 0.5)
        case .teal: return Color(red: 0.3, green: 0.85, blue: 0.9)
        }
    }
}

enum LockGlassStyle: String, CaseIterable, Identifiable {
    case clear, regular, tinted
    var id: String { rawValue }
    var title: String {
        switch self {
        case .clear: return L10n.t(.glassClear)
        case .regular: return L10n.t(.glassRegular)
        case .tinted: return L10n.t(.glassTinted)
        }
    }
}

enum LockWidgetPosition: String, CaseIterable, Identifiable {
    case top, center, bottom
    var id: String { rawValue }
    var title: String {
        switch self {
        case .top: return L10n.t(.posTop)
        case .center: return L10n.t(.posCenter)
        case .bottom: return L10n.t(.posBottom)
        }
    }
}

/// Tüm kullanıcı tercihleri. Her değişiklik anında UserDefaults'a yazılır.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private let d = UserDefaults.standard

    // Varsayılan boyut / şekil değerleri
    /// Varsayılan ada menü çubuğunun içine sığar: çubuğun yüksekliği ölçülür, ada 1 pt boşlukla içine oturur.
    /// (Çentikli ekranda ada zaten çentik boyutunu kullanır; bu değerler düz ekranlar içindir.)
    static var sizeDefaults: [String: Double] {
        let bar = Double(menuBarHeight)
        let h = max(18, bar - 2)
        return [
            "compactWidth": (h * 5).rounded(), "compactHeight": h, "wingScale": 1.0,
            "expandedWidth": 600, "cornerRadius": 38, "topMargin": 1
        ]
    }

    /// Çentiksiz ekrandaki menü çubuğu yüksekliği (ölçülemezse 24 pt).
    static var menuBarHeight: CGFloat {
        let flat = NSScreen.screens.first { $0.safeAreaInsets.top == 0 } ?? NSScreen.main
        guard let s = flat else { return 24 }
        let bar = s.frame.maxY - s.visibleFrame.maxY
        return bar >= 18 && bar <= 32 ? bar : 24
    }
    static let animationDefaults: [String: Double] = [
        "animationSpeed": 1.0, "bounce": 0.26, "hoverDelay": 0.16
    ]

    // Görünüm
    @Published var style: IslandStyle { didSet { d.set(style.rawValue, forKey: "style") } }
    @Published var compactWidth: Double { didSet { d.set(compactWidth, forKey: "compactWidth") } }
    @Published var compactHeight: Double { didSet { d.set(compactHeight, forKey: "compactHeight") } }
    @Published var wingScale: Double { didSet { d.set(wingScale, forKey: "wingScale") } }
    @Published var expandedWidth: Double { didSet { d.set(expandedWidth, forKey: "expandedWidth") } }
    @Published var cornerRadius: Double { didSet { d.set(cornerRadius, forKey: "cornerRadius") } }
    @Published var topMargin: Double { didSet { d.set(topMargin, forKey: "topMargin") } }
    @Published var showShadow: Bool { didSet { d.set(showShadow, forKey: "showShadow") } }
    @Published var showBorder: Bool { didSet { d.set(showBorder, forKey: "showBorder") } }
    @Published var colorfulHUD: Bool { didSet { d.set(colorfulHUD, forKey: "colorfulHUD") } }

    // Animasyon
    @Published var animationSpeed: Double { didSet { d.set(animationSpeed, forKey: "animationSpeed") } }
    @Published var bounce: Double { didSet { d.set(bounce, forKey: "bounce") } }
    @Published var hoverDelay: Double { didSet { d.set(hoverDelay, forKey: "hoverDelay") } }

    // Davranış
    @Published var hoverToExpand: Bool { didSet { d.set(hoverToExpand, forKey: "hoverToExpand") } }
    @Published var hapticFeedback: Bool { didSet { d.set(hapticFeedback, forKey: "hapticFeedback") } }
    @Published var hapticStrength: HapticStrength { didSet { d.set(hapticStrength.rawValue, forKey: "hapticStrength") } }
    @Published var trackpadGestures: Bool { didSet { d.set(trackpadGestures, forKey: "trackpadGestures") } }
    @Published var gestureSensitivity: Double { didSet { d.set(gestureSensitivity, forKey: "gestureSensitivity") } }
    @Published var swapGestureAxes: Bool { didSet { d.set(swapGestureAxes, forKey: "swapGestureAxes") } }
    @Published var hideWhenIdle: Bool { didSet { d.set(hideWhenIdle, forKey: "hideWhenIdle") } }
    @Published var hideInFullscreen: Bool { didSet { d.set(hideInFullscreen, forKey: "hideInFullscreen") } }
    @Published var display: DisplayChoice { didSet { d.set(display.rawValue, forKey: "display") } }

    // Canlı etkinlikler
    @Published var showMusicActivity: Bool { didSet { d.set(showMusicActivity, forKey: "showMusicActivity") } }
    @Published var showVolumeHUD: Bool { didSet { d.set(showVolumeHUD, forKey: "showVolumeHUD") } }
    @Published var showBrightnessHUD: Bool { didSet { d.set(showBrightnessHUD, forKey: "showBrightnessHUD") } }
    @Published var showChargingActivity: Bool { didSet { d.set(showChargingActivity, forKey: "showChargingActivity") } }
    @Published var showNotifications: Bool { didSet { d.set(showNotifications, forKey: "showNotifications") } }
    /// Ada bildirimi gösterince macOS'un kendi afişini kapat.
    @Published var hideSystemBanners: Bool { didSet { d.set(hideSystemBanners, forKey: "hideSystemBanners") } }
    @Published var showStopwatchActivity: Bool { didSet { d.set(showStopwatchActivity, forKey: "showStopwatchActivity") } }
    @Published var showRecordingActivity: Bool { didSet { d.set(showRecordingActivity, forKey: "showRecordingActivity") } }
    @Published var showScreenshotActivity: Bool { didSet { d.set(showScreenshotActivity, forKey: "showScreenshotActivity") } }
    /// Ses / parlaklık tuşlarını yakala: macOS'un kendi göstergesi çıkmasın, yalnızca yan çubuk görünsün.
    @Published var hideSystemHUD: Bool { didSet { d.set(hideSystemHUD, forKey: "hideSystemHUD") } }
    @Published var hudEdge: HUDEdge { didSet { d.set(hudEdge.rawValue, forKey: "hudEdge") } }
    @Published var hudDuration: Double { didSet { d.set(hudDuration, forKey: "hudDuration") } }
    @Published var notificationDuration: Double { didSet { d.set(notificationDuration, forKey: "notificationDuration") } }

    // Tema ve sekmeler
    @Published var accentTheme: AccentTheme { didSet { d.set(accentTheme.rawValue, forKey: "accentTheme") } }
    @Published var hiddenTabs: Set<String> { didSet { d.set(Array(hiddenTabs), forKey: "hiddenTabs") } }

    // Kilit ekranı
    @Published var lockScreenWidget: Bool { didSet { d.set(lockScreenWidget, forKey: "lockScreenWidget") } }
    @Published var lockWidgetPosition: LockWidgetPosition { didSet { d.set(lockWidgetPosition.rawValue, forKey: "lockWidgetPosition") } }
    @Published var lockShowLyrics: Bool { didSet { d.set(lockShowLyrics, forKey: "lockShowLyrics") } }
    /// Kilit ekranında sözler açıkken bir süre dokunulmazsa ekran kararır, yalnızca söylenen satır parlar.
    @Published var lockLyricsSleep: Bool { didSet { d.set(lockLyricsSleep, forKey: "lockLyricsSleep") } }
    @Published var lockShowInfo: Bool { didSet { d.set(lockShowInfo, forKey: "lockShowInfo") } }
    @Published var lockShowIsland: Bool { didSet { d.set(lockShowIsland, forKey: "lockShowIsland") } }
    @Published var lockWidgetScale: Double { didSet { d.set(lockWidgetScale, forKey: "lockWidgetScale") } }
    @Published var lockWidgetWidth: Double { didSet { d.set(lockWidgetWidth, forKey: "lockWidgetWidth") } }
    @Published var lockWidgetCorner: Double { didSet { d.set(lockWidgetCorner, forKey: "lockWidgetCorner") } }
    @Published var lockWidgetVertical: Double { didSet { d.set(lockWidgetVertical, forKey: "lockWidgetVertical") } }
    @Published var lockGlassStyle: LockGlassStyle { didSet { d.set(lockGlassStyle.rawValue, forKey: "lockGlassStyle") } }
    @Published var lockGlassTint: Double { didSet { d.set(lockGlassTint, forKey: "lockGlassTint") } }
    @Published var lockGlow: Bool { didSet { d.set(lockGlow, forKey: "lockGlow") } }
    @Published var showUnlockAnimation: Bool { didSet { d.set(showUnlockAnimation, forKey: "showUnlockAnimation") } }

    // Ek etkinlikler
    @Published var showTimerActivity: Bool { didSet { d.set(showTimerActivity, forKey: "showTimerActivity") } }
    @Published var showBluetoothActivity: Bool { didSet { d.set(showBluetoothActivity, forKey: "showBluetoothActivity") } }
    @Published var showFocusActivity: Bool { didSet { d.set(showFocusActivity, forKey: "showFocusActivity") } }
    @Published var showEventReminders: Bool { didSet { d.set(showEventReminders, forKey: "showEventReminders") } }
    @Published var showCalendar: Bool { didSet { d.set(showCalendar, forKey: "showCalendar") } }
    @Published var showWeather: Bool { didSet { d.set(showWeather, forKey: "showWeather") } }
    @Published var clipboardHistory: Bool { didSet { d.set(clipboardHistory, forKey: "clipboardHistory") } }
    @Published var showLyrics: Bool { didSet { d.set(showLyrics, forKey: "showLyrics") } }
    @Published var lyricsFullscreen: Bool { didSet { d.set(lyricsFullscreen, forKey: "lyricsFullscreen") } }
    @Published var lyricsOffset: Double { didSet { d.set(lyricsOffset, forKey: "lyricsOffset") } }

    // Müzik
    @Published var useAlbumColors: Bool { didSet { d.set(useAlbumColors, forKey: "useAlbumColors") } }
    @Published var mediaSource: MediaSourcePreference { didSet { d.set(mediaSource.rawValue, forKey: "mediaSource") } }

    // Dil
    @Published var language: AppLanguage {
        didSet {
            d.set(language.rawValue, forKey: "appLanguage")
            L10n.shared.language = language
        }
    }

    // Güncellemeler
    @Published var autoCheckUpdates: Bool { didSet { d.set(autoCheckUpdates, forKey: "autoCheckUpdates") } }
    @Published var autoInstallUpdates: Bool { didSet { d.set(autoInstallUpdates, forKey: "autoInstallUpdates") } }

    @Published var launchAtLogin: Bool {
        didSet {
            guard launchAtLogin != oldValue else { return }
            do {
                if launchAtLogin { try SMAppService.mainApp.register() }
                else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("Giriş öğesi güncellenemedi: \(error.localizedDescription)")
            }
        }
    }

    private init() {
        var defaults: [String: Any] = [
            "style": IslandStyle.island.rawValue,
            "showShadow": true, "showBorder": false, "colorfulHUD": true,
            "hoverToExpand": true, "hapticFeedback": true,
            "hapticStrength": HapticStrength.medium.rawValue, "trackpadGestures": true,
            "gestureSensitivity": 1.0, "swapGestureAxes": false, "hideWhenIdle": false,
            "hideInFullscreen": true, "display": DisplayChoice.automatic.rawValue,
            "showMusicActivity": true, "showVolumeHUD": true, "showBrightnessHUD": true,
            "showChargingActivity": true, "showNotifications": true, "hideSystemBanners": true,
            "showStopwatchActivity": true, "showRecordingActivity": true, "showScreenshotActivity": true,
            "hudDuration": 1.7, "hideSystemHUD": true, "notificationDuration": 4.0,
            "useAlbumColors": true,
            "accentTheme": AccentTheme.album.rawValue, "hiddenTabs": [String](),
            "lockScreenWidget": true, "lockWidgetPosition": LockWidgetPosition.center.rawValue,
            "lockShowLyrics": true, "lockShowIsland": true, "lockLyricsSleep": true,
            "lockWidgetScale": 1.0, "lockWidgetWidth": 370.0, "lockWidgetCorner": 30.0, "lockWidgetVertical": 0.66,
            "lockGlassStyle": LockGlassStyle.tinted.rawValue, "lockGlassTint": 0.35, "lockGlow": true, "lockShowInfo": false, "showUnlockAnimation": true,
            "showTimerActivity": true, "showBluetoothActivity": true, "showFocusActivity": true, "showEventReminders": true,
            "showCalendar": true, "showWeather": true, "clipboardHistory": true, "showLyrics": true, "lyricsFullscreen": true, "lyricsOffset": 0.25, "mediaSource": MediaSourcePreference.automatic.rawValue,
            "autoCheckUpdates": true, "autoInstallUpdates": true
        ]
        Self.sizeDefaults.forEach { defaults[$0.key] = $0.value }
        Self.animationDefaults.forEach { defaults[$0.key] = $0.value }
        d.register(defaults: defaults)
        // Bir kerelik: ada varsayılan olarak menü çubuğuna sığar (eski 150×32 / 6 pt boyut sıfırlanır).
        if !UserDefaults.standard.bool(forKey: "menuBarFitV1") {
            for key in ["compactWidth", "compactHeight", "topMargin"] { UserDefaults.standard.removeObject(forKey: key) }
            UserDefaults.standard.set(true, forKey: "menuBarFitV1")
        }

        style = IslandStyle(rawValue: d.string(forKey: "style") ?? "") ?? .island
        compactWidth = d.double(forKey: "compactWidth")
        compactHeight = d.double(forKey: "compactHeight")
        wingScale = d.double(forKey: "wingScale")
        expandedWidth = d.double(forKey: "expandedWidth")
        cornerRadius = d.double(forKey: "cornerRadius")
        topMargin = d.double(forKey: "topMargin")
        showShadow = d.bool(forKey: "showShadow")
        showBorder = d.bool(forKey: "showBorder")
        colorfulHUD = d.bool(forKey: "colorfulHUD")
        animationSpeed = d.double(forKey: "animationSpeed")
        bounce = d.double(forKey: "bounce")
        hoverDelay = d.double(forKey: "hoverDelay")
        hoverToExpand = d.bool(forKey: "hoverToExpand")
        hapticFeedback = d.bool(forKey: "hapticFeedback")
        hapticStrength = HapticStrength(rawValue: d.string(forKey: "hapticStrength") ?? "") ?? .medium
        trackpadGestures = d.bool(forKey: "trackpadGestures")
        gestureSensitivity = d.double(forKey: "gestureSensitivity")
        swapGestureAxes = d.bool(forKey: "swapGestureAxes")
        hideWhenIdle = d.bool(forKey: "hideWhenIdle")
        hideInFullscreen = d.bool(forKey: "hideInFullscreen")
        display = DisplayChoice(rawValue: d.string(forKey: "display") ?? "") ?? .automatic
        showMusicActivity = d.bool(forKey: "showMusicActivity")
        showVolumeHUD = d.bool(forKey: "showVolumeHUD")
        showBrightnessHUD = d.bool(forKey: "showBrightnessHUD")
        showChargingActivity = d.bool(forKey: "showChargingActivity")
        showNotifications = d.bool(forKey: "showNotifications")
        hideSystemBanners = d.bool(forKey: "hideSystemBanners")
        showStopwatchActivity = d.bool(forKey: "showStopwatchActivity")
        showRecordingActivity = d.bool(forKey: "showRecordingActivity")
        showScreenshotActivity = d.bool(forKey: "showScreenshotActivity")
        hudDuration = d.double(forKey: "hudDuration")
        hideSystemHUD = d.bool(forKey: "hideSystemHUD")
        hudEdge = HUDEdge(rawValue: d.string(forKey: "hudEdge") ?? "") ?? .left
        notificationDuration = d.double(forKey: "notificationDuration")
        useAlbumColors = d.bool(forKey: "useAlbumColors")
        accentTheme = AccentTheme(rawValue: d.string(forKey: "accentTheme") ?? "") ?? .album
        hiddenTabs = Set(d.stringArray(forKey: "hiddenTabs") ?? [])
        // Bir kerelik: kilit ekranı kartı iPhone ölçülerine taşındı (daha dar, adın hemen üstünde, bilgi çipleri yok).
        let ud = UserDefaults.standard
        if !ud.bool(forKey: "lockLayoutV2") {
            for key in ["lockWidgetScale", "lockWidgetWidth", "lockWidgetCorner", "lockWidgetVertical", "lockShowInfo"] {
                ud.removeObject(forKey: key)
            }
            ud.set(true, forKey: "lockLayoutV2")
        }
        // Bir kerelik: bildirimler yalnızca adada görünsün (macOS afişi ada gösterince kapatılır).
        if !ud.bool(forKey: "notifIslandOnlyV1") {
            ud.removeObject(forKey: "hideSystemBanners")
            ud.set(true, forKey: "notifIslandOnlyV1")
        }
        lockScreenWidget = d.bool(forKey: "lockScreenWidget")
        lockWidgetPosition = LockWidgetPosition(rawValue: d.string(forKey: "lockWidgetPosition") ?? "") ?? .center
        lockShowLyrics = d.bool(forKey: "lockShowLyrics")
        lockLyricsSleep = d.bool(forKey: "lockLyricsSleep")
        lockShowInfo = d.bool(forKey: "lockShowInfo")
        showUnlockAnimation = d.bool(forKey: "showUnlockAnimation")
        lockShowIsland = d.bool(forKey: "lockShowIsland")
        lockWidgetScale = d.double(forKey: "lockWidgetScale")
        lockWidgetWidth = d.double(forKey: "lockWidgetWidth")
        lockWidgetCorner = d.double(forKey: "lockWidgetCorner")
        lockWidgetVertical = d.double(forKey: "lockWidgetVertical")
        lockGlassStyle = LockGlassStyle(rawValue: d.string(forKey: "lockGlassStyle") ?? "") ?? .tinted
        lockGlassTint = d.double(forKey: "lockGlassTint")
        lockGlow = d.bool(forKey: "lockGlow")
        showTimerActivity = d.bool(forKey: "showTimerActivity")
        showBluetoothActivity = d.bool(forKey: "showBluetoothActivity")
        showFocusActivity = d.bool(forKey: "showFocusActivity")
        showEventReminders = d.bool(forKey: "showEventReminders")
        showCalendar = d.bool(forKey: "showCalendar")
        showWeather = d.bool(forKey: "showWeather")
        clipboardHistory = d.bool(forKey: "clipboardHistory")
        showLyrics = d.bool(forKey: "showLyrics")
        lyricsFullscreen = d.bool(forKey: "lyricsFullscreen")
        lyricsOffset = d.double(forKey: "lyricsOffset")
        mediaSource = MediaSourcePreference(rawValue: d.string(forKey: "mediaSource") ?? "") ?? .automatic
        autoCheckUpdates = d.bool(forKey: "autoCheckUpdates")
        autoInstallUpdates = d.bool(forKey: "autoInstallUpdates")
        language = AppLanguage(rawValue: d.string(forKey: "appLanguage") ?? "") ?? .en
        launchAtLogin = SMAppService.mainApp.status == .enabled
        L10n.shared.language = language
    }

    func resetSize() {
        compactWidth = Self.sizeDefaults["compactWidth"]!
        compactHeight = Self.sizeDefaults["compactHeight"]!
        wingScale = Self.sizeDefaults["wingScale"]!
        expandedWidth = Self.sizeDefaults["expandedWidth"]!
        cornerRadius = Self.sizeDefaults["cornerRadius"]!
        topMargin = Self.sizeDefaults["topMargin"]!
    }

    func resetLockWidget() {
        lockWidgetScale = 1.0
        lockWidgetWidth = 370
        lockWidgetCorner = 30
        lockWidgetVertical = 0.66
        lockGlassStyle = .tinted
        lockGlassTint = 0.35
        lockGlow = true
    }

    func resetAnimation() {
        animationSpeed = Self.animationDefaults["animationSpeed"]!
        bounce = Self.animationDefaults["bounce"]!
        hoverDelay = Self.animationDefaults["hoverDelay"]!
    }

    /// Kilit ekranı kartının gerçek ölçeği.
    var lockCardScale: Double { lockWidgetScale }

    /// Kullanıcının seçtiği hız ve esneklikle yay animasyonu.
    var islandAnimation: Animation { islandAnimation(expanding: true) }

    /// Apple'ın adası gibi: büyürken canlı, hafif esnek; küçülürken daha hızlı ve sakin oturur.
    func islandAnimation(expanding: Bool) -> Animation {
        let speed = max(0.3, animationSpeed)
        if expanding {
            return .spring(response: 0.48 / speed, dampingFraction: max(0.45, 1 - bounce), blendDuration: 0.12)
        }
        return .spring(response: 0.4 / speed, dampingFraction: min(0.95, max(0.62, 1 - bounce * 0.6)), blendDuration: 0.12)
    }
}
