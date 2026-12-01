import SwiftUI
import AppKit

final class SettingsWindowController {
    private let model: IslandViewModel
    private var window: NSWindow?
    private var keyMonitor: Any?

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
            w.title = "RuneIsland Ayarları"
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
        case .appearance: return "Görünüm"
        case .size: return "Boyut ve Şekil"
        case .animation: return "Animasyon"
        case .trackpad: return "Trackpad"
        case .tabs: return "Sekmeler"
        case .lockScreen: return "Kilit Ekranı"
        case .lyrics: return "Şarkı Sözleri"
        case .calendar: return "Takvim ve Hava"
        case .activities: return "Canlı Etkinlikler"
        case .notifications: return "Bildirimler"
        case .music: return "Müzik"
        case .general: return "Genel"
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
    @State private var page: SettingsPage?

    var body: some View {
        ZStack {
            if let page {
                ScrollView {
                    SettingsPageView(page: page, model: model, settings: settings, watcher: model.notifications) {
                        withAnimation(.spring(response: 0.42, dampingFraction: 0.96)) { self.page = nil }
                    }
                }
                .transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .trailing)))
                .zIndex(1)
            } else {
                ScrollView {
                    SettingsHome(model: model, settings: settings, watcher: model.notifications) { p in
                        withAnimation(.spring(response: 0.42, dampingFraction: 0.96)) { page = p }
                    }
                }
                .transition(.asymmetric(insertion: .move(edge: .leading).combined(with: .opacity),
                                        removal: .move(edge: .leading).combined(with: .opacity)))
            }
        }
        .frame(minWidth: 420, maxWidth: .infinity, minHeight: 540, maxHeight: .infinity)
        .background(SettingsBackdrop())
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
        case .notifications: return watcher.isTrusted ? (settings.showNotifications ? "Açık" : "Kapalı") : "İzin gerekli"
        case .music: return settings.mediaSource.title
        case .trackpad: return settings.trackpadGestures ? "Hareketler açık" : nil
        case .lockScreen: return settings.lockScreenWidget ? "Açık" : "Kapalı"
        case .tabs: return "\(model.visibleTabs.count) sekme"
        case .general: return updater.availableRelease != nil ? "Yeni sürüm" : nil
        default: return nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            HStack(alignment: .firstTextBaseline) {
                Text("RuneIsland")
                    .font(.system(size: 30, weight: .bold))
                Spacer()
                Text("Sürüm \(appVersion)")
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

            SettingsSection(footer: "Ayarlara adadaki ⚙︎ düğmesinden ya da adaya sağ tıklayarak ulaşabilirsin.") {
                NavigationRow(symbol: SettingsPage.general.symbol, color: SettingsPage.general.color,
                              title: SettingsPage.general.title) { open(.general) }
            }

            SettingsSection {
                Button {
                    NSApp.terminate(nil)
                } label: {
                    Text("RuneIsland'dan Çık")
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
                        Text("Ayarlar").font(.system(size: 14))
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
            SettingsSection(header: "Stil",
                            footer: "Çentik, ekranın üst kenarından sarkar. Dynamic Island ise iPhone'daki gibi yüzen bir hap gibi açılır.") {
                HStack(spacing: 16) {
                    ForEach(IslandStyle.allCases) { style in
                        StyleOption(style: style, selected: settings.style == style)
                            .onTapGesture { withAnimation(.island) { settings.style = style } }
                    }
                }
                .padding(16)
            }
            SettingsSection(header: "Tema Rengi",
                            footer: "Ekolayzer, ses çubuğu ve kilit ekranı widget'ı bu rengi kullanır.") {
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
            SettingsSection(header: "Detaylar") {
                ToggleRow(symbol: "shadow", color: .gray, title: "Gölge", subtitle: "Açıkken adanın altında yumuşak gölge",
                          isOn: $settings.showShadow)
                RowDivider()
                ToggleRow(symbol: "circle.dashed", color: .teal, title: "Kenar Parıltısı", subtitle: "İnce, cam gibi bir çerçeve",
                          isOn: $settings.showBorder)
                RowDivider()
                ToggleRow(symbol: "paintpalette.fill", color: .orange, title: "Renkli Göstergeler",
                          subtitle: "Parlaklık sarı görünür", isOn: $settings.colorfulHUD)
            }
        }
    }

    // Boyut ve şekil
    private var size: some View {
        VStack(alignment: .leading, spacing: 24) {
            IslandPreviewCard(settings: settings)
            SettingsSection(header: "Kompakt ada",
                            footer: model.geometry.hasNotch
                                ? "Çentikli ekranlarda kompakt ada çentiğin boyutunu kullanır; kanat genişliği yine uygulanır."
                                : "Ada boştayken ve canlı etkinliklerde bu boyutları kullanır.") {
                SliderRow(symbol: "arrow.left.and.right", color: .indigo, title: "Genişlik",
                          value: $settings.compactWidth, range: 90...280) { "\(Int($0)) pt" }
                RowDivider()
                SliderRow(symbol: "arrow.up.and.down", color: .indigo, title: "Yükseklik",
                          value: $settings.compactHeight, range: 24...46) { "\(Int($0)) pt" }
                RowDivider()
                SliderRow(symbol: "arrow.left.and.right.square", color: .blue, title: "Kanat Genişliği",
                          value: $settings.wingScale, range: 0.7...1.5) { "\(Int(($0 * 100).rounded()))%" }
            }
            SettingsSection(header: "Genişlemiş ada") {
                SliderRow(symbol: "rectangle.expand.vertical", color: .purple, title: "Genişlik",
                          value: $settings.expandedWidth, range: 460...760) { "\(Int($0)) pt" }
                RowDivider()
                SliderRow(symbol: "app.fill", color: .pink, title: "Köşe Yuvarlaklığı",
                          value: $settings.cornerRadius, range: 14...56) { "\(Int($0))" }
                RowDivider()
                SliderRow(symbol: "arrow.down.to.line", color: .teal, title: "Üst Boşluk",
                          value: $settings.topMargin, range: 0...28) { "\(Int($0)) pt" }
            }
            SettingsSection {
                NavigationRow(symbol: "rectangle.expand.vertical", color: .indigo, title: "Genişlemiş adayı göster") {
                    model.demo(.expanded)
                }
                RowDivider()
                NavigationRow(symbol: "arrow.counterclockwise", color: .gray, title: "Varsayılana Dön") {
                    withAnimation(.island) { settings.resetSize() }
                }
            }
        }
    }

    // Animasyon
    private var animation: some View {
        VStack(alignment: .leading, spacing: 24) {
            IslandPreviewCard(settings: settings)
            SettingsSection(header: "Hareket", footer: "Esneklik arttıkça ada açılırken daha çok zıplar.") {
                SliderRow(symbol: "hare.fill", color: .purple, title: "Hız",
                          value: $settings.animationSpeed, range: 0.5...1.8) { String(format: "%.1f×", $0) }
                RowDivider()
                SliderRow(symbol: "waveform.path", color: .pink, title: "Esneklik",
                          value: $settings.bounce, range: 0...0.5) { "\(Int(($0 * 200).rounded()))%" }
                RowDivider()
                SliderRow(symbol: "timer", color: .orange, title: "Üzerine Gelme Gecikmesi",
                          value: $settings.hoverDelay, range: 0...0.8) { String(format: "%.2f sn", $0) }
            }
            SettingsSection {
                NavigationRow(symbol: "play.fill", color: .iosGreen, title: "Animasyonu Dene") { model.demo(.expanded) }
                RowDivider()
                NavigationRow(symbol: "arrow.counterclockwise", color: .gray, title: "Varsayılana Dön") {
                    settings.resetAnimation()
                }
            }
        }
    }

    // Trackpad
    private var trackpad: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsSection(header: "İki Parmak Hareketleri",
                            footer: settings.swapGestureAxes
                                ? "İmleç adanın üzerindeyken: iki parmakla sağa/sola kaydır → ses, yukarı/aşağı kaydır → parlaklık."
                                : "İmleç adanın üzerindeyken: iki parmakla yukarı/aşağı kaydır → ses, sağa/sola kaydır → parlaklık. Genişlemiş adada ses veya parlaklık çubuğunun üstünde kaydırırsan o değişir.") {
                ToggleRow(symbol: "hand.draw.fill", color: .teal, title: "Ses ve Parlaklık Hareketleri",
                          isOn: $settings.trackpadGestures)
                RowDivider()
                SliderRow(symbol: "gauge.with.dots.needle.67percent", color: .indigo, title: "Hassasiyet",
                          value: $settings.gestureSensitivity, range: 0.4...2.5) { String(format: "%.1f×", $0) }
                RowDivider()
                ToggleRow(symbol: "arrow.left.arrow.right", color: .orange, title: "Yönleri Değiştir",
                          subtitle: "Ses ↔ parlaklık yönlerini takas et", isOn: $settings.swapGestureAxes)
            }
            SettingsSection(header: "Dokunsal Geri Bildirim",
                            footer: Haptics.shared.isAvailable
                                ? "Ada açılırken, bildirim gelince ve kaydırırken her %10'da trackpad hafifçe titrer."
                                : "Bu Mac'te Force Touch trackpad bulunamadı; titreşim çalışmayabilir.") {
                ToggleRow(symbol: "hand.tap.fill", color: .purple, title: "Trackpad Titreşimi",
                          isOn: $settings.hapticFeedback)
                RowDivider()
                SettingsRow(symbol: "waveform", color: .pink, title: "Güç") {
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
                NavigationRow(symbol: "play.fill", color: .iosGreen, title: "Titreşimi Dene") {
                    Haptics.shared.play(settings.hapticStrength)
                }
            }
        }
    }

    // Canlı etkinlikler
    private var activities: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsSection(header: "Göster",
                            footer: "Birden fazla etkinlik varsa öncelik: ekran kaydı › kronometre › müzik.") {
                ToggleRow(symbol: "music.note", color: .pink, title: "Şu An Çalan",
                          subtitle: "Spotify / Apple Müzik", isOn: $settings.showMusicActivity)
                RowDivider()
                ToggleRow(symbol: "stopwatch.fill", color: .orange, title: "Kronometre", isOn: $settings.showStopwatchActivity)
                RowDivider()
                ToggleRow(symbol: "record.circle", color: .red, title: "Ekran Kaydı",
                          subtitle: "⌘⇧5 ve QuickTime kayıtları", isOn: $settings.showRecordingActivity)
                RowDivider()
                ToggleRow(symbol: "waveform", color: .pink, title: "Müziğe Tepki Veren Çubuklar",
                          subtitle: "Ada ve sözler açıkken gerçek sesi dinler (mor simge yanar)", isOn: $reactiveEqualizer)
                RowDivider()
                ToggleRow(symbol: "camera.viewfinder", color: .iosBlue, title: "Ekran Görüntüsü",
                          subtitle: "Çekince adada önizleme, kopyala ve sürükle", isOn: $settings.showScreenshotActivity)
                RowDivider()
                ToggleRow(symbol: "speaker.wave.2.fill", color: .iosBlue, title: "Ses Göstergesi", isOn: $settings.showVolumeHUD)
                RowDivider()
                ToggleRow(symbol: "sun.max.fill", color: .orange, title: "Parlaklık Göstergesi", isOn: $settings.showBrightnessHUD)
                RowDivider()
                ToggleRow(symbol: "rectangle.slash", color: .gray, title: "macOS Göstergesini Gizle",
                          subtitle: "Ses ve parlaklık tuşlarında yalnızca yan çubuk görünür", isOn: $settings.hideSystemHUD)
                RowDivider()
                ToggleRow(symbol: "bolt.fill", color: .iosGreen, title: "Şarj Animasyonu", isOn: $settings.showChargingActivity)
                RowDivider()
                ToggleRow(symbol: "timer", color: .orange, title: "Zamanlayıcı", isOn: $settings.showTimerActivity)
                RowDivider()
                ToggleRow(symbol: "airpodspro", color: .gray, title: "AirPods ve Kulaklıklar",
                          subtitle: "Bağlanınca pil durumu", isOn: $settings.showBluetoothActivity)
                RowDivider()
                ToggleRow(symbol: "moon.fill", color: .indigo, title: "Rahatsız Etme",
                          subtitle: "Açılıp kapanınca göster; açıkken bildirimleri gizle", isOn: $settings.showFocusActivity)
            }
            SettingsSection(footer: FocusMonitor.hasFileAccess
                            ? "Rahatsız Etme algılaması açık."
                            : "macOS, Rahatsız Etme durumunu yalnızca Tam Disk Erişimi olan uygulamalara gösterir. Listeye + ile RuneIsland'ı ekleyip açın.") {
                NavigationRow(symbol: FocusMonitor.hasFileAccess ? "checkmark.shield.fill" : "lock.shield.fill",
                              color: FocusMonitor.hasFileAccess ? .iosGreen : .orange,
                              title: FocusMonitor.hasFileAccess ? "Rahatsız Etme İzni Verildi" : "Rahatsız Etme İçin İzin Ver") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
            SettingsSection(header: "Konum", footer: "Ses ve parlaklık çubuğu seçtiğin kenarın tam ortasında açılır.") {
                HUDEdgePicker(edge: $settings.hudEdge) { model.demo(.hud(.volume)) }
            }
            SettingsSection(header: "Süre") {
                SliderRow(symbol: "clock.fill", color: .gray, title: "Gösterge Süresi",
                          value: $settings.hudDuration, range: 0.8...4) { String(format: "%.1f sn", $0) }
            }
        }
    }

    // Bildirimler
    private var notifications: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsSection(header: "İzin",
                            footer: "macOS diğer uygulamaların bildirimlerini doğrudan paylaşmaz. RuneIsland, ekrana gelen bildirim afişlerini Erişilebilirlik izniyle okuyup adada kısaca gösterir. Hiçbir veri cihazından çıkmaz.") {
                SettingsRow(symbol: watcher.isTrusted ? "checkmark.shield.fill" : "lock.shield.fill",
                            color: watcher.isTrusted ? .iosGreen : .orange,
                            title: "Erişilebilirlik",
                            subtitle: watcher.isTrusted ? "İzin verildi" : "İzin gerekli") {
                    if !watcher.isTrusted {
                        Button("İzin Ver") { watcher.requestPermission() }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                    }
                }
            }
            SettingsSection(header: "Gösterim") {
                ToggleRow(symbol: "bell.badge.fill", color: .red, title: "Bildirimleri Adada Göster",
                          isOn: $settings.showNotifications)
                RowDivider()
                ToggleRow(symbol: "rectangle.badge.xmark", color: .orange, title: "macOS Afişini Kapat",
                          subtitle: "Ada gösterince sağ üstteki afiş kapanır, ama macOS bildirimi Bildirim Merkezi'nden de siler",
                          isOn: $settings.hideSystemBanners)
                RowDivider()
                SliderRow(symbol: "clock.fill", color: .gray, title: "Gösterim Süresi",
                          value: $settings.notificationDuration, range: 2...10) { String(format: "%.0f sn", $0) }
            }
            SettingsSection(footer: "İpucu: Sağ üstteki sistem afişini istemiyorsan Sistem Ayarları › Bildirimler'den uygulamanın stilini \"Geçici\" yapabilirsin.") {
                NavigationRow(symbol: "bell.and.waves.left.and.right.fill", color: .red, title: "Bildirimi Dene") {
                    model.demo(.notification)
                }
                RowDivider()
                NavigationRow(symbol: "trash.fill", color: .gray, title: "Geçmişi Temizle",
                              value: "\(watcher.history.count)") { watcher.clearHistory() }
            }
        }
    }

    // Sekmeler
    private var tabsPage: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsSection(header: "Genişlemiş Adada Göster",
                            footer: "Kapattığın sekmeler genişlemiş adanın üstündeki sekme çubuğunda görünmez.") {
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
            SettingsSection(header: "Pano", footer: "Parola yöneticilerinden kopyalanan gizli öğeler kaydedilmez. Geçmiş yalnızca bellekte tutulur.") {
                ToggleRow(symbol: "doc.on.clipboard.fill", color: .gray, title: "Pano Geçmişini Kaydet",
                          isOn: $settings.clipboardHistory)
                RowDivider()
                NavigationRow(symbol: "trash.fill", color: .gray, title: "Pano Geçmişini Temizle",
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
            SettingsSection(header: "Kilit Ekranında",
                            footer: "Mac kilitliyken çalan şarkı Liquid Glass bir kartta görünür. Karttaki 💬 düğmesine ya da kapağa dokununca kart büyür ve canlı sözler akar.") {
                ToggleRow(symbol: "lock.rectangle.stack.fill", color: .indigo, title: "Şu An Çalan Widget'ı",
                          isOn: $settings.lockScreenWidget)
                RowDivider()
                ToggleRow(symbol: "capsule.fill", color: .black, title: "Dynamic Island",
                          subtitle: "Ada kilit ekranında da görünür", isOn: $settings.lockShowIsland)
                RowDivider()
                ToggleRow(symbol: "quote.bubble.fill", color: .pink, title: "Büyütünce Sözleri Göster",
                          isOn: $settings.lockShowLyrics)
                RowDivider()
                ToggleRow(symbol: "moon.stars.fill", color: .indigo, title: "Sözlerde Uyku Modu",
                          subtitle: "20 sn dokunulmazsa ekran kararır, yalnızca söylenen satır parlar",
                          isOn: $settings.lockLyricsSleep)
                RowDivider()
                ToggleRow(symbol: "cloud.sun.fill", color: .teal, title: "Hava, Takvim ve Pil",
                          isOn: $settings.lockShowInfo)
            }
            SettingsSection(header: "Boyut ve Konum") {
                SliderRow(symbol: "plus.magnifyingglass", color: .indigo, title: "Boyut",
                          value: $settings.lockWidgetScale, range: 0.75...1.4) { "\(Int(($0 * 100).rounded()))%" }
                RowDivider()
                SliderRow(symbol: "arrow.left.and.right", color: .blue, title: "Genişlik",
                          value: $settings.lockWidgetWidth, range: 360...560) { "\(Int($0)) pt" }
                RowDivider()
                SliderRow(symbol: "app.fill", color: .pink, title: "Köşe Yuvarlaklığı",
                          value: $settings.lockWidgetCorner, range: 16...52) { "\(Int($0))" }
                RowDivider()
                SliderRow(symbol: "arrow.up.and.down", color: .teal, title: "Dikey Konum",
                          value: $settings.lockWidgetVertical, range: 0.3...0.85) { v in
                    v < 0.45 ? "Üst" : (v < 0.62 ? "Orta" : "Alt")
                }
            }
            SettingsSection(header: "Cam") {
                SettingsRow(symbol: "drop.fill", color: .cyan, title: "Cam Stili") {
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
                SliderRow(symbol: "paintpalette.fill", color: .orange, title: "Renk Yoğunluğu",
                          value: $settings.lockGlassTint, range: 0...0.8) { "\(Int(($0 * 125).rounded()))%" }
                RowDivider()
                ToggleRow(symbol: "light.max", color: .yellow, title: "Kapak Işıltısı",
                          subtitle: "Camın arkasında albüm renginde ışık", isOn: $settings.lockGlow)
            }
            SettingsSection(header: "Kilit Açma") {
                ToggleRow(symbol: "lock.open.fill", color: .gray, title: "Kilit Açma Animasyonu",
                          subtitle: "Mac açılınca adada kilit açılır", isOn: $settings.showUnlockAnimation)
            }
            SettingsSection(footer: "Önizleme widget'ı 8 saniyeliğine masaüstünde gösterir; büyütmeyi orada deneyebilirsin.") {
                NavigationRow(symbol: "eye.fill", color: .indigo, title: "Widget'ı Önizle") { model.previewLockScreen?() }
                RowDivider()
                NavigationRow(symbol: "lock.open.fill", color: .gray, title: "Kilit açmayı dene") { model.demo(.unlock) }
                RowDivider()
                NavigationRow(symbol: "arrow.counterclockwise", color: .gray, title: "Varsayılana Dön") {
                    withAnimation(.island) { settings.resetLockWidget() }
                }
            }
        }
    }

    // Sözler
    private var lyricsPage: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsSection(header: "Sözler",
                            footer: "Sözler LRCLIB'den (lrclib.net, ücretsiz ve açık söz veritabanı) getirilir. Bunun için yalnızca şarkı adı, sanatçı, albüm ve süre gönderilir.") {
                ToggleRow(symbol: "quote.bubble.fill", color: .pink, title: "Şarkı Sözlerini Getir", isOn: $settings.showLyrics)
                RowDivider()
                SliderRow(symbol: "metronome.fill", color: .orange, title: "Söz Zamanlaması",
                          value: $settings.lyricsOffset, range: -1.0...1.5) { v in
                    v >= 0 ? String(format: "%.2f sn erken", v) : String(format: "%.2f sn geç", -v)
                }
                RowDivider()
                ResetSyncRow(settings: settings, media: model.media)
                RowDivider()
                ToggleRow(symbol: "arrow.up.left.and.arrow.down.right", color: .indigo, title: "Tam Ekran Aç",
                          subtitle: "Esc ile kapanır · Boşluk: oynat/durdur", isOn: $settings.lyricsFullscreen)
                RowDivider()
                NavigationRow(symbol: "rectangle.inset.filled", color: .purple, title: "Sözleri Büyük Göster") {
                    model.openLyrics?()
                }
            }
        }
    }

    // Takvim ve hava
    private var calendarPage: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsSection(header: "Takvim") {
                SettingsRow(symbol: model.calendar.authorized ? "checkmark.shield.fill" : "calendar",
                            color: model.calendar.authorized ? .iosGreen : .red,
                            title: "Takvim Erişimi",
                            subtitle: model.calendar.authorized ? "İzin verildi" : "İzin gerekli") {
                    if !model.calendar.authorized {
                        Button("İzin Ver") { model.calendar.requestAccess() }
                            .buttonStyle(.borderedProminent).controlSize(.small)
                    }
                }
                RowDivider()
                ToggleRow(symbol: "calendar.badge.clock", color: .red, title: "Sıradaki Etkinlik",
                          subtitle: "Kilit ekranında göster", isOn: $settings.showCalendar)
                RowDivider()
                ToggleRow(symbol: "bell.and.waves.left.and.right.fill", color: .orange, title: "5 Dakika Önce Hatırlat",
                          isOn: $settings.showEventReminders)
            }
            SettingsSection(header: "Hava Durumu",
                            footer: "Hava durumu Open-Meteo'dan alınır; yalnızca yaklaşık konum (2 ondalık basamak) gönderilir.") {
                SettingsRow(symbol: model.weather.isAuthorized ? "checkmark.shield.fill" : "location.fill",
                            color: model.weather.isAuthorized ? .iosGreen : .iosBlue,
                            title: "Konum Erişimi",
                            subtitle: model.weather.isAuthorized ? "İzin verildi" : "İzin gerekli") {
                    if !model.weather.isAuthorized {
                        Button("İzin Ver") { model.weather.requestAccess() }
                            .buttonStyle(.borderedProminent).controlSize(.small)
                    }
                }
                RowDivider()
                ToggleRow(symbol: "cloud.sun.fill", color: .teal, title: "Hava Durumunu Göster",
                          subtitle: "Genişlemiş adada ve kilit ekranında", isOn: $settings.showWeather)
            }
        }
    }

    // Müzik
    private var music: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsSection(header: "Oynatıcı") {
                SettingsRow(symbol: "play.circle.fill", color: .red, title: "Kaynak") {
                    Picker("", selection: $settings.mediaSource) {
                        ForEach(MediaSourcePreference.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                RowDivider()
                ToggleRow(symbol: "paintpalette.fill", color: .teal, title: "Albüm Renklerini Kullan",
                          subtitle: "Ekolayzer kapak rengini alır", isOn: $settings.useAlbumColors)
            }
            SettingsSection(footer: "Spotify ve Müzik'i kontrol etmek için macOS bir kez izin ister.") {
                NavigationRow(symbol: "lock.shield.fill", color: .iosBlue, title: "Otomasyon İzinleri") {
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
            SettingsSection(header: "Etkileşim") {
                ToggleRow(symbol: "cursorarrow.motionlines", color: .indigo, title: "Üzerine Gelince Genişlet",
                          subtitle: "Kapalıyken tıklayarak açılır", isOn: $settings.hoverToExpand)
            }
            SettingsSection(header: "Görünürlük") {
                ToggleRow(symbol: "arrow.up.left.and.arrow.down.right", color: .iosBlue, title: "Tam Ekranda Gizle",
                          subtitle: "Video, oyun ve tam ekran uygulamalarda", isOn: $settings.hideInFullscreen)
                RowDivider()
                ToggleRow(symbol: "eye.slash.fill", color: .gray, title: "Boştayken Gizle",
                          subtitle: "Yalnızca çentiksiz ekranlarda", isOn: $settings.hideWhenIdle)
                RowDivider()
                SettingsRow(symbol: "display", color: .teal, title: "Ekran") {
                    Picker("", selection: $settings.display) {
                        ForEach(DisplayChoice.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
            }
            SettingsSection {
                ToggleRow(symbol: "power", color: .gray, title: "Girişte Başlat", isOn: $settings.launchAtLogin)
                RowDivider()
                NavigationRow(symbol: "sparkles", color: .iosBlue, title: "Kurulum Sihirbazını Aç") {
                    model.openOnboarding?()
                }
            }
            SettingsSection(header: "Sürüm ve Güncellemeler",
                            footer: "Güncellemeler GitHub üzerinden otomatik indirilir ve imza korunarak kurulur.") {
                SettingsRow(symbol: "info.circle.fill", color: .gray, title: "Mevcut Sürüm") {
                    Text("v\(updater.currentVersion) (Derleme \(updater.currentBuild))")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                RowDivider()
                ToggleRow(symbol: "arrow.triangle.2.circlepath", color: .iosBlue, title: "Güncellemeleri Otomatik Denetle",
                          isOn: $settings.autoCheckUpdates)
                RowDivider()
                ToggleRow(symbol: "arrow.down.circle.fill", color: .iosGreen, title: "Otomatik İndir ve Kur",
                          subtitle: "Yeni sürüm bulunduğunda arka planda günceller",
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
            SettingsRow(symbol: "magnifyingglass", color: .iosBlue, title: "GitHub kontrol ediliyor…") {
                ProgressView().controlSize(.small)
            }
        case .downloading(let progress):
            SettingsRow(symbol: "arrow.down.circle", color: .iosBlue,
                        title: "İndiriliyor… %\(Int((progress * 100).rounded()))") {
                ProgressView(value: progress)
                    .frame(width: 90)
            }
        case .installing:
            SettingsRow(symbol: "gear.badge.checkmark", color: .iosGreen,
                        title: "Kuruluyor ve yeniden başlatılıyor…") {
                ProgressView().controlSize(.small)
            }
        case .available(let info):
            Button {
                Task { await updater.installUpdate(info) }
            } label: {
                SettingsRow(symbol: "arrow.down.app.fill", color: .iosGreen,
                            title: "Yeni Sürüm Hazır: v\(info.version)",
                            subtitle: "Kurmak için tıkla") {
                    Text("Güncelle")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.iosBlue)
                }
            }
            .buttonStyle(RowPressStyle())
        case .upToDate:
            Button {
                Task { await updater.checkForUpdates(userInitiated: true) }
            } label: {
                SettingsRow(symbol: "checkmark.seal.fill", color: .iosGreen, title: "RuneIsland Güncel",
                            subtitle: "Yeniden denetlemek için tıkla") {
                    Text("Denetle")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.iosBlue)
                }
            }
            .buttonStyle(RowPressStyle())
        case .failed(let message):
            Button {
                Task { await updater.checkForUpdates(userInitiated: true) }
            } label: {
                SettingsRow(symbol: "exclamationmark.triangle.fill", color: .orange, title: "Güncelleme Hatası",
                            subtitle: message) {
                    Text("Tekrar Dene")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.iosBlue)
                }
            }
            .buttonStyle(RowPressStyle())
        case .idle:
            Button {
                Task { await updater.checkForUpdates(userInitiated: true) }
            } label: {
                SettingsRow(symbol: "arrow.clockwise.circle.fill", color: .iosBlue, title: "Güncellemeleri Denetle") {
                    Text("Denetle")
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
                Text("Çubuğa tıklayarak da seçebilirsin.")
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

    /// Oynatma sırası: boşta → müzik → genişlemiş oynatıcı → müzik → ses → bildirim → ekran kaydı
    private static let sequence = [0, 1, 4, 1, 2, 3, 5]
    private static let step: TimeInterval = 2.3

    var body: some View {
        GeometryReader { g in
            TimelineView(.periodic(from: .now, by: Self.step)) { ctx in
                let i = Int(ctx.date.timeIntervalSinceReferenceDate / Self.step) % Self.sequence.count
                let phase = fixedPhase ?? Self.sequence[i]
                ZStack(alignment: .top) {
                    Wallpaper.gradient
                    Circle().fill(.white.opacity(0.18)).frame(width: 240).blur(radius: 55).offset(x: -g.size.width * 0.3, y: 80)
                    Circle().fill(Color.cyan.opacity(0.25)).frame(width: 200).blur(radius: 50).offset(x: g.size.width * 0.32, y: 110)

                    // Sahte menü çubuğu
                    HStack(spacing: 12) {
                        Image(systemName: "apple.logo")
                        Text("Finder").fontWeight(.semibold)
                        Text("Dosya")
                        Spacer()
                        Image(systemName: "wifi")
                        Text("12:41")
                    }
                    .font(.system(size: 9.5))
                    .foregroundStyle(.white.opacity(0.92))
                    .padding(.horizontal, 12)
                    .frame(height: 18)
                    .background(.white.opacity(0.12))

                    MiniSideHUD(edge: settings.hudEdge, visible: phase == 2)
                        .frame(width: g.size.width, height: g.size.height)

                    MiniIsland(style: settings.style, phase: phase,
                               scale: min(0.72, (g.size.width - 36) / CGFloat(max(settings.expandedWidth, 400))),
                               settings: settings)
                }
                .frame(width: g.size.width, height: g.size.height)
                .clipped()
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 196)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(.white.opacity(0.15), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.15), radius: 12, y: 6)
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
        .shadow(color: phase == 4 ? accent.opacity(0.45) : .black.opacity(settings?.showShadow == false ? 0 : (phase == 3 ? 0.4 : 0.15)),
                radius: phase >= 3 ? 18 : 4, y: 6)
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
                        Text("şimdi").font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.45))
                    }
                    Text("Akşam maça geliyor musun? ⚽️ Saat 8'de sahada buluşalım.")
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
                    Text("Kayıt").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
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
                        Text("Gece Yarısı").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                        Spacer()
                        EqualizerView(color: accent, isPlaying: true, bars: 5, barWidth: 3, reactive: false).frame(width: 24, height: 12)
                    }
                    HStack(spacing: 6) {
                        Text("Deniz").foregroundStyle(.white.opacity(0.55))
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
                Circle().fill(.white.opacity(0.2)).frame(width: 200).blur(radius: 50).offset(x: -110, y: 40)
                Circle().fill(Color.cyan.opacity(0.3)).frame(width: 180).blur(radius: 45).offset(x: 130, y: 150)
                VStack(spacing: 0) {
                    if settings.lockShowIsland {
                        Capsule().fill(.black).frame(width: 64, height: 15).padding(.top, 5)
                    } else {
                        Color.clear.frame(height: 20)
                    }
                    Text("Cuma 14 Kasım").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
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
        SettingsRow(symbol: "arrow.counterclockwise", color: .gray, title: "Tüm Şarkıların Senkronunu Sıfırla",
                    subtitle: "Şarkıya özel ayarlar silinir, zamanlama 0,25 sn'ye döner") {
            Button {
                media.resetAllTrackOffsets()
                settings.lyricsOffset = 0.25
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { done = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    withAnimation(.easeOut(duration: 0.3)) { done = false }
                }
            } label: {
                Label(done ? "Sıfırlandı" : "Sıfırla", systemImage: done ? "checkmark" : "arrow.counterclockwise")
                    .contentTransition(.symbolEffect(.replace))
                    .frame(minWidth: 84)
            }
            .controlSize(.small)
            .disabled(done)
        }
    }
}
