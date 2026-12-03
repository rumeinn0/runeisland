import Foundation
import SwiftUI

/// Desteklenen uygulama dilleri. `.system` macOS sistem dilini otomatik algılar.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system
    case en
    case tr
    case de
    case fr
    case es
    case ja
    case zh

    var id: String { rawValue }

    var resolved: AppLanguage {
        guard self == .system else { return self }
        let code = (Locale.preferredLanguages.first ?? "en").lowercased()
        if code.hasPrefix("tr") { return .tr }
        if code.hasPrefix("de") { return .de }
        if code.hasPrefix("fr") { return .fr }
        if code.hasPrefix("es") { return .es }
        if code.hasPrefix("ja") { return .ja }
        if code.hasPrefix("zh") { return .zh }
        return .en
    }

    var localeIdentifier: String {
        switch resolved {
        case .en, .system: return "en_US"
        case .tr: return "tr_TR"
        case .de: return "de_DE"
        case .fr: return "fr_FR"
        case .es: return "es_ES"
        case .ja: return "ja_JP"
        case .zh: return "zh_CN"
        }
    }

    var locale: Locale { Locale(identifier: localeIdentifier) }

    var title: String {
        switch self {
        case .system: return L10n.t(.langSystem)
        case .en: return "English"
        case .tr: return "Türkçe"
        case .de: return "Deutsch"
        case .fr: return "Français"
        case .es: return "Español"
        case .ja: return "日本語"
        case .zh: return "简体中文"
        }
    }
}

/// Çalışma zamanında anında dil değişimi sağlayan yerelleştirme yöneticisi.
final class L10n: ObservableObject {
    static let shared = L10n()

    @Published var language: AppLanguage {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: "appLanguage")
        }
    }

    private init() {
        let raw = UserDefaults.standard.string(forKey: "appLanguage") ?? AppLanguage.en.rawValue
        self.language = AppLanguage(rawValue: raw) ?? .en
    }

    static var current: AppLanguage { shared.language.resolved }
    static var locale: Locale { shared.language.locale }

    static func t(_ key: LKey) -> String {
        let lang = current
        if let s = key.table[lang] { return s }
        return key.table[.en] ?? ""
    }

    /// Satır içi çeviri: ortak bir anahtarı olmayan tekil metinler için. İngilizce zorunlu, diğerleri yoksa İngilizceye düşer.
    static func s(_ en: String, tr: String? = nil, de: String? = nil, fr: String? = nil,
                  es: String? = nil, ja: String? = nil, zh: String? = nil) -> String {
        switch current {
        case .tr: return tr ?? en
        case .de: return de ?? en
        case .fr: return fr ?? en
        case .es: return es ?? en
        case .ja: return ja ?? en
        case .zh: return zh ?? en
        default: return en
        }
    }

    static func f(_ key: LKey, _ args: CVarArg...) -> String {
        String(format: t(key), locale: locale, arguments: args)
    }
}

enum LKey {
    // MARK: Language
    case langSystem
    case languageHeader
    case languageTitle
    case languageSubtitle
    case languageFooter

    // MARK: Enums & Common
    case styleIsland, styleNotch
    case mediaAuto, mediaSpotify, mediaMusic
    case displayAuto, displayMain, displayBuiltin
    case edgeLeft, edgeRight, edgeTop, edgeBottom
    case themeAlbum, themeWhite, themeBlue, themePurple, themePink, themeOrange, themeGreen, themeTeal
    case glassClear, glassRegular, glassTinted
    case posTop, posCenter, posBottom
    case hapticLight, hapticMedium, hapticStrong
    case tabMedia, tabLyrics, tabToday, tabShortcuts, tabClock, tabShelf, tabClipboard, tabNotifications

    // MARK: Common Actions & Status
    case on, off, permissionNeeded, permissionGranted, grantPermission, openSettings, settings, back, cancel, clear, areYouSure, reset, resetDone, tryIt, check, update, retry
    case connected, disconnected, now, minutesLater, today, yesterday, location, loading

    // MARK: Settings Window & Home
    case settingsWindowTitle
    case versionBadge
    case settingsHomeFooter
    case quitApp
    case trackpadGesturesOn
    case tabCount
    case newVersionBadge

    // MARK: Settings Pages
    case pageAppearance, pageSize, pageAnimation, pageTrackpad, pageTabs, pageLockScreen, pageLyrics, pageCalendar, pageActivities, pageNotifications, pageMusic, pageGeneral

    // MARK: Appearance
    case styleHeader, styleFooter
    case accentThemeHeader, accentThemeFooter
    case detailsHeader
    case shadowTitle, shadowSubtitle
    case borderTitle, borderSubtitle
    case colorfulHUDTitle, colorfulHUDSubtitle

    // MARK: Size
    case compactIslandHeader, compactIslandNotchFooter, compactIslandFlatFooter
    case widthTitle, heightTitle, wingScaleTitle
    case expandedIslandHeader, cornerRadiusTitle, topMarginTitle
    case showExpandedIsland, resetToDefaults

    // MARK: Animation
    case motionHeader, motionFooter
    case speedTitle, bounceTitle, hoverDelayTitle
    case testAnimation

    // MARK: Trackpad
    case twoFingerHeader, twoFingerSwappedFooter, twoFingerDefaultFooter
    case volBrightGesturesTitle, sensitivityTitle, swapAxesTitle, swapAxesSubtitle
    case hapticHeader, hapticAvailableFooter, hapticUnavailableFooter
    case trackpadVibrationTitle, strengthTitle, testVibration

    // MARK: Activities
    case showHeader, activitiesPriorityFooter
    case nowPlayingTitle, nowPlayingSubtitle
    case stopwatchTitle
    case screenRecordingTitle, screenRecordingSubtitle
    case reactiveBarsTitle, reactiveBarsSubtitle
    case screenshotTitle, screenshotSubtitle
    case volumeHUDTitle, brightnessHUDTitle
    case hideSystemHUDTitle, hideSystemHUDSubtitle
    case chargingAnimTitle, timerTitle
    case airpodsTitle, airpodsSubtitle
    case dndTitle, dndSubtitle
    case dndPermissionGrantedFooter, dndPermissionNeededFooter
    case dndPermissionGrantedTitle, dndPermissionNeededTitle
    case positionHeader, positionFooter
    case durationHeader, hudDurationTitle

    // MARK: Notifications
    case permissionHeader, notificationsPermissionFooter
    case accessibilityTitle
    case displayHeader, showNotifInIslandTitle
    case hideSystemBannersTitle, hideSystemBannersSubtitle
    case displayDurationTitle
    case notificationsTipFooter
    case testNotification, clearHistory

    // MARK: Tabs & Clipboard
    case showInExpandedHeader, tabsFooter
    case clipboardHeader, clipboardFooter
    case saveClipboardTitle, clearClipboardTitle

    // MARK: Lock Screen
    case onLockScreenHeader, onLockScreenFooter
    case nowPlayingWidgetTitle, islandOnLockTitle, islandOnLockSubtitle
    case showLyricsWhenExpandedTitle, lyricsSleepTitle, lyricsSleepSubtitle
    case weatherCalendarBatteryTitle
    case sizeAndPositionHeader, sizeTitle, verticalPositionTitle
    case glassHeader, glassStyleTitle, tintIntensityTitle, coverGlowTitle, coverGlowSubtitle
    case unlockHeader, unlockAnimTitle, unlockAnimSubtitle
    case lockPreviewFooter, previewWidgetTitle, testUnlockTitle

    // MARK: Lyrics
    case lyricsHeader, lyricsFooter
    case fetchLyricsTitle, lyricsTimingTitle, secondsEarly, secondsLate
    case openFullscreenTitle, openFullscreenSubtitle, showLargeLyricsTitle
    case resetSyncTitle, resetSyncSubtitle

    // MARK: Calendar & Weather
    case calendarHeader, calendarAccessTitle, nextEventTitle, nextEventSubtitle, remind5MinTitle
    case weatherHeader, weatherFooter, locationAccessTitle, showWeatherTitle, showWeatherSubtitle

    // MARK: Music
    case playerHeader, sourceTitle, useAlbumColorsTitle, useAlbumColorsSubtitle
    case musicAutomationFooter, automationPermissionsTitle

    // MARK: General & Updates
    case interactionHeader, hoverToExpandTitle, hoverToExpandSubtitle
    case visibilityHeader, hideInFullscreenTitle, hideInFullscreenSubtitle, hideWhenIdleTitle, hideWhenIdleSubtitle, displayTitle
    case launchAtLoginTitle, openOnboardingTitle
    case updatesHeader, updatesFooter
    case currentVersionTitle, versionBuildFormat
    case autoCheckUpdatesTitle, autoInstallUpdatesTitle, autoInstallUpdatesSubtitle
    case checkingGitHub, downloadingPercent, installingRestarting
    case newVersionReady, clickToInstall
    case upToDateTitle, clickToRecheck
    case updateErrorTitle, checkUpdatesTitle

    // MARK: Update Errors
    case errInvalidURL, errInvalidResponse, errHttpStatus, errMissingAsset, errChecksumMismatch, errAppNotFound, errProcessFailed

    // MARK: Onboarding
    case onboardingWindowTitle
    case onboardWelcomeTitle, onboardWelcomeSub
    case onboardSetupTitle, onboardSetupSub
    case onboardPermTitle, onboardPermSub
    case whatItOffersHeader
    case featMusicTitle, featMusicSub
    case featBannersTitle, featBannersSub
    case featExpandedTitle, featExpandedSub
    case featLockTitle, featLockSub
    case islandStyleHeader, basicSettingsHeader, basicSettingsFooter
    case launchAtLoginSub
    case essentialPermsHeader, essentialPermsFooter
    case automationTitle, automationSub
    case optionalPermsHeader, optionalPermsFooter
    case fullDiskTitle, fullDiskSub, calendarSub, locationSub
    case skip, continueBtn, finishSetup

    // MARK: Context Menu & Island UI
    case settingsEllipsis, styleMenu, stopStopwatch, startStopwatch
    case previewSongTitle, previewArtistName, previewDate
    case weatherLoading, weatherTitle, grantLocation
    case calendarTitle, grantCalendar, noUpcomingEvents, calendarEmptySub
    case eventsTodayCount, eventInMinutes
    case clipboardEmptyTitle, clipboardEmptySub, clipboardTitle, pinnedFilter
    case notifEmptyTitle, notifEmptySub, notifTitle
    case shelfEmptyTitle, shelfEmptySub, shelfTitle, shelfDropHint
    case stopwatchTab, timerTab, start, pause, resume, lap, lapsCount, resetBtn, minutesShort
    case searchLyrics, noLyricsFound, noTrackPlaying, openMusicToSeeLyrics
    case shareLyrics, copyLine, syncEarlier, syncLater
    case screenshotSaved, copyImage, openFile
    case recordingActive

    // MARK: Weather Descriptions
    case weatherClear, weatherPartlyCloudy, weatherCloudy, weatherFog, weatherDrizzle, weatherRain, weatherSnow, weatherStorm

    var table: [AppLanguage: String] {
        switch self {
        case .langSystem:
            return [.en: "System Default", .tr: "Sistem Varsayılanı", .de: "Systemstandard", .fr: "Système", .es: "Predeterminado del sistema", .ja: "システムデフォルト", .zh: "跟随系统"]
        case .languageHeader:
            return [.en: "Language", .tr: "Dil", .de: "Sprache", .fr: "Langue", .es: "Idioma", .ja: "言語", .zh: "语言"]
        case .languageTitle:
            return [.en: "App Language", .tr: "Uygulama Dili", .de: "App-Sprache", .fr: "Langue de l’app", .es: "Idioma de la app", .ja: "アプリの言語", .zh: "应用语言"]
        case .languageSubtitle:
            return [.en: "Changes take effect immediately", .tr: "Değişiklik anında uygulanır", .de: "Änderungen werden sofort wirksam", .fr: "Appliqué immédiatement", .es: "Se aplica al instante", .ja: "変更はすぐに反映されます", .zh: "更改立即生效"]
        case .languageFooter:
            return [.en: "Choose System Default to follow your macOS language.", .tr: "macOS dilini kullanmak için Sistem Varsayılanı'nı seçebilirsin.", .de: "Wähle Systemstandard, um der macOS-Sprache zu folgen.", .fr: "Choisissez Système pour suivre la langue de macOS.", .es: "Elige Predeterminado del sistema para usar el idioma de macOS.", .ja: "macOSの言語に合わせるにはシステムデフォルトを選択してください。", .zh: "选择“跟随系统”以使用您的 macOS 语言。"]

        case .styleIsland:
            return [.en: "Dynamic Island", .tr: "Dynamic Island", .de: "Dynamic Island", .fr: "Dynamic Island", .es: "Dynamic Island", .ja: "Dynamic Island", .zh: "灵动岛"]
        case .styleNotch:
            return [.en: "Notch", .tr: "Çentik", .de: "Notch", .fr: "Encoche", .es: "Notch", .ja: "ノッチ", .zh: "刘海"]
        case .mediaAuto:
            return [.en: "Automatic", .tr: "Otomatik", .de: "Automatisch", .fr: "Automatique", .es: "Automático", .ja: "自動", .zh: "自动"]
        case .mediaSpotify:
            return [.en: "Spotify", .tr: "Spotify", .de: "Spotify", .fr: "Spotify", .es: "Spotify", .ja: "Spotify", .zh: "Spotify"]
        case .mediaMusic:
            return [.en: "Apple Music", .tr: "Apple Müzik", .de: "Apple Music", .fr: "Apple Music", .es: "Apple Music", .ja: "Apple Music", .zh: "Apple Music"]
        case .displayAuto:
            return [.en: "Automatic", .tr: "Otomatik", .de: "Automatisch", .fr: "Automatique", .es: "Automático", .ja: "自動", .zh: "自动"]
        case .displayMain:
            return [.en: "Main Display", .tr: "Ana Ekran", .de: "Hauptbildschirm", .fr: "Écran principal", .es: "Pantalla principal", .ja: "メインディスプレイ", .zh: "主显示器"]
        case .displayBuiltin:
            return [.en: "Built-in Display", .tr: "Dahili Ekran", .de: "Integriertes Display", .fr: "Écran intégré", .es: "Pantalla integrada", .ja: "内蔵ディスプレイ", .zh: "内置显示器"]
        case .edgeLeft:
            return [.en: "Left", .tr: "Sol", .de: "Links", .fr: "Gauche", .es: "Izquierda", .ja: "左", .zh: "左侧"]
        case .edgeRight:
            return [.en: "Right", .tr: "Sağ", .de: "Rechts", .fr: "Droite", .es: "Derecha", .ja: "右", .zh: "右侧"]
        case .edgeTop:
            return [.en: "Top", .tr: "Üst", .de: "Oben", .fr: "Haut", .es: "Arriba", .ja: "上", .zh: "顶部"]
        case .edgeBottom:
            return [.en: "Bottom", .tr: "Alt", .de: "Unten", .fr: "Bas", .es: "Abajo", .ja: "下", .zh: "底部"]
        case .themeAlbum:
            return [.en: "Album Art", .tr: "Albüm Kapağı", .de: "Albumcover", .fr: "Pochette", .es: "Carátula", .ja: "アルバムアート", .zh: "专辑封面"]
        case .themeWhite:
            return [.en: "White", .tr: "Beyaz", .de: "Weiß", .fr: "Blanc", .es: "Blanco", .ja: "ホワイト", .zh: "白色"]
        case .themeBlue:
            return [.en: "Blue", .tr: "Mavi", .de: "Blau", .fr: "Bleu", .es: "Azul", .ja: "ブルー", .zh: "蓝色"]
        case .themePurple:
            return [.en: "Purple", .tr: "Mor", .de: "Lila", .fr: "Violet", .es: "Morado", .ja: "パープル", .zh: "紫色"]
        case .themePink:
            return [.en: "Pink", .tr: "Pembe", .de: "Pink", .fr: "Rose", .es: "Rosa", .ja: "ピンク", .zh: "粉色"]
        case .themeOrange:
            return [.en: "Orange", .tr: "Turuncu", .de: "Orange", .fr: "Orange", .es: "Naranja", .ja: "オレンジ", .zh: "橙色"]
        case .themeGreen:
            return [.en: "Green", .tr: "Yeşil", .de: "Grün", .fr: "Vert", .es: "Verde", .ja: "グリーン", .zh: "绿色"]
        case .themeTeal:
            return [.en: "Teal", .tr: "Turkuaz", .de: "Türkis", .fr: "Turquoise", .es: "Turquesa", .ja: "ティール", .zh: "青色"]
        case .glassClear:
            return [.en: "Clear", .tr: "Şeffaf", .de: "Klar", .fr: "Clair", .es: "Transparente", .ja: "クリア", .zh: "透明"]
        case .glassRegular:
            return [.en: "Frosted", .tr: "Buzlu", .de: "Mattiert", .fr: "Givré", .es: "Esmerilado", .ja: "フロスト", .zh: "磨砂"]
        case .glassTinted:
            return [.en: "Tinted", .tr: "Renkli", .de: "Getönt", .fr: "Teinté", .es: "Teñido", .ja: "ティント", .zh: "着色"]
        case .posTop:
            return [.en: "Top", .tr: "Üst", .de: "Oben", .fr: "Haut", .es: "Arriba", .ja: "上", .zh: "顶部"]
        case .posCenter:
            return [.en: "Center", .tr: "Orta", .de: "Mitte", .fr: "Centre", .es: "Centro", .ja: "中央", .zh: "居中"]
        case .posBottom:
            return [.en: "Bottom", .tr: "Alt", .de: "Unten", .fr: "Bas", .es: "Abajo", .ja: "下", .zh: "底部"]
        case .hapticLight:
            return [.en: "Light", .tr: "Hafif", .de: "Leicht", .fr: "Léger", .es: "Suave", .ja: "弱", .zh: "轻柔"]
        case .hapticMedium:
            return [.en: "Medium", .tr: "Orta", .de: "Mittel", .fr: "Moyen", .es: "Medio", .ja: "中", .zh: "适中"]
        case .hapticStrong:
            return [.en: "Strong", .tr: "Güçlü", .de: "Stark", .fr: "Fort", .es: "Fuerte", .ja: "強", .zh: "强劲"]
        case .tabMedia:
            return [.en: "Music", .tr: "Müzik", .de: "Musik", .fr: "Musique", .es: "Música", .ja: "ミュージック", .zh: "音乐"]
        case .tabLyrics:
            return [.en: "Lyrics", .tr: "Sözler", .de: "Liedtexte", .fr: "Paroles", .es: "Letras", .ja: "歌詞", .zh: "歌词"]
        case .tabToday:
            return [.en: "Today", .tr: "Bugün", .de: "Heute", .fr: "Aujourd’hui", .es: "Hoy", .ja: "今日", .zh: "今天"]
        case .tabShortcuts:
            return [.en: "Shortcuts", .tr: "Kısayollar", .de: "Kurzbefehle", .fr: "Raccourcis", .es: "Atajos", .ja: "ショートカット", .zh: "快捷指令"]
        case .tabClock:
            return [.en: "Stopwatch & Timer", .tr: "Kronometre ve Zamanlayıcı", .de: "Stoppuhr & Timer", .fr: "Chronomètre & Minuteur", .es: "Cronómetro y Temporizador", .ja: "ストップウォッチとタイマー", .zh: "秒表与计时器"]
        case .tabShelf:
            return [.en: "File Shelf", .tr: "Dosya Rafı", .de: "Dateiablage", .fr: "Étagère", .es: "Estante", .ja: "ファイルシェルフ", .zh: "文件暂存架"]
        case .tabClipboard:
            return [.en: "Clipboard History", .tr: "Pano Geçmişi", .de: "Zwischenablage", .fr: "Presse-papiers", .es: "Portapapeles", .ja: "クリップボード履歴", .zh: "剪贴板历史"]
        case .tabNotifications:
            return [.en: "Notifications", .tr: "Bildirimler", .de: "Mitteilungen", .fr: "Notifications", .es: "Notificaciones", .ja: "通知", .zh: "通知"]

        case .on:
            return [.en: "On", .tr: "Açık", .de: "Ein", .fr: "Activé", .es: "Activado", .ja: "オン", .zh: "开启"]
        case .off:
            return [.en: "Off", .tr: "Kapalı", .de: "Aus", .fr: "Désactivé", .es: "Desactivado", .ja: "オフ", .zh: "关闭"]
        case .permissionNeeded:
            return [.en: "Permission needed", .tr: "İzin gerekli", .de: "Berechtigung erforderlich", .fr: "Autorisation requise", .es: "Permiso necesario", .ja: "許可が必要", .zh: "需要权限"]
        case .permissionGranted:
            return [.en: "Granted", .tr: "İzin verildi", .de: "Erteilt", .fr: "Accordé", .es: "Concedido", .ja: "許可済み", .zh: "已授权"]
        case .grantPermission:
            return [.en: "Allow", .tr: "İzin Ver", .de: "Erlauben", .fr: "Autoriser", .es: "Permitir", .ja: "許可", .zh: "允许"]
        case .openSettings:
            return [.en: "Open Settings", .tr: "Ayarları Aç", .de: "Einstellungen öffnen", .fr: "Ouvrir Réglages", .es: "Abrir Ajustes", .ja: "設定を開く", .zh: "打开设置"]
        case .settings:
            return [.en: "Settings", .tr: "Ayarlar", .de: "Einstellungen", .fr: "Réglages", .es: "Ajustes", .ja: "設定", .zh: "设置"]
        case .back:
            return [.en: "Back", .tr: "Geri", .de: "Zurück", .fr: "Retour", .es: "Atrás", .ja: "戻る", .zh: "返回"]
        case .cancel:
            return [.en: "Cancel", .tr: "Vazgeç", .de: "Abbrechen", .fr: "Annuler", .es: "Cancelar", .ja: "キャンセル", .zh: "取消"]
        case .clear:
            return [.en: "Clear", .tr: "Temizle", .de: "Leeren", .fr: "Effacer", .es: "Limpiar", .ja: "消去", .zh: "清除"]
        case .areYouSure:
            return [.en: "Are you sure?", .tr: "Emin misin?", .de: "Sicher?", .fr: "Confirmer ?", .es: "¿Seguro?", .ja: "よろしいですか？", .zh: "确定吗？"]
        case .reset:
            return [.en: "Reset", .tr: "Sıfırla", .de: "Zurücksetzen", .fr: "Réinitialiser", .es: "Restablecer", .ja: "リセット", .zh: "重置"]
        case .resetDone:
            return [.en: "Reset", .tr: "Sıfırlandı", .de: "Zurückgesetzt", .fr: "Réinitialisé", .es: "Restablecido", .ja: "リセット完了", .zh: "已重置"]
        case .tryIt:
            return [.en: "Test", .tr: "Dene", .de: "Testen", .fr: "Tester", .es: "Probar", .ja: "テスト", .zh: "测试"]
        case .check:
            return [.en: "Check", .tr: "Denetle", .de: "Prüfen", .fr: "Vérifier", .es: "Buscar", .ja: "確認", .zh: "检查"]
        case .update:
            return [.en: "Update", .tr: "Güncelle", .de: "Aktualisieren", .fr: "Mettre à jour", .es: "Actualizar", .ja: "アップデート", .zh: "更新"]
        case .retry:
            return [.en: "Retry", .tr: "Tekrar Dene", .de: "Erneut versuchen", .fr: "Réessayer", .es: "Reintentar", .ja: "再試行", .zh: "重试"]
        case .connected:
            return [.en: "Connected", .tr: "Bağlandı", .de: "Verbunden", .fr: "Connecté", .es: "Conectado", .ja: "接続済み", .zh: "已连接"]
        case .disconnected:
            return [.en: "Disconnected", .tr: "Bağlantı Kesildi", .de: "Getrennt", .fr: "Déconnecté", .es: "Desconectado", .ja: "切断されました", .zh: "已断开"]
        case .now:
            return [.en: "Now", .tr: "Şimdi", .de: "Jetzt", .fr: "Maintenant", .es: "Ahora", .ja: "今", .zh: "现在"]
        case .minutesLater:
            return [.en: "in %d min", .tr: "%d dk sonra", .de: "in %d Min.", .fr: "dans %d min", .es: "en %d min", .ja: "%d分後", .zh: "%d 分钟后"]
        case .today:
            return [.en: "Today", .tr: "Bugün", .de: "Heute", .fr: "Aujourd’hui", .es: "Hoy", .ja: "今日", .zh: "今天"]
        case .yesterday:
            return [.en: "Yesterday", .tr: "Dün", .de: "Gestern", .fr: "Hier", .es: "Ayer", .ja: "昨日", .zh: "昨天"]
        case .location:
            return [.en: "Location", .tr: "Konum", .de: "Standort", .fr: "Position", .es: "Ubicación", .ja: "現在地", .zh: "位置"]
        case .loading:
            return [.en: "Loading…", .tr: "Yükleniyor…", .de: "Laden…", .fr: "Chargement…", .es: "Cargando…", .ja: "読み込み中…", .zh: "加载中…"]

        case .settingsWindowTitle:
            return [.en: "RuneIsland Settings", .tr: "RuneIsland Ayarları", .de: "RuneIsland-Einstellungen", .fr: "Réglages RuneIsland", .es: "Ajustes de RuneIsland", .ja: "RuneIsland 設定", .zh: "RuneIsland 设置"]
        case .versionBadge:
            return [.en: "Version %@", .tr: "Sürüm %@", .de: "Version %@", .fr: "Version %@", .es: "Versión %@", .ja: "バージョン %@", .zh: "版本 %@"]
        case .settingsHomeFooter:
            return [.en: "You can open Settings anytime from the ⚙︎ button in the island or by right-clicking the island.", .tr: "Ayarlara adadaki ⚙︎ düğmesinden ya da adaya sağ tıklayarak ulaşabilirsin.", .de: "Du kannst die Einstellungen jederzeit über ⚙︎ oder per Rechtsklick auf die Island öffnen.", .fr: "Ouvrez les réglages à tout moment via ⚙︎ ou un clic droit sur l’îlot.", .es: "Puedes abrir los ajustes desde el botón ⚙︎ o haciendo clic derecho en la isla.", .ja: "アイランドの ⚙︎ ボタンまたは右クリックからいつでも設定を開けます。", .zh: "可随时通过灵动岛上的 ⚙︎ 按钮或右键点击打开设置。"]
        case .quitApp:
            return [.en: "Quit RuneIsland", .tr: "RuneIsland'dan Çık", .de: "RuneIsland beenden", .fr: "Quitter RuneIsland", .es: "Salir de RuneIsland", .ja: "RuneIsland を終了", .zh: "退出 RuneIsland"]
        case .trackpadGesturesOn:
            return [.en: "Gestures on", .tr: "Hareketler açık", .de: "Gesten aktiv", .fr: "Gestes activés", .es: "Gestos activos", .ja: "ジェスチャーオン", .zh: "手势已开启"]
        case .tabCount:
            return [.en: "%d tabs", .tr: "%d sekme", .de: "%d Tabs", .fr: "%d onglets", .es: "%d pestañas", .ja: "%d タブ", .zh: "%d 个标签页"]
        case .newVersionBadge:
            return [.en: "Update available", .tr: "Yeni sürüm", .de: "Neue Version", .fr: "Mise à jour", .es: "Nueva versión", .ja: "新バージョン", .zh: "有新版本"]

        case .pageAppearance:
            return [.en: "Appearance", .tr: "Görünüm", .de: "Erscheinungsbild", .fr: "Apparence", .es: "Apariencia", .ja: "外観", .zh: "外观"]
        case .pageSize:
            return [.en: "Size & Shape", .tr: "Boyut ve Şekil", .de: "Größe & Form", .fr: "Taille et forme", .es: "Tamaño y forma", .ja: "サイズと形状", .zh: "大小与形状"]
        case .pageAnimation:
            return [.en: "Animation", .tr: "Animasyon", .de: "Animation", .fr: "Animation", .es: "Animación", .ja: "アニメーション", .zh: "动画"]
        case .pageTrackpad:
            return [.en: "Trackpad", .tr: "Trackpad", .de: "Trackpad", .fr: "Trackpad", .es: "Trackpad", .ja: "トラックパッド", .zh: "触控板"]
        case .pageTabs:
            return [.en: "Tabs", .tr: "Sekmeler", .de: "Tabs", .fr: "Onglets", .es: "Pestañas", .ja: "タブ", .zh: "标签页"]
        case .pageLockScreen:
            return [.en: "Lock Screen", .tr: "Kilit Ekranı", .de: "Sperrbildschirm", .fr: "Écran verrouillé", .es: "Pantalla de bloqueo", .ja: "ロック画面", .zh: "锁屏"]
        case .pageLyrics:
            return [.en: "Lyrics", .tr: "Şarkı Sözleri", .de: "Liedtexte", .fr: "Paroles", .es: "Letras", .ja: "歌詞", .zh: "歌词"]
        case .pageCalendar:
            return [.en: "Calendar & Weather", .tr: "Takvim ve Hava", .de: "Kalender & Wetter", .fr: "Calendrier et météo", .es: "Calendario y clima", .ja: "カレンダーと天気", .zh: "日历与天气"]
        case .pageActivities:
            return [.en: "Live Activities", .tr: "Canlı Etkinlikler", .de: "Live-Aktivitäten", .fr: "Activités en direct", .es: "Actividades en vivo", .ja: "ライブアクティビティ", .zh: "实时活动"]
        case .pageNotifications:
            return [.en: "Notifications", .tr: "Bildirimler", .de: "Mitteilungen", .fr: "Notifications", .es: "Notificaciones", .ja: "通知", .zh: "通知"]
        case .pageMusic:
            return [.en: "Music", .tr: "Müzik", .de: "Musik", .fr: "Musique", .es: "Música", .ja: "ミュージック", .zh: "音乐"]
        case .pageGeneral:
            return [.en: "General", .tr: "Genel", .de: "Allgemein", .fr: "Général", .es: "General", .ja: "一般", .zh: "通用"]

        case .styleHeader:
            return [.en: "Style", .tr: "Stil", .de: "Stil", .fr: "Style", .es: "Estilo", .ja: "スタイル", .zh: "样式"]
        case .styleFooter:
            return [.en: "Notch hangs from the top edge of the screen. Dynamic Island floats like a pill on iPhone.", .tr: "Çentik, ekranın üst kenarından sarkar. Dynamic Island ise iPhone'daki gibi yüzen bir hap gibi açılır.", .de: "Notch hängt am oberen Bildschirmrand. Dynamic Island schwebt wie eine Pille.", .fr: "L’encoche s’accroche au bord supérieur. Dynamic Island flotte comme une pilule.", .es: "El Notch cuelga del borde superior. Dynamic Island flota como una píldora.", .ja: "ノッチは画面上端から垂れ下がり、Dynamic Island はピル型に浮かびます。", .zh: "刘海贴合屏幕顶部边缘，灵动岛则像胶囊一样悬浮展开。"]
        case .accentThemeHeader:
            return [.en: "Accent Color", .tr: "Tema Rengi", .de: "Akzentfarbe", .fr: "Couleur d’accent", .es: "Color de acento", .ja: "アクセントカラー", .zh: "强调色"]
        case .accentThemeFooter:
            return [.en: "Used by the equalizer, volume bar, and lock screen widget.", .tr: "Ekolayzer, ses çubuğu ve kilit ekranı widget'ı bu rengi kullanır.", .de: "Wird für Equalizer, Lautstärkebalken und Sperrbildschirm-Widget verwendet.", .fr: "Utilisée par l’égaliseur, la barre de volume et le widget verrouillé.", .es: "Usado por el ecualizador, la barra de volumen y el widget de bloqueo.", .ja: "イコライザー、音量バー、ロック画面ウィジェットに使用されます。", .zh: "用于均衡器、音量条和锁屏小组件。"]
        case .detailsHeader:
            return [.en: "Details", .tr: "Detaylar", .de: "Details", .fr: "Détails", .es: "Detalles", .ja: "詳細", .zh: "细节"]
        case .shadowTitle:
            return [.en: "Shadow", .tr: "Gölge", .de: "Schatten", .fr: "Ombre", .es: "Sombra", .ja: "シャドウ", .zh: "阴影"]
        case .shadowSubtitle:
            return [.en: "Soft shadow beneath the island when active", .tr: "Açıkken adanın altında yumuşak gölge", .de: "Weicher Schatten unter der Island", .fr: "Ombre douce sous l’îlot", .es: "Sombra suave debajo de la isla", .ja: "アクティブ時にアイランドの下に柔らかな影を表示", .zh: "激活时在灵动岛下方显示柔和阴影"]
        case .borderTitle:
            return [.en: "Edge Glow", .tr: "Kenar Parıltısı", .de: "Randleuchten", .fr: "Lueur de bord", .es: "Brillo de borde", .ja: "エッジグロー", .zh: "边缘微光"]
        case .borderSubtitle:
            return [.en: "Subtle glass-like border", .tr: "İnce, cam gibi bir çerçeve", .de: "Feiner glasartiger Rahmen", .fr: "Bordure fine effet verre", .es: "Borde sutil estilo cristal", .ja: "繊細なガラス風の枠線", .zh: "细腻的玻璃质感边框"]
        case .colorfulHUDTitle:
            return [.en: "Colorful Indicators", .tr: "Renkli Göstergeler", .de: "Farbige Anzeigen", .fr: "Indicateurs colorés", .es: "Indicadores coloridos", .ja: "カラーインジケーター", .zh: "彩色指示器"]
        case .colorfulHUDSubtitle:
            return [.en: "Brightness appears in yellow", .tr: "Parlaklık sarı görünür", .de: "Helligkeit wird gelb dargestellt", .fr: "La luminosité apparaît en jaune", .es: "El brillo aparece en amarillo", .ja: "明るさを黄色で表示", .zh: "亮度以黄色显示"]

        case .compactIslandHeader:
            return [.en: "Compact Island", .tr: "Kompakt ada", .de: "Kompakte Island", .fr: "Îlot compact", .es: "Isla compacta", .ja: "コンパクトアイランド", .zh: "紧凑灵动岛"]
        case .compactIslandNotchFooter:
            return [.en: "On notched displays, the compact island matches the notch size; wing scale still applies.", .tr: "Çentikli ekranlarda kompakt ada çentiğin boyutunu kullanır; kanat genişliği yine uygulanır.", .de: "Auf Displays mit Notch nutzt die kompakte Island die Notch-Größe.", .fr: "Sur écran à encoche, l’îlot compact suit la taille de l’encoche.", .es: "En pantallas con notch, la isla compacta usa el tamaño del notch.", .ja: "ノッチ付きディスプレイではノッチサイズに合わせます。", .zh: "在刘海屏上紧凑尺寸将匹配刘海；侧翼缩放仍有效。"]
        case .compactIslandFlatFooter:
            return [.en: "Used when the island is idle and during live activities.", .tr: "Ada boştayken ve canlı etkinliklerde bu boyutları kullanır.", .de: "Wird im Ruhezustand und bei Live-Aktivitäten verwendet.", .fr: "Utilisé au repos et pendant les activités en direct.", .es: "Se usa en reposo y durante actividades en vivo.", .ja: "待機中およびライブアクティビティ中に使用されます。", .zh: "空闲和实时活动时使用这些尺寸。"]
        case .widthTitle:
            return [.en: "Width", .tr: "Genişlik", .de: "Breite", .fr: "Largeur", .es: "Ancho", .ja: "幅", .zh: "宽度"]
        case .heightTitle:
            return [.en: "Height", .tr: "Yükseklik", .de: "Höhe", .fr: "Hauteur", .es: "Alto", .ja: "高さ", .zh: "高度"]
        case .wingScaleTitle:
            return [.en: "Wing Width", .tr: "Kanat Genişliği", .de: "Flügelbreite", .fr: "Largeur des ailes", .es: "Ancho de alas", .ja: "ウィング幅", .zh: "侧翼宽度"]
        case .expandedIslandHeader:
            return [.en: "Expanded Island", .tr: "Genişlemiş ada", .de: "Erweiterte Island", .fr: "Îlot étendu", .es: "Isla expandida", .ja: "展開アイランド", .zh: "展开灵动岛"]
        case .cornerRadiusTitle:
            return [.en: "Corner Radius", .tr: "Köşe Yuvarlaklığı", .de: "Eckenradius", .fr: "Rayon des coins", .es: "Radio de esquina", .ja: "角の丸み", .zh: "圆角半径"]
        case .topMarginTitle:
            return [.en: "Top Margin", .tr: "Üst Boşluk", .de: "Oberer Abstand", .fr: "Marge supérieure", .es: "Margen superior", .ja: "上余白", .zh: "顶部间距"]
        case .showExpandedIsland:
            return [.en: "Preview Expanded Island", .tr: "Genişlemiş adayı göster", .de: "Erweiterte Island zeigen", .fr: "Afficher l’îlot étendu", .es: "Mostrar isla expandida", .ja: "展開アイランドを表示", .zh: "预览展开灵动岛"]
        case .resetToDefaults:
            return [.en: "Reset to Defaults", .tr: "Varsayılana Dön", .de: "Zurücksetzen", .fr: "Réinitialiser", .es: "Restablecer valores", .ja: "デフォルトに戻す", .zh: "恢复默认"]

        case .motionHeader:
            return [.en: "Motion", .tr: "Hareket", .de: "Bewegung", .fr: "Mouvement", .es: "Movimiento", .ja: "モーション", .zh: "动效"]
        case .motionFooter:
            return [.en: "Higher bounce makes the island springier when opening.", .tr: "Esneklik arttıkça ada açılırken daha çok zıplar.", .de: "Höhere Federung sorgt für ein lebendigeres Öffnen.", .fr: "Plus le rebond est élevé, plus l’îlot est élastique.", .es: "Mayor rebote hace la apertura más elástica.", .ja: "バウンスを高めると開くときの弾みが増します。", .zh: "弹性越高，展开时的回弹效果越明显。"]
        case .speedTitle:
            return [.en: "Speed", .tr: "Hız", .de: "Geschwindigkeit", .fr: "Vitesse", .es: "Velocidad", .ja: "速度", .zh: "速度"]
        case .bounceTitle:
            return [.en: "Bounce", .tr: "Esneklik", .de: "Federung", .fr: "Rebond", .es: "Rebote", .ja: "バウンス", .zh: "弹性"]
        case .hoverDelayTitle:
            return [.en: "Hover Delay", .tr: "Üzerine Gelme Gecikmesi", .de: "Hover-Verzögerung", .fr: "Délai de survol", .es: "Retraso al pasar", .ja: "ホバー遅延", .zh: "悬停延迟"]
        case .testAnimation:
            return [.en: "Test Animation", .tr: "Animasyonu Dene", .de: "Animation testen", .fr: "Tester l’animation", .es: "Probar animación", .ja: "アニメーションをテスト", .zh: "测试动画"]

        case .twoFingerHeader:
            return [.en: "Two-Finger Gestures", .tr: "İki Parmak Hareketleri", .de: "Zwei-Finger-Gesten", .fr: "Gestes à deux doigts", .es: "Gestos con dos dedos", .ja: "2本指ジェスチャー", .zh: "双指手势"]
        case .twoFingerSwappedFooter:
            return [.en: "While hovering the island: swipe left/right for volume, up/down for brightness.", .tr: "İmleç adanın üzerindeyken: iki parmakla sağa/sola kaydır → ses, yukarı/aşağı kaydır → parlaklık.", .de: "Über der Island: links/rechts → Lautstärke, hoch/runter → Helligkeit.", .fr: "Sur l’îlot : gauche/droite → volume, haut/bas → luminosité.", .es: "Sobre la isla: izquierda/derecha → volumen, arriba/abajo → brillo.", .ja: "アイランド上で左右スワイプ→音量、上下→明るさ。", .zh: "悬停灵动岛时：左右滑动调节音量，上下滑动调节亮度。"]
        case .twoFingerDefaultFooter:
            return [.en: "While hovering the island: swipe up/down for volume, left/right for brightness. Scrolling over a slider adjusts it directly.", .tr: "İmleç adanın üzerindeyken: iki parmakla yukarı/aşağı kaydır → ses, sağa/sola kaydır → parlaklık. Genişlemiş adada ses veya parlaklık çubuğunun üstünde kaydırırsan o değişir.", .de: "Über der Island: hoch/runter → Lautstärke, links/rechts → Helligkeit.", .fr: "Sur l’îlot : haut/bas → volume, gauche/droite → luminosité.", .es: "Sobre la isla: arriba/abajo → volumen, izquierda/derecha → brillo.", .ja: "アイランド上で上下スワイプ→音量、左右→明るさ。", .zh: "悬停灵动岛时：上下滑动调节音量，左右滑动调节亮度。"]
        case .volBrightGesturesTitle:
            return [.en: "Volume & Brightness Gestures", .tr: "Ses ve Parlaklık Hareketleri", .de: "Lautstärke- & Helligkeitsgesten", .fr: "Gestes volume et luminosité", .es: "Gestos de volumen y brillo", .ja: "音量・明るさジェスチャー", .zh: "音量与亮度手势"]
        case .sensitivityTitle:
            return [.en: "Sensitivity", .tr: "Hassasiyet", .de: "Empfindlichkeit", .fr: "Sensibilité", .es: "Sensibilidad", .ja: "感度", .zh: "灵敏度"]
        case .swapAxesTitle:
            return [.en: "Swap Axes", .tr: "Yönleri Değiştir", .de: "Achsen tauschen", .fr: "Inverser les axes", .es: "Intercambiar ejes", .ja: "軸を入れ替える", .zh: "交换方向"]
        case .swapAxesSubtitle:
            return [.en: "Swap volume ↔ brightness directions", .tr: "Ses ↔ parlaklık yönlerini takas et", .de: "Lautstärke ↔ Helligkeit tauschen", .fr: "Inverser volume ↔ luminosité", .es: "Intercambiar volumen ↔ brillo", .ja: "音量と明るさの方向を入れ替え", .zh: "交换音量与亮度滑动方向"]
        case .hapticHeader:
            return [.en: "Haptic Feedback", .tr: "Dokunsal Geri Bildirim", .de: "Haptisches Feedback", .fr: "Retour haptique", .es: "Respuesta háptica", .ja: "触覚フィードバック", .zh: "触觉反馈"]
        case .hapticAvailableFooter:
            return [.en: "Trackpad subtly clicks when expanding, on notifications, and every 10% while scrolling.", .tr: "Ada açılırken, bildirim gelince ve kaydırırken her %10'da trackpad hafifçe titrer.", .de: "Das Trackpad vibriert leicht beim Öffnen, bei Mitteilungen und alle 10 %.", .fr: "Le trackpad vibre légèrement à l’ouverture, aux notifications et tous les 10 %.", .es: "El trackpad vibra suavemente al abrir, en notificaciones y cada 10 %.", .ja: "展開時、通知時、スクロール10%ごとに軽く振動します。", .zh: "展开、收到通知以及每滑动10%时触控板会轻柔震动。"]
        case .hapticUnavailableFooter:
            return [.en: "No Force Touch trackpad detected on this Mac; haptics may not work.", .tr: "Bu Mac'te Force Touch trackpad bulunamadı; titreşim çalışmayabilir.", .de: "Kein Force-Touch-Trackpad gefunden; Haptik funktioniert ggf. nicht.", .fr: "Aucun trackpad Force Touch détecté sur ce Mac.", .es: "No se detectó trackpad Force Touch en este Mac.", .ja: "このMacではForce Touchトラックパッドが検出されませんでした。", .zh: "此 Mac 未检测到 Force Touch 触控板，震动可能不可用。"]
        case .trackpadVibrationTitle:
            return [.en: "Trackpad Haptics", .tr: "Trackpad Titreşimi", .de: "Trackpad-Haptik", .fr: "Vibration du trackpad", .es: "Háptica del trackpad", .ja: "トラックパッド触覚", .zh: "触控板震动"]
        case .strengthTitle:
            return [.en: "Strength", .tr: "Güç", .de: "Stärke", .fr: "Intensité", .es: "Intensidad", .ja: "強さ", .zh: "强度"]
        case .testVibration:
            return [.en: "Test Haptics", .tr: "Titreşimi Dene", .de: "Haptik testen", .fr: "Tester la vibration", .es: "Probar háptica", .ja: "触覚をテスト", .zh: "测试震动"]

        case .showHeader:
            return [.en: "Show", .tr: "Göster", .de: "Anzeigen", .fr: "Afficher", .es: "Mostrar", .ja: "表示", .zh: "显示"]
        case .activitiesPriorityFooter:
            return [.en: "When multiple activities are active: screen recording › stopwatch › music.", .tr: "Birden fazla etkinlik varsa öncelik: ekran kaydı › kronometre › müzik.", .de: "Priorität bei mehreren Aktivitäten: Bildschirmaufnahme › Stoppuhr › Musik.", .fr: "Priorité : enregistrement d’écran › chronomètre › musique.", .es: "Prioridad: grabación de pantalla › cronómetro › música.", .ja: "複数のアクティビティ時の優先度：画面収録 › ストップウォッチ › ミュージック。", .zh: "多项活动同时进行时的优先级：屏幕录制 › 秒表 › 音乐。"]
        case .nowPlayingTitle:
            return [.en: "Now Playing", .tr: "Şu An Çalan", .de: "Aktuelle Wiedergabe", .fr: "Lecture en cours", .es: "En reproducción", .ja: "再生中", .zh: "正在播放"]
        case .nowPlayingSubtitle:
            return [.en: "Spotify / Apple Music", .tr: "Spotify / Apple Müzik", .de: "Spotify / Apple Music", .fr: "Spotify / Apple Music", .es: "Spotify / Apple Music", .ja: "Spotify / Apple Music", .zh: "Spotify / Apple Music"]
        case .stopwatchTitle:
            return [.en: "Stopwatch", .tr: "Kronometre", .de: "Stoppuhr", .fr: "Chronomètre", .es: "Cronómetro", .ja: "ストップウォッチ", .zh: "秒表"]
        case .screenRecordingTitle:
            return [.en: "Screen Recording", .tr: "Ekran Kaydı", .de: "Bildschirmaufnahme", .fr: "Enregistrement d’écran", .es: "Grabación de pantalla", .ja: "画面収録", .zh: "屏幕录制"]
        case .screenRecordingSubtitle:
            return [.en: "⌘⇧5 and QuickTime recordings", .tr: "⌘⇧5 ve QuickTime kayıtları", .de: "⌘⇧5 und QuickTime-Aufnahmen", .fr: "⌘⇧5 et enregistrements QuickTime", .es: "⌘⇧5 y grabaciones de QuickTime", .ja: "⌘⇧5 および QuickTime 収録", .zh: "⌘⇧5 与 QuickTime 录制"]
        case .reactiveBarsTitle:
            return [.en: "Audio-Reactive Bars", .tr: "Müziğe Tepki Veren Çubuklar", .de: "Musikreaktive Balken", .fr: "Barres réactives", .es: "Barras reactivas", .ja: "オーディオ連動バー", .zh: "音频动态柱状图"]
        case .reactiveBarsSubtitle:
            return [.en: "Listens to live audio while island or lyrics are open", .tr: "Ada ve sözler açıkken gerçek sesi dinler (mor simge yanar)", .de: "Hört bei geöffneter Island oder Liedtexten auf echtes Audio", .fr: "Écoute l’audio en direct quand l’îlot ou les paroles sont ouverts", .es: "Escucha el audio real cuando la isla o letras están abiertas", .ja: "アイランドや歌詞が開いている間、実際の音声に連動します", .zh: "灵动岛或歌词打开时实时响应音频"]
        case .screenshotTitle:
            return [.en: "Screenshots", .tr: "Ekran Görüntüsü", .de: "Bildschirmfotos", .fr: "Captures d’écran", .es: "Capturas de pantalla", .ja: "スクリーンショット", .zh: "截屏"]
        case .screenshotSubtitle:
            return [.en: "Preview, copy, and drag from the island", .tr: "Çekince adada önizleme, kopyala ve sürükle", .de: "Vorschau, Kopieren und Ziehen aus der Island", .fr: "Aperçu, copie et glisser depuis l’îlot", .es: "Vista previa, copiar y arrastrar desde la isla", .ja: "アイランドからプレビュー、コピー、ドラッグ", .zh: "在灵动岛中预览、复制和拖拽"]
        case .volumeHUDTitle:
            return [.en: "Volume Indicator", .tr: "Ses Göstergesi", .de: "Lautstärkeanzeige", .fr: "Indicateur de volume", .es: "Indicador de volumen", .ja: "音量インジケーター", .zh: "音量指示器"]
        case .brightnessHUDTitle:
            return [.en: "Brightness Indicator", .tr: "Parlaklık Göstergesi", .de: "Helligkeitsanzeige", .fr: "Indicateur de luminosité", .es: "Indicador de brillo", .ja: "明るさインジケーター", .zh: "亮度指示器"]
        case .hideSystemHUDTitle:
            return [.en: "Hide macOS HUD", .tr: "macOS Göstergesini Gizle", .de: "macOS-HUD ausblenden", .fr: "Masquer le HUD macOS", .es: "Ocultar HUD de macOS", .ja: "macOS標準HUDを隠す", .zh: "隐藏 macOS 原生提示"]
        case .hideSystemHUDSubtitle:
            return [.en: "Show only the side bar on volume and brightness keys", .tr: "Ses ve parlaklık tuşlarında yalnızca yan çubuk görünür", .de: "Zeigt nur die Seitenleiste bei Lautstärke-/Helligkeitstasten", .fr: "Affiche uniquement la barre latérale", .es: "Muestra solo la barra lateral con las teclas", .ja: "音量・明るさキーでサイドバーのみ表示", .zh: "调节音量和亮度时仅显示侧边条"]
        case .chargingAnimTitle:
            return [.en: "Charging Animation", .tr: "Şarj Animasyonu", .de: "Ladeanimation", .fr: "Animation de charge", .es: "Animación de carga", .ja: "充電アニメーション", .zh: "充电动画"]
        case .timerTitle:
            return [.en: "Timer", .tr: "Zamanlayıcı", .de: "Timer", .fr: "Minuteur", .es: "Temporizador", .ja: "タイマー", .zh: "计时器"]
        case .airpodsTitle:
            return [.en: "AirPods & Headphones", .tr: "AirPods ve Kulaklıklar", .de: "AirPods & Kopfhörer", .fr: "AirPods et écouteurs", .es: "AirPods y auriculares", .ja: "AirPods・ヘッドホン", .zh: "AirPods 与耳机"]
        case .airpodsSubtitle:
            return [.en: "Battery status when connected", .tr: "Bağlanınca pil durumu", .de: "Akkustand beim Verbinden", .fr: "Niveau de batterie à la connexion", .es: "Estado de batería al conectar", .ja: "接続時にバッテリー残量を表示", .zh: "连接时显示电量"]
        case .dndTitle:
            return [.en: "Do Not Disturb", .tr: "Rahatsız Etme", .de: "Nicht stören", .fr: "Ne pas déranger", .es: "No molestar", .ja: "おやすみモード", .zh: "勿扰模式"]
        case .dndSubtitle:
            return [.en: "Show toggle banner; hide notifications while active", .tr: "Açılıp kapanınca göster; açıkken bildirimleri gizle", .de: "Status zeigen; Mitteilungen währenddessen ausblenden", .fr: "Afficher l’état et masquer les notifications", .es: "Mostrar estado y ocultar notificaciones", .ja: "切替時に表示し、オンの間は通知を非表示", .zh: "切换时显示，开启时隐藏通知"]
        case .dndPermissionGrantedFooter:
            return [.en: "Do Not Disturb detection is active.", .tr: "Rahatsız Etme algılaması açık.", .de: "Erkennung für „Nicht stören“ aktiv.", .fr: "Détection Ne pas déranger active.", .es: "Detección de No molestar activa.", .ja: "おやすみモードの検出が有効です。", .zh: "勿扰模式检测已启用。"]
        case .dndPermissionNeededFooter:
            return [.en: "macOS requires Full Disk Access to read Focus status. Add RuneIsland with + and enable it.", .tr: "macOS, Rahatsız Etme durumunu yalnızca Tam Disk Erişimi olan uygulamalara gösterir. Listeye + ile RuneIsland'ı ekleyip açın.", .de: "macOS benötigt Festplattenvollzugriff für den Fokus-Status.", .fr: "macOS nécessite l’accès complet au disque pour lire le mode Concentration.", .es: "macOS requiere Acceso total al disco para leer el estado de Concentración.", .ja: "集中モードを読み取るにはフルディスクアクセスが必要です。", .zh: "macOS 需要“完全磁盘访问权限”才能读取专注模式状态。"]
        case .dndPermissionGrantedTitle:
            return [.en: "Focus Permission Granted", .tr: "Rahatsız Etme İzni Verildi", .de: "Fokus-Berechtigung erteilt", .fr: "Autorisation accordée", .es: "Permiso concedido", .ja: "集中モード許可済み", .zh: "已授予勿扰权限"]
        case .dndPermissionNeededTitle:
            return [.en: "Grant Focus Permission", .tr: "Rahatsız Etme İçin İzin Ver", .de: "Fokus-Berechtigung erteilen", .fr: "Autoriser Concentration", .es: "Permitir No molestar", .ja: "集中モードを許可", .zh: "授予勿扰权限"]
        case .positionHeader:
            return [.en: "Position", .tr: "Konum", .de: "Position", .fr: "Position", .es: "Posición", .ja: "位置", .zh: "位置"]
        case .positionFooter:
            return [.en: "The volume and brightness bar appears centered on the chosen edge.", .tr: "Ses ve parlaklık çubuğu seçtiğin kenarın tam ortasında açılır.", .de: "Die Leiste erscheint mittig am gewählten Bildschirmrand.", .fr: "La barre apparaît centrée sur le bord choisi.", .es: "La barra aparece centrada en el borde elegido.", .ja: "音量・明るさバーは選択した辺の中央に表示されます。", .zh: "音量与亮度条将显示在所选边缘的中央。"]
        case .durationHeader:
            return [.en: "Duration", .tr: "Süre", .de: "Dauer", .fr: "Durée", .es: "Duración", .ja: "表示時間", .zh: "持续时间"]
        case .hudDurationTitle:
            return [.en: "Indicator Duration", .tr: "Gösterge Süresi", .de: "Anzeigedauer", .fr: "Durée d’affichage", .es: "Duración del indicador", .ja: "インジケーター表示時間", .zh: "指示器显示时长"]

        case .permissionHeader:
            return [.en: "Permission", .tr: "İzin", .de: "Berechtigung", .fr: "Autorisation", .es: "Permiso", .ja: "権限", .zh: "权限"]
        case .notificationsPermissionFooter:
            return [.en: "RuneIsland uses Accessibility permission to read incoming macOS notification banners and mirror them in the island. No data leaves your Mac.", .tr: "macOS diğer uygulamaların bildirimlerini doğrudan paylaşmaz. RuneIsland, ekrana gelen bildirim afişlerini Erişilebilirlik izniyle okuyup adada kısaca gösterir. Hiçbir veri cihazından çıkmaz.", .de: "RuneIsland nutzt Bedienungshilfen, um eingehende Banner kurz in der Island zu zeigen. Alle Daten bleiben lokal.", .fr: "RuneIsland utilise l’accessibilité pour afficher brièvement les bannières dans l’îlot. Aucune donnée ne quitte votre Mac.", .es: "RuneIsland usa Accesibilidad para mostrar banners en la isla. Ningún dato sale de tu Mac.", .ja: "アクセシビリティ権限を使って通知バナーをアイランドに表示します。データは外部送信されません。", .zh: "RuneIsland 使用辅助功能权限读取系统通知横幅并在灵动岛中显示，所有数据均保留在本地。"]
        case .accessibilityTitle:
            return [.en: "Accessibility", .tr: "Erişilebilirlik", .de: "Bedienungshilfen", .fr: "Accessibilité", .es: "Accesibilidad", .ja: "アクセシビリティ", .zh: "辅助功能"]
        case .displayHeader:
            return [.en: "Display", .tr: "Gösterim", .de: "Anzeige", .fr: "Affichage", .es: "Visualización", .ja: "表示", .zh: "显示"]
        case .showNotifInIslandTitle:
            return [.en: "Show Notifications in Island", .tr: "Bildirimleri Adada Göster", .de: "Mitteilungen in Island zeigen", .fr: "Afficher dans l’îlot", .es: "Mostrar en la isla", .ja: "アイランドに通知を表示", .zh: "在灵动岛中显示通知"]
        case .hideSystemBannersTitle:
            return [.en: "Dismiss macOS Banner", .tr: "macOS Afişini Kapat", .de: "macOS-Banner schließen", .fr: "Fermer la bannière macOS", .es: "Cerrar banner de macOS", .ja: "macOSバナーを閉じる", .zh: "关闭 macOS 原生横幅"]
        case .hideSystemBannersSubtitle:
            return [.en: "Closes the top-right banner (also removes it from Notification Center)", .tr: "Ada gösterince sağ üstteki afiş kapanır, ama macOS bildirimi Bildirim Merkezi'nden de siler", .de: "Schließt das Banner oben rechts (entfernt es auch aus der Zentrale)", .fr: "Ferme la bannière en haut à droite", .es: "Cierra el banner superior derecho", .ja: "右上のバナーを閉じます（通知センターからも消えます）", .zh: "显示灵动岛通知时关闭右上角横幅"]
        case .displayDurationTitle:
            return [.en: "Display Duration", .tr: "Gösterim Süresi", .de: "Anzeigedauer", .fr: "Durée d’affichage", .es: "Duración", .ja: "表示時間", .zh: "显示时长"]
        case .notificationsTipFooter:
            return [.en: "Tip: To avoid persistent system banners, set the app style to “Temporary” in System Settings › Notifications.", .tr: "İpucu: Sağ üstteki sistem afişini istemiyorsan Sistem Ayarları › Bildirimler'den uygulamanın stilini \"Geçici\" yapabilirsin.", .de: "Tipp: Stelle in Systemeinstellungen › Mitteilungen den Stil auf „Temporär“.", .fr: "Astuce : réglez le style sur « Temporaire » dans Réglages Système › Notifications.", .es: "Consejo: cambia el estilo a «Temporal» en Ajustes del Sistema › Notificaciones.", .ja: "ヒント：システム設定 › 通知 でスタイルを「一時的」にすると便利です。", .zh: "提示：可在“系统设置 › 通知”中将应用通知样式设为“临时”。"]
        case .testNotification:
            return [.en: "Test Notification", .tr: "Bildirimi Dene", .de: "Mitteilung testen", .fr: "Tester une notification", .es: "Probar notificación", .ja: "通知をテスト", .zh: "测试通知"]
        case .clearHistory:
            return [.en: "Clear History", .tr: "Geçmişi Temizle", .de: "Verlauf löschen", .fr: "Effacer l’historique", .es: "Borrar historial", .ja: "履歴を消去", .zh: "清除历史"]

        case .showInExpandedHeader:
            return [.en: "Show in Expanded Island", .tr: "Genişlemiş Adada Göster", .de: "In erweiterter Island zeigen", .fr: "Afficher dans l’îlot étendu", .es: "Mostrar en isla expandida", .ja: "展開アイランドに表示", .zh: "在展开灵动岛中显示"]
        case .tabsFooter:
            return [.en: "Disabled tabs are hidden from the top tab bar.", .tr: "Kapattığın sekmeler genişlemiş adanın üstündeki sekme çubuğunda görünmez.", .de: "Deaktivierte Tabs werden in der oberen Leiste ausgeblendet.", .fr: "Les onglets désactivés sont masqués de la barre supérieure.", .es: "Las pestañas desactivadas se ocultan de la barra superior.", .ja: "オフにしたタブは上部のタブバーから非表示になります。", .zh: "关闭的标签页将从顶部标签栏隐藏。"]
        case .clipboardHeader:
            return [.en: "Clipboard", .tr: "Pano", .de: "Zwischenablage", .fr: "Presse-papiers", .es: "Portapapeles", .ja: "クリップボード", .zh: "剪贴板"]
        case .clipboardFooter:
            return [.en: "Concealed items from password managers are never saved. History is kept in memory only.", .tr: "Parola yöneticilerinden kopyalanan gizli öğeler kaydedilmez. Geçmiş yalnızca bellekte tutulur.", .de: "Vertrauliche Passwort-Einträge werden nie gespeichert. Nur im Arbeitsspeicher.", .fr: "Les éléments sensibles des gestionnaires de mots de passe ne sont jamais enregistrés.", .es: "Los elementos confidenciales no se guardan. Solo en memoria.", .ja: "パスワード管理ツールの機密項目は保存されません。メモリ内のみに保持されます。", .zh: "来自密码管理器的私密内容不会被保存，历史仅保存在内存中。"]
        case .saveClipboardTitle:
            return [.en: "Save Clipboard History", .tr: "Pano Geçmişini Kaydet", .de: "Verlauf speichern", .fr: "Enregistrer l’historique", .es: "Guardar historial", .ja: "クリップボード履歴を保存", .zh: "保存剪贴板历史"]
        case .clearClipboardTitle:
            return [.en: "Clear Clipboard History", .tr: "Pano Geçmişini Temizle", .de: "Zwischenablage leeren", .fr: "Effacer le presse-papiers", .es: "Limpiar portapapeles", .ja: "クリップボード履歴を消去", .zh: "清空剪贴板历史"]

        case .onLockScreenHeader:
            return [.en: "On Lock Screen", .tr: "Kilit Ekranında", .de: "Auf dem Sperrbildschirm", .fr: "Écran verrouillé", .es: "En pantalla de bloqueo", .ja: "ロック画面", .zh: "锁屏界面"]
        case .onLockScreenFooter:
            return [.en: "Shows a Liquid Glass music card while locked. Tap the 💬 button or cover art to expand live lyrics.", .tr: "Mac kilitliyken çalan şarkı Liquid Glass bir kartta görünür. Karttaki 💬 düğmesine ya da kapağa dokununca kart büyür ve canlı sözler akar.", .de: "Zeigt eine Liquid-Glass-Karte im Sperrzustand. Tippe auf 💬 oder das Cover für Live-Liedtexte.", .fr: "Affiche une carte Liquid Glass. Touchez 💬 ou la pochette pour les paroles.", .es: "Muestra una tarjeta Liquid Glass. Toca 💬 o la carátula para ver letras en vivo.", .ja: "ロック中に Liquid Glass カードを表示します。💬 またはアートワークで歌詞を展開できます。", .zh: "锁屏时显示液态玻璃音乐卡片，点击 💬 或封面可展开实时歌词。"]
        case .nowPlayingWidgetTitle:
            return [.en: "Now Playing Widget", .tr: "Şu An Çalan Widget'ı", .de: "Wiedergabe-Widget", .fr: "Widget Lecture", .es: "Widget de reproducción", .ja: "再生中ウィジェット", .zh: "正在播放小组件"]
        case .islandOnLockTitle:
            return [.en: "Dynamic Island", .tr: "Dynamic Island", .de: "Dynamic Island", .fr: "Dynamic Island", .es: "Dynamic Island", .ja: "Dynamic Island", .zh: "灵动岛"]
        case .islandOnLockSubtitle:
            return [.en: "Show the island on the lock screen", .tr: "Ada kilit ekranında da görünür", .de: "Island auch auf dem Sperrbildschirm zeigen", .fr: "Afficher l’îlot sur l’écran verrouillé", .es: "Mostrar la isla en la pantalla de bloqueo", .ja: "ロック画面にもアイランドを表示", .zh: "在锁屏界面也显示灵动岛"]
        case .showLyricsWhenExpandedTitle:
            return [.en: "Show Lyrics When Expanded", .tr: "Büyütünce Sözleri Göster", .de: "Liedtexte beim Erweitern zeigen", .fr: "Afficher les paroles", .es: "Mostrar letras al expandir", .ja: "拡大時に歌詞を表示", .zh: "展开时显示歌词"]
        case .lyricsSleepTitle:
            return [.en: "Lyrics Sleep Mode", .tr: "Sözlerde Uyku Modu", .de: "Liedtext-Schlafmodus", .fr: "Mode veille des paroles", .es: "Modo reposo de letras", .ja: "歌詞スリープモード", .zh: "歌词息屏模式"]
        case .lyricsSleepSubtitle:
            return [.en: "Dims after 20s idle, highlighting only the active line", .tr: "20 sn dokunulmazsa ekran kararır, yalnızca söylenen satır parlar", .de: "Dimmt nach 20 s und hebt nur die aktuelle Zeile hervor", .fr: "Assombrit après 20 s, seule la ligne active brille", .es: "Se atenúa tras 20 s, resaltando solo la línea actual", .ja: "20秒操作がないと暗くなり、現在の行のみ光ります", .zh: "20秒无操作后变暗，仅高亮当前歌词行"]
        case .weatherCalendarBatteryTitle:
            return [.en: "Weather, Calendar & Battery", .tr: "Hava, Takvim ve Pil", .de: "Wetter, Kalender & Batterie", .fr: "Météo, calendrier et batterie", .es: "Clima, calendario y batería", .ja: "天気・カレンダー・バッテリー", .zh: "天气、日历与电池"]
        case .sizeAndPositionHeader:
            return [.en: "Size & Position", .tr: "Boyut ve Konum", .de: "Größe & Position", .fr: "Taille et position", .es: "Tamaño y posición", .ja: "サイズと位置", .zh: "大小与位置"]
        case .sizeTitle:
            return [.en: "Scale", .tr: "Boyut", .de: "Größe", .fr: "Taille", .es: "Tamaño", .ja: "サイズ", .zh: "缩放"]
        case .verticalPositionTitle:
            return [.en: "Vertical Position", .tr: "Dikey Konum", .de: "Vertikale Position", .fr: "Position verticale", .es: "Posición vertical", .ja: "垂直位置", .zh: "垂直位置"]
        case .glassHeader:
            return [.en: "Glass", .tr: "Cam", .de: "Glas", .fr: "Verre", .es: "Cristal", .ja: "ガラス", .zh: "玻璃质感"]
        case .glassStyleTitle:
            return [.en: "Glass Style", .tr: "Cam Stili", .de: "Glasstil", .fr: "Style de verre", .es: "Estilo de cristal", .ja: "ガラススタイル", .zh: "玻璃样式"]
        case .tintIntensityTitle:
            return [.en: "Tint Intensity", .tr: "Renk Yoğunluğu", .de: "Farbintensität", .fr: "Intensité de teinte", .es: "Intensidad de tinte", .ja: "色合い", .zh: "着色强度"]
        case .coverGlowTitle:
            return [.en: "Artwork Glow", .tr: "Kapak Işıltısı", .de: "Cover-Leuchten", .fr: "Lueur de pochette", .es: "Brillo de carátula", .ja: "アートワークグロー", .zh: "封面辉光"]
        case .coverGlowSubtitle:
            return [.en: "Album-colored glow behind the glass", .tr: "Camın arkasında albüm renginde ışık", .de: "Albumfarbiges Leuchten hinter dem Glas", .fr: "Lueur aux couleurs de l’album", .es: "Luz del color del álbum detrás del cristal", .ja: "ガラス背面にアルバム色の光を表示", .zh: "玻璃背面呈现专辑主题色微光"]
        case .unlockHeader:
            return [.en: "Unlock", .tr: "Kilit Açma", .de: "Entsperren", .fr: "Déverrouillage", .es: "Desbloqueo", .ja: "ロック解除", .zh: "解锁"]
        case .unlockAnimTitle:
            return [.en: "Unlock Animation", .tr: "Kilit Açma Animasyonu", .de: "Entsperranimation", .fr: "Animation de déverrouillage", .es: "Animación de desbloqueo", .ja: "ロック解除アニメーション", .zh: "解锁动画"]
        case .unlockAnimSubtitle:
            return [.en: "Plays unlock animation in the island when Mac wakes", .tr: "Mac açılınca adada kilit açılır", .de: "Zeigt beim Entsperren eine Animation in der Island", .fr: "Joue l’animation au déverrouillage du Mac", .es: "Muestra animación al desbloquear el Mac", .ja: "Mac解除時にアイランドでロック解除アニメーション", .zh: "解锁 Mac 时在灵动岛播放解锁动画"]
        case .lockPreviewFooter:
            return [.en: "Preview shows the widget on your desktop for 8 seconds.", .tr: "Önizleme widget'ı 8 saniyeliğine masaüstünde gösterir; büyütmeyi orada deneyebilirsin.", .de: "Die Vorschau zeigt das Widget 8 Sekunden auf dem Schreibtisch.", .fr: "L’aperçu affiche le widget pendant 8 secondes sur le bureau.", .es: "La vista previa muestra el widget durante 8 segundos.", .ja: "プレビューはデスクトップに8秒間ウィジェットを表示します。", .zh: "预览会在桌面显示小组件 8 秒。"]
        case .previewWidgetTitle:
            return [.en: "Preview Widget", .tr: "Widget'ı Önizle", .de: "Widget-Vorschau", .fr: "Aperçu du widget", .es: "Previsualizar widget", .ja: "ウィジェットをプレビュー", .zh: "预览小组件"]
        case .testUnlockTitle:
            return [.en: "Test Unlock Animation", .tr: "Kilit açmayı dene", .de: "Entsperren testen", .fr: "Tester le déverrouillage", .es: "Probar desbloqueo", .ja: "ロック解除をテスト", .zh: "测试解锁动画"]

        case .lyricsHeader:
            return [.en: "Lyrics", .tr: "Sözler", .de: "Liedtexte", .fr: "Paroles", .es: "Letras", .ja: "歌詞", .zh: "歌词"]
        case .lyricsFooter:
            return [.en: "Lyrics are fetched from LRCLIB (lrclib.net). Only track title, artist, album, and duration are sent.", .tr: "Sözler LRCLIB'den (lrclib.net, ücretsiz ve açık söz veritabanı) getirilir. Bunun için yalnızca şarkı adı, sanatçı, albüm ve süre gönderilir.", .de: "Liedtexte werden über LRCLIB (lrclib.net) geladen.", .fr: "Les paroles proviennent de LRCLIB (lrclib.net).", .es: "Las letras se obtienen de LRCLIB (lrclib.net).", .ja: "歌詞は LRCLIB (lrclib.net) から取得されます。", .zh: "歌词来自开源数据库 LRCLIB (lrclib.net)。"]
        case .fetchLyricsTitle:
            return [.en: "Fetch Lyrics", .tr: "Şarkı Sözlerini Getir", .de: "Liedtexte laden", .fr: "Récupérer les paroles", .es: "Obtener letras", .ja: "歌詞を取得", .zh: "获取歌词"]
        case .lyricsTimingTitle:
            return [.en: "Lyrics Timing", .tr: "Söz Zamanlaması", .de: "Liedtext-Timing", .fr: "Synchronisation", .es: "Sincronización", .ja: "歌詞タイミング", .zh: "歌词时间轴"]
        case .secondsEarly:
            return [.en: "%.2fs early", .tr: "%.2f sn erken", .de: "%.2f s früher", .fr: "%.2f s plus tôt", .es: "%.2f s antes", .ja: "%.2f秒早く", .zh: "提前 %.2f 秒"]
        case .secondsLate:
            return [.en: "%.2fs late", .tr: "%.2f sn geç", .de: "%.2f s später", .fr: "%.2f s plus tard", .es: "%.2f s después", .ja: "%.2f秒遅く", .zh: "延迟 %.2f 秒"]
        case .openFullscreenTitle:
            return [.en: "Open Fullscreen", .tr: "Tam Ekran Aç", .de: "Vollbild öffnen", .fr: "Ouvrir en plein écran", .es: "Abrir en pantalla completa", .ja: "フルスクリーンで開く", .zh: "全屏打开"]
        case .openFullscreenSubtitle:
            return [.en: "Esc to close · Space: play/pause", .tr: "Esc ile kapanır · Boşluk: oynat/durdur", .de: "Esc: Schließen · Leertaste: Wiedergabe/Pause", .fr: "Échap : fermer · Espace : lecture/pause", .es: "Esc: cerrar · Espacio: reproducir/pausar", .ja: "Escで閉じる · スペース：再生/一時停止", .zh: "Esc 关闭 · 空格：播放/暂停"]
        case .showLargeLyricsTitle:
            return [.en: "Open Lyrics Window", .tr: "Sözleri Büyük Göster", .de: "Liedtext-Fenster öffnen", .fr: "Ouvrir la fenêtre des paroles", .es: "Abrir ventana de letras", .ja: "歌詞ウィンドウを開く", .zh: "打开大屏歌词"]
        case .resetSyncTitle:
            return [.en: "Reset All Track Sync Offsets", .tr: "Tüm Şarkıların Senkronunu Sıfırla", .de: "Alle Song-Offsets zurücksetzen", .fr: "Réinitialiser la synchro", .es: "Restablecer sincronización", .ja: "すべての同期オフセットをリセット", .zh: "重置所有歌曲同步偏移"]
        case .resetSyncSubtitle:
            return [.en: "Clears per-track offsets and resets timing to 0.25s", .tr: "Şarkıya özel ayarlar silinir, zamanlama 0,25 sn'ye döner", .de: "Löscht songspezifische Offsets und setzt auf 0,25 s zurück", .fr: "Efface les réglages par titre et remet à 0,25 s", .es: "Borra ajustes por canción y vuelve a 0,25 s", .ja: "曲ごとの調整を削除し 0.25秒 に戻します", .zh: "清除单曲偏移并将时间轴重置为 0.25 秒"]

        case .calendarHeader:
            return [.en: "Calendar", .tr: "Takvim", .de: "Kalender", .fr: "Calendrier", .es: "Calendario", .ja: "カレンダー", .zh: "日历"]
        case .calendarAccessTitle:
            return [.en: "Calendar Access", .tr: "Takvim Erişimi", .de: "Kalenderzugriff", .fr: "Accès au calendrier", .es: "Acceso al calendario", .ja: "カレンダーへのアクセス", .zh: "日历权限"]
        case .nextEventTitle:
            return [.en: "Next Event", .tr: "Sıradaki Etkinlik", .de: "Nächstes Ereignis", .fr: "Prochain événement", .es: "Próximo evento", .ja: "次の予定", .zh: "下一个日程"]
        case .nextEventSubtitle:
            return [.en: "Show on lock screen", .tr: "Kilit ekranında göster", .de: "Auf dem Sperrbildschirm zeigen", .fr: "Afficher sur l’écran verrouillé", .es: "Mostrar en pantalla de bloqueo", .ja: "ロック画面に表示", .zh: "在锁屏界面显示"]
        case .remind5MinTitle:
            return [.en: "Remind 5 Minutes Before", .tr: "5 Dakika Önce Hatırlat", .de: "5 Minuten vorher erinnern", .fr: "Rappeler 5 min avant", .es: "Recordar 5 min antes", .ja: "5分前に通知", .zh: "提前 5 分钟提醒"]
        case .weatherHeader:
            return [.en: "Weather", .tr: "Hava Durumu", .de: "Wetter", .fr: "Météo", .es: "Clima", .ja: "天気", .zh: "天气"]
        case .weatherFooter:
            return [.en: "Weather data from Open-Meteo; only approximate coordinates (2 decimal places) are sent.", .tr: "Hava durumu Open-Meteo'dan alınır; yalnızca yaklaşık konum (2 ondalık basamak) gönderilir.", .de: "Wetterdaten von Open-Meteo; nur ungefähre Koordinaten werden gesendet.", .fr: "Données météo Open-Meteo ; seules des coordonnées approximatives sont envoyées.", .es: "Datos del clima de Open-Meteo; solo se envían coordenadas aproximadas.", .ja: "天気は Open-Meteo から取得（おおよその位置情報のみ送信）。", .zh: "天气数据来自 Open-Meteo，仅发送近似位置。"]
        case .locationAccessTitle:
            return [.en: "Location Access", .tr: "Konum Erişimi", .de: "Standortzugriff", .fr: "Accès à la position", .es: "Acceso a la ubicación", .ja: "位置情報へのアクセス", .zh: "位置权限"]
        case .showWeatherTitle:
            return [.en: "Show Weather", .tr: "Hava Durumunu Göster", .de: "Wetter anzeigen", .fr: "Afficher la météo", .es: "Mostrar clima", .ja: "天気を表示", .zh: "显示天气"]
        case .showWeatherSubtitle:
            return [.en: "In expanded island and lock screen", .tr: "Genişlemiş adada ve kilit ekranında", .de: "In erweiterter Island und Sperrbildschirm", .fr: "Dans l’îlot étendu et l’écran verrouillé", .es: "En isla expandida y pantalla de bloqueo", .ja: "展開アイランドとロック画面に表示", .zh: "在展开灵动岛和锁屏中显示"]

        case .playerHeader:
            return [.en: "Player", .tr: "Oynatıcı", .de: "Player", .fr: "Lecteur", .es: "Reproductor", .ja: "プレーヤー", .zh: "播放器"]
        case .sourceTitle:
            return [.en: "Source", .tr: "Kaynak", .de: "Quelle", .fr: "Source", .es: "Fuente", .ja: "ソース", .zh: "音源"]
        case .useAlbumColorsTitle:
            return [.en: "Use Album Colors", .tr: "Albüm Renklerini Kullan", .de: "Albumfarben verwenden", .fr: "Couleurs de l’album", .es: "Usar colores del álbum", .ja: "アルバムカラーを使用", .zh: "使用专辑配色"]
        case .useAlbumColorsSubtitle:
            return [.en: "Equalizer adapts to cover art colors", .tr: "Ekolayzer kapak rengini alır", .de: "Equalizer passt sich dem Cover an", .fr: "L’égaliseur adopte les couleurs de la pochette", .es: "El ecualizador toma los colores de la carátula", .ja: "イコライザーがカバー色に連動します", .zh: "均衡器跟随封面颜色变化"]
        case .musicAutomationFooter:
            return [.en: "macOS asks for Automation permission once to control Spotify and Apple Music.", .tr: "Spotify ve Müzik'i kontrol etmek için macOS bir kez izin ister.", .de: "macOS fragt einmalig nach der Automatisierungsberechtigung.", .fr: "macOS demande l’autorisation d’automatisation une seule fois.", .es: "macOS solicita permiso de automatización una vez.", .ja: "SpotifyとMusicの制御に初回のみオートメーション許可が必要です。", .zh: "控制 Spotify 和音乐时 macOS 会请求一次自动化权限。"]
        case .automationPermissionsTitle:
            return [.en: "Automation Permissions", .tr: "Otomasyon İzinleri", .de: "Automatisierungsrechte", .fr: "Autorisations d’automatisation", .es: "Permisos de automatización", .ja: "オートメーション権限", .zh: "自动化权限"]

        case .interactionHeader:
            return [.en: "Interaction", .tr: "Etkileşim", .de: "Interaktion", .fr: "Interaction", .es: "Interacción", .ja: "操作", .zh: "交互"]
        case .hoverToExpandTitle:
            return [.en: "Hover to Expand", .tr: "Üzerine Gelince Genişlet", .de: "Bei Hover erweitern", .fr: "Étendre au survol", .es: "Expandir al pasar el cursor", .ja: "ホバーで展開", .zh: "悬停展开"]
        case .hoverToExpandSubtitle:
            return [.en: "Click to expand when disabled", .tr: "Kapalıyken tıklayarak açılır", .de: "Deaktiviert: per Klick öffnen", .fr: "Clic pour ouvrir si désactivé", .es: "Haz clic para abrir si está desactivado", .ja: "オフ時はクリックで開きます", .zh: "关闭时需点击展开"]
        case .visibilityHeader:
            return [.en: "Visibility", .tr: "Görünürlük", .de: "Sichtbarkeit", .fr: "Visibilité", .es: "Visibilidad", .ja: "表示設定", .zh: "可见性"]
        case .hideInFullscreenTitle:
            return [.en: "Hide in Fullscreen", .tr: "Tam Ekranda Gizle", .de: "Im Vollbild ausblenden", .fr: "Masquer en plein écran", .es: "Ocultar en pantalla completa", .ja: "フルスクリーン時に隠す", .zh: "全屏时隐藏"]
        case .hideInFullscreenSubtitle:
            return [.en: "During videos, games, and fullscreen apps", .tr: "Video, oyun ve tam ekran uygulamalarda", .de: "Bei Videos, Spielen und Vollbild-Apps", .fr: "Vidéos, jeux et apps en plein écran", .es: "En vídeos, juegos y apps a pantalla completa", .ja: "動画、ゲーム、フルスクリーンアプリ中", .zh: "观看视频、游戏或全屏应用时"]
        case .hideWhenIdleTitle:
            return [.en: "Hide When Idle", .tr: "Boştayken Gizle", .de: "Bei Inaktivität ausblenden", .fr: "Masquer au repos", .es: "Ocultar en reposo", .ja: "待機時に隠す", .zh: "空闲时隐藏"]
        case .hideWhenIdleSubtitle:
            return [.en: "On non-notch displays only", .tr: "Yalnızca çentiksiz ekranlarda", .de: "Nur auf Displays ohne Notch", .fr: "Uniquement sans encoche", .es: "Solo en pantallas sin notch", .ja: "ノッチなしディスプレイのみ", .zh: "仅限无刘海屏幕"]
        case .displayTitle:
            return [.en: "Display", .tr: "Ekran", .de: "Bildschirm", .fr: "Écran", .es: "Pantalla", .ja: "ディスプレイ", .zh: "显示器"]
        case .launchAtLoginTitle:
            return [.en: "Launch at Login", .tr: "Girişte Başlat", .de: "Beim Anmelden starten", .fr: "Lancer à l’ouverture", .es: "Iniciar al arrancar", .ja: "ログイン時に起動", .zh: "登录时启动"]
        case .openOnboardingTitle:
            return [.en: "Open Setup Wizard", .tr: "Kurulum Sihirbazını Aç", .de: "Einrichtungsassistent öffnen", .fr: "Ouvrir l’assistant", .es: "Abrir asistente", .ja: "セットアップを開く", .zh: "打开设置向导"]
        case .updatesHeader:
            return [.en: "Version & Updates", .tr: "Sürüm ve Güncellemeler", .de: "Version & Updates", .fr: "Version et mises à jour", .es: "Versión y actualizaciones", .ja: "バージョンとアップデート", .zh: "版本与更新"]
        case .updatesFooter:
            return [.en: "Updates are downloaded from GitHub and installed while preserving your signature.", .tr: "Güncellemeler GitHub üzerinden otomatik indirilir ve imza korunarak kurulur.", .de: "Updates werden von GitHub geladen und signiert installiert.", .fr: "Mises à jour téléchargées depuis GitHub.", .es: "Las actualizaciones se descargan desde GitHub.", .ja: "アップデートはGitHubからダウンロードしてインストールされます。", .zh: "更新将从 GitHub 下载并保留签名安装。"]
        case .currentVersionTitle:
            return [.en: "Current Version", .tr: "Mevcut Sürüm", .de: "Aktuelle Version", .fr: "Version actuelle", .es: "Versión actual", .ja: "現在のバージョン", .zh: "当前版本"]
        case .versionBuildFormat:
            return [.en: "v%@ (Build %@)", .tr: "v%@ (Derleme %@)", .de: "v%@ (Build %@)", .fr: "v%@ (Build %@)", .es: "v%@ (Compilación %@)", .ja: "v%@ (ビルド %@)", .zh: "v%@ (构建 %@)"]
        case .autoCheckUpdatesTitle:
            return [.en: "Check for Updates Automatically", .tr: "Güncellemeleri Otomatik Denetle", .de: "Automatisch nach Updates suchen", .fr: "Vérifier automatiquement", .es: "Buscar actualizaciones automáticamente", .ja: "自動でアップデートを確認", .zh: "自动检查更新"]
        case .autoInstallUpdatesTitle:
            return [.en: "Auto-Download & Install", .tr: "Otomatik İndir ve Kur", .de: "Automatisch laden & installieren", .fr: "Télécharger et installer auto", .es: "Descargar e instalar automáticamente", .ja: "自動ダウンロードとインストール", .zh: "自动下载并安装"]
        case .autoInstallUpdatesSubtitle:
            return [.en: "Updates in the background when a new version is found", .tr: "Yeni sürüm bulunduğunda arka planda günceller", .de: "Aktualisiert im Hintergrund bei neuer Version", .fr: "Met à jour en arrière-plan", .es: "Actualiza en segundo plano", .ja: "新バージョンが見つかったらバックグラウンドで更新", .zh: "发现新版本时在后台自动更新"]
        case .checkingGitHub:
            return [.en: "Checking GitHub…", .tr: "GitHub kontrol ediliyor…", .de: "GitHub wird geprüft…", .fr: "Vérification sur GitHub…", .es: "Comprobando GitHub…", .ja: "GitHubを確認中…", .zh: "正在检查 GitHub…"]
        case .downloadingPercent:
            return [.en: "Downloading… %d%%", .tr: "İndiriliyor… %%%d", .de: "Wird geladen… %d %%", .fr: "Téléchargement… %d %%", .es: "Descargando… %d%%", .ja: "ダウンロード中… %d%%", .zh: "正在下载… %d%%"]
        case .installingRestarting:
            return [.en: "Installing and restarting…", .tr: "Kuruluyor ve yeniden başlatılıyor…", .de: "Wird installiert und neu gestartet…", .fr: "Installation et redémarrage…", .es: "Instalando y reiniciando…", .ja: "インストールして再起動中…", .zh: "正在安装并重启…"]
        case .newVersionReady:
            return [.en: "New Version Ready: v%@", .tr: "Yeni Sürüm Hazır: v%@", .de: "Neue Version bereit: v%@", .fr: "Nouvelle version prête : v%@", .es: "Nueva versión lista: v%@", .ja: "新バージョンの準備完了: v%@", .zh: "新版本已就绪: v%@"]
        case .clickToInstall:
            return [.en: "Click to install", .tr: "Kurmak için tıkla", .de: "Zum Installieren klicken", .fr: "Cliquer pour installer", .es: "Clic para instalar", .ja: "クリックしてインストール", .zh: "点击安装"]
        case .upToDateTitle:
            return [.en: "RuneIsland is Up to Date", .tr: "RuneIsland Güncel", .de: "RuneIsland ist aktuell", .fr: "RuneIsland est à jour", .es: "RuneIsland está actualizado", .ja: "RuneIsland は最新です", .zh: "RuneIsland 已是最新版本"]
        case .clickToRecheck:
            return [.en: "Click to check again", .tr: "Yeniden denetlemek için tıkla", .de: "Erneut prüfen", .fr: "Cliquer pour revérifier", .es: "Clic para comprobar de nuevo", .ja: "クリックして再確認", .zh: "点击重新检查"]
        case .updateErrorTitle:
            return [.en: "Update Error", .tr: "Güncelleme Hatası", .de: "Update-Fehler", .fr: "Erreur de mise à jour", .es: "Error de actualización", .ja: "アップデートエラー", .zh: "更新错误"]
        case .checkUpdatesTitle:
            return [.en: "Check for Updates", .tr: "Güncellemeleri Denetle", .de: "Nach Updates suchen", .fr: "Rechercher des mises à jour", .es: "Buscar actualizaciones", .ja: "アップデートを確認", .zh: "检查更新"]

        case .errInvalidURL:
            return [.en: "Invalid update URL.", .tr: "Geçersiz güncelleme adresi.", .de: "Ungültige Update-URL.", .fr: "URL de mise à jour invalide.", .es: "URL de actualización no válida.", .ja: "無効なアップデートURLです。", .zh: "无效的更新地址。"]
        case .errInvalidResponse:
            return [.en: "Could not read GitHub response.", .tr: "GitHub yanıtı okunamadı.", .de: "GitHub-Antwort unlesbar.", .fr: "Réponse GitHub illisible.", .es: "No se pudo leer la respuesta de GitHub.", .ja: "GitHubの応答を読み取れませんでした。", .zh: "无法读取 GitHub 响应。"]
        case .errHttpStatus:
            return [.en: "GitHub error (HTTP %d).", .tr: "GitHub hatası (HTTP %d).", .de: "GitHub-Fehler (HTTP %d).", .fr: "Erreur GitHub (HTTP %d).", .es: "Error de GitHub (HTTP %d).", .ja: "GitHubエラー (HTTP %d)。", .zh: "GitHub 错误 (HTTP %d)。"]
        case .errMissingAsset:
            return [.en: "No DMG asset found in release.", .tr: "Sürümde DMG dosyası bulunamadı.", .de: "Keine DMG-Datei im Release gefunden.", .fr: "Aucun fichier DMG trouvé.", .es: "No se encontró DMG en la versión.", .ja: "リリースにDMGが見つかりません。", .zh: "发布中未找到 DMG 文件。"]
        case .errChecksumMismatch:
            return [.en: "SHA-256 verification failed.", .tr: "İndirilen dosyanın SHA-256 doğrulaması başarısız.", .de: "SHA-256-Prüfung fehlgeschlagen.", .fr: "Échec de vérification SHA-256.", .es: "Falló la verificación SHA-256.", .ja: "SHA-256検証に失敗しました。", .zh: "SHA-256 校验失败。"]
        case .errAppNotFound:
            return [.en: "RuneIsland.app not found inside DMG.", .tr: "DMG içinde RuneIsland.app bulunamadı.", .de: "RuneIsland.app nicht im DMG gefunden.", .fr: "RuneIsland.app introuvable dans le DMG.", .es: "No se encontró RuneIsland.app en el DMG.", .ja: "DMG内にRuneIsland.appが見つかりません。", .zh: "DMG 中未找到 RuneIsland.app。"]
        case .errProcessFailed:
            return [.en: "Install error: %@", .tr: "Kurulum hatası: %@", .de: "Installationsfehler: %@", .fr: "Erreur d’installation : %@", .es: "Error de instalación: %@", .ja: "インストールエラー: %@", .zh: "安装错误：%@"]

        case .onboardingWindowTitle:
            return [.en: "RuneIsland Setup", .tr: "RuneIsland Kurulumu", .de: "RuneIsland-Einrichtung", .fr: "Configuration RuneIsland", .es: "Configuración de RuneIsland", .ja: "RuneIsland セットアップ", .zh: "RuneIsland 设置向导"]
        case .onboardWelcomeTitle:
            return [.en: "Welcome to RuneIsland", .tr: "RuneIsland'a Hoş Geldin", .de: "Willkommen bei RuneIsland", .fr: "Bienvenue sur RuneIsland", .es: "Bienvenido a RuneIsland", .ja: "RuneIsland へようこそ", .zh: "欢迎使用 RuneIsland"]
        case .onboardWelcomeSub:
            return [.en: "Turn your MacBook notch and top screen edge into a living, smart island.", .tr: "MacBook çentiğini ve ekranının üstünü canlı, akıllı bir adaya dönüştür.", .de: "Verwandle deine MacBook-Notch in eine lebendige, smarte Island.", .fr: "Transformez votre encoche MacBook en un îlot intelligent.", .es: "Convierte el notch de tu MacBook en una isla inteligente.", .ja: "MacBookのノッチをスマートなライブアイランドに変身させます。", .zh: "将 MacBook 刘海和屏幕顶部变成智能灵动岛。"]
        case .onboardSetupTitle:
            return [.en: "Appearance & Behavior", .tr: "Görünüm ve Davranış", .de: "Aussehen & Verhalten", .fr: "Apparence et comportement", .es: "Apariencia y comportamiento", .ja: "外観と動作", .zh: "外观与行为"]
        case .onboardSetupSub:
            return [.en: "Choose your island style and customize core behavior.", .tr: "Adanın stilini seç ve temel davranışları kendine göre ayarla.", .de: "Wähle deinen Island-Stil und passe Grundfunktionen an.", .fr: "Choisissez le style de l’îlot et les réglages de base.", .es: "Elige el estilo de tu isla y ajusta el comportamiento.", .ja: "アイランドのスタイルと基本動作を設定します。", .zh: "选择灵动岛样式并自定义核心行为。"]
        case .onboardPermTitle:
            return [.en: "Permissions & Automation", .tr: "İzinler ve Otomasyon", .de: "Berechtigungen & Automation", .fr: "Autorisations et automatisation", .es: "Permisos y automatización", .ja: "権限とオートメーション", .zh: "权限与自动化"]
        case .onboardPermSub:
            return [.en: "Grant the permissions needed for all features to work smoothly.", .tr: "Özelliklerin sorunsuz çalışması için gerekli izinleri buradan verebilirsin.", .de: "Erteile hier die Berechtigungen für alle Funktionen.", .fr: "Accordez les autorisations nécessaires au bon fonctionnement.", .es: "Concede los permisos necesarios para todas las funciones.", .ja: "各機能がスムーズに動作するために必要な権限を許可します。", .zh: "授予所需权限以确保所有功能顺畅运行。"]
        case .whatItOffersHeader:
            return [.en: "What It Offers", .tr: "Neler Sunar?", .de: "Funktionen", .fr: "Fonctionnalités", .es: "Qué ofrece", .ja: "主な機能", .zh: "核心功能"]
        case .featMusicTitle:
            return [.en: "Music & Live Lyrics", .tr: "Müzik ve Canlı Sözler", .de: "Musik & Live-Liedtexte", .fr: "Musique et paroles", .es: "Música y letras en vivo", .ja: "音楽とライブ歌詞", .zh: "音乐与实时歌词"]
        case .featMusicSub:
            return [.en: "Spotify & Apple Music controls, audio spectrum, and synced lyrics", .tr: "Spotify ve Apple Müzik kontrolü, ses spektrumu ve senkronize şarkı sözleri", .de: "Spotify & Apple Music, Audiospektrum und synchronisierte Liedtexte", .fr: "Contrôle Spotify/Apple Music, spectre audio et paroles synchronisées", .es: "Control de Spotify/Apple Music, espectro y letras sincronizadas", .ja: "Spotify・Apple Music操作、オーディオ波形、同期歌詞", .zh: "Spotify 与 Apple Music 控制、音频频谱及同步歌词"]
        case .featBannersTitle:
            return [.en: "Smart System Banners", .tr: "Akıllı Sistem Afişleri", .de: "Smarte System-Banner", .fr: "Bannières intelligentes", .es: "Banners inteligentes", .ja: "スマートシステムバナー", .zh: "智能系统横幅"]
        case .featBannersSub:
            return [.en: "Volume, brightness, AirPods, charging, notifications, and upcoming meetings", .tr: "Ses, parlaklık, AirPods, şarj, bildirim ve yaklaşan toplantı uyarıları", .de: "Lautstärke, Helligkeit, AirPods, Laden, Mitteilungen & Termine", .fr: "Volume, luminosité, AirPods, charge, notifications et réunions", .es: "Volumen, brillo, AirPods, carga, notificaciones y reuniones", .ja: "音量、明るさ、AirPods、充電、通知、予定リマインダー", .zh: "音量、亮度、AirPods、充电、通知和会议提醒"]
        case .featExpandedTitle:
            return [.en: "Expanded Island", .tr: "Genişleyen Ada", .de: "Erweiterte Island", .fr: "Îlot étendu", .es: "Isla expandida", .ja: "展開アイランド", .zh: "展开灵动岛"]
        case .featExpandedSub:
            return [.en: "Today widgets, file shelf, clipboard history, stopwatch, and quick shortcuts", .tr: "Bugün paneli, dosya rafı, pano geçmişi, kronometre ve hızlı kısayollar", .de: "Heute-Widgets, Dateiablage, Zwischenablage, Stoppuhr & Kurzbefehle", .fr: "Widgets, étagère, presse-papiers, chronomètre et raccourcis", .es: "Panel Hoy, estante, portapapeles, cronómetro y atajos", .ja: "今日パネル、ファイルシェルフ、クリップボード、タイマー、ショートカット", .zh: "今日面板、文件架、剪贴板历史、秒表和快捷指令"]
        case .featLockTitle:
            return [.en: "Lock Screen Widget", .tr: "Kilit Ekranı Aracı", .de: "Sperrbildschirm-Widget", .fr: "Widget écran verrouillé", .es: "Widget de bloqueo", .ja: "ロック画面ウィジェット", .zh: "锁屏小组件"]
        case .featLockSub:
            return [.en: "Live media, weather, and calendar on your lock screen", .tr: "Kilit ekranında canlı medya, hava durumu ve takvim görünümü", .de: "Live-Medien, Wetter und Kalender auf dem Sperrbildschirm", .fr: "Média, météo et calendrier sur l’écran verrouillé", .es: "Multimedia, clima y calendario en pantalla de bloqueo", .ja: "ロック画面でライブメディア、天気、カレンダーを表示", .zh: "在锁屏界面显示实时媒体、天气与日历"]
        case .islandStyleHeader:
            return [.en: "Island Style", .tr: "Ada Stili", .de: "Island-Stil", .fr: "Style d’îlot", .es: "Estilo de isla", .ja: "アイランドスタイル", .zh: "灵动岛样式"]
        case .basicSettingsHeader:
            return [.en: "Basic Settings", .tr: "Temel Ayarlar", .de: "Grundeinstellungen", .fr: "Réglages de base", .es: "Ajustes básicos", .ja: "基本設定", .zh: "基本设置"]
        case .basicSettingsFooter:
            return [.en: "You can change all settings anytime via ⚙︎ or right-click.", .tr: "Ayarlara daha sonra adadaki ⚙︎ düğmesinden veya adaya sağ tıklayarak ulaşabilirsin.", .de: "Alle Einstellungen lassen sich jederzeit über ⚙︎ anpassen.", .fr: "Modifiez tous les réglages à tout moment via ⚙︎.", .es: "Puedes cambiar estos ajustes luego desde ⚙︎.", .ja: "後から ⚙︎ ボタンまたは右クリックでいつでも設定を変更できます。", .zh: "稍后可随时通过 ⚙︎ 按钮或右键点击修改设置。"]
        case .launchAtLoginSub:
            return [.en: "Starts automatically when you log in", .tr: "Mac açıldığında otomatik başlar", .de: "Startet automatisch beim Anmelden", .fr: "Démarre automatiquement à l’ouverture", .es: "Se inicia automáticamente al encender el Mac", .ja: "ログイン時に自動起動します", .zh: "登录 Mac 时自动启动"]
        case .essentialPermsHeader:
            return [.en: "Essential Permissions", .tr: "Temel İzinler", .de: "Wichtige Berechtigungen", .fr: "Autorisations essentielles", .es: "Permisos esenciales", .ja: "必須の権限", .zh: "必要权限"]
        case .essentialPermsFooter:
            return [.en: "Automation is used for Spotify & Apple Music control; Accessibility is used to show notifications.", .tr: "Otomasyon izni Spotify ve Apple Müzik kontrolü için, Erişilebilirlik izni ise bildirimleri adada göstermek için kullanılır.", .de: "Automation steuert Spotify/Musik; Bedienungshilfen zeigen Mitteilungen.", .fr: "L’automatisation contrôle Spotify/Musique ; l’accessibilité affiche les notifications.", .es: "Automatización controla Spotify/Música; Accesibilidad muestra notificaciones.", .ja: "オートメーションは音楽操作、アクセシビリティは通知表示に使用します。", .zh: "自动化权限用于控制音乐播放，辅助功能权限用于显示通知。"]
        case .automationTitle:
            return [.en: "Automation (Spotify & Music)", .tr: "Otomasyon (Spotify & Müzik)", .de: "Automation (Spotify & Musik)", .fr: "Automatisation (Spotify & Musique)", .es: "Automatización (Spotify y Música)", .ja: "オートメーション (Spotify・Music)", .zh: "自动化 (Spotify 与音乐)"]
        case .automationSub:
            return [.en: "System Settings › Privacy & Security › Automation", .tr: "Medya kontrolü için Sistem Ayarları › Otomasyon", .de: "Systemeinstellungen › Datenschutz › Automation", .fr: "Réglages Système › Automatisation", .es: "Ajustes del Sistema › Automatización", .ja: "システム設定 › オートメーション", .zh: "系统设置 › 隐私与安全性 › 自动化"]
        case .optionalPermsHeader:
            return [.en: "Optional Permissions", .tr: "İsteğe Bağlı İzinler", .de: "Optionale Berechtigungen", .fr: "Autorisations optionnelles", .es: "Permisos opcionales", .ja: "オプションの権限", .zh: "可选权限"]
        case .optionalPermsFooter:
            return [.en: "All permissions stay on your device; no data is ever sent externally.", .tr: "Tüm izinler yalnızca cihazında işlenir; hiçbir veri dışarı gönderilmez. Daha sonra Ayarlar'dan da açabilirsin.", .de: "Alle Daten werden nur lokal verarbeitet.", .fr: "Toutes les données restent sur votre appareil.", .es: "Todos los permisos se procesan localmente.", .ja: "すべてのデータはデバイス内のみで処理されます。", .zh: "所有权限仅在本地设备处理，绝不上传任何数据。"]
        case .fullDiskTitle:
            return [.en: "Full Disk Access", .tr: "Tam Disk Erişimi", .de: "Festplattenvollzugriff", .fr: "Accès complet au disque", .es: "Acceso total al disco", .ja: "フルディスクアクセス", .zh: "完全磁盘访问权限"]
        case .fullDiskSub:
            return [.en: "To detect Do Not Disturb status", .tr: "Rahatsız Etme durumunu algılamak için", .de: "Zur Erkennung von „Nicht stören“", .fr: "Pour détecter Ne pas déranger", .es: "Para detectar No molestar", .ja: "おやすみモードの検出用", .zh: "用于检测勿扰模式状态"]
        case .calendarSub:
            return [.en: "To show upcoming meetings", .tr: "Sıradaki toplantıları göstermek için", .de: "Für bevorstehende Termine", .fr: "Pour afficher les réunions à venir", .es: "Para mostrar próximas reuniones", .ja: "今後の予定を表示するため", .zh: "用于显示即将开始的日程"]
        case .locationSub:
            return [.en: "To show local weather", .tr: "Hava durumunu göstermek için", .de: "Für das lokale Wetter", .fr: "Pour afficher la météo locale", .es: "Para mostrar el clima local", .ja: "現在の天気を表示するため", .zh: "用于显示本地天气"]
        case .skip:
            return [.en: "Skip", .tr: "Atla", .de: "Überspringen", .fr: "Ignorer", .es: "Omitir", .ja: "スキップ", .zh: "跳过"]
        case .continueBtn:
            return [.en: "Continue", .tr: "Devam Et", .de: "Weiter", .fr: "Continuer", .es: "Continuar", .ja: "続ける", .zh: "继续"]
        case .finishSetup:
            return [.en: "Finish Setup", .tr: "Kurulumu Tamamla", .de: "Einrichtung abschließen", .fr: "Terminer", .es: "Finalizar", .ja: "セットアップを完了", .zh: "完成设置"]

        case .settingsEllipsis:
            return [.en: "Settings…", .tr: "Ayarlar…", .de: "Einstellungen…", .fr: "Réglages…", .es: "Ajustes…", .ja: "設定…", .zh: "设置…"]
        case .styleMenu:
            return [.en: "Style", .tr: "Stil", .de: "Stil", .fr: "Style", .es: "Estilo", .ja: "スタイル", .zh: "样式"]
        case .stopStopwatch:
            return [.en: "Stop Stopwatch", .tr: "Kronometreyi Durdur", .de: "Stoppuhr stoppen", .fr: "Arrêter le chronomètre", .es: "Detener cronómetro", .ja: "ストップウォッチを停止", .zh: "停止秒表"]
        case .startStopwatch:
            return [.en: "Start Stopwatch", .tr: "Kronometreyi Başlat", .de: "Stoppuhr starten", .fr: "Démarrer le chronomètre", .es: "Iniciar cronómetro", .ja: "ストップウォッチを開始", .zh: "启动秒表"]
        case .previewSongTitle:
            return [.en: "Midnight", .tr: "Gece Yarısı", .de: "Mitternacht", .fr: "Minuit", .es: "Medianoche", .ja: "ミッドナイト", .zh: "午夜"]
        case .previewArtistName:
            return [.en: "Aurora", .tr: "Deniz", .de: "Aurora", .fr: "Aurore", .es: "Aurora", .ja: "オーロラ", .zh: "极光"]
        case .previewDate:
            return [.en: "Fri, Nov 14", .tr: "Cuma 14 Kasım", .de: "Fr, 14. Nov", .fr: "Ven 14 nov", .es: "Vie, 14 nov", .ja: "11月14日 (金)", .zh: "11月14日 周五"]
        case .weatherLoading:
            return [.en: "Loading weather", .tr: "Hava durumu yükleniyor", .de: "Wetter wird geladen", .fr: "Chargement météo", .es: "Cargando clima", .ja: "天気を読み込み中", .zh: "正在加载天气"]
        case .weatherTitle:
            return [.en: "Weather", .tr: "Hava durumu", .de: "Wetter", .fr: "Météo", .es: "Clima", .ja: "天気", .zh: "天气"]
        case .grantLocation:
            return [.en: "Allow Location", .tr: "Konum izni ver", .de: "Standort erlauben", .fr: "Autoriser position", .es: "Permitir ubicación", .ja: "位置情報を許可", .zh: "允许位置权限"]
        case .calendarTitle:
            return [.en: "Calendar", .tr: "Takvim", .de: "Kalender", .fr: "Calendrier", .es: "Calendario", .ja: "カレンダー", .zh: "日历"]
        case .grantCalendar:
            return [.en: "Allow Calendar", .tr: "Takvim izni ver", .de: "Kalender erlauben", .fr: "Autoriser calendrier", .es: "Permitir calendario", .ja: "カレンダーを許可", .zh: "允许日历权限"]
        case .noUpcomingEvents:
            return [.en: "No upcoming events", .tr: "Yaklaşan etkinlik yok", .de: "Keine Termine", .fr: "Aucun événement", .es: "Sin eventos próximos", .ja: "予定はありません", .zh: "暂无日程"]
        case .calendarEmptySub:
            return [.en: "Your day looks clear", .tr: "Bugün takvimin boş görünüyor", .de: "Dein Tag sieht frei aus", .fr: "Votre journée est libre", .es: "Tu día está libre", .ja: "今日の予定は空いています", .zh: "今天暂无安排"]
        case .eventsTodayCount:
            return [.en: "%d today", .tr: "Bugün %d", .de: "Heute %d", .fr: "%d aujourd’hui", .es: "%d hoy", .ja: "今日 %d件", .zh: "今日 %d 项"]
        case .eventInMinutes:
            return [.en: "Starts in %d min", .tr: "%d dk içinde", .de: "In %d Min.", .fr: "Dans %d min", .es: "En %d min", .ja: "%d分後", .zh: "%d 分钟后开始"]
        case .clipboardEmptyTitle:
            return [.en: "Clipboard history is empty", .tr: "Pano geçmişi boş", .de: "Zwischenablage ist leer", .fr: "Presse-papiers vide", .es: "Portapapeles vacío", .ja: "クリップボード履歴は空です", .zh: "剪贴板历史为空"]
        case .clipboardEmptySub:
            return [.en: "Copied items are kept here for 30 days. Click to copy again.", .tr: "Kopyaladıkların burada 30 gün saklanır. Tıklayınca yeniden kopyalanır.", .de: "Kopierte Elemente werden 30 Tage gespeichert.", .fr: "Les éléments copiés sont gardés 30 jours.", .es: "Los elementos copiados se guardan 30 días.", .ja: "コピーした項目は30日間保持されます。", .zh: "复制的内容将保留 30 天，点击即可重新复制。"]
        case .clipboardTitle:
            return [.en: "Clipboard", .tr: "Pano", .de: "Zwischenablage", .fr: "Presse-papiers", .es: "Portapapeles", .ja: "クリップボード", .zh: "剪贴板"]
        case .pinnedFilter:
            return [.en: "Pinned", .tr: "Sabitlenen", .de: "Angeheftet", .fr: "Épinglés", .es: "Fijados", .ja: "ピン留め", .zh: "已固定"]
        case .notifEmptyTitle:
            return [.en: "No notifications yet", .tr: "Henüz bildirim yok", .de: "Noch keine Mitteilungen", .fr: "Aucune notification", .es: "Sin notificaciones", .ja: "通知はまだありません", .zh: "暂无通知"]
        case .notifEmptySub:
            return [.en: "Recent notifications appear here", .tr: "Gelen bildirimler burada listelenir", .de: "Letzte Mitteilungen erscheinen hier", .fr: "Les notifications récentes apparaissent ici", .es: "Las notificaciones recientes aparecen aquí", .ja: "最近の通知がここに表示されます", .zh: "最近的通知会显示在这里"]
        case .notifTitle:
            return [.en: "Notifications", .tr: "Bildirimler", .de: "Mitteilungen", .fr: "Notifications", .es: "Notificaciones", .ja: "通知", .zh: "通知"]
        case .shelfEmptyTitle:
            return [.en: "File shelf is empty", .tr: "Dosya rafı boş", .de: "Dateiablage ist leer", .fr: "Étagère vide", .es: "Estante vacío", .ja: "ファイルシェルフは空です", .zh: "文件暂存架为空"]
        case .shelfEmptySub:
            return [.en: "Drop files onto the island to keep them handy", .tr: "Dosyaları adanın üstüne sürükleyip bırakabilirsin", .de: "Ziehe Dateien auf die Island", .fr: "Glissez des fichiers sur l’îlot", .es: "Arrastra archivos a la isla", .ja: "ファイルをアイランドにドロップして一時保存", .zh: "将文件拖放到灵动岛即可暂存"]
        case .shelfTitle:
            return [.en: "Shelf", .tr: "Raf", .de: "Ablage", .fr: "Étagère", .es: "Estante", .ja: "シェルフ", .zh: "暂存架"]
        case .shelfDropHint:
            return [.en: "Drop to add", .tr: "Bırak ve ekle", .de: "Zum Hinzufügen ablegen", .fr: "Déposer pour ajouter", .es: "Soltar para añadir", .ja: "ドロップして追加", .zh: "松开以添加"]
        case .stopwatchTab:
            return [.en: "Stopwatch", .tr: "Kronometre", .de: "Stoppuhr", .fr: "Chronomètre", .es: "Cronómetro", .ja: "ストップウォッチ", .zh: "秒表"]
        case .timerTab:
            return [.en: "Timer", .tr: "Zamanlayıcı", .de: "Timer", .fr: "Minuteur", .es: "Temporizador", .ja: "タイマー", .zh: "计时器"]
        case .start:
            return [.en: "Start", .tr: "Başlat", .de: "Start", .fr: "Démarrer", .es: "Iniciar", .ja: "開始", .zh: "开始"]
        case .pause:
            return [.en: "Pause", .tr: "Duraklat", .de: "Pause", .fr: "Pause", .es: "Pausar", .ja: "一時停止", .zh: "暂停"]
        case .resume:
            return [.en: "Resume", .tr: "Devam", .de: "Fortsetzen", .fr: "Reprendre", .es: "Reanudar", .ja: "再開", .zh: "继续"]
        case .lap:
            return [.en: "Lap", .tr: "Tur", .de: "Runde", .fr: "Tour", .es: "Vuelta", .ja: "ラップ", .zh: "计次"]
        case .lapsCount:
            return [.en: "%d laps", .tr: "%d tur", .de: "%d Runden", .fr: "%d tours", .es: "%d vueltas", .ja: "%d ラップ", .zh: "%d 圈"]
        case .resetBtn:
            return [.en: "Reset", .tr: "Sıfırla", .de: "Reset", .fr: "RAZ", .es: "Reiniciar", .ja: "リセット", .zh: "重置"]
        case .minutesShort:
            return [.en: "min", .tr: "dk", .de: "Min", .fr: "min", .es: "min", .ja: "分", .zh: "分钟"]
        case .searchLyrics:
            return [.en: "Searching lyrics…", .tr: "Sözler aranıyor…", .de: "Liedtexte suchen…", .fr: "Recherche des paroles…", .es: "Buscando letras…", .ja: "歌詞を検索中…", .zh: "正在搜索歌词…"]
        case .noLyricsFound:
            return [.en: "No lyrics found", .tr: "Söz bulunamadı", .de: "Keine Liedtexte gefunden", .fr: "Aucune parole trouvée", .es: "No se encontraron letras", .ja: "歌詞が見つかりません", .zh: "未找到歌词"]
        case .noTrackPlaying:
            return [.en: "Nothing playing", .tr: "Çalan şarkı yok", .de: "Keine Wiedergabe", .fr: "Aucune lecture", .es: "Nada en reproducción", .ja: "再生中なし", .zh: "未在播放"]
        case .openMusicToSeeLyrics:
            return [.en: "Play a song in Spotify or Apple Music", .tr: "Spotify veya Apple Müzik'ten bir şarkı aç", .de: "Spiele einen Song in Spotify oder Apple Music", .fr: "Lancez un titre sur Spotify ou Apple Music", .es: "Reproduce una canción en Spotify o Apple Music", .ja: "SpotifyまたはApple Musicで曲を再生", .zh: "在 Spotify 或 Apple Music 中播放歌曲"]
        case .shareLyrics:
            return [.en: "Share", .tr: "Paylaş", .de: "Teilen", .fr: "Partager", .es: "Compartir", .ja: "共有", .zh: "分享"]
        case .copyLine:
            return [.en: "Copy", .tr: "Kopyala", .de: "Kopieren", .fr: "Copier", .es: "Copiar", .ja: "コピー", .zh: "复制"]
        case .syncEarlier:
            return [.en: "Earlier", .tr: "Erken", .de: "Früher", .fr: "Plus tôt", .es: "Antes", .ja: "早く", .zh: "提前"]
        case .syncLater:
            return [.en: "Later", .tr: "Geç", .de: "Später", .fr: "Plus tard", .es: "Después", .ja: "遅く", .zh: "延后"]
        case .screenshotSaved:
            return [.en: "Screenshot", .tr: "Ekran Görüntüsü", .de: "Bildschirmfoto", .fr: "Capture d’écran", .es: "Captura de pantalla", .ja: "スクリーンショット", .zh: "截屏"]
        case .copyImage:
            return [.en: "Copy", .tr: "Kopyala", .de: "Kopieren", .fr: "Copier", .es: "Copiar", .ja: "コピー", .zh: "复制"]
        case .openFile:
            return [.en: "Open", .tr: "Aç", .de: "Öffnen", .fr: "Ouvrir", .es: "Abrir", .ja: "開く", .zh: "打开"]
        case .recordingActive:
            return [.en: "Recording", .tr: "Kayıt", .de: "Aufnahme", .fr: "Enregistrement", .es: "Grabando", .ja: "収録中", .zh: "录制中"]

        case .weatherClear:
            return [.en: "Clear", .tr: "Açık", .de: "Klar", .fr: "Dégagé", .es: "Despejado", .ja: "晴れ", .zh: "晴朗"]
        case .weatherPartlyCloudy:
            return [.en: "Partly Cloudy", .tr: "Parçalı bulutlu", .de: "Teilweise bewölkt", .fr: "Partiellement nuageux", .es: "Parcialmente nublado", .ja: "晴れ時々曇り", .zh: "多云"]
        case .weatherCloudy:
            return [.en: "Cloudy", .tr: "Bulutlu", .de: "Bewölkt", .fr: "Nuageux", .es: "Nublado", .ja: "曇り", .zh: "阴天"]
        case .weatherFog:
            return [.en: "Foggy", .tr: "Sisli", .de: "Neblig", .fr: "Brumeux", .es: "Niebla", .ja: "霧", .zh: "有雾"]
        case .weatherDrizzle:
            return [.en: "Drizzle", .tr: "Çiseleme", .de: "Nieselregen", .fr: "Bruine", .es: "Llovizna", .ja: "霧雨", .zh: "毛毛雨"]
        case .weatherRain:
            return [.en: "Rainy", .tr: "Yağmurlu", .de: "Regnerisch", .fr: "Pluvieux", .es: "Lluvioso", .ja: "雨", .zh: "有雨"]
        case .weatherSnow:
            return [.en: "Snowy", .tr: "Karlı", .de: "Schnee", .fr: "Neigeux", .es: "Nevado", .ja: "雪", .zh: "有雪"]
        case .weatherStorm:
            return [.en: "Thunderstorm", .tr: "Fırtına", .de: "Gewitter", .fr: "Orage", .es: "Tormenta", .ja: "雷雨", .zh: "雷暴"]
        }
    }
}
