import SwiftUI
import UniformTypeIdentifiers
import QuickLookThumbnailing

// MARK: - Kompakt: Zamanlayıcı

struct CompactTimerView: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var timer: CountdownTimer
    /// Pomodoro molasında yeşil, diğer durumlarda turuncu.
    private var orange: Color {
        timer.pomodoro && timer.phase == .rest ? Color(red: 0.2, green: 0.85, blue: 0.4) : Color(red: 1, green: 0.62, blue: 0.04)
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
            HStack(spacing: 0) {
                ZStack {
                    Circle().stroke(orange.opacity(0.25), lineWidth: 2.5)
                    Circle().trim(from: 0, to: 1 - timer.progress(at: ctx.date))
                        .stroke(orange, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 0.5), value: timer.progress(at: ctx.date))
                }
                .frame(width: 15, height: 15)
                Spacer(minLength: model.baseSize.width)
                Text(CountdownTimer.format(timer.remaining(at: ctx.date)))
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(orange)
                    .lineLimit(1)
                    .fixedSize()
                    .contentTransition(.numericText(countsDown: true))
            }
        }
        .padding(.horizontal, model.contentInset(for: .timer))
        .frame(height: model.baseSize.height)
    }
}

// MARK: - Kompakt: Kilit açıldı

struct CompactUnlockView: View {
    @ObservedObject var model: IslandViewModel
    @State private var open = false

    var body: some View {
        HStack(spacing: 0) {
            LockGlyph(progress: open ? 1 : 0, size: 15)
                .scaleEffect(open ? 1.06 : 0.92)
            Spacer(minLength: model.baseSize.width)
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color(red: 0.2, green: 0.85, blue: 0.4))
                .symbolEffect(.bounce, value: open)
                .scaleEffect(open ? 1 : 0.2)
                .opacity(open ? 1 : 0)
                .shadow(color: Color(red: 0.2, green: 0.85, blue: 0.4).opacity(open ? 0.6 : 0), radius: 6)
        }
        .padding(.horizontal, model.contentInset(for: .unlock))
        .frame(height: model.baseSize.height)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.55)) { open = true }
                model.haptic(.light)
            }
        }
    }
}

// MARK: - Kompakt: Kilitli

/// Kilitliyken: yalnızca kilit simgesi, hafifçe nefes alır. Ada büyümez, içerik göstermez.
struct CompactLockedView: View {
    @ObservedObject var model: IslandViewModel
    @State private var breathe = false
    @State private var appeared = false
    @State private var closed = false

    var body: some View {
        HStack(spacing: 0) {
            // Kilitlenince tersi: açık halka iner ve kilitlenir.
            LockGlyph(progress: closed ? 0 : 1, size: 15)
                .scaleEffect(appeared ? 1 : 0.4)
                .opacity(breathe ? 1 : 0.7)
            Spacer(minLength: model.baseSize.width)
        }
        .padding(.horizontal, model.contentInset(for: .locked))
        .frame(height: model.baseSize.height)
        .onAppear {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { appeared = true }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.6).delay(0.25)) { closed = true }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { breathe = true }
        }
    }
}

// MARK: - Kompakt: Rahatsız Etme

/// iPhone'daki gibi: solda ay simgesi dolarak/boşalarak değişir, sağda "Açık" / "Kapalı".
struct CompactFocusView: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var focus: FocusMonitor
    @State private var shown: Bool?
    private let purple = Color(red: 0.55, green: 0.45, blue: 1.0)

    var body: some View {
        let on = shown ?? !focus.isFocused          // önce eski hal, sonra yenisine döner
        HStack(spacing: 0) {
            Image(systemName: on ? "moon.fill" : "moon")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(on ? purple : .white.opacity(0.55))
                .contentTransition(.symbolEffect(.replace.downUp))
                .symbolEffect(.bounce, value: on)
                .shadow(color: purple.opacity(on ? 0.7 : 0), radius: 6)
            Spacer(minLength: model.baseSize.width)
            Text(on ? L10n.t(.on) : L10n.t(.off))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(on ? purple : .white.opacity(0.6))
                .lineLimit(1)
                .fixedSize()
                .contentTransition(.interpolate)
        }
        .padding(.horizontal, model.contentInset(for: .dnd))
        .frame(height: model.baseSize.height)
        .help(L10n.t(.dndTitle))
        .onAppear {
            shown = !focus.isFocused
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { shown = focus.isFocused }
            }
        }
        .onChange(of: focus.isFocused) { _, v in
            withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { shown = v }
        }
    }
}

// MARK: - Kompakt: AirPods / Bluetooth

struct CompactBluetoothView: View {
    @ObservedObject var model: IslandViewModel
    @State private var appeared = false

    var body: some View {
        let e = model.bluetoothEvent
        HStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: e?.symbol ?? "headphones")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .symbolEffect(.bounce, value: appeared)
                Text(e?.name ?? "")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
            }
            Spacer(minLength: model.baseSize.width)
            if let b = e?.battery {
                HStack(spacing: 5) {
                    Text("%\(b)").font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                        .lineLimit(1).fixedSize()
                    BatteryGlyph(level: b, charging: false)
                }
                .foregroundStyle(b <= 20 ? .red : Color(red: 0.2, green: 0.85, blue: 0.4))
            } else {
                Text(L10n.t(.connected))
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(Color(red: 0.2, green: 0.85, blue: 0.4))
            }
        }
        .padding(.horizontal, model.contentInset(for: .bluetooth))
        .frame(height: model.baseSize.height)
        .onAppear { appeared = true }
    }
}

// MARK: - AirPods pilleri (sol / sağ / kutu)

/// iPhone'daki AirPods kartı gibi: aygıt adı ve üç pil halkası; halkalar sırayla dolar.
struct AirPodsBannerView: View {
    @ObservedObject var model: IslandViewModel

    var body: some View {
        let e = model.bluetoothEvent
        BannerLayout(model: model, presentation: .airpods, leading: {
            Image(systemName: e?.symbol ?? "airpods")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
        }, title: e?.name ?? "AirPods", subtitle: L10n.t(.connected), trailing: {
            HStack(spacing: 10) {
                if let l = e?.left { BatteryRing(level: l, symbol: "l.circle", delay: 0.05) }
                if let r = e?.right { BatteryRing(level: r, symbol: "r.circle", delay: 0.15) }
                if let c = e?.caseLevel { BatteryRing(level: c, symbol: "airpods.chargingcase", delay: 0.25) }
            }
        })
    }
}

struct BatteryRing: View {
    let level: Int
    let symbol: String
    var delay: Double = 0
    @State private var fill: Double = 0

    var body: some View {
        let color = level <= 20 ? Color.red : Color(red: 0.2, green: 0.85, blue: 0.4)
        VStack(spacing: 2) {
            ZStack {
                Circle().stroke(color.opacity(0.2), lineWidth: 3)
                Circle().trim(from: 0, to: fill)
                    .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
            }
            .frame(width: 26, height: 26)
            Text("%\(level)")
                .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white.opacity(0.75))
        }
        .onAppear {
            withAnimation(.spring(response: 0.9, dampingFraction: 0.85).delay(0.25 + delay)) {
                fill = Double(level) / 100
            }
        }
    }
}

// MARK: - Afişler: Takvim hatırlatması ve zamanlayıcı bitti

struct BannerLayout<Leading: View, Trailing: View>: View {
    @ObservedObject var model: IslandViewModel
    let presentation: IslandPresentation
    @ViewBuilder var leading: () -> Leading
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        let size = model.size(for: presentation)
        VStack(spacing: 0) {
            Color.clear.frame(height: model.geometry.hasNotch ? model.baseSize.height : 0)
            HStack(spacing: 11) {
                leading()
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                    Text(subtitle).font(.system(size: 12)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                }
                Spacer(minLength: 6)
                trailing()
            }
            .padding(.horizontal, model.contentInset(for: presentation))
            .frame(maxHeight: .infinity)
        }
        .frame(width: size.width, height: size.height)
    }
}

struct EventBannerView: View {
    @ObservedObject var model: IslandViewModel

    var body: some View {
        let e = model.reminderEvent
        let subtitle = (e?.location?.isEmpty == false ? e?.location : e?.timeText) ?? ""
        BannerLayout(model: model, presentation: .event, leading: {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white)
                VStack(spacing: 0) {
                    Text(e.map { Self.weekday($0.start) } ?? "")
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundStyle(.red)
                    Text(e.map { "\(Calendar.current.component(.day, from: $0.start))" } ?? "")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.black)
                }
            }
            .frame(width: 34, height: 34)
        }, title: e?.title ?? "Etkinlik", subtitle: subtitle, trailing: {
            Text(e?.relativeText ?? "")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color(red: 1, green: 0.62, blue: 0.2))
        })
    }

    static func weekday(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = L10n.locale
        f.dateFormat = "EEE"
        return f.string(from: d).uppercased(with: L10n.locale)
    }
}

struct TimerDoneBannerView: View {
    @ObservedObject var model: IslandViewModel
    @State private var ring = false
    private let orange = Color(red: 1, green: 0.62, blue: 0.04)

    var body: some View {
        BannerLayout(model: model, presentation: .timerDone, leading: {
            Image(systemName: "timer")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(orange)
                .symbolEffect(.bounce, options: .repeating, value: ring)
                .frame(width: 34, height: 34)
        }, title: bannerTitle, subtitle: bannerSubtitle, trailing: {
            HStack(spacing: 8) {
                if !model.timer.pomodoro {
                Button {
                    model.timer.setDuration(minutes: 5)
                    model.timer.start()
                } label: {
                    Text("+5 dk").font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Capsule().fill(.white.opacity(0.15)))
                }
                .buttonStyle(PressScaleStyle(scale: 0.9))
                }
            }
        })
        .onAppear { ring = true }
    }

    private var bannerTitle: String {
        guard model.timer.pomodoro else { return L10n.s("Time’s up", tr: "Süre doldu", de: "Zeit abgelaufen", fr: "Temps écoulé", es: "Tiempo agotado", ja: "時間になりました", zh: "时间到") }
        return model.timer.phase == .rest ? L10n.s("Break time", tr: "Mola zamanı", de: "Pausenzeit", fr: "C’est l’heure de la pause", es: "Hora del descanso", ja: "休憩の時間", zh: "休息时间") : L10n.s("Focus time", tr: "Odaklanma zamanı", de: "Fokuszeit", fr: "Temps de concentration", es: "Hora de concentrarse", ja: "集中の時間", zh: "专注时间")
    }

    private var bannerSubtitle: String {
        guard model.timer.pomodoro else { return L10n.s("Timer finished", tr: "Zamanlayıcı tamamlandı", de: "Timer abgelaufen", fr: "Minuteur terminé", es: "Temporizador finalizado", ja: "タイマー終了", zh: "计时结束") }
        let mins = Int(model.timer.duration / 60)
        return model.timer.phase == .rest
            ? String(format: L10n.s("Round %d done · %d min break", tr: "%d. tur bitti · %d dk mola", de: "Runde %d fertig · %d Min. Pause", fr: "Tour %d terminé · pause de %d min", es: "Ronda %d terminada · descanso de %d min", ja: "%d回目終了 · %d分休憩", zh: "第 %d 轮完成 · 休息 %d 分钟"), model.timer.round, mins)
            : String(format: L10n.s("Round %d · %d min focus", tr: "%d. tur · %d dk odak", de: "Runde %d · %d Min. Fokus", fr: "Tour %d · %d min de concentration", es: "Ronda %d · %d min de enfoque", ja: "%d回目 · %d分集中", zh: "第 %d 轮 · 专注 %d 分钟"), model.timer.round + 1, mins)
    }
}

// MARK: - Saat paneli (Kronometre + Zamanlayıcı)

struct ClockPanel: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var stopwatch: Stopwatch
    @ObservedObject var timer: CountdownTimer
    @Namespace private var ns

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 2) {
                ForEach(ClockMode.allCases, id: \.self) { mode in
                    let selected = model.clockMode == mode
                    Text(mode == .stopwatch ? L10n.t(.stopwatchTab) : L10n.t(.timerTab))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(selected ? .white : .white.opacity(0.45))
                        .padding(.horizontal, 10).padding(.vertical, 3)
                        .background {
                            if selected {
                                Capsule().fill(.white.opacity(0.14)).matchedGeometryEffect(id: "clockPill", in: ns)
                            }
                        }
                        .contentShape(Capsule())
                        .onTapGesture { withAnimation(.islandSnappy) { model.clockMode = mode } }
                }
                Spacer()
            }
            ZStack {
                if model.clockMode == .stopwatch {
                    StopwatchPanel(stopwatch: stopwatch).transition(.tabSlide)
                } else {
                    TimerPanel(model: model, timer: timer).transition(.tabSlide)
                }
            }
            .animation(.spring(response: 0.38, dampingFraction: 0.85), value: model.clockMode)
        }
    }
}

struct TimerPanel: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var timer: CountdownTimer
    private let orange = Color(red: 1, green: 0.62, blue: 0.04)
    private let presets: [Double] = [1, 5, 10, 25, 45]

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            TimelineView(.animation(minimumInterval: 1 / 10, paused: !timer.isRunning)) { ctx in
                ZStack {
                    Circle().stroke(orange.opacity(0.18), lineWidth: 5)
                    Circle().trim(from: 0, to: 1 - timer.progress(at: ctx.date))
                        .stroke(orange, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(CountdownTimer.format(timer.remaining(at: ctx.date)))
                        .font(.system(size: 15, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white)
                }
                .frame(width: 74, height: 74)
            }

            VStack(alignment: .leading, spacing: 8) {
                if timer.isActive && timer.pomodoro {
                    HStack(spacing: 6) {
                        Image(systemName: timer.phase == .focus ? "brain.head.profile" : "cup.and.saucer.fill")
                        Text(timer.phase == .focus ? "Odak · \(timer.round + 1). tur" : "Mola · \(timer.round). tur bitti")
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(timer.phase == .focus ? orange : Color(red: 0.2, green: 0.85, blue: 0.4))
                    PomodoroDots(round: timer.round, focusing: timer.phase == .focus, tint: orange)
                } else if timer.isActive {
                    Text(timer.isRunning ? L10n.s("Counting down", tr: "Geri sayım sürüyor", de: "Countdown läuft", fr: "Compte à rebours", es: "Cuenta atrás", ja: "カウントダウン中", zh: "倒计时中") : L10n.s("Paused", tr: "Duraklatıldı", de: "Pausiert", fr: "En pause", es: "En pausa", ja: "一時停止中", zh: "已暂停"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                } else {
                    HStack(spacing: 6) {
                        ForEach(presets, id: \.self) { m in
                            let selected = abs(timer.duration - m * 60) < 1
                            Text("\(Int(m)) dk")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(selected ? .black : .white)
                                .padding(.horizontal, 9).padding(.vertical, 5)
                                .background(Capsule().fill(selected ? orange : .white.opacity(0.12)))
                                .contentShape(Capsule())
                                .onTapGesture { withAnimation(.islandSnappy) { timer.setDuration(minutes: m) } }
                        }
                    }
                    HStack(spacing: 5) {
                        Image(systemName: "brain.head.profile")
                        Text("Pomodoro · 25/5")
                    }
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Capsule().fill(LinearGradient(colors: [orange.opacity(0.55), .red.opacity(0.45)],
                                                              startPoint: .leading, endPoint: .trailing)))
                    .contentShape(Capsule())
                    .onTapGesture { withAnimation(.islandSnappy) { timer.startPomodoro() } }
                    .help("25 dk odak, 5 dk mola; her 4 turda 15 dk uzun mola")
                }
            }
            Spacer(minLength: 0)
            ClockButton(title: timer.isActive ? L10n.t(.cancel) : L10n.t(.resetBtn), fg: .white, bg: Color(white: 0.2),
                        enabled: timer.isActive) {
                withAnimation(.islandSnappy) { timer.pomodoro ? timer.stopPomodoro() : timer.cancel() }
            }
            ClockButton(title: timer.isRunning ? L10n.t(.pause) : (timer.isActive ? L10n.t(.resume) : L10n.t(.start)),
                        fg: timer.isRunning ? orange : Color(red: 0.2, green: 0.85, blue: 0.4),
                        bg: timer.isRunning ? Color(red: 0.33, green: 0.2, blue: 0.02) : Color(red: 0.06, green: 0.26, blue: 0.11),
                        enabled: true) {
                withAnimation(.islandSnappy) { timer.toggle() }
            }
        }
        .frame(maxHeight: .infinity)
        .padding(.bottom, 4)
    }
}

/// Pomodoro turları: dört nokta; tamamlananlar dolu, süren odak turu nefes alır.
struct PomodoroDots: View {
    let round: Int
    let focusing: Bool
    let tint: Color
    @State private var pulse = false

    var body: some View {
        let done = round % 4
        HStack(spacing: 6) {
            ForEach(0..<4, id: \.self) { i in
                let filled = i < done || (done == 0 && round > 0 && !focusing)
                let current = focusing && i == done
                Circle()
                    .fill(filled ? tint : .white.opacity(current ? 0.5 : 0.15))
                    .frame(width: 7, height: 7)
                    .scaleEffect(current && pulse ? 1.3 : 1)
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

// MARK: - Kısayollar

/// Adadan tek tıkla açılan uygulamalar. Liste kullanıcıya göre düzenlenir (+ ile ekle, sağ tıkla kaldır).
final class ShortcutsModel: ObservableObject {
    @Published private(set) var apps: [URL] = []
    private let key = "shortcutApps"

    init() {
        if let saved = UserDefaults.standard.stringArray(forKey: key) {
            apps = saved.map { URL(fileURLWithPath: $0) }.filter { FileManager.default.fileExists(atPath: $0.path) }
        } else {
            let defaults = ["com.apple.finder", "com.apple.Safari", "com.spotify.client", "com.apple.MobileSMS",
                            "com.apple.Notes", "com.apple.iCal", "com.apple.systempreferences", "com.apple.Terminal"]
            apps = defaults.compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
        }
    }

    private func save() { UserDefaults.standard.set(apps.map(\.path), forKey: key) }

    func open(_ url: URL) {
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    func remove(_ url: URL) { apps.removeAll { $0 == url }; save() }

    func add() {
        let panel = NSOpenPanel()
        panel.title = L10n.s("Add Shortcut", tr: "Kısayol ekle", de: "Kurzbefehl hinzufügen", fr: "Ajouter un raccourci", es: "Añadir atajo", ja: "ショートカットを追加", zh: "添加快捷方式")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK else { return }
        for u in panel.urls where !apps.contains(u) { apps.append(u) }
        if apps.count > 10 { apps = Array(apps.prefix(10)) }
        save()
    }
}

struct ShortcutsPanel: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var shortcuts: ShortcutsModel

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 6)
        ScrollView(.vertical, showsIndicators: false) {
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Array(shortcuts.apps.enumerated()), id: \.element) { i, url in
                    ShortcutTile(url: url, index: i) {
                        shortcuts.open(url)
                        model.collapse()
                    }
                    .contextMenu {
                        Button(L10n.s("Show in Finder", tr: "Finder'da Göster", de: "Im Finder anzeigen", fr: "Afficher dans le Finder", es: "Mostrar en el Finder", ja: "Finderで表示", zh: "在访达中显示")) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                        Button(L10n.s("Remove from Shortcuts", tr: "Kısayollardan Kaldır", de: "Aus Kurzbefehlen entfernen", fr: "Retirer des raccourcis", es: "Quitar de atajos", ja: "ショートカットから削除", zh: "从快捷方式中移除")) { withAnimation(.islandSnappy) { shortcuts.remove(url) } }
                    }
                }
                if shortcuts.apps.count < 10 {
                    Button { shortcuts.add() } label: {
                        VStack(spacing: 4) {
                            Image(systemName: "plus")
                                .font(.system(size: 16, weight: .semibold))
                                .frame(width: 38, height: 38)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
                            Text(L10n.s("Add", tr: "Ekle", de: "Hinzufügen", fr: "Ajouter", es: "Añadir", ja: "追加", zh: "添加")).font(.system(size: 10, weight: .medium))
                        }
                        .foregroundStyle(.white.opacity(0.55))
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PressScaleStyle(scale: 0.9))
                }
            }
            .padding(.top, 4)
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: shortcuts.apps)
    }
}

struct ShortcutTile: View {
    let url: URL
    let index: Int
    let action: () -> Void
    @State private var hovering = false
    @State private var appeared = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 38, height: 38)
                    .shadow(color: .black.opacity(0.35), radius: hovering ? 6 : 2, y: hovering ? 3 : 1)
                    .scaleEffect(hovering ? 1.12 : 1)
                    .offset(y: hovering ? -2 : 0)
                Text(FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: ""))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(hovering ? 1 : 0.75))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.88))
        .onHover { h in withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { hovering = h } }
        // Açılışta soldan sağa sırayla yerine oturur.
        .scaleEffect(appeared ? 1 : 0.6)
        .opacity(appeared ? 1 : 0)
        .onAppear {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.7).delay(Double(index) * 0.03)) { appeared = true }
        }
        .help(FileManager.default.displayName(atPath: url.path))
    }
}

// MARK: - Dosya rafı

struct ShelfPanel: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var shelf: ShelfModel

    var body: some View {
        Group {
            if shelf.items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray.and.arrow.down.fill")
                        .font(.system(size: 26, weight: .semibold))
                        .symbolEffect(.bounce, value: model.isDropTargeted)
                    Text(L10n.s("Drag and drop files onto the island", tr: "Dosyaları adaya sürükleyip bırak", de: "Ziehe Dateien auf die Insel", fr: "Glissez des fichiers sur l’île", es: "Arrastra archivos a la isla", ja: "ファイルをアイランドにドラッグ＆ドロップ", zh: "将文件拖放到灵动岛"))
                        .font(.system(size: 13, weight: .semibold))
                    Text(L10n.s("Then drag them anywhere from here or send via AirDrop", tr: "Sonra buradan istediğin yere sürükle ya da AirDrop ile gönder", de: "Ziehe sie dann von hier überallhin oder sende sie per AirDrop", fr: "Faites-les ensuite glisser où vous voulez ou envoyez-les via AirDrop", es: "Luego arrástralos a cualquier sitio o envíalos con AirDrop", ja: "あとでここから好きな場所へドラッグするか、AirDropで送信", zh: "之后可从这里拖到任意位置，或通过隔空投送发送"))
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .foregroundStyle(.white.opacity(model.isDropTargeted ? 1 : 0.65))
                .scaleEffect(model.isDropTargeted ? 1.04 : 1)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(DropZoneBorder(active: model.isDropTargeted, tint: model.accentColor))
                .animation(.spring(response: 0.35, dampingFraction: 0.65), value: model.isDropTargeted)
                .padding(.bottom, 10)
            } else {
                VStack(spacing: 8) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(shelf.items) { item in
                                ShelfTile(item: item, shelf: shelf)
                                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    HStack(spacing: 8) {
                        Text(String(format: L10n.s("%d items", tr: "%d öğe", de: "%d Objekte", fr: "%d éléments", es: "%d elementos", ja: "%d個の項目", zh: "%d 个项目"), shelf.items.count))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.45))
                        Spacer()
                        LaunchChip(title: "AirDrop", symbol: "airplayaudio", tint: .blue) { shelf.airDrop() }
                        LaunchChip(title: "Temizle", symbol: "xmark", tint: .white.opacity(0.8)) {
                            withAnimation(.islandSnappy) { shelf.clear() }
                        }
                    }
                }
                .animation(.spring(response: 0.4, dampingFraction: 0.8), value: shelf.items)
                .overlay {
                    if model.isDropTargeted {
                        DropZoneBorder(active: true, tint: model.accentColor)
                            .padding(-4)
                            .transition(.opacity)
                    }
                }
                .animation(.easeOut(duration: 0.2), value: model.isDropTargeted)
            }
        }
    }
}

/// Bırakma alanı: dosya üstündeyken kenar çizgileri akar ve tema rengiyle parlar.
struct DropZoneBorder: View {
    var active: Bool
    var tint: Color
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !active)) { ctx in
            let phase = CGFloat(ctx.date.timeIntervalSinceReferenceDate * 22).truncatingRemainder(dividingBy: 11)
            let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
            ZStack {
                shape.fill(tint.opacity(active ? 0.12 : 0))
                shape.strokeBorder(style: StrokeStyle(lineWidth: active ? 2 : 1.5, lineCap: .round,
                                                      dash: [6, 5], dashPhase: active ? -phase : 0))
                    .foregroundStyle(active ? tint : .white.opacity(0.2))
                    .shadow(color: tint.opacity(active ? 0.7 : 0), radius: 6)
            }
        }
    }
}

struct ShelfTile: View {
    let item: ShelfItem
    @ObservedObject var shelf: ShelfModel
    @State private var hovering = false
    @State private var thumbnail: NSImage?
    @State private var appeared = false

    var body: some View {
        VStack(spacing: 4) {
            Group {
                if let thumbnail {
                    Image(nsImage: thumbnail)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .shadow(color: .black.opacity(0.4), radius: 3, y: 1.5)
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                } else {
                    Image(nsImage: item.icon)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                }
            }
            .frame(width: 44, height: 44)
            .scaleEffect(hovering ? 1.08 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: hovering)
            Text(item.name)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 70)
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(hovering ? 0.12 : 0.05)))
        .overlay(alignment: .topTrailing) {
            if hovering {
                Button { withAnimation(.islandSnappy) { shelf.remove(item) } } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.white, Color(white: 0.3))
                }
                .buttonStyle(.plain)
                .offset(x: 4, y: -4)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
        // Rafa düşerken hafif sekerek yerleşir.
        .scaleEffect(appeared ? 1 : 0.5)
        .rotationEffect(.degrees(appeared ? 0 : -8))
        .opacity(appeared ? 1 : 0)
        .onAppear { withAnimation(.spring(response: 0.45, dampingFraction: 0.58)) { appeared = true } }
        .task(id: item.url) {
            let req = QLThumbnailGenerator.Request(fileAt: item.url, size: CGSize(width: 88, height: 88),
                                                   scale: 2, representationTypes: .thumbnail)
            if let rep = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: req) {
                withAnimation(.easeOut(duration: 0.3)) { thumbnail = rep.nsImage }
            }
        }
        .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }
        .onTapGesture(count: 2) { shelf.open(item) }
        .contextMenu {
            Button(L10n.t(.openFile)) { shelf.open(item) }
            Button(L10n.s("Show in Finder", tr: "Finder'da Göster", de: "Im Finder anzeigen", fr: "Afficher dans le Finder", es: "Mostrar en el Finder", ja: "Finderで表示", zh: "在访达中显示")) { shelf.reveal(item) }
            Button(L10n.s("Send via AirDrop", tr: "AirDrop ile Gönder", de: "Per AirDrop senden", fr: "Envoyer via AirDrop", es: "Enviar con AirDrop", ja: "AirDropで送信", zh: "通过隔空投送发送")) { shelf.airDrop(item) }
            Divider()
            Button(L10n.s("Remove from Shelf", tr: "Raftan Kaldır", de: "Aus Ablage entfernen", fr: "Retirer de l’étagère", es: "Quitar del estante", ja: "シェルフから削除", zh: "从文件架移除")) { shelf.remove(item) }
        }
        .help(item.name)
    }
}

// MARK: - Pano geçmişi

// MARK: - Dosya bırakma

extension View {
    /// Adaya dosya sürüklenince rafı açar ve bırakılanları ekler.
    func shelfDropTarget(_ model: IslandViewModel) -> some View {
        self.onDrop(of: [.fileURL], isTargeted: Binding(
            get: { model.isDropTargeted },
            set: { targeted in
                model.isDropTargeted = targeted
                if targeted { model.expand(to: .shelf) }
            })) { providers in
            for p in providers {
                _ = p.loadObject(ofClass: URL.self) { @Sendable url, _ in
                    guard let url else { return }
                    DispatchQueue.main.async { model.shelf.add([url]) }
                }
            }
            model.haptic(.light)
            return true
        }
    }
}

// MARK: - Ekran görüntüsü afişi

/// Ekran görüntüsü çekilince: deklanşör parlaması, küçük resim adaya "düşer";
/// kopyala, Finder'da göster, rafa ekle. Küçük resim sürüklenerek başka uygulamaya bırakılabilir.
struct ScreenshotBannerView: View {
    @ObservedObject var model: IslandViewModel
    @State private var landed = false
    @State private var flash = 1.0
    @State private var done: String?

    var body: some View {
        let shot = model.lastCapture
        BannerLayout(model: model, presentation: .screenshot, leading: {
            thumbnail(shot)
        }, title: shot?.isVideo == true ? L10n.s("Screen Recording", tr: "Ekran kaydı", de: "Bildschirmaufnahme", fr: "Enregistrement d’écran", es: "Grabación de pantalla", ja: "画面収録", zh: "屏幕录制") : L10n.t(.screenshotSaved), subtitle: subtitle(shot), trailing: {
            HStack(spacing: 7) {
                if shot?.fromClipboard == true {
                    // Zaten panoda: kopyalamak yerine Masaüstü'ne kaydet.
                    action("square.and.arrow.down", id: "save") { saveToDesktop(shot) }
                } else {
                    action("doc.on.doc", id: "copy") { copy(shot) }
                    action("folder", id: "finder") { if let u = shot?.url { NSWorkspace.shared.activateFileViewerSelecting([u]) } }
                }
                action("tray.and.arrow.down", id: "shelf") { if let u = shot?.url { model.shelf.add([u]) } }
            }
        })
        .onAppear {
            landed = false
            flash = 1
            withAnimation(.spring(response: 0.5, dampingFraction: 0.68).delay(0.05)) { landed = true }
            withAnimation(.easeOut(duration: 0.55)) { flash = 0 }
        }
    }

    private func thumbnail(_ shot: CapturedShot?) -> some View {
        ZStack {
            if let img = shot?.thumbnail {
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
            } else {
                Color.white.opacity(0.15)
            }
            Color.white.opacity(flash)
            if shot?.isVideo == true {
                Image(systemName: "play.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                    .shadow(radius: 3)
            }
        }
        .frame(width: 58, height: 38)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(.white.opacity(0.35), lineWidth: 1))
        .shadow(color: .black.opacity(0.4), radius: 4, y: 2)
        // Deklanşör: büyük ve eğik başlayıp yerine yaylanarak oturur.
        .scaleEffect(landed ? 1 : 1.9)
        .rotationEffect(.degrees(landed ? 0 : -8))
        .offset(y: landed ? 0 : 26)
        .opacity(landed ? 1 : 0)
        .onDrag {
            guard let u = shot?.url else { return NSItemProvider() }
            return NSItemProvider(contentsOf: u) ?? NSItemProvider()
        }
        .help(L10n.s("Drag and drop anywhere", tr: "Sürükleyip istediğin yere bırak", de: "Ziehen und überall ablegen", fr: "Glissez-déposez où vous voulez", es: "Arrastra y suelta donde quieras", ja: "好きな場所にドラッグ＆ドロップ", zh: "拖放到任意位置"))
    }

    private func subtitle(_ shot: CapturedShot?) -> String {
        guard let shot else { return "" }
        if shot.fromClipboard {
            return String(format: L10n.s("Copied to clipboard · %d×%d", tr: "Panoya kopyalandı · %d×%d", de: "In Zwischenablage kopiert · %d×%d", fr: "Copié dans le presse-papiers · %d×%d", es: "Copiado al portapapeles · %d×%d", ja: "クリップボードにコピー · %d×%d", zh: "已拷贝到剪贴板 · %d×%d"), Int(shot.pixelSize.width), Int(shot.pixelSize.height))
        }
        let folder = FileManager.default.displayName(atPath: shot.url.deletingLastPathComponent().path)
        if shot.pixelSize.width > 0 {
            return "\(folder) · \(Int(shot.pixelSize.width))×\(Int(shot.pixelSize.height))"
        }
        return folder
    }

    private func action(_ symbol: String, id: String, _ run: @escaping () -> Void) -> some View {
        Button {
            run()
            model.haptic(.light)
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { done = id }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { if done == id { done = nil } }
            }
        } label: {
            Image(systemName: done == id ? "checkmark" : symbol)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(done == id ? Color(red: 0.2, green: 0.85, blue: 0.4) : .white)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 30, height: 30)
                .background(Circle().fill(.white.opacity(0.14)))
        }
        .buttonStyle(PressScaleStyle(scale: 0.88))
    }

    private func saveToDesktop(_ shot: CapturedShot?) {
        guard let shot, let desk = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first else { return }
        let dest = desk.appendingPathComponent(shot.url.lastPathComponent)
        try? FileManager.default.copyItem(at: shot.url, to: dest)
    }

    private func copy(_ shot: CapturedShot?) {
        guard let shot else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        if !shot.isVideo, let img = NSImage(contentsOf: shot.url) {
            pb.writeObjects([img, shot.url as NSURL])
        } else {
            pb.writeObjects([shot.url as NSURL])
        }
    }
}
