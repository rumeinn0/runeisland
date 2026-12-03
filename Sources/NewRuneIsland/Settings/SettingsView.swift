import SwiftUI
import AppKit
import Combine

final class SettingsWindowController {
    private let model: IslandViewModel
    private var window: NSWindow?
    private var keyMonitor: Any?
    private var langSub: AnyCancellable?

    init(model: IslandViewModel) {
        self.model = model
        // ⌘W, ⌘Q ve ⌘A ayarlar penceresini kapatır (uygulama kapanmaz).
        // ⌘A yazı alanında düzenleme yapılırken "tümünü seç" olarak kalır.
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, let w = self.window, w.isKeyWindow,
                  e.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
                  let k = e.charactersIgnoringModifiers?.lowercased() else { return e }
            let editing = w.firstResponder is NSTextView
            if k == "w" || k == "q" || (k == "a" && !editing) {
                w.performClose(nil)
                return nil
            }
            return e
        }
        langSub = L10n.shared.$language.sink { [weak self] _ in
            DispatchQueue.main.async {
                self?.window?.title = L10n.t(.settingsWindowTitle)
            }
        }
    }

    func show() {
        if window == nil {
            // Başlık şeridi opak: kapat/küçült düğmeleri içeriğin üstüne binmez.
            // Pencere hafifçe büyütülüp küçültülebilir; boyutu hatırlanır.
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 760),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable],
                             backing: .buffered, defer: false)
            w.titlebarAppearsTransparent = false
            w.titleVisibility = .visible
            w.title = L10n.t(.settingsWindowTitle)
            w.contentMinSize = NSSize(width: 420, height: 540)
            w.contentMaxSize = NSSize(width: 680, height: 1400)
            w.isReleasedWhenClosed = false
            // Pencere boyutu SwiftUI içeriğinin ideal genişliğine göre değişmesin:
            // önizleme animasyonu her evrede içeriği yeniden ölçünce yazılar sağa sola kayıyordu.
            let host = NSHostingView(rootView: SettingsView(model: model, settings: model.settings))
            host.sizingOptions = []
            w.contentView = host
            w.center()
            w.setFrameAutosaveName("RuneIslandSettingsWindow")
            // Tam ekran gereksiz: yeşil düğme yalnızca pencereyi büyütür/küçültür.
            w.collectionBehavior = [.fullScreenNone]
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

enum SettingsPage: String, CaseIterable, Identifiable {
    case appearance, size, animation, trackpad, tabs, lockScreen, activities, notifications, music, lyrics, calendar, general
    var id: String { rawValue }

    var title: String {
        switch self {
        case .appearance: return L10n.t(.pageAppearance)
        case .size: return L10n.t(.pageSize)
        case .animation: return L10n.t(.pageAnimation)
        case .trackpad: return L10n.t(.pageTrackpad)
        case .tabs: return L10n.t(.pageTabs)
        case .lockScreen: return L10n.t(.pageLockScreen)
        case .lyrics: return L10n.t(.pageLyrics)
        case .calendar: return L10n.t(.pageCalendar)
        case .activities: return L10n.t(.pageActivities)
        case .notifications: return L10n.t(.pageNotifications)
        case .music: return L10n.t(.pageMusic)
        case .general: return L10n.t(.pageGeneral)
        }
    }
    var symbol: String {
        switch self {
        case .appearance: return "paintbrush.fill"
        case .size: return "arrow.up.left.and.arrow.down.right"
        case .animation: return "wand.and.stars"
        case .trackpad: return "hand.point.up.left.fill"
        case .tabs: return "square.grid.3x1.below.line.grid.1x2.fill"
        case .lockScreen: return "lock.fill"
        case .lyrics: return "quote.bubble.fill"
        case .calendar: return "calendar"
        case .activities: return "waveform.path.ecg"
        case .notifications: return "bell.badge.fill"
        case .music: return "music.note"
        case .general: return "gearshape.fill"
        }
    }
    var color: Color {
        switch self {
        case .appearance: return .iosBlue
        case .size: return .indigo
        case .animation: return .purple
        case .trackpad: return .teal
        case .tabs: return .blue
        case .lockScreen: return .indigo
        case .lyrics: return .pink
        case .calendar: return .red
        case .activities: return .orange
        case .notifications: return .red
        case .music: return .pink
        case .general: return .gray
        }
    }
}

// MARK: - Ana görünüm (iOS tarzı itme gezinmesi)

struct SettingsView: View {
    let model: IslandViewModel
    @ObservedObject var settings: AppSettings
    /// Ekranda olan (ya da kayarak gelen/giden) sayfa. nil → yalnızca ana liste.
    @State private var current: SettingsPage?
    /// Sayfanın görünürlüğü: 1 = tamamen açık, 0 = tamamen sağda (gizli). Parmağı birebir takip eder.
    @State private var slide: CGFloat = 0
    /// Geri gidilen son sayfa: iki parmakla sola kaydırınca (ileri) yeniden açılır.
    @State private var forwardPage: SettingsPage?
    @State private var dragging = false

    private let spring = Animation.spring(response: 0.42, dampingFraction: 0.96)

    private func push(_ p: SettingsPage) {
        forwardPage = nil
        current = p; slide = 0
        DispatchQueue.main.async { withAnimation(spring) { slide = 1 } }
    }

    private func pop() {
        guard let c = current else { return }
        forwardPage = c
        withAnimation(spring) { slide = 0 } completion: { if slide == 0 { current = nil } }
    }

    private enum DragMode { case back, forward }
    @State private var dragMode: DragMode?

    private func dragChanged(_ dx: CGFloat, width: CGFloat) {
        guard width > 0 else { return }
        if dragMode == nil {
            if current != nil, dx > 0 { dragMode = .back }
            else if current == nil, let f = forwardPage, dx < 0 { dragMode = .forward; current = f; slide = 0 }
            else { return }
        }
        switch dragMode {
        case .back: slide = min(1, max(0, 1 - dx / width))
        case .forward: slide = min(1, max(0, -dx / width))
        case nil: break
        }
    }

    private func dragEnded(_ dx: CGFloat, width: CGFloat) {
        guard dragMode != nil else { return }
        dragMode = nil
        if slide > 0.5 {
            withAnimation(spring) { slide = 1 }
        } else {
            if let c = current { forwardPage = c }
            withAnimation(spring) { slide = 0 } completion: { if slide == 0 { current = nil } }
        }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ScrollView {
                    SettingsHome(model: model, settings: settings, watcher: model.notifications) { p in push(p) }
                }
                .scaleEffect(1 - 0.06 * slide, anchor: .center)
                .offset(x: -slide * geo.size.width * 0.22)
                .opacity(1 - 0.4 * slide)
                .allowsHitTesting(current == nil)

                if let page = current {
                    ScrollView {
                        SettingsPageView(page: page, model: model, settings: settings, watcher: model.notifications) { pop() }
                    }
                    .background(SettingsBackdrop())
                    .clipShape(RoundedRectangle(cornerRadius: 26 * (1 - slide), style: .continuous))
                    .background {
                        if slide < 1 {
                            RoundedRectangle(cornerRadius: 26 * (1 - slide), style: .continuous)
                                .fill(Color.groupedBackground)
                                .shadow(color: .black.opacity(0.25), radius: 18, x: -6)
                        }
                    }
                    .offset(x: (1 - slide) * geo.size.width)
                    .allowsHitTesting(slide == 1)
                }
            }
            .background(TwoFingerSwipeCatcher(onChange: { dragChanged($0, width: geo.size.width) },
                                              onEnd: { dragEnded($0, width: geo.size.width) }))
        }
        .frame(minWidth: 420, maxWidth: .infinity, minHeight: 540, maxHeight: .infinity)
        .background(SettingsBackdrop())
    }
}

/// Trackpad'de iki parmakla yatay kaydırmayı yakalar ve parmağın toplam yatay yolunu bildirir
/// (sağa pozitif). Yalnızca ayarlar penceresi aktifken çalışır; dikey kaydırmaya karışmaması için
/// hareket baskın biçimde yatay olmalıdır (eksen kilitlenir).
private struct TwoFingerSwipeCatcher: NSViewRepresentable {
    let onChange: (CGFloat) -> Void
    let onEnd: (CGFloat) -> Void

    func makeNSView(context: Context) -> NSView { CatcherView() }
    func updateNSView(_ v: NSView, context: Context) {
        guard let v = v as? CatcherView else { return }
        v.onChange = onChange; v.onEnd = onEnd
    }

    final class CatcherView: NSView {
        var onChange: ((CGFloat) -> Void)?
        var onEnd: ((CGFloat) -> Void)?
        private var monitor: Any?
        private var dx: CGFloat = 0, dy: CGFloat = 0
        private var locked = false
        private var inverted = true

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] e in
                self?.handle(e) == true ? nil : e
            }
        }

        deinit { if let m = monitor { NSEvent.removeMonitor(m) } }

        /// true → olay yatay hareket olarak tüketildi.
        private func handle(_ e: NSEvent) -> Bool {
            guard let w = window, e.window === w, w.isKeyWindow, e.hasPreciseScrollingDeltas else { return false }
            if e.phase == .began || e.phase == .mayBegin { dx = 0; dy = 0; locked = false }
            if e.momentumPhase != [] { return locked }
            if e.phase == .ended || e.phase == .cancelled {
                let was = locked
                if was { onEnd?(finger(dx)) }
                locked = false; dx = 0; dy = 0
                return was
            }
            inverted = e.isDirectionInvertedFromDevice
            dx += e.scrollingDeltaX; dy += e.scrollingDeltaY
            if !locked {
                guard max(abs(dx), abs(dy)) > 8 else { return false }
                guard abs(dx) > abs(dy) * 1.5 else { dx = 0; dy = 0; return false }
                locked = true
            }
            onChange?(finger(dx))
            return true
        }

        /// Doğal kaydırmada parmaklar sağa giderken scrollingDeltaX pozitiftir.
        private func finger(_ v: CGFloat) -> CGFloat { inverted ? v : -v }
    }
}

struct SettingsHome: View {
    let model: IslandViewModel
    @ObservedObject var settings: AppSettings
    @ObservedObject var watcher: NotificationWatcher
    let open: (SettingsPage) -> Void
    @ObservedObject private var stopwatchObserver: Stopwatch
    @ObservedObject private var updater = UpdateService.shared

    init(model: IslandViewModel, settings: AppSettings, watcher: NotificationWatcher, open: @escaping (SettingsPage) -> Void) {
        self.model = model
        self.settings = settings
        self.watcher = watcher
        self.open = open
        self.stopwatchObserver = model.stopwatch
    }

    private func value(for p: SettingsPage) -> String? {
        switch p {
        case .appearance: return settings.style.title
        case .notifications: return watcher.isTrusted ? (settings.showNotifications ? L10n.t(.on) : L10n.t(.off)) : L10n.t(.permissionNeeded)
        case .music: return settings.mediaSource.title
        case .trackpad: return settings.trackpadGestures ? L10n.t(.trackpadGesturesOn) : nil
        case .lockScreen: return settings.lockScreenWidget ? L10n.t(.on) : L10n.t(.off)
        case .tabs: return L10n.f(.tabCount, model.visibleTabs.count)
        case .general: return updater.availableRelease != nil ? L10n.t(.newVersionBadge) : settings.language.title
        default: return nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            HStack(alignment: .firstTextBaseline) {
                Text("RuneIsland")
                    .font(.system(size: 30, weight: .bold))
                Spacer()
                Text(L10n.f(.versionBadge, appVersion))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.primary.opacity(0.07)))
            }
            .padding(.horizontal, 4)

            IslandPreviewCard(settings: settings)

            SettingsSection {
                ForEach(Array([SettingsPage.appearance, .size, .animation, .trackpad].enumerated()), id: \.element) { i, p in
                    if i > 0 { RowDivider() }
                    NavigationRow(symbol: p.symbol, color: p.color, title: p.title, value: value(for: p)) { open(p) }
                }
            }

            SettingsSection {
                ForEach(Array([SettingsPage.lockScreen, .tabs, .activities, .notifications].enumerated()), id: \.element) { i, p in
                    if i > 0 { RowDivider() }
                    NavigationRow(symbol: p.symbol, color: p.color, title: p.title, value: value(for: p)) { open(p) }
                }
            }

            SettingsSection {
                ForEach(Array([SettingsPage.music, .lyrics, .calendar].enumerated()), id: \.element) { i, p in
                    if i > 0 { RowDivider() }
                    NavigationRow(symbol: p.symbol, color: p.color, title: p.title, value: value(for: p)) { open(p) }
                }
            }

            SettingsSection(footer: L10n.t(.settingsHomeFooter)) {
                NavigationRow(symbol: SettingsPage.general.symbol, color: SettingsPage.general.color,
                              title: SettingsPage.general.title, value: value(for: .general)) { open(.general) }
            }

            SettingsSection {
                Button {
                    NSApp.terminate(nil)
                } label: {
                    Text(L10n.t(.quitApp))
                        .font(.system(size: 13.5))
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RowPressStyle())
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 24)
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "3.0"
    }
}

// MARK: - Alt sayfalar

struct SettingsPageView: View {
    let page: SettingsPage
    let model: IslandViewModel
    @ObservedObject var settings: AppSettings
    @ObservedObject var watcher: NotificationWatcher
    let back: () -> Void
    @AppStorage("reactiveEqualizer") private var reactiveEqualizer = true
    @ObservedObject private var updater = UpdateService.shared

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                Button(action: back) {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left").font(.system(size: 15, weight: .semibold))
                        Text(L10n.t(.settings)).font(.system(size: 14))
                    }
                    .foregroundStyle(Color.iosBlue)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Text(page.title)
                    .font(.system(size: 28, weight: .bold))
                    .padding(.leading, 4)
            }
            content
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 24)
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .appearance: appearance
        case .size: size
        case .animation: animation
        case .trackpad: trackpad
        case .tabs: tabsPage
        case .lockScreen: lockScreenPage
        case .lyrics: lyricsPage
        case .calendar: calendarPage
        case .activities: activities
        case .notifications: notifications
        case .music: music
        case .general: general
        }
    }

    // Görünüm
    private var appearance: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsSection(header: L10n.t(.styleHeader),
                            footer: L10n.t(.styleFooter)) {
                HStack(spacing: 16) {
                    ForEach(IslandStyle.allCases) { style in
                        StyleOption(style: style, selected: settings.style == style)
                            .onTapGesture { withAnimation(.island) { settings.style = style } }
                    }
                }
                .padding(16)
            }
            SettingsSection(header: L10n.t(.accentThemeHeader),
                            footer: L10n.t(.accentThemeFooter)) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 14) {
                    ForEach(AccentTheme.allCases) { theme in
                        let selected = settings.accentTheme == theme
                        VStack(spacing: 6) {
                            ZStack {
                                if let c = theme.color {
                                    Circle().fill(c.gradient)
                                } else {
                                    Circle().fill(AngularGradient(colors: [.pink, .orange, .yellow, .green, .blue, .purple, .pink],
                                                                  center: .center))
                                }
                                if selected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(theme == .white ? .black : .white)
                                        .transition(.scale.combined(with: .opacity))
                                }
                            }
                            .frame(width: 34, height: 34)
                            .overlay(Circle().strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
                            .padding(3)
                            .overlay(Circle().strokeBorder(selected ? Color.iosBlue : .clear, lineWidth: 2))
                            Text(theme.title).font(.system(size: 10.5)).foregroundStyle(.secondary).lineLimit(1)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { withAnimation(.islandSnappy) { settings.accentTheme = theme } }
                    }
                }
                .padding(14)
            }
            SettingsSection(header: L10n.t(.detailsHeader)) {
                ToggleRow(symbol: "shadow", color: .gray, title: L10n.t(.shadowTitle), subtitle: L10n.t(.shadowSubtitle),
                          isOn: $settings.showShadow)
                RowDivider()
                ToggleRow(symbol: "circle.dashed", color: .teal, title: L10n.t(.borderTitle), subtitle: L10n.t(.borderSubtitle),
                          isOn: $settings.showBorder)
                RowDivider()
                ToggleRow(symbol: "paintpalette.fill", color: .orange, title: L10n.t(.colorfulHUDTitle),
                          subtitle: L10n.t(.colorfulHUDSubtitle), isOn: $settings.colorfulHUD)
            }
        }
    }

    // Boyut ve şekil
    private var size: some View {
        VStack(alignment: .leading, spacing: 24) {
            IslandPreviewCard(settings: settings)
            SettingsSection(header: L10n.t(.compactIslandHeader),
                            footer: model.geometry.hasNotch
                                ? L10n.t(.compactIslandNotchFooter)
                                : L10n.t(.compactIslandFlatFooter)) {
                SliderRow(symbol: "arrow.left.and.right", color: .indigo, title: L10n.t(.widthTitle),
                          value: $settings.compactWidth, range: 90...280) { "\(Int($0)) pt" }
                RowDivider()
                SliderRow(symbol: "arrow.up.and.down", color: .indigo, title: L10n.t(.heightTitle),
                          value: $settings.compactHeight, range: 24...46) { "\(Int($0)) pt" }
                RowDivider()
                SliderRow(symbol: "arrow.left.and.right.square", color: .blue, title: L10n.t(.wingScaleTitle),
                          value: $settings.wingScale, range: 0.7...1.5) { "\(Int(($0 * 100).rounded()))%" }
            }
            SettingsSection(header: L10n.t(.expandedIslandHeader)) {
                SliderRow(symbol: "rectangle.expand.vertical", color: .purple, title: L10n.t(.widthTitle),
                          value: $settings.expandedWidth, range: 460...760) { "\(Int($0)) pt" }
                RowDivider()
                SliderRow(symbol: "app.fill", color: .pink, title: L10n.t(.cornerRadiusTitle),
                          value: $settings.cornerRadius, range: 14...56) { "\(Int($0))" }
                RowDivider()
                SliderRow(symbol: "arrow.down.to.line", color: .teal, title: L10n.t(.topMarginTitle),
                          value: $settings.topMargin, range: 0...28) { "\(Int($0)) pt" }
            }
            SettingsSection {
                NavigationRow(symbol: "rectangle.expand.vertical", color: .indigo, title: L10n.t(.showExpandedIsland)) {
                    model.demo(.expanded)
                }
                RowDivider()
                NavigationRow(symbol: "arrow.counterclockwise", color: .gray, title: L10n.t(.resetToDefaults)) {
                    withAnimation(.island) { settings.resetSize() }
                }
            }
        }
    }

    // Animasyon
    private var animation: some View {
        VStack(alignment: .leading, spacing: 24) {
            IslandPreviewCard(settings: settings)
            SettingsSection(header: L10n.t(.motionHeader), footer: L10n.t(.motionFooter)) {
                SliderRow(symbol: "hare.fill", color: .purple, title: L10n.t(.speedTitle),
                          value: $settings.animationSpeed, range: 0.5...1.8) { String(format: "%.1f×", $0) }
                RowDivider()
                SliderRow(symbol: "waveform.path", color: .pink, title: L10n.t(.bounceTitle),
                          value: $settings.bounce, range: 0...0.5) { "\(Int(($0 * 200).rounded()))%" }
                RowDivider()
                SliderRow(symbol: "timer", color: .orange, title: L10n.t(.hoverDelayTitle),
                          value: $settings.hoverDelay, range: 0...0.8) { String(format: "%.2f s", $0) }
            }
            SettingsSection {
                NavigationRow(symbol: "play.fill", color: .iosGreen, title: L10n.t(.testAnimation)) { model.demo(.expanded) }
                RowDivider()
                NavigationRow(symbol: "arrow.counterclockwise", color: .gray, title: L10n.t(.resetToDefaults)) {
                    settings.resetAnimation()
                }
            }
        }
    }

    // Trackpad
    private var trackpad: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsSection(header: L10n.t(.twoFingerHeader),
                            footer: settings.swapGestureAxes
                                ? L10n.t(.twoFingerSwappedFooter)
                                : L10n.t(.twoFingerDefaultFooter)) {
                ToggleRow(symbol: "hand.draw.fill", color: .teal, title: L10n.t(.volBrightGesturesTitle),
                          isOn: $settings.trackpadGestures)
                RowDivider()
                SliderRow(symbol: "gauge.with.dots.needle.67percent", color: .indigo, title: L10n.t(.sensitivityTitle),
                          value: $settings.gestureSensitivity, range: 0.4...2.5) { String(format: "%.1f×", $0) }
                RowDivider()
                ToggleRow(symbol: "arrow.left.arrow.right", color: .orange, title: L10n.t(.swapAxesTitle),
                          subtitle: L10n.t(.swapAxesSubtitle), isOn: $settings.swapGestureAxes)
            }
            SettingsSection(header: L10n.t(.hapticHeader),
                            footer: Haptics.shared.isAvailable
                                ? L10n.t(.hapticAvailableFooter)
                                : L10n.t(.hapticUnavailableFooter)) {
                ToggleRow(symbol: "hand.tap.fill", color: .purple, title: L10n.t(.trackpadVibrationTitle),
                          isOn: $settings.hapticFeedback)
                RowDivider()
                SettingsRow(symbol: "waveform", color: .pink, title: L10n.t(.strengthTitle)) {
                    HStack(spacing: 4) {
                        ForEach(HapticStrength.allCases) { st in
                            let selected = settings.hapticStrength == st
                            Text(st.title)
                                .font(.system(size: 12, weight: selected ? .semibold : .regular))
                                .foregroundStyle(selected ? Color.primary : Color.secondary)
                                .padding(.horizontal, 10).padding(.vertical, 4)
                                .background(Capsule().fill(selected ? Color.groupedBackground : .clear)
                                    .shadow(color: .black.opacity(selected ? 0.12 : 0), radius: 2, y: 1))
                                .contentShape(Capsule())
                                .onTapGesture {
                                    withAnimation(.islandSnappy) { settings.hapticStrength = st }
                                    Haptics.shared.play(st)
                                }
                        }
                    }
                    .padding(2)
                    .background(Capsule().fill(Color.primary.opacity(0.07)))
                }
                RowDivider()
                NavigationRow(symbol: "play.fill", color: .iosGreen, title: L10n.t(.testVibration)) {
                    Haptics.shared.play(settings.hapticStrength)
                }
            }
        }
    }

    // Canlı etkinlikler
    private var activities: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsSection(header: L10n.t(.showHeader),
                            footer: L10n.t(.activitiesPriorityFooter)) {
                ToggleRow(symbol: "music.note", color: .pink, title: L10n.t(.nowPlayingTitle),
                          subtitle: L10n.t(.nowPlayingSubtitle), isOn: $settings.showMusicActivity)
                RowDivider()
                ToggleRow(symbol: "stopwatch.fill", color: .orange, title: L10n.t(.stopwatchTitle), isOn: $settings.showStopwatchActivity)
                RowDivider()
                ToggleRow(symbol: "record.circle", color: .red, title: L10n.t(.screenRecordingTitle),
                          subtitle: L10n.t(.screenRecordingSubtitle), isOn: $settings.showRecordingActivity)
                RowDivider()
                ToggleRow(symbol: "waveform", color: .pink, title: L10n.t(.reactiveBarsTitle),
                          subtitle: L10n.t(.reactiveBarsSubtitle), isOn: $reactiveEqualizer)
                RowDivider()
                ToggleRow(symbol: "camera.viewfinder", color: .iosBlue, title: L10n.t(.screenshotTitle),
                          subtitle: L10n.t(.screenshotSubtitle), isOn: $settings.showScreenshotActivity)
                RowDivider()
                ToggleRow(symbol: "speaker.wave.2.fill", color: .iosBlue, title: L10n.t(.volumeHUDTitle), isOn: $settings.showVolumeHUD)
                RowDivider()
                ToggleRow(symbol: "sun.max.fill", color: .orange, title: L10n.t(.brightnessHUDTitle), isOn: $settings.showBrightnessHUD)
                RowDivider()
                ToggleRow(symbol: "rectangle.slash", color: .gray, title: L10n.t(.hideSystemHUDTitle),
                          subtitle: L10n.t(.hideSystemHUDSubtitle), isOn: $settings.hideSystemHUD)
                RowDivider()
                ToggleRow(symbol: "bolt.fill", color: .iosGreen, title: L10n.t(.chargingAnimTitle), isOn: $settings.showChargingActivity)
                RowDivider()
                ToggleRow(symbol: "timer", color: .orange, title: L10n.t(.timerTitle), isOn: $settings.showTimerActivity)
                RowDivider()
                ToggleRow(symbol: "airpodspro", color: .gray, title: L10n.t(.airpodsTitle),
                          subtitle: L10n.t(.airpodsSubtitle), isOn: $settings.showBluetoothActivity)
                RowDivider()
                ToggleRow(symbol: "moon.fill", color: .indigo, title: L10n.t(.dndTitle),
                          subtitle: L10n.t(.dndSubtitle), isOn: $settings.showFocusActivity)
            }
            SettingsSection(footer: FocusMonitor.hasFileAccess
                            ? L10n.t(.dndPermissionGrantedFooter)
                            : L10n.t(.dndPermissionNeededFooter)) {
                NavigationRow(symbol: FocusMonitor.hasFileAccess ? "checkmark.shield.fill" : "lock.shield.fill",
                              color: FocusMonitor.hasFileAccess ? .iosGreen : .orange,
                              title: FocusMonitor.hasFileAccess ? L10n.t(.dndPermissionGrantedTitle) : L10n.t(.dndPermissionNeededTitle)) {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
            SettingsSection(header: L10n.t(.positionHeader), footer: L10n.t(.positionFooter)) {
                HUDEdgePicker(edge: $settings.hudEdge) { model.demo(.hud(.volume)) }
            }
            SettingsSection(header: L10n.t(.durationHeader)) {
                SliderRow(symbol: "clock.fill", color: .gray, title: L10n.t(.hudDurationTitle),
                          value: $settings.hudDuration, range: 0.8...4) { String(format: "%.1f s", $0) }
            }
        }
    }

    // Bildirimler
    private var notifications: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsSection(header: L10n.t(.permissionHeader),
                            footer: L10n.t(.notificationsPermissionFooter)) {
                SettingsRow(symbol: watcher.isTrusted ? "checkmark.shield.fill" : "lock.shield.fill",
                            color: watcher.isTrusted ? .iosGreen : .orange,
                            title: L10n.t(.accessibilityTitle),
                            subtitle: watcher.isTrusted ? L10n.t(.permissionGranted) : L10n.t(.permissionNeeded)) {
                    if !watcher.isTrusted {
                        Button(L10n.t(.grantPermission)) { watcher.requestPermission() }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                    }
                }
            }
            SettingsSection(header: L10n.t(.displayHeader)) {
                ToggleRow(symbol: "bell.badge.fill", color: .red, title: L10n.t(.showNotifInIslandTitle),
                          isOn: $settings.showNotifications)
                RowDivider()
                ToggleRow(symbol: "rectangle.badge.xmark", color: .orange, title: L10n.t(.hideSystemBannersTitle),
                          subtitle: L10n.t(.hideSystemBannersSubtitle),
                          isOn: $settings.hideSystemBanners)
                RowDivider()
                SliderRow(symbol: "clock.fill", color: .gray, title: L10n.t(.displayDurationTitle),
                          value: $settings.notificationDuration, range: 2...10) { String(format: "%.0f s", $0) }
            }
            SettingsSection(footer: L10n.t(.notificationsTipFooter)) {
                NavigationRow(symbol: "bell.and.waves.left.and.right.fill", color: .red, title: L10n.t(.testNotification)) {
                    model.demo(.notification)
                }
                RowDivider()
                NavigationRow(symbol: "trash.fill", color: .gray, title: L10n.t(.clearHistory),
                              value: "\(watcher.history.count)") { watcher.clearHistory() }
            }
        }
    }

    // Sekmeler
    private var tabsPage: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsSection(header: L10n.t(.showInExpandedHeader),
                            footer: L10n.t(.tabsFooter)) {
                ForEach(Array(ExpandedTab.allCases.enumerated()), id: \.element) { i, tab in
                    if i > 0 { RowDivider() }
                    ToggleRow(symbol: tab.symbol, color: tabColor(tab), title: tab.title, isOn: Binding(
                        get: { !settings.hiddenTabs.contains(tab.rawValue) },
                        set: { on in
                            if on { settings.hiddenTabs.remove(tab.rawValue) }
                            else if model.visibleTabs.count > 1 { settings.hiddenTabs.insert(tab.rawValue) }
                        }))
                }
            }
            SettingsSection(header: L10n.t(.clipboardHeader), footer: L10n.t(.clipboardFooter)) {
                ToggleRow(symbol: "doc.on.clipboard.fill", color: .gray, title: L10n.t(.saveClipboardTitle),
                          isOn: $settings.clipboardHistory)
                RowDivider()
                NavigationRow(symbol: "trash.fill", color: .gray, title: L10n.t(.clearClipboardTitle),
                              value: "\(model.clipboard.history.count)") { model.clipboard.clear() }
            }
        }
    }

    private func tabColor(_ t: ExpandedTab) -> Color {
        switch t {
        case .media: return .pink
        case .lyrics: return .purple
        case .today: return .cyan
        case .shortcuts: return .indigo
        case .clock: return .orange
        case .shelf: return .blue
        case .clipboard: return .gray
        case .notifications: return .red
        }
    }

    // Kilit ekranı
    private var lockScreenPage: some View {
        VStack(alignment: .leading, spacing: 24) {
            LockPreviewCard(settings: settings)
            SettingsSection(header: L10n.t(.onLockScreenHeader),
                            footer: L10n.t(.onLockScreenFooter)) {
                ToggleRow(symbol: "lock.rectangle.stack.fill", color: .indigo, title: L10n.t(.nowPlayingWidgetTitle),
                          isOn: $settings.lockScreenWidget)
                RowDivider()
                ToggleRow(symbol: "capsule.fill", color: .black, title: L10n.t(.islandOnLockTitle),
                          subtitle: L10n.t(.islandOnLockSubtitle), isOn: $settings.lockShowIsland)
                RowDivider()
                ToggleRow(symbol: "quote.bubble.fill", color: .pink, title: L10n.t(.showLyricsWhenExpandedTitle),
                          isOn: $settings.lockShowLyrics)
                RowDivider()
                ToggleRow(symbol: "moon.stars.fill", color: .indigo, title: L10n.t(.lyricsSleepTitle),
                          subtitle: L10n.t(.lyricsSleepSubtitle),
                          isOn: $settings.lockLyricsSleep)
                RowDivider()
                ToggleRow(symbol: "cloud.sun.fill", color: .teal, title: L10n.t(.weatherCalendarBatteryTitle),
                          isOn: $settings.lockShowInfo)
            }
            SettingsSection(header: L10n.t(.sizeAndPositionHeader)) {
                SliderRow(symbol: "plus.magnifyingglass", color: .indigo, title: L10n.t(.sizeTitle),
                          value: $settings.lockWidgetScale, range: 0.75...1.4) { "\(Int(($0 * 100).rounded()))%" }
                RowDivider()
                SliderRow(symbol: "arrow.left.and.right", color: .blue, title: L10n.t(.widthTitle),
                          value: $settings.lockWidgetWidth, range: 360...560) { "\(Int($0)) pt" }
                RowDivider()
                SliderRow(symbol: "app.fill", color: .pink, title: L10n.t(.cornerRadiusTitle),
                          value: $settings.lockWidgetCorner, range: 16...52) { "\(Int($0))" }
                RowDivider()
                SliderRow(symbol: "arrow.up.and.down", color: .teal, title: L10n.t(.verticalPositionTitle),
                          value: $settings.lockWidgetVertical, range: 0.3...0.85) { v in
                    v < 0.45 ? L10n.t(.posTop) : (v < 0.62 ? L10n.t(.posCenter) : L10n.t(.posBottom))
                }
            }
            SettingsSection(header: L10n.t(.glassHeader)) {
                SettingsRow(symbol: "drop.fill", color: .cyan, title: L10n.t(.glassStyleTitle)) {
                    HStack(spacing: 4) {
                        ForEach(LockGlassStyle.allCases) { st in
                            let selected = settings.lockGlassStyle == st
                            Text(st.title)
                                .font(.system(size: 12, weight: selected ? .semibold : .regular))
                                .foregroundStyle(selected ? Color.primary : Color.secondary)
                                .padding(.horizontal, 10).padding(.vertical, 4)
                                .background(Capsule().fill(selected ? Color.groupedBackground : .clear)
                                    .shadow(color: .black.opacity(selected ? 0.12 : 0), radius: 2, y: 1))
                                .contentShape(Capsule())
                                .onTapGesture { withAnimation(.islandSnappy) { settings.lockGlassStyle = st } }
                        }
                    }
                    .padding(2)
                    .background(Capsule().fill(Color.primary.opacity(0.07)))
                }
                RowDivider()
                SliderRow(symbol: "paintpalette.fill", color: .orange, title: L10n.t(.tintIntensityTitle),
                          value: $settings.lockGlassTint, range: 0...0.8) { "\(Int(($0 * 125).rounded()))%" }
                RowDivider()
                ToggleRow(symbol: "light.max", color: .yellow, title: L10n.t(.coverGlowTitle),
                          subtitle: L10n.t(.coverGlowSubtitle), isOn: $settings.lockGlow)
            }
            SettingsSection(header: L10n.t(.unlockHeader)) {
                ToggleRow(symbol: "lock.open.fill", color: .gray, title: L10n.t(.unlockAnimTitle),
                          subtitle: L10n.t(.unlockAnimSubtitle), isOn: $settings.showUnlockAnimation)
            }
            SettingsSection(footer: L10n.t(.lockPreviewFooter)) {
                NavigationRow(symbol: "eye.fill", color: .indigo, title: L10n.t(.previewWidgetTitle)) { model.previewLockScreen?() }
                RowDivider()
                NavigationRow(symbol: "lock.open.fill", color: .gray, title: L10n.t(.testUnlockTitle)) { model.demo(.unlock) }
                RowDivider()
                NavigationRow(symbol: "arrow.counterclockwise", color: .gray, title: L10n.t(.resetToDefaults)) {
                    withAnimation(.island) { settings.resetLockWidget() }
                }
            }
        }
    }

    // Sözler
    private var lyricsPage: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsSection(header: L10n.t(.lyricsHeader),
                            footer: L10n.t(.lyricsFooter)) {
                ToggleRow(symbol: "quote.bubble.fill", color: .pink, title: L10n.t(.fetchLyricsTitle), isOn: $settings.showLyrics)
                RowDivider()
                SliderRow(symbol: "metronome.fill", color: .orange, title: L10n.t(.lyricsTimingTitle),
                          value: $settings.lyricsOffset, range: -1.0...1.5) { v in
                    v >= 0 ? L10n.f(.secondsEarly, v) : L10n.f(.secondsLate, -v)
                }
                RowDivider()
                ResetSyncRow(settings: settings, media: model.media)
                RowDivider()
                ToggleRow(symbol: "arrow.up.left.and.arrow.down.right", color: .indigo, title: L10n.t(.openFullscreenTitle),
                          subtitle: L10n.t(.openFullscreenSubtitle), isOn: $settings.lyricsFullscreen)
                RowDivider()
                NavigationRow(symbol: "rectangle.inset.filled", color: .purple, title: L10n.t(.showLargeLyricsTitle)) {
                    model.openLyrics?()
                }
            }
        }
    }

    // Takvim ve hava
    private var calendarPage: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsSection(header: L10n.t(.calendarHeader)) {
                SettingsRow(symbol: model.calendar.authorized ? "checkmark.shield.fill" : "calendar",
                            color: model.calendar.authorized ? .iosGreen : .red,
                            title: L10n.t(.calendarAccessTitle),
                            subtitle: model.calendar.authorized ? L10n.t(.permissionGranted) : L10n.t(.permissionNeeded)) {
                    if !model.calendar.authorized {
                        Button(L10n.t(.grantPermission)) { model.calendar.requestAccess() }
                            .buttonStyle(.borderedProminent).controlSize(.small)
                    }
                }
                RowDivider()
                ToggleRow(symbol: "calendar.badge.clock", color: .red, title: L10n.t(.nextEventTitle),
                          subtitle: L10n.t(.nextEventSubtitle), isOn: $settings.showCalendar)
                RowDivider()
                ToggleRow(symbol: "bell.and.waves.left.and.right.fill", color: .orange, title: L10n.t(.remind5MinTitle),
                          isOn: $settings.showEventReminders)
            }
            SettingsSection(header: L10n.t(.weatherHeader),
                            footer: L10n.t(.weatherFooter)) {
                SettingsRow(symbol: model.weather.isAuthorized ? "checkmark.shield.fill" : "location.fill",
                            color: model.weather.isAuthorized ? .iosGreen : .iosBlue,
                            title: L10n.t(.locationAccessTitle),
                            subtitle: model.weather.isAuthorized ? L10n.t(.permissionGranted) : L10n.t(.permissionNeeded)) {
                    if !model.weather.isAuthorized {
                        Button(L10n.t(.grantPermission)) { model.weather.requestAccess() }
                            .buttonStyle(.borderedProminent).controlSize(.small)
                    }
                }
                RowDivider()
                ToggleRow(symbol: "cloud.sun.fill", color: .teal, title: L10n.t(.showWeatherTitle),
                          subtitle: L10n.t(.showWeatherSubtitle), isOn: $settings.showWeather)
            }
        }
    }

    // Müzik
    private var music: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsSection(header: L10n.t(.playerHeader)) {
                SettingsRow(symbol: "play.circle.fill", color: .red, title: L10n.t(.sourceTitle)) {
                    Picker("", selection: $settings.mediaSource) {
                        ForEach(MediaSourcePreference.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                RowDivider()
                ToggleRow(symbol: "paintpalette.fill", color: .teal, title: L10n.t(.useAlbumColorsTitle),
                          subtitle: L10n.t(.useAlbumColorsSubtitle), isOn: $settings.useAlbumColors)
            }
            SettingsSection(footer: L10n.t(.musicAutomationFooter)) {
                NavigationRow(symbol: "lock.shield.fill", color: .iosBlue, title: L10n.t(.automationPermissionsTitle)) {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }
    }

    // Genel
    private var general: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsSection(header: L10n.t(.languageHeader), footer: L10n.t(.languageFooter)) {
                SettingsRow(symbol: "globe", color: .iosBlue, title: L10n.t(.languageTitle),
                            subtitle: L10n.t(.languageSubtitle)) {
                    Picker("", selection: $settings.language) {
                        ForEach(AppLanguage.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
            }
            SettingsSection(header: L10n.t(.interactionHeader)) {
                ToggleRow(symbol: "cursorarrow.motionlines", color: .indigo, title: L10n.t(.hoverToExpandTitle),
                          subtitle: L10n.t(.hoverToExpandSubtitle), isOn: $settings.hoverToExpand)
            }
            SettingsSection(header: L10n.t(.visibilityHeader)) {
                ToggleRow(symbol: "arrow.up.left.and.arrow.down.right", color: .iosBlue, title: L10n.t(.hideInFullscreenTitle),
                          subtitle: L10n.t(.hideInFullscreenSubtitle), isOn: $settings.hideInFullscreen)
                RowDivider()
                ToggleRow(symbol: "eye.slash.fill", color: .gray, title: L10n.t(.hideWhenIdleTitle),
                          subtitle: L10n.t(.hideWhenIdleSubtitle), isOn: $settings.hideWhenIdle)
                RowDivider()
                SettingsRow(symbol: "display", color: .teal, title: L10n.t(.displayTitle)) {
                    Picker("", selection: $settings.display) {
                        ForEach(DisplayChoice.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
            }
            SettingsSection {
                ToggleRow(symbol: "power", color: .gray, title: L10n.t(.launchAtLoginTitle), isOn: $settings.launchAtLogin)
                RowDivider()
                NavigationRow(symbol: "sparkles", color: .iosBlue, title: L10n.t(.openOnboardingTitle)) {
                    model.openOnboarding?()
                }
            }
            SettingsSection(header: L10n.t(.updatesHeader),
                            footer: L10n.t(.updatesFooter)) {
                SettingsRow(symbol: "info.circle.fill", color: .gray, title: L10n.t(.currentVersionTitle)) {
                    Text(L10n.f(.versionBuildFormat, updater.currentVersion, updater.currentBuild))
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                RowDivider()
                ToggleRow(symbol: "arrow.triangle.2.circlepath", color: .iosBlue, title: L10n.t(.autoCheckUpdatesTitle),
                          isOn: $settings.autoCheckUpdates)
                RowDivider()
                ToggleRow(symbol: "arrow.down.circle.fill", color: .iosGreen, title: L10n.t(.autoInstallUpdatesTitle),
                          subtitle: L10n.t(.autoInstallUpdatesSubtitle),
                          isOn: $settings.autoInstallUpdates)
                RowDivider()
                updateActionRow
            }
        }
    }

    @ViewBuilder
    private var updateActionRow: some View {
        switch updater.status {
        case .checking:
            SettingsRow(symbol: "magnifyingglass", color: .iosBlue, title: L10n.t(.checkingGitHub)) {
                ProgressView().controlSize(.small)
            }
        case .downloading(let progress):
            SettingsRow(symbol: "arrow.down.circle", color: .iosBlue,
                        title: L10n.f(.downloadingPercent, Int((progress * 100).rounded()))) {
                ProgressView(value: progress)
                    .frame(width: 90)
            }
        case .installing:
            SettingsRow(symbol: "gear.badge.checkmark", color: .iosGreen,
                        title: L10n.t(.installingRestarting)) {
                ProgressView().controlSize(.small)
            }
        case .available(let info):
            Button {
                Task { await updater.installUpdate(info) }
            } label: {
                SettingsRow(symbol: "arrow.down.app.fill", color: .iosGreen,
                            title: L10n.f(.newVersionReady, info.version),
                            subtitle: L10n.t(.clickToInstall)) {
                    Text(L10n.t(.update))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.iosBlue)
                }
            }
            .buttonStyle(RowPressStyle())
        case .upToDate:
            Button {
                Task { await updater.checkForUpdates(userInitiated: true) }
            } label: {
                SettingsRow(symbol: "checkmark.seal.fill", color: .iosGreen, title: L10n.t(.upToDateTitle),
                            subtitle: L10n.t(.clickToRecheck)) {
                    Text(L10n.t(.check))
                        .font(.system(size: 13))
                        .foregroundStyle(Color.iosBlue)
                }
            }
            .buttonStyle(RowPressStyle())
        case .failed(let message):
            Button {
                Task { await updater.checkForUpdates(userInitiated: true) }
            } label: {
                SettingsRow(symbol: "exclamationmark.triangle.fill", color: .orange, title: L10n.t(.updateErrorTitle),
                            subtitle: message) {
                    Text(L10n.t(.retry))
                        .font(.system(size: 13))
                        .foregroundStyle(Color.iosBlue)
                }
            }
            .buttonStyle(RowPressStyle())
        case .idle:
            Button {
                Task { await updater.checkForUpdates(userInitiated: true) }
            } label: {
                SettingsRow(symbol: "arrow.clockwise.circle.fill", color: .iosBlue, title: L10n.t(.checkUpdatesTitle)) {
                    Text(L10n.t(.check))
                        .font(.system(size: 13))
                        .foregroundStyle(Color.iosBlue)
                }
            }
            .buttonStyle(RowPressStyle())
        }
    }
}

// MARK: - Stil seçeneği (iOS "Görünüm" seçici gibi)

struct StyleOption: View {
    let style: IslandStyle
    let selected: Bool

    var body: some View {
        VStack(spacing: 10) {
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Wallpaper.gradient)
                MiniIsland(style: style, phase: 1, scale: 0.42, settings: nil)
            }
            .frame(height: 86)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(selected ? Color.iosBlue : Color.primary.opacity(0.08), lineWidth: selected ? 2.5 : 1)
            )
            .scaleEffect(selected ? 1 : 0.97)

            Text(style.title).font(.system(size: 13, weight: .medium))
            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 20))
                .foregroundStyle(selected ? Color.iosBlue : Color.secondary.opacity(0.5))
                .contentTransition(.symbolEffect(.replace))
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .animation(.island, value: selected)
    }
}

// MARK: - Canlı önizleme kartı

/// Küçük bir ekran çizimi: kenarlardaki çubuklardan birine tıklayarak konumu seç.
struct HUDEdgePicker: View {
    @Binding var edge: HUDEdge
    var preview: () -> Void

    var body: some View {
        HStack(spacing: 22) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Wallpaper.gradient)
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(.white.opacity(0.25), lineWidth: 1)
                // Ada
                Capsule().fill(.black).frame(width: 34, height: 9).frame(maxHeight: .infinity, alignment: .top).padding(.top, 3)
                ForEach(HUDEdge.allCases) { e in
                    slot(e)
                }
            }
            .frame(width: 168, height: 106)
            .shadow(color: .black.opacity(0.18), radius: 6, y: 3)

            VStack(alignment: .leading, spacing: 10) {
                Picker("", selection: $edge) {
                    ForEach(HUDEdge.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Text(L10n.s("You can also pick by clicking the bar.", tr: "Çubuğa tıklayarak da seçebilirsin.", de: "Du kannst auch auf die Leiste klicken.", fr: "Vous pouvez aussi cliquer sur la barre.", es: "También puedes elegir haciendo clic en la barra.", ja: "バーをクリックして選ぶこともできます。", zh: "也可以点击该条进行选择。"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .onChange(of: edge) { _, _ in preview() }
    }

    private func slot(_ e: HUDEdge) -> some View {
        let on = edge == e
        let size = e.isVertical ? CGSize(width: 7, height: 34) : CGSize(width: 34, height: 7)
        let align: Alignment = [.left: .leading, .right: .trailing, .top: .top, .bottom: .bottom][e]!
        return Capsule()
            .fill(on ? Color.white : Color.white.opacity(0.32))
            .frame(width: size.width, height: size.height)
            .shadow(color: on ? .white.opacity(0.6) : .clear, radius: 5)
            .scaleEffect(on ? 1.12 : 1)
            .padding(e.isVertical ? 10 : 0)
            .padding(.top, e == .top ? 18 : 0)
            .padding(.bottom, e == .bottom ? 10 : 0)
            .contentShape(Rectangle().inset(by: -10))
            .onTapGesture { withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { edge = e } }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: align)
            .animation(.spring(response: 0.35, dampingFraction: 0.7), value: on)
    }
}

enum Wallpaper {
    static let gradient = LinearGradient(
        colors: [Color(red: 0.36, green: 0.22, blue: 0.85), Color(red: 0.86, green: 0.3, blue: 0.62), Color(red: 1.0, green: 0.62, blue: 0.4)],
        startPoint: .topLeading, endPoint: .bottomTrailing)
}

struct IslandPreviewCard: View {
    @ObservedObject var settings: AppSettings
    var fixedPhase: Int? = nil

    /// Playback order: idle → music → expanded player → music → volume → notification → screen recording
    private static let sequence = [0, 1, 4, 1, 2, 3, 5]
    private static let step: TimeInterval = 2.4

    private static func title(_ phase: Int) -> (String, String) {
        switch phase {
        case 1: return ("music.note", L10n.s("Now Playing", tr: "Şimdi Çalıyor", de: "Aktuelle Wiedergabe", fr: "Lecture en cours", es: "En reproducción", ja: "再生中", zh: "正在播放"))
        case 2: return ("speaker.wave.2.fill", L10n.s("Volume HUD", tr: "Ses Göstergesi", de: "Lautstärke-Anzeige", fr: "Volume", es: "Volumen", ja: "音量表示", zh: "音量提示"))
        case 3: return ("bell.badge.fill", L10n.s("Notification", tr: "Bildirim", de: "Mitteilung", fr: "Notification", es: "Notificación", ja: "通知", zh: "通知"))
        case 4: return ("rectangle.expand.vertical", L10n.s("Expanded Panel", tr: "Genişlemiş Panel", de: "Erweitertes Panel", fr: "Panneau étendu", es: "Panel ampliado", ja: "拡張パネル", zh: "展开面板"))
        case 5: return ("record.circle", L10n.s("Screen Recording", tr: "Ekran Kaydı", de: "Bildschirmaufnahme", fr: "Enregistrement", es: "Grabación", ja: "画面収録", zh: "屏幕录制"))
        default: return ("capsule.fill", L10n.s("Idle", tr: "Boşta", de: "Ruhezustand", fr: "Repos", es: "Inactivo", ja: "待機", zh: "空闲"))
        }
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: Self.step)) { ctx in
            let i = Int(ctx.date.timeIntervalSinceReferenceDate / Self.step) % Self.sequence.count
            let phase = fixedPhase ?? Self.sequence[i]
            VStack(spacing: 10) {
                screen(phase: phase)
                if fixedPhase == nil { caption(phase: phase, index: i) }
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// A tiny display: dark bezel, wallpaper, menu bar, a ghost window and a dock — with the island on top.
    private func screen(phase: Int) -> some View {
        GeometryReader { g in
            ZStack(alignment: .top) {
                Wallpaper.gradient
                    // Işıklar boyutu etkilemesin diye overlay'de: ZStack'i büyütüp içeriği yukarı itiyorlardı.
                    .overlay {
                        Circle().fill(RadialGradient(colors: [.white.opacity(0.2), .clear], center: .center, startRadius: 0, endRadius: 140)).frame(width: 140*2, height: 140*2).offset(x: -g.size.width * 0.32, y: 70)
                        Circle().fill(RadialGradient(colors: [Color.cyan.opacity(0.28), .clear], center: .center, startRadius: 0, endRadius: 125)).frame(width: 125*2, height: 125*2).offset(x: g.size.width * 0.34, y: 100)
                    }
                    .clipped()

                // Ghost window
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(.white.opacity(0.16))
                    .overlay(alignment: .topLeading) {
                        HStack(spacing: 3) {
                            ForEach([Color.red, .yellow, .green], id: \.self) { Circle().fill($0.opacity(0.85)).frame(width: 5, height: 5) }
                        }.padding(6)
                    }
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(.white.opacity(0.22), lineWidth: 0.5))
                    .frame(width: g.size.width * 0.46, height: g.size.height * 0.42)
                    .offset(x: g.size.width * 0.04, y: g.size.height * 0.3)

                // Menu bar
                HStack(spacing: 10) {
                    Image(systemName: "apple.logo")
                    Text("Finder").fontWeight(.semibold)
                    Text(L10n.s("File", tr: "Dosya", de: "Ablage", fr: "Fichier", es: "Archivo", ja: "ファイル", zh: "文件"))
                    Text(L10n.s("Edit", tr: "Düzen", de: "Bearbeiten", fr: "Édition", es: "Edición", ja: "編集", zh: "编辑"))
                    Text(L10n.s("View", tr: "Görünüm", de: "Darstellung", fr: "Présentation", es: "Visualización", ja: "表示", zh: "显示"))
                    Spacer()
                    Image(systemName: "battery.100percent")
                    Image(systemName: "wifi")
                    Text("12:41")
                }
                .font(.system(size: 8.5))
                .foregroundStyle(.white.opacity(0.92))
                .padding(.horizontal, 10)
                .frame(height: 16)
                .frame(maxWidth: .infinity)
                .background(.black.opacity(0.14))

                // Dock
                HStack(spacing: 5) {
                    ForEach(Array([Color.blue, .orange, .green, .pink, .purple, .teal].enumerated()), id: \.offset) { _, c in
                        RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                            .fill(LinearGradient(colors: [c.opacity(0.95), c.opacity(0.6)], startPoint: .top, endPoint: .bottom))
                            .frame(width: 13, height: 13)
                    }
                }
                .padding(.horizontal, 7).padding(.vertical, 4)
                .background(Capsule().fill(.white.opacity(0.2)))
                .overlay(Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 0.5))
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 6)

                MiniSideHUD(edge: settings.hudEdge, visible: phase == 2)
                    .frame(width: g.size.width, height: g.size.height)

                MiniIsland(style: settings.style, phase: phase,
                           scale: min(0.72, (g.size.width - 28) / CGFloat(max(settings.expandedWidth, 400))),
                           settings: settings)
                    .padding(.top, settings.style == .notch ? 0 : 16)
            }
            .frame(width: g.size.width, height: g.size.height)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.16), Color(white: 0.04)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 0.8))
        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(.black).shadow(color: .black.opacity(0.22), radius: 14, y: 8))
        .frame(height: 188)
    }

    private func caption(phase: Int, index: Int) -> some View {
        let (symbol, name) = Self.title(phase)
        return HStack(spacing: 10) {
            Label(name, systemImage: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .labelStyle(.titleAndIcon)
                .contentTransition(.opacity)
                .id(phase)
            Spacer()
            HStack(spacing: 4) {
                ForEach(0..<Self.sequence.count, id: \.self) { n in
                    Capsule()
                        .fill(Color.primary.opacity(n == index ? 0.55 : 0.15))
                        .frame(width: n == index ? 14 : 5, height: 5)
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: index)
        }
        .padding(.horizontal, 6)
        .animation(.easeInOut(duration: 0.25), value: phase)
    }
}

/// Uygulamadaki yan ses göstergesinin (ekran kenarındaki cam çubuk) küçük kopyası.
struct MiniSideHUD: View {
    let edge: HUDEdge
    let visible: Bool
    private let value: CGFloat = 0.62

    var body: some View {
        let vertical = edge.isVertical
        let long: CGFloat = 96, thick: CGFloat = 24
        let bar = ZStack(alignment: vertical ? .bottom : .leading) {
            Color.black.opacity(0.35)
            Rectangle().fill(Color.white.gradient)
                .frame(width: vertical ? nil : long * value, height: vertical ? long * value : nil)
            Image(systemName: "speaker.wave.3.fill", variableValue: Double(value))
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(.black.opacity(0.62))
                .frame(width: vertical ? thick : 26, height: vertical ? 26 : thick)
        }
        .frame(width: vertical ? thick : long, height: vertical ? long : thick)
        .clipShape(Capsule(style: .continuous))
        .overlay(Capsule(style: .continuous).strokeBorder(.white.opacity(0.25), lineWidth: 0.8))
        .shadow(color: .black.opacity(0.25), radius: 8, y: 4)

        let label = Text("62")
            .font(.system(size: 10, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.4), radius: 3)

        let stack = Group {
            if vertical { VStack(spacing: 5) { label; bar } } else { HStack(spacing: 6) { bar; label } }
        }
        let align: Alignment = switch edge { case .left: .leading; case .right: .trailing; case .top: .top; case .bottom: .bottom }
        let hidden: CGSize = switch edge {
        case .left: CGSize(width: -60, height: 0)
        case .right: CGSize(width: 60, height: 0)
        case .top: CGSize(width: 0, height: -60)
        case .bottom: CGSize(width: 0, height: 60)
        }
        return stack
            .padding(edge == .top ? 26 : 12)
            .offset(visible ? .zero : hidden)
            .blur(radius: visible ? 0 : 4)
            .opacity(visible ? 1 : 0)
            .scaleEffect(visible ? 1 : 0.86)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: align)
            .animation(visible ? .spring(response: 0.46, dampingFraction: 0.78) : .spring(response: 0.42, dampingFraction: 0.95), value: visible)
    }
}

/// Önizleme için ölçeklenmiş, kendi kendine oynayan ada (uygulamanın güncel görünümüyle).
/// phase: 0 boşta, 1 müzik, 2 ses (ada boşta, yan gösterge çıkar), 3 bildirim, 4 genişlemiş oynatıcı, 5 ekran kaydı
struct MiniIsland: View {
    let style: IslandStyle
    let phase: Int
    let scale: CGFloat
    let settings: AppSettings?

    private var base: CGSize {
        CGSize(width: settings?.compactWidth ?? 130, height: settings?.compactHeight ?? 30)
    }
    private var wing: CGFloat { CGFloat(settings?.wingScale ?? 1) }
    private var radius: CGFloat { CGFloat(settings?.cornerRadius ?? 34) }
    private let accent = Color(red: 1, green: 0.3, blue: 0.5)

    private var size: CGSize {
        let b = base
        switch phase {
        case 1: return CGSize(width: b.width + 2 * (b.height + 16) * wing, height: b.height)
        case 3: return CGSize(width: max(b.width + 250, 430), height: max(76, b.height + 46))
        case 4: return CGSize(width: max(b.width + 230, CGFloat(settings?.expandedWidth ?? 560)), height: b.height + 148)
        case 5: return CGSize(width: b.width + 2 * max(84 * wing, 92), height: b.height)
        default: return b
        }
    }

    private var shape: IslandShape {
        switch style {
        case .notch:
            if phase == 4 { return IslandShape(flare: 14, topRadius: 0, bottomRadius: radius) }
            if phase == 3 { return IslandShape(flare: 10, topRadius: 0, bottomRadius: min(radius, 26)) }
            return IslandShape(flare: 6, topRadius: 0, bottomRadius: min(13, size.height / 2.4))
        case .island:
            if phase == 4 { return IslandShape(flare: 0, topRadius: radius, bottomRadius: radius) }
            let r = phase == 3 ? min(size.height / 2, 34) : size.height / 2
            return IslandShape(flare: 0, topRadius: r, bottomRadius: r)
        }
    }

    var body: some View {
        let s = size
        let top: CGFloat = style == .island ? CGFloat(settings?.topMargin ?? 6) : 0
        let anim = settings?.islandAnimation ?? .island
        ZStack(alignment: .top) {
            shape.fill(.black)
            // Genişlemiş oynatıcıda şarkı rengindeki iç ışıma
            if phase == 4 {
                RadialGradient(colors: [accent.opacity(0.35), .clear], center: .bottomLeading, startRadius: 0, endRadius: s.width * 0.6)
                    .transition(.opacity)
            }
            content
                .frame(width: s.width, height: s.height, alignment: .top)
        }
        .frame(width: s.width, height: s.height)
        .clipShape(shape)
        .overlay(shape.stroke(.white.opacity(settings?.showBorder == true && phase > 0 ? 0.2 : 0), lineWidth: 1))
        .background(shape.fill(.black)
            .shadow(color: phase == 4 ? accent.opacity(0.45) : .black.opacity(settings?.showShadow == false ? 0 : (phase == 3 ? 0.4 : 0.15)),
                    radius: phase >= 3 ? 18 : 4, y: 6))
        .padding(.top, top)
        .scaleEffect(scale, anchor: .top)
        .frame(width: s.width * scale, height: (s.height + top) * scale, alignment: .top)
        .animation(anim, value: phase)
        .animation(anim, value: style)
        .animation(anim, value: s)
    }

    private var art: LinearGradient {
        LinearGradient(colors: [Color(red: 1, green: 0.55, blue: 0.3), accent, Color(red: 0.6, green: 0.3, blue: 1)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    @ViewBuilder private var content: some View {
        let inset: CGFloat = style == .notch ? 18 : max(12, base.height * 0.3)
        let h = base.height
        switch phase {
        case 1:
            HStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(art)
                    .frame(width: h - 10, height: h - 10)
                Spacer()
                EqualizerView(color: accent, isPlaying: true, bars: 4, barWidth: 3, reactive: false).frame(width: 18, height: 14)
            }
            .padding(.horizontal, inset)
            .frame(height: h)
            .transition(.islandContent)
        case 3:
            HStack(spacing: 12) {
                NotificationIcon(image: nil, size: 40)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Ece").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                        Spacer()
                        Text(L10n.t(.now).lowercased()).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.45))
                    }
                    Text(L10n.s("Coming to the game tonight? ⚽️ Let’s meet at the pitch at 8.", tr: "Akşam maça geliyor musun? ⚽️ Saat 8'de sahada buluşalım.", de: "Kommst du heute Abend zum Spiel? ⚽️ Treffen wir uns um 8 auf dem Platz.", fr: "Tu viens au match ce soir ? ⚽️ Rendez-vous à 20 h sur le terrain.", es: "¿Vienes al partido esta noche? ⚽️ Quedamos a las 8 en el campo.", ja: "今夜の試合、来る？⚽️ 8時にグラウンドで会おう。", zh: "今晚来看比赛吗？⚽️ 8点球场见。"))
                        .font(.system(size: 13)).foregroundStyle(.white.opacity(0.78))
                        .lineLimit(2)
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, 20)
            .frame(maxHeight: .infinity)
            .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.82, anchor: .top)).animation(.spring(response: 0.42, dampingFraction: 0.78).delay(0.1)),
                                    removal: .opacity.combined(with: .scale(scale: 0.85, anchor: .top))))
        case 4:
            expanded(inset: inset, h: h)
                .transition(.islandContent)
        case 5:
            HStack {
                HStack(spacing: 6) {
                    Circle().fill(Color.red).frame(width: 9, height: 9).shadow(color: .red.opacity(0.8), radius: 4)
                    Text(L10n.t(.recordingActive)).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
                }
                Spacer()
                Text("0:12")
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Color(red: 1, green: 0.35, blue: 0.35))
            }
            .padding(.horizontal, inset)
            .frame(height: h)
            .transition(.islandContent)
        default:
            Color.clear
        }
    }

    /// Uygulamadaki genişlemiş müzik sekmesinin küçük kopyası: cam sekmeler, kapak, ilerleme, cam kaydırıcılar.
    private func expanded(inset: CGFloat, h: CGFloat) -> some View {
        VStack(spacing: 0) {
            // Üst satır: cam sekme şeridi + hava / pil
            HStack(spacing: 0) {
                HStack(spacing: 4) {
                    ForEach(Array(["music.note", "quote.bubble.fill", "sun.horizon.fill", "square.grid.2x2.fill",
                                   "tray.full.fill", "doc.on.clipboard.fill", "bell.fill"].enumerated()), id: \.offset) { i, sym in
                        Image(systemName: sym)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(i == 0 ? 1 : 0.55))
                            .frame(width: 26, height: 22)
                            .background(Capsule().fill(.white.opacity(i == 0 ? 0.16 : 0)))
                    }
                }
                .padding(3)
                .background(Capsule().fill(.white.opacity(0.08)))
                .glassRim()
                Spacer(minLength: 8)
                HStack(spacing: 8) {
                    Label("14°", systemImage: "cloud.sun.fill")
                        .symbolRenderingMode(.multicolor)
                    Text("87%")
                    BatteryGlyph(level: 87, charging: false)
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .labelStyle(.titleAndIcon)
                .lineLimit(1)
                .fixedSize()
            }
            .frame(height: 28)
            .padding(.top, 8)

            // Şimdi çalıyor
            HStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(art)
                    .overlay(Image(systemName: "music.note").font(.system(size: 26, weight: .semibold)).foregroundStyle(.white.opacity(0.85)))
                    .frame(width: 72, height: 72)
                    .shadow(color: accent.opacity(0.4), radius: 10, y: 4)
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(L10n.t(.previewSongTitle)).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                        Spacer()
                        EqualizerView(color: accent, isPlaying: true, bars: 5, barWidth: 3, reactive: false).frame(width: 24, height: 12)
                    }
                    HStack(spacing: 6) {
                        Text(L10n.t(.previewArtistName)).foregroundStyle(.white.opacity(0.55))
                        Text("Spotify").font(.system(size: 10, weight: .bold)).foregroundStyle(.green)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Capsule().fill(.green.opacity(0.18)))
                    }
                    .font(.system(size: 13))
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.18))
                        Capsule().fill(LinearGradient(colors: [accent, .white], startPoint: .leading, endPoint: .trailing))
                            .frame(width: 120)
                    }
                    .frame(height: 6)
                    .padding(.top, 9)
                    HStack {
                        Text("1:01"); Spacer(); Text("-2:48")
                    }
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.45))
                }
            }
            .padding(.top, 12)

            // Kontroller
            HStack(spacing: 0) {
                miniSlider(icon: "speaker.wave.2.fill", value: 0.55)
                Spacer(minLength: 10)
                HStack(spacing: 30) {
                    Image(systemName: "backward.fill")
                    Image(systemName: "pause.fill").font(.system(size: 21))
                    Image(systemName: "forward.fill")
                }
                .font(.system(size: 16))
                .foregroundStyle(.white)
                Spacer(minLength: 10)
                miniSlider(icon: "sun.max.fill", value: 0.4)
            }
            .frame(height: 28)
            .padding(.top, 10)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, inset + 10)
    }

    private func miniSlider(icon: String, value: CGFloat) -> some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Color.white.opacity(0.1)
                Rectangle().fill(.white).frame(width: g.size.width * value)
                Image(systemName: icon).font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.black.opacity(0.7))
                    .padding(.leading, 11)
            }
            .clipShape(Capsule(style: .continuous))
            .glassRim()
        }
        .frame(maxWidth: 120)
    }
}

// MARK: - Kilit ekranı önizleme kartı

struct LockPreviewCard: View {
    @ObservedObject var settings: AppSettings
    private let cardHeight: CGFloat = 260

    var body: some View {
        GeometryReader { g in
            let k = g.size.width / 1440 * 2.2          // ekranı küçültme oranı
            let scale = CGFloat(settings.lockCardScale) * k
            let w = CGFloat(settings.lockWidgetWidth) * scale
            let corner = CGFloat(settings.lockWidgetCorner) * scale
            ZStack(alignment: .top) {
                Wallpaper.gradient
                    // Işıklar boyutu etkilemesin diye overlay'de: ZStack'i büyütüp içeriği yukarı itiyorlardı.
                    .overlay {
                        Circle().fill(RadialGradient(colors: [.white.opacity(0.2), .clear], center: .center, startRadius: 0, endRadius: 130)).frame(width: 130*2, height: 130*2).offset(x: -110, y: 40)
                        Circle().fill(RadialGradient(colors: [Color.cyan.opacity(0.3), .clear], center: .center, startRadius: 0, endRadius: 120)).frame(width: 120*2, height: 120*2).offset(x: 130, y: 150)
                    }
                    .clipped()
                VStack(spacing: 0) {
                    if settings.lockShowIsland {
                        Capsule().fill(.black).frame(width: 64, height: 15).padding(.top, 5)
                    } else {
                        Color.clear.frame(height: 20)
                    }
                    Text(L10n.t(.previewDate)).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                        .padding(.top, 6)
                    Text("09:41").font(.system(size: 46, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.92))
                }
                if settings.lockScreenWidget {
                    miniWidget(width: w, corner: corner, scale: scale)
                        .position(x: g.size.width / 2, y: cardHeight * CGFloat(settings.lockWidgetVertical))
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                }
                // Parola alanı
                Capsule().fill(.white.opacity(0.25)).frame(width: 90, height: 14)
                    .position(x: g.size.width / 2, y: cardHeight - 22)
            }
        }
        .frame(height: cardHeight)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: settings.lockWidgetVertical)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: settings.lockWidgetScale)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: settings.lockWidgetWidth)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: settings.lockScreenWidget)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: settings.lockShowIsland)
    }

    private func miniWidget(width: CGFloat, corner: CGFloat, scale: CGFloat) -> some View {
        let tint = settings.accentTheme.color ?? .pink
        return VStack(spacing: 8 * scale) {
            HStack(spacing: 10 * scale) {
                RoundedRectangle(cornerRadius: 14 * scale, style: .continuous)
                    .fill(LinearGradient(colors: [.orange, .pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 62 * scale, height: 62 * scale)
                VStack(alignment: .leading, spacing: 5 * scale) {
                    Capsule().fill(.white).frame(width: 120 * scale, height: 11 * scale)
                    Capsule().fill(.white.opacity(0.55)).frame(width: 80 * scale, height: 9 * scale)
                }
                Spacer(minLength: 0)
            }
            Capsule().fill(.white.opacity(0.3)).frame(height: 4 * scale)
                .overlay(alignment: .leading) { Capsule().fill(.white).frame(width: 120 * scale, height: 4 * scale) }
                .padding(.top, 6 * scale)
            HStack(spacing: 20 * scale) {
                Circle().fill(.white.opacity(0.2)).frame(width: 40 * scale)
                Circle().fill(tint.opacity(0.6)).frame(width: 54 * scale)
                Circle().fill(.white.opacity(0.2)).frame(width: 40 * scale)
            }
        }
        .padding(20 * scale)
        .frame(width: width)
        .glassSurface(settings.lockGlassStyle, tint: tint, intensity: settings.lockGlassTint, cornerRadius: corner)
        .glassRim(cornerRadius: corner)
        .background {
            if settings.lockGlow {
                RoundedRectangle(cornerRadius: corner).fill(tint).blur(radius: 24).opacity(0.5).offset(y: 6)
            }
        }
    }
}

/// Tüm şarkılara özel söz kaydırmalarını ([ ] ile yapılanlar) ve genel zamanlamayı varsayılana döndürür.
private struct ResetSyncRow: View {
    @ObservedObject var settings: AppSettings
    let media: MediaController
    @State private var done = false

    var body: some View {
        SettingsRow(symbol: "arrow.counterclockwise", color: .gray, title: L10n.t(.resetSyncTitle),
                    subtitle: L10n.t(.resetSyncSubtitle)) {
            Button {
                media.resetAllTrackOffsets()
                settings.lyricsOffset = 0.25
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { done = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    withAnimation(.easeOut(duration: 0.3)) { done = false }
                }
            } label: {
                Label(done ? L10n.t(.resetDone) : L10n.t(.reset), systemImage: done ? "checkmark" : "arrow.counterclockwise")
                    .contentTransition(.symbolEffect(.replace))
                    .frame(minWidth: 84)
            }
            .controlSize(.small)
            .disabled(done)
        }
    }
}
