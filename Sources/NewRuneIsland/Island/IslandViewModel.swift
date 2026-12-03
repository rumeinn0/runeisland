import AppKit
import SwiftUI
import Combine

enum HUDKind: Equatable { case volume, brightness }

enum IslandPresentation: Equatable {
    case idle, music, stopwatch, timer, recording, hud(HUDKind), charging, notification,
         unlock, locked, bluetooth, airpods, screenshot, dnd, event, upcoming, timerDone, expanded

    /// Bildirim gibi iki satırlık, büyük afiş şeklinde gösterilenler.
    var isBanner: Bool { self == .notification || self == .event || self == .timerDone || self == .airpods || self == .screenshot }
}

enum ClockMode: String, CaseIterable { case stopwatch, timer }

enum ExpandedTab: String, CaseIterable, Identifiable {
    case media, lyrics, today, shortcuts, clock, shelf, clipboard, notifications
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .media: return "music.note"
        case .lyrics: return "quote.bubble.fill"
        case .today: return "sun.horizon.fill"
        case .shortcuts: return "square.grid.2x2.fill"
        case .clock: return "timer"
        case .shelf: return "tray.full.fill"
        case .clipboard: return "doc.on.clipboard.fill"
        case .notifications: return "bell.fill"
        }
    }
    var title: String {
        switch self {
        case .media: return L10n.t(.tabMedia)
        case .lyrics: return L10n.t(.tabLyrics)
        case .today: return L10n.t(.tabToday)
        case .shortcuts: return L10n.t(.tabShortcuts)
        case .clock: return L10n.t(.tabClock)
        case .shelf: return L10n.t(.tabShelf)
        case .clipboard: return L10n.t(.tabClipboard)
        case .notifications: return L10n.t(.tabNotifications)
        }
    }
}

extension Animation {
    /// Ayarlar ekranında kullanılan sabit Apple tarzı yay.
    static let island = Animation.spring(response: 0.46, dampingFraction: 0.74, blendDuration: 0.1)
    static let islandSnappy = Animation.spring(response: 0.28, dampingFraction: 0.86)
}

struct ScreenGeometry: Equatable {
    var hasNotch: Bool
    var notchSize: CGSize

    static let flat = ScreenGeometry(hasNotch: false, notchSize: .zero)

    static func preferredScreen(_ choice: DisplayChoice) -> NSScreen? {
        let screens = NSScreen.screens
        let builtin = screens.first { s in
            guard let id = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { return false }
            return CGDisplayIsBuiltin(id) != 0
        }
        switch choice {
        case .main: return NSScreen.main ?? screens.first
        case .builtin: return builtin ?? NSScreen.main ?? screens.first
        case .automatic:
            return screens.first { $0.safeAreaInsets.top > 0 } ?? builtin ?? NSScreen.main ?? screens.first
        }
    }

    static func detect(_ screen: NSScreen?) -> ScreenGeometry {
        guard let s = screen, s.safeAreaInsets.top > 0,
              let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea else { return .flat }
        let width = s.frame.width - l.width - r.width
        return ScreenGeometry(hasNotch: true, notchSize: CGSize(width: max(width, 120), height: s.safeAreaInsets.top))
    }
}

/// Adanın tüm durumunu ve davranışını yöneten model.
final class IslandViewModel: ObservableObject {
    let settings: AppSettings
    let media: MediaController
    let volume: VolumeController
    let brightness: BrightnessController
    let battery: BatteryMonitor
    let notifications: NotificationWatcher
    let stopwatch: Stopwatch
    let system: SystemMonitor
    let lyrics = LyricsService()
    private(set) lazy var lineTracker = LyricsLineTracker(lyrics: lyrics, media: media)
    let timer = CountdownTimer()
    let shelf = ShelfModel()
    let clipboard = ClipboardWatcher()
    let shortcuts = ShortcutsModel()
    /// Ses / parlaklık göstergesi ekranın solunda ayrı bir çubukta (adada değil).
    let sideHUD = SideHUDModel()
    /// Son çekilen ekran görüntüsü / kaydı (adada önizleme).
    @Published private(set) var lastCapture: CapturedShot?
    private let screenshots = ScreenshotWatcher()
    let calendar = CalendarService()
    let weather = WeatherService()
    let bluetooth = BluetoothMonitor()
    let focus = FocusMonitor()

    @Published var geometry = ScreenGeometry.flat
    @Published private(set) var isExpanded = false
    @Published private(set) var transient: IslandPresentation?
    @Published private(set) var hudValue: Double = 0
    @Published private(set) var hudMuted = false
    @Published var currentNotification: IslandNotification?
    @Published var tab: ExpandedTab = .media
    /// Kilitliyken ada yalnızca kilit simgesini gösterir: açılmaz, bildirim ve özel içerik göstermez.
    @Published var isLocked = false {
        didSet {
            // Kilitliyken arka plan taramaları durur (kilit ekranı akıcı kalsın).
            notifications.paused = isLocked
            system.paused = isLocked
            guard isLocked, !oldValue else { return }
            hoverWork?.cancel()
            transientWork?.cancel()
            transient = nil
            isExpanded = false
        }
    }
    @Published var lockWidgetExpanded = false
    /// Artınca adadaki kilitlenme animasyonu baştan oynar (kilit ekranı görünür olduktan sonra).
    @Published var lockAnimationToken = 0
    /// Söz ekranı açıkken ada gizlenir (söz ekranı adadan doğar ve ona geri döner).
    @Published var lyricsOpen = false
    /// Kilit ekranı sözleri "uyku" modunda: ekran kararır, yalnızca söylenen satır parlar.
    @Published var lockLyricsDimmed = false
    let lockFlight = LockFlight()
    /// Kilit ekranı penceresinde tıklanabilir alan (SwiftUI koordinatı).
    var lockInteractiveRect: CGRect = .zero
    /// Yalnızca müzik kartının çerçevesi (büyük kapak açıkken tıklanabilir alan daha geniştir).
    var lockCardRect: CGRect = .zero
    /// Kilit ekranında kapak büyütüldü mü (iPhone'daki gibi kapağa dokununca).
    @Published var lockArtLarge = false
    @Published private(set) var bluetoothEvent: BluetoothEvent?
    @Published var reminderEvent: UpcomingEvent?
    @Published var clockMode: ClockMode = .stopwatch
    @Published var isDropTargeted = false

    @Published private(set) var isHovering = false
    /// Ayarlardaki "Dene" için örnek etkinlik.
    @Published var demoUpcoming: UpcomingEvent?
    var openSettings: (() -> Void)?
    var openOnboarding: (() -> Void)?
    var openLyrics: (() -> Void)?
    var previewLockScreen: (() -> Void)?
    /// Yalnızca anlık görüntü (snapshot) modunda kullanılır.
    var forcedPresentation: IslandPresentation?

    private var hoverWork: DispatchWorkItem?
    private var lastScroll = Date.distantPast
    private var transientWork: DispatchWorkItem?
    private var bag = Set<AnyCancellable>()

    init(settings: AppSettings, media: MediaController, volume: VolumeController,
         brightness: BrightnessController, battery: BatteryMonitor,
         notifications: NotificationWatcher, stopwatch: Stopwatch, system: SystemMonitor) {
        self.settings = settings
        self.media = media
        self.volume = volume
        self.brightness = brightness
        self.battery = battery
        self.notifications = notifications
        self.stopwatch = stopwatch
        self.system = system

        for publisher in [settings.objectWillChange, media.objectWillChange, battery.objectWillChange,
                          stopwatch.objectWillChange, system.objectWillChange, notifications.objectWillChange,
                          timer.objectWillChange, shelf.objectWillChange, calendar.objectWillChange,
                          weather.objectWillChange] {
            publisher.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &bag)
        }

        volume.onChange = { [weak self] v, muted in
            guard let self, self.settings.showVolumeHUD else { return }
            self.sideHUD.show(.volume, value: Double(v), muted: muted, duration: self.settings.hudDuration)
        }
        brightness.onChange = { [weak self] v in
            guard let self, self.settings.showBrightnessHUD else { return }
            self.sideHUD.show(.brightness, value: Double(v), muted: false, duration: self.settings.hudDuration)
        }
        AudioSpectrum.shared.delayProvider = { [weak media] in (media?.outputDelay ?? 0) + 0.04 }
        screenshots.onCapture = { [weak self] shot in
            guard let self, self.settings.showScreenshotActivity, !self.isLocked else { return }
            self.lastCapture = shot
            self.present(.screenshot, for: 6)
            self.haptic(.light)
        }
        sideHUD.onDrag = { [weak self] kind, v in
            guard let self else { return }
            let old = kind == .volume ? Double(self.volume.volume) : Double(self.brightness.brightness)
            switch kind {
            case .volume: self.volume.setVolume(Float(v))
            case .brightness: self.brightness.setBrightness(Float(v))
            }
            if (v <= 0.0001 || v >= 0.9999) && abs(old - v) > 0.0001 { self.haptic(.strong) }
            else if Int(old * 10) != Int(v * 10) { self.haptic(.light) }
        }
        battery.onPowerConnected = { [weak self] in
            guard let self, self.settings.showChargingActivity else { return }
            self.present(.charging, for: 3.4)
        }
        // Şarkı değişince sözleri getir.
        // Şarkı değişince eski sözler hemen kalkar; arama ise bilgiler oturunca yapılır
        // (Spotify geçişte kimliği, adı ve süreyi aynı anda güncellemeyebiliyor).
        let tracks = media.$track.removeDuplicates().receive(on: DispatchQueue.main).share()
        tracks.sink { [weak self] track in
            guard let self, let track, self.settings.showLyrics else { return }
            self.lyrics.prepare(title: track.title, artist: track.artist,
                                key: "\(self.media.source?.rawValue ?? ""):\(track.id)")
        }.store(in: &bag)
        tracks.debounce(for: .milliseconds(450), scheduler: DispatchQueue.main).sink { [weak self] _ in
            guard let self else { return }
            guard let track = self.media.track, self.settings.showLyrics else { self.lyrics.clear(); return }
            self.lyrics.load(title: track.title, artist: track.artist, album: track.album,
                             duration: track.duration, key: "\(self.media.source?.rawValue ?? ""):\(track.id)")
        }.store(in: &bag)

        // Kendi sözleri silinince aynı şarkının sözleri çevrimiçi kaynaktan yeniden getirilir.
        lyrics.pendingReload = { [weak self] key in
            guard let self, let t = self.media.track else { return }
            self.lyrics.load(title: t.title, artist: t.artist, album: t.album, duration: t.duration, key: key)
        }
        media.$artwork.sink { img in ArtworkBackdrop.warm(img) }.store(in: &bag)
        settings.$lyricsOffset.sink { [weak self] v in self?.media.lyricsOffset = v }.store(in: &bag)
        // Sözler görünürken (tam ekran ya da kilit ekranında açık) konum daha sık okunur.
        Publishers.CombineLatest($lyricsOpen, $lockWidgetExpanded)
            .map { $0 || $1 }
            .removeDuplicates()
            .sink { [weak self] on in self?.media.fastPolling = on }
            .store(in: &bag)
        settings.$clipboardHistory.sink { [weak self] on in self?.clipboard.isEnabled = on }.store(in: &bag)

        timer.onFinish = { [weak self] in
            guard let self else { return }
            self.haptic(.strong)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { self.haptic(.strong) }
            NSSound(named: "Glass")?.play()
            self.isExpanded = false
            self.present(.timerDone, for: 6)
        }
        bluetooth.onEvent = { [weak self] e in
            guard let self, self.settings.showBluetoothActivity, e.connected else { return }
            self.bluetoothEvent = e
            // Sol/sağ/kutu pilleri biliniyorsa iPhone'daki gibi ayrıntılı afiş.
            self.present(e.hasDetail ? .airpods : .bluetooth, for: e.hasDetail ? 4.2 : 3.2)
        }
        calendar.onReminder = { [weak self] e in
            guard let self, self.settings.showEventReminders else { return }
            self.reminderEvent = e
            self.haptic()
            self.present(.event, for: 8)
        }

        // Rahatsız Etme / Odak açılıp kapanınca kısa bir animasyon.
        focus.onChange = { [weak self] _ in
            guard let self, self.settings.showFocusActivity else { return }
            self.haptic(.light)
            self.present(.dnd, for: 2.2)
        }
        notifications.onNotification = { [weak self] n in
            // Rahatsız Etme açıkken bildirimler adada gösterilmez (geçmişe yine eklenir).
            guard let self, self.settings.showNotifications, !self.focus.isFocused else { return }
            self.currentNotification = n
            self.present(.notification, for: self.settings.notificationDuration)
            self.haptic()
        }
    }

    var animation: Animation { settings.islandAnimation }

    // MARK: - Durum

    var presentation: IslandPresentation {
        if let forcedPresentation { return forcedPresentation }
        if isLocked { return .locked }
        if isExpanded { return .expanded }
        if let transient { return transient }
        if settings.showRecordingActivity, system.isRecording { return .recording }
        if settings.showTimerActivity, timer.isRunning { return .timer }
        if settings.showEventReminders, calendar.soonEvent != nil { return .upcoming }
        if settings.showStopwatchActivity, stopwatch.isRunning { return .stopwatch }
        if settings.showMusicActivity, media.hasTrack, media.isPlaying { return .music }
        return .idle
    }

    var isHiddenWhenIdle: Bool {
        presentation == .idle && settings.hideWhenIdle && !geometry.hasNotch
    }

    var isHiddenForFullscreen: Bool {
        // Söz ekranı açıkken ada gizlenmez: tam ekran sözlerin üstünde de görünür kalır.
        forcedPresentation == nil && settings.hideInFullscreen && system.isFullscreen && !isLocked
    }

    // MARK: - Geometri

    var baseSize: CGSize {
        geometry.hasNotch
            ? geometry.notchSize
            : CGSize(width: settings.compactWidth, height: settings.compactHeight)
    }

    private var wing: CGFloat { CGFloat(settings.wingScale) }

    /// Çentikli ekranda kanat (çentiğin yanındaki görünür şerit) içeriğin sığacağı kadar geniş kalmalı.
    /// Kanat ölçeği küçükse (ör. 0,7) içerik çentiğin altına girip kesiliyordu; düz ekranda sorun olmadığından yalnız çentikte uygulanır.
    private func wingWidth(_ nominal: CGFloat, content: CGFloat) -> CGFloat {
        guard geometry.hasNotch else { return nominal }
        // 16: kenar boşluğu (kulak + iç boşluk), 6: çentikle içerik arası pay.
        return max(nominal, 16 + content + 6)
    }

    func size(for p: IslandPresentation) -> CGSize {
        let b = baseSize
        switch p {
        case .idle: return b
        case .music: return CGSize(width: b.width + 2 * wingWidth((b.height + 16) * wing, content: b.height - 10), height: b.height)
        // Kanatlar küçültülse bile yazıların sığacağı en küçük genişlik korunur (alt satıra kaymaz).
        case .stopwatch, .recording, .timer, .upcoming: return CGSize(width: b.width + 2 * max(84 * wing, 92), height: b.height)
        case .unlock, .locked: return CGSize(width: b.width + 2 * wingWidth(46 * wing, content: 18), height: b.height)
        case .bluetooth: return CGSize(width: b.width + 2 * max(104 * wing, 110), height: b.height)
        case .dnd: return CGSize(width: b.width + 2 * max(70 * wing, 78), height: b.height)
        case .hud: return CGSize(width: b.width + 2 * wingWidth(90 * wing, content: 42 * min(1.3, wing) + 31), height: b.height)
        case .charging: return CGSize(width: b.width + 2 * max(86 * wing, 96), height: b.height)
        case .notification:
            // iPhone bildirim kartı ölçüleri: 40 pt simge, başlık + iki satır metin.
            let h = geometry.hasNotch ? b.height + 64 : max(76, b.height + 46)
            return CGSize(width: max(b.width + 250, 430), height: h)
        case .event, .timerDone, .airpods, .screenshot:
            let h = geometry.hasNotch ? b.height + 50 : max(58, b.height + 26)
            return CGSize(width: max(b.width + 220, 400), height: h)
        case .expanded:
            return CGSize(width: max(b.width + 230, CGFloat(settings.expandedWidth)), height: b.height + 148)
        }
    }

    var hitSize: CGSize { size(for: presentation) }

    var topOffset: CGFloat {
        switch settings.style {
        case .notch: return 0
        case .island:
            let m = CGFloat(settings.topMargin)
            if presentation == .expanded || presentation.isBanner { return max(m, 4) }
            return geometry.hasNotch ? 0 : m
        }
    }

    func shape(for p: IslandPresentation) -> IslandShape {
        let s = size(for: p)
        let r = CGFloat(settings.cornerRadius)
        switch settings.style {
        case .notch:
            switch p {
            case .expanded: return IslandShape(flare: 14, topRadius: 0, bottomRadius: r)
            case .notification, .event, .timerDone, .airpods, .screenshot: return IslandShape(flare: 10, topRadius: 0, bottomRadius: min(r, 26))
            default: return IslandShape(flare: 6, topRadius: 0, bottomRadius: min(13, s.height / 2.4))
            }
        case .island:
            switch p {
            case .expanded: return IslandShape(flare: 0, topRadius: r, bottomRadius: r)
            case .notification: return IslandShape(flare: 0, topRadius: min(s.height / 2, 34), bottomRadius: min(s.height / 2, 34))
            case .event, .timerDone, .airpods, .screenshot: return IslandShape(flare: 0, topRadius: min(s.height / 2, r), bottomRadius: min(s.height / 2, r))
            default: return IslandShape(flare: 0, topRadius: s.height / 2, bottomRadius: s.height / 2)
            }
        }
    }

    /// İçeriğin kenarlardan ne kadar içeride duracağı.
    func contentInset(for p: IslandPresentation) -> CGFloat {
        let flare = shape(for: p).flare
        if p == .expanded { return flare + 22 }
        if p.isBanner { return flare + 16 }
        return flare + max(10, baseSize.height * 0.3)
    }

    // MARK: - Etkileşim

    func setHovering(_ hovering: Bool) {
        guard hovering != isHovering else { return }
        isHovering = hovering
        hoverWork?.cancel()
        hoverWork = nil

        // Ekran görüntüsü afişinin üzerindeyken açılma; afiş de kapanmasın (düğmelere basılabilsin).
        if transient == .screenshot {
            if hovering { transientWork?.cancel() } else { present(.screenshot, for: 2.5) }
            return
        }
        if hovering {
            guard settings.hoverToExpand, !isExpanded, !isLocked else { return }
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.isHovering,
                      Date().timeIntervalSince(self.lastScroll) > 0.5 else { return }
                self.expand()
            }
            hoverWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + settings.hoverDelay, execute: work)
        } else if isExpanded {
            let work = DispatchWorkItem { [weak self] in
                guard let self, !self.isHovering else { return }
                self.collapse()
            }
            hoverWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
        }
    }

    func handleTap() {
        guard !isLocked else { return }
        if isExpanded {
            if !settings.hoverToExpand { collapse() }
        } else {
            expand()
        }
    }

    func expand() {
        guard !isExpanded, !isLocked else { return }
        // Açılınca en anlamlı sekmeyi göster.
        if transient == .notification { tab = .notifications }
        else if presentation == .upcoming || transient == .event { tab = .today }
        else if timer.isActive && !media.isPlaying { tab = .clock; clockMode = .timer }
        else if stopwatch.isRunning && !media.isPlaying { tab = .clock; clockMode = .stopwatch }
        else if media.isPlaying && !visibleTabs.contains(tab) { tab = .media }
        if !visibleTabs.contains(tab) { tab = visibleTabs.first ?? .media }
        transientWork?.cancel()
        transient = nil
        isExpanded = true
        haptic()
    }

    /// Belirli bir sekmeyle aç (ör. dosya sürüklenince raf).
    func expand(to tab: ExpandedTab) {
        guard !isLocked else { return }
        self.tab = tab
        if !isExpanded {
            transientWork?.cancel()
            transient = nil
            isExpanded = true
            haptic()
        }
    }

    var visibleTabs: [ExpandedTab] {
        ExpandedTab.allCases.filter { t in
            if settings.hiddenTabs.contains(t.rawValue) { return false }
            if t == .lyrics && !settings.showLyrics { return false }
            if t == .clipboard && !settings.clipboardHistory { return false }
            return true
        }
    }

    /// Tema rengi (albüm teması seçiliyse kapak rengi).
    var accentColor: Color {
        settings.accentTheme.color ?? media.accent
    }

    func showUnlock() {
        guard settings.showUnlockAnimation else { return }
        present(.unlock, for: 1.9)
    }

    /// Kompakt geri sayımda gösterilen etkinlik.
    var upcomingEvent: UpcomingEvent? { demoUpcoming ?? calendar.soonEvent }

    func collapse() {
        guard isExpanded else { return }
        isExpanded = false
    }

    private func present(_ p: IslandPresentation, for duration: TimeInterval) {
        // Kilitliyken hiçbir geçici içerik (bildirim, ses, takvim…) gösterilmez; yalnızca kilit açma animasyonu.
        guard !isExpanded, !isLocked || p == .unlock else { return }
        transient = p
        transientWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.transient = nil }
        transientWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }

    func haptic(_ strength: HapticStrength? = nil) {
        guard settings.hapticFeedback else { return }
        Haptics.shared.play(strength ?? settings.hapticStrength)
    }

    // MARK: - Trackpad hareketleri

    /// İki parmakla kaydırma. dx: parmaklar sağa (+), dy: parmaklar yukarı (+).
    /// relativeX: imlecin ada içindeki yatay konumu (0…1).
    /// Olay işlendiyse true döner.
    func handleScroll(dx: CGFloat, dy: CGFloat, precise: Bool, relativeX: CGFloat) -> Bool {
        guard settings.trackpadGestures, dx != 0 || dy != 0 else { return false }
        let vertical = abs(dy) >= abs(dx)

        var kind: HUDKind
        if isExpanded && tab == .media && relativeX < 0.33 {
            kind = .volume                       // sol: ses kaydırıcısının üstü
        } else if isExpanded && tab == .media && relativeX > 0.67 {
            kind = .brightness                   // sağ: parlaklık kaydırıcısının üstü
        } else {
            kind = vertical != settings.swapGestureAxes ? .volume : .brightness
        }
        if kind == .brightness && !brightness.isAvailable { kind = .volume }

        let delta = vertical ? dy : dx
        let step = precise ? Double(delta) / 380 * settings.gestureSensitivity
                           : (delta > 0 ? 1.0 : -1.0) / 16
        guard step != 0 else { return true }

        // Kompakt adada kaydırırken genişlemeyi beklet.
        lastScroll = Date()
        if !isExpanded { hoverWork?.cancel(); hoverWork = nil }

        let old: Double
        switch kind {
        case .volume: old = volume.isMuted ? 0 : Double(volume.volume)
        case .brightness: old = Double(brightness.brightness)
        }
        let new = min(1, max(0, old + step))
        guard abs(new - old) > 0.0001 else { return true }

        switch kind {
        case .volume: volume.setVolume(Float(new))
        case .brightness: brightness.setBrightness(Float(new))
        }

        // Her %10'da hafif "tık", uçlarda belirgin titreşim.
        if new <= 0.0001 || new >= 0.9999 {
            haptic(.strong)
        } else if Int(old * 10) != Int(new * 10) {
            haptic(.light)
        }

        if !isExpanded {
            sideHUD.show(kind, value: new, muted: false, duration: settings.hudDuration)
        }
        return true
    }

    // MARK: - Ses / parlaklık tuşları (macOS göstergesi yerine)

    /// Tuşu kendimiz uygularız; true dönerse olay yutulur ve macOS'un göstergesi çıkmaz.
    func handleMediaKey(_ key: MediaKeyInterceptor.Key, fine: Bool) -> Bool {
        let step = fine ? 1.0 / 64 : 1.0 / 16
        func stepped(_ v: Double, _ dir: Double) -> Double {
            // macOS gibi adım ızgarasına otur: 0.53 → yukarı 0.5625, aşağı 0.5.
            let n = dir > 0 ? floor(v / step + 0.001) + 1 : ceil(v / step - 0.001) - 1
            return min(1, max(0, n * step))
        }
        switch key {
        case .volumeUp, .volumeDown, .mute:
            guard settings.showVolumeHUD, volume.canSetVolume else { return false }
            if key == .mute {
                volume.setMuted(!volume.isMuted)
            } else {
                let cur = volume.isMuted ? (key == .volumeUp ? Double(volume.volume) : 0) : Double(volume.volume)
                let new = stepped(cur, key == .volumeUp ? 1 : -1)
                if volume.isMuted && key == .volumeUp { volume.setMuted(false) }
                volume.setVolume(Float(new))
            }
            sideHUD.show(.volume, value: Double(volume.volume), muted: volume.isMuted || volume.volume <= 0.0001,
                         duration: settings.hudDuration)
        case .brightnessUp, .brightnessDown:
            guard settings.showBrightnessHUD, brightness.isAvailable else { return false }
            let new = stepped(Double(brightness.brightness), key == .brightnessUp ? 1 : -1)
            brightness.setBrightness(Float(new))
            sideHUD.show(.brightness, value: new, muted: false, duration: settings.hudDuration)
        }
        return true
    }

    /// Ayarlar ekranından canlı önizleme için.
    func demo(_ p: IslandPresentation) {
        switch p {
        case .hud(let kind):
            sideHUD.show(kind, value: kind == .volume ? Double(volume.volume) : Double(brightness.brightness),
                         muted: false, duration: settings.hudDuration)
        case .charging:
            present(.charging, for: 3.0)
        case .unlock:
            present(.unlock, for: 1.9)
        case .timerDone:
            present(.timerDone, for: 5)
        case .dnd:
            present(.dnd, for: 2.2)
        case .bluetooth:
            bluetoothEvent = BluetoothEvent(name: "AirPods Pro", symbol: "airpodspro", battery: 85, connected: true)
            present(.bluetooth, for: 3.2)
        case .screenshot:
            let img = NSImage(size: NSSize(width: 320, height: 200), flipped: false) { r in
                NSGradient(colors: [.systemIndigo, .systemPink, .systemOrange])!.draw(in: r, angle: -30)
                NSColor.white.withAlphaComponent(0.85).setFill()
                NSBezierPath(roundedRect: NSRect(x: 40, y: 40, width: 240, height: 120), xRadius: 10, yRadius: 10).fill()
                return true
            }
            lastCapture = CapturedShot(url: URL(fileURLWithPath: NSHomeDirectory() + "/Desktop/Ekran Resmi.png"), thumbnail: img,
                                       pixelSize: CGSize(width: 2880, height: 1800), isVideo: false)
            present(.screenshot, for: 6)
        case .airpods:
            bluetoothEvent = BluetoothEvent(name: "AirPods Pro", symbol: "airpodspro", battery: 72, connected: true,
                                            left: 82, right: 72, caseLevel: 46)
            present(.airpods, for: 4.2)
        case .event:
            reminderEvent = calendar.nextEvent ?? UpcomingEvent(id: "demo", title: L10n.s("Weekly sync", tr: "Haftalık toplantı", de: "Wöchentliches Meeting", fr: "Réunion hebdomadaire", es: "Reunión semanal", ja: "週次ミーティング", zh: "每周例会"),
                                                                start: Date().addingTimeInterval(300),
                                                                end: Date().addingTimeInterval(3900))
            present(.event, for: 6)
        case .notification:
            currentNotification = NotificationWatcher.makeNotification(
                from: [L10n.s("Messages", tr: "Mesajlar", de: "Nachrichten", fr: "Messages", es: "Mensajes", ja: "メッセージ", zh: "信息"),
                       L10n.s("Hello 👋", tr: "Merhaba 👋", de: "Hallo 👋", fr: "Bonjour 👋", es: "Hola 👋", ja: "こんにちは 👋", zh: "你好 👋"),
                       L10n.s("Notifications appear in the island like this, with the sending app’s icon.", tr: "Bildirimler adada böyle, gönderen uygulamanın simgesiyle görünecek.", de: "So erscheinen Mitteilungen in der Insel, mit dem Symbol der absendenden App.", fr: "Voici comment les notifications s’affichent dans l’île, avec l’icône de l’app.", es: "Así se ven las notificaciones en la isla, con el icono de la app emisora.", ja: "通知はこのように送信元アプリのアイコン付きで表示されます。", zh: "通知会像这样显示，并带有发送应用的图标。")])
            present(.notification, for: settings.notificationDuration)
        case .upcoming:
            demoUpcoming = calendar.soonEvent ?? UpcomingEvent(id: "demo", title: L10n.s("Design review", tr: "Tasarım toplantısı", de: "Design-Review", fr: "Revue de design", es: "Revisión de diseño", ja: "デザインレビュー", zh: "设计评审"),
                                                               start: Date().addingTimeInterval(8 * 60 + 30),
                                                               end: Date().addingTimeInterval(3900), color: .systemPurple)
            present(.upcoming, for: 5)
            DispatchQueue.main.asyncAfter(deadline: .now() + 5.6) { [weak self] in self?.demoUpcoming = nil }
        case .expanded:
            expand()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
                guard let self, !self.isHovering else { return }
                self.collapse()
            }
        default: break
        }
    }

    func demoNotificationForSnapshot() {
        currentNotification = NotificationWatcher.makeNotification(
            from: ["Ece", L10n.s("Coming to the game tonight? It starts at 8 ⚽️", tr: "Akşam maça geliyor musun? Saat 8'de başlıyor ⚽️", de: "Kommst du heute Abend zum Spiel? Es beginnt um 8 ⚽️", fr: "Tu viens au match ce soir ? Ça commence à 20 h ⚽️", es: "¿Vienes al partido esta noche? Empieza a las 8 ⚽️", ja: "今夜の試合、来る？8時開始だよ ⚽️", zh: "今晚来看比赛吗？8点开始 ⚽️")], description: "Messages, Ece, Match")
    }
}
