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
            w.title = L10n.t(.onboardingWindowTitle)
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
        case .welcome: return L10n.t(.onboardWelcomeTitle)
        case .setup: return L10n.t(.onboardSetupTitle)
        case .permissions: return L10n.t(.onboardPermTitle)
        }
    }

    var subtitle: String {
        switch self {
        case .welcome: return L10n.t(.onboardWelcomeSub)
        case .setup: return L10n.t(.onboardSetupSub)
        case .permissions: return L10n.t(.onboardPermSub)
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

            SettingsSection(header: L10n.t(.whatItOffersHeader)) {
                featureRow(symbol: "music.note", color: .pink,
                           title: L10n.t(.featMusicTitle),
                           subtitle: L10n.t(.featMusicSub))
                RowDivider()
                featureRow(symbol: "bell.badge.fill", color: .red,
                           title: L10n.t(.featBannersTitle),
                           subtitle: L10n.t(.featBannersSub))
                RowDivider()
                featureRow(symbol: "square.grid.2x2.fill", color: .iosBlue,
                           title: L10n.t(.featExpandedTitle),
                           subtitle: L10n.t(.featExpandedSub))
                RowDivider()
                featureRow(symbol: "lock.fill", color: .indigo,
                           title: L10n.t(.featLockTitle),
                           subtitle: L10n.t(.featLockSub))
            }
        }
    }

    // MARK: - Adım 2: Görünüm ve Hızlı Ayarlar

    private var setupStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            SettingsSection(header: L10n.t(.islandStyleHeader)) {
                HStack(spacing: 14) {
                    ForEach(IslandStyle.allCases) { st in
                        StyleOption(style: st, selected: settings.style == st)
                            .onTapGesture { settings.style = st }
                    }
                }
                .padding(14)
            }

            SettingsSection(header: L10n.t(.basicSettingsHeader),
                            footer: L10n.t(.basicSettingsFooter)) {
                ToggleRow(symbol: "power", color: .gray, title: L10n.t(.launchAtLoginTitle),
                          subtitle: L10n.t(.launchAtLoginSub), isOn: $settings.launchAtLogin)
                RowDivider()
                ToggleRow(symbol: "cursorarrow.motionlines", color: .indigo, title: L10n.t(.hoverToExpandTitle),
                          subtitle: L10n.t(.hoverToExpandSubtitle), isOn: $settings.hoverToExpand)
                RowDivider()
                ToggleRow(symbol: "lock.fill", color: .iosBlue, title: L10n.t(.featLockTitle),
                          subtitle: L10n.s("Show media on the lock screen", tr: "Kilit ekranında medyayı göster", de: "Medien auf dem Sperrbildschirm anzeigen", fr: "Afficher les médias sur l’écran verrouillé", es: "Mostrar multimedia en la pantalla de bloqueo", ja: "ロック画面にメディアを表示", zh: "在锁屏上显示媒体"), isOn: $settings.lockScreenWidget)
            }
        }
    }

    // MARK: - Adım 3: İzinler ve Otomasyon

    private var permissionsStep: some View {
        let _ = refreshTick
        return VStack(alignment: .leading, spacing: 18) {
            SettingsSection(header: L10n.t(.essentialPermsHeader),
                            footer: L10n.t(.essentialPermsFooter)) {
                SettingsRow(symbol: "music.note.list", color: .iosBlue,
                            title: L10n.t(.automationTitle),
                            subtitle: L10n.t(.automationSub)) {
                    Button(L10n.t(.openSettings)) {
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
                            title: L10n.t(.accessibilityTitle),
                            subtitle: watcher.isTrusted ? L10n.t(.permissionGranted) : L10n.s("To show notifications in the island", tr: "Bildirimleri adada göstermek için", de: "Um Mitteilungen in der Insel anzuzeigen", fr: "Pour afficher les notifications dans l’île", es: "Para mostrar notificaciones en la isla", ja: "通知をアイランドに表示するため", zh: "用于在灵动岛中显示通知")) {
                    if !watcher.isTrusted {
                        Button(L10n.t(.grantPermission)) { watcher.requestPermission() }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                    }
                }
            }

            SettingsSection(header: L10n.t(.optionalPermsHeader),
                            footer: L10n.t(.optionalPermsFooter)) {
                SettingsRow(symbol: FocusMonitor.hasFileAccess ? "checkmark.shield.fill" : "moon.fill",
                            color: FocusMonitor.hasFileAccess ? .iosGreen : .indigo,
                            title: L10n.t(.fullDiskTitle),
                            subtitle: FocusMonitor.hasFileAccess ? L10n.t(.permissionGranted) : L10n.t(.fullDiskSub)) {
                    if !FocusMonitor.hasFileAccess {
                        Button(L10n.t(.openSettings)) {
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
                            title: L10n.s("Calendar Access", tr: "Takvim Erişimi", de: "Kalenderzugriff", fr: "Accès au calendrier", es: "Acceso al calendario", ja: "カレンダーへのアクセス", zh: "日历访问"),
                            subtitle: calendar.authorized ? L10n.t(.permissionGranted) : L10n.t(.calendarSub)) {
                    if !calendar.authorized {
                        Button(L10n.t(.grantPermission)) { calendar.requestAccess() }
                            .controlSize(.small)
                    }
                }
                RowDivider()
                SettingsRow(symbol: weather.isAuthorized ? "checkmark.shield.fill" : "location.fill",
                            color: weather.isAuthorized ? .iosGreen : .teal,
                            title: L10n.s("Location Access", tr: "Konum Erişimi", de: "Standortzugriff", fr: "Accès à la position", es: "Acceso a la ubicación", ja: "位置情報へのアクセス", zh: "位置访问"),
                            subtitle: weather.isAuthorized ? L10n.t(.permissionGranted) : L10n.t(.locationSub)) {
                    if !weather.isAuthorized {
                        Button(L10n.t(.grantPermission)) { weather.requestAccess() }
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
                Button(L10n.t(.back)) {
                    goingForward = false
                    withAnimation(.island) {
                        step = OnboardingStep(rawValue: step.rawValue - 1) ?? .welcome
                    }
                }
                .controlSize(.large)
            } else {
                Button(L10n.t(.skip)) { onFinish() }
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
                Button(L10n.t(.finishSetup)) { onFinish() }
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
