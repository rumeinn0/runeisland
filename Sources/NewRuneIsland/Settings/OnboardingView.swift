import SwiftUI
import AppKit

/// İlk açılışta uygulamayı tanıtan ve gerekli macOS izinlerini isteyen kurulum penceresi.
final class OnboardingWindowController {
    private let model: IslandViewModel
    private var window: NSWindow?
    private var keyMonitor: Any?

    init(model: IslandViewModel) {
        self.model = model
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, let w = self.window, w.isKeyWindow,
                  e.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
                  let k = e.charactersIgnoringModifiers?.lowercased(),
                  k == "w" || k == "q" else { return e }
            w.performClose(nil)
            return nil
        }
    }

    func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 640),
                             styleMask: [.titled, .closable, .miniaturizable],
                             backing: .buffered, defer: false)
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.title = "RuneIsland Kurulumu"
            w.isReleasedWhenClosed = false
            w.collectionBehavior = [.fullScreenNone]

            let view = OnboardingView(
                model: model,
                settings: model.settings,
                watcher: model.notifications,
                calendar: model.calendar,
                weather: model.weather
            ) { [weak self] in
                self?.close()
            }
            let host = NSHostingView(rootView: view)
            host.sizingOptions = []
            w.contentView = host
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func close() {
        UserDefaults.standard.set(true, forKey: "didOnboard")
        window?.close()
    }
}

private enum OnboardingStep: Int, CaseIterable {
    case welcome, setup, permissions

    var title: String {
        switch self {
        case .welcome: return "RuneIsland'a Hoş Geldin"
        case .setup: return "Görünüm ve Davranış"
        case .permissions: return "İzinler ve Otomasyon"
        }
    }

    var subtitle: String {
        switch self {
        case .welcome: return "MacBook çentiğini ve ekranının üstünü canlı, akıllı bir adaya dönüştür."
        case .setup: return "Adanın stilini seç ve temel davranışları kendine göre ayarla."
        case .permissions: return "Özelliklerin sorunsuz çalışması için gerekli izinleri buradan verebilirsin."
        }
    }
}

struct OnboardingView: View {
    let model: IslandViewModel
    @ObservedObject var settings: AppSettings
    @ObservedObject var watcher: NotificationWatcher
    @ObservedObject var calendar: CalendarService
    @ObservedObject var weather: WeatherService
    let onFinish: () -> Void

    @State private var step: OnboardingStep = .welcome
    @State private var goingForward = true
    @State private var refreshTick = false

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "3.0"
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.top, 28)
                .padding(.horizontal, 26)
                .padding(.bottom, 18)

            ScrollView {
                Group {
                    switch step {
                    case .welcome: welcomeStep
                    case .setup: setupStep
                    case .permissions: permissionsStep
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 18)
                .transition(.asymmetric(
                    insertion: .move(edge: goingForward ? .trailing : .leading).combined(with: .opacity),
                    removal: .move(edge: goingForward ? .leading : .trailing).combined(with: .opacity)
                ))
            }

            Divider().opacity(0.35)
            footer
                .padding(.horizontal, 22)
                .padding(.vertical, 14)
        }
        .frame(width: 480, height: 640)
        .background(SettingsBackdrop())
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshTick.toggle()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                if let icon = NSApp.applicationIconImage {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 38, height: 38)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(step.title)
                            .font(.system(size: 21, weight: .bold))
                        if step == .welcome {
                            Text("v\(appVersion)")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2.5)
                                .background(Capsule().fill(Color.primary.opacity(0.07)))
                        }
                    }
                    Text(step.subtitle)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: - Adım 1: Tanıtım

    private var welcomeStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            IslandPreviewCard(settings: settings)

            SettingsSection(header: "Neler Sunar?") {
                featureRow(symbol: "music.note", color: .pink,
                           title: "Müzik ve Canlı Sözler",
                           subtitle: "Spotify ve Apple Müzik kontrolü, ses spektrumu ve senkronize şarkı sözleri")
                RowDivider()
                featureRow(symbol: "bell.badge.fill", color: .red,
                           title: "Akıllı Sistem Afişleri",
                           subtitle: "Ses, parlaklık, AirPods, şarj, bildirim ve yaklaşan toplantı uyarıları")
                RowDivider()
                featureRow(symbol: "square.grid.2x2.fill", color: .iosBlue,
                           title: "Genişleyen Ada",
                           subtitle: "Bugün paneli, dosya rafı, pano geçmişi, kronometre ve hızlı kısayollar")
                RowDivider()
                featureRow(symbol: "lock.fill", color: .indigo,
                           title: "Kilit Ekranı Aracı",
                           subtitle: "Kilit ekranında canlı medya, hava durumu ve takvim görünümü")
            }
        }
    }

    // MARK: - Adım 2: Görünüm ve Hızlı Ayarlar

    private var setupStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            SettingsSection(header: "Ada Stili") {
                HStack(spacing: 14) {
                    ForEach(IslandStyle.allCases) { st in
                        StyleOption(style: st, selected: settings.style == st)
                            .onTapGesture { settings.style = st }
                    }
                }
                .padding(14)
            }

            SettingsSection(header: "Temel Ayarlar",
                            footer: "Ayarlara daha sonra adadaki ⚙︎ düğmesinden veya adaya sağ tıklayarak ulaşabilirsin.") {
                ToggleRow(symbol: "power", color: .gray, title: "Girişte Başlat",
                          subtitle: "Mac açıldığında otomatik başlar", isOn: $settings.launchAtLogin)
                RowDivider()
                ToggleRow(symbol: "cursorarrow.motionlines", color: .indigo, title: "Üzerine Gelince Genişlet",
                          subtitle: "Kapalıyken tıklayarak açılır", isOn: $settings.hoverToExpand)
                RowDivider()
                ToggleRow(symbol: "lock.fill", color: .iosBlue, title: "Kilit Ekranı Aracı",
                          subtitle: "Kilit ekranında medyayı göster", isOn: $settings.lockScreenWidget)
            }
        }
    }

    // MARK: - Adım 3: İzinler ve Otomasyon

    private var permissionsStep: some View {
        let _ = refreshTick
        return VStack(alignment: .leading, spacing: 18) {
            SettingsSection(header: "Temel İzinler",
                            footer: "Otomasyon izni Spotify ve Apple Müzik kontrolü için, Erişilebilirlik izni ise bildirimleri adada göstermek için kullanılır.") {
                SettingsRow(symbol: "music.note.list", color: .iosBlue,
                            title: "Otomasyon (Spotify & Müzik)",
                            subtitle: "Medya kontrolü için Sistem Ayarları › Otomasyon") {
                    Button("Ayarları Aç") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                RowDivider()
                SettingsRow(symbol: watcher.isTrusted ? "checkmark.shield.fill" : "accessibility",
                            color: watcher.isTrusted ? .iosGreen : .orange,
                            title: "Erişilebilirlik",
                            subtitle: watcher.isTrusted ? "İzin verildi" : "Bildirimleri adada göstermek için") {
                    if !watcher.isTrusted {
                        Button("İzin Ver") { watcher.requestPermission() }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                    }
                }
            }

            SettingsSection(header: "İsteğe Bağlı İzinler",
                            footer: "Tüm izinler yalnızca cihazında işlenir; hiçbir veri dışarı gönderilmez. Daha sonra Ayarlar'dan da açabilirsin.") {
                SettingsRow(symbol: FocusMonitor.hasFileAccess ? "checkmark.shield.fill" : "moon.fill",
                            color: FocusMonitor.hasFileAccess ? .iosGreen : .indigo,
                            title: "Tam Disk Erişimi",
                            subtitle: FocusMonitor.hasFileAccess ? "İzin verildi" : "Rahatsız Etme durumunu algılamak için") {
                    if !FocusMonitor.hasFileAccess {
                        Button("Ayarları Aç") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                        .controlSize(.small)
                    }
                }
                RowDivider()
                SettingsRow(symbol: calendar.authorized ? "checkmark.shield.fill" : "calendar",
                            color: calendar.authorized ? .iosGreen : .red,
                            title: "Takvim Erişimi",
                            subtitle: calendar.authorized ? "İzin verildi" : "Sıradaki toplantıları göstermek için") {
                    if !calendar.authorized {
                        Button("İzin Ver") { calendar.requestAccess() }
                            .controlSize(.small)
                    }
                }
                RowDivider()
                SettingsRow(symbol: weather.isAuthorized ? "checkmark.shield.fill" : "location.fill",
                            color: weather.isAuthorized ? .iosGreen : .teal,
                            title: "Konum Erişimi",
                            subtitle: weather.isAuthorized ? "İzin verildi" : "Hava durumunu göstermek için") {
                    if !weather.isAuthorized {
                        Button("İzin Ver") { weather.requestAccess() }
                            .controlSize(.small)
                    }
                }
            }
        }
    }

    private func featureRow(symbol: String, color: Color, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol, color: color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var footer: some View {
        HStack {
            if step != .welcome {
                Button("Geri") {
                    goingForward = false
                    withAnimation(.island) {
                        step = OnboardingStep(rawValue: step.rawValue - 1) ?? .welcome
                    }
                }
                .controlSize(.large)
            } else {
                Button("Atla") { onFinish() }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .font(.system(size: 13))
            }

            Spacer()

            HStack(spacing: 6) {
                ForEach(OnboardingStep.allCases, id: \.rawValue) { s in
                    Capsule()
                        .fill(s == step ? Color.iosBlue : Color.primary.opacity(0.18))
                        .frame(width: s == step ? 18 : 6, height: 6)
                        .animation(.islandSnappy, value: step)
                }
            }

            Spacer()

            if step == .permissions {
                Button("Kurulumu Tamamla") { onFinish() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            } else {
                Button("Devam Et") {
                    goingForward = true
                    withAnimation(.island) {
                        step = OnboardingStep(rawValue: step.rawValue + 1) ?? .permissions
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
        }
    }
}
