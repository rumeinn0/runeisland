import SwiftUI

struct ExpandedIslandView: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var media: MediaController
    @ObservedObject var volume: VolumeController
    @ObservedObject var brightness: BrightnessController
    @ObservedObject var battery: BatteryMonitor
    @ObservedObject var stopwatch: Stopwatch
    @ObservedObject var notifications: NotificationWatcher
    let ns: Namespace.ID
    @Namespace private var tabNS

    private static var dateFormatter: DateFormatter {
        let f = DateFormatter()
        f.locale = L10n.locale
        f.dateFormat = "EEE d MMM"
        return f
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .frame(height: model.baseSize.height)
            ZStack {
                switch model.tab {
                case .media:
                    mediaTab.transition(.tabSlide)
                case .lyrics:
                    LyricsIslandPanel(lyrics: model.lyrics, media: media) {
                        model.collapse()
                        model.openLyrics?()
                    }
                    .transition(.tabSlide)
                case .today:
                    TodayPanel(model: model, calendar: model.calendar, weather: model.weather).transition(.tabSlide)
                case .clock:
                    ClockPanel(model: model, stopwatch: stopwatch, timer: model.timer).transition(.tabSlide)
                case .shelf:
                    ShelfPanel(model: model, shelf: model.shelf).transition(.tabSlide)
                case .clipboard:
                    ClipboardPanel(clipboard: model.clipboard).transition(.tabSlide)
                case .shortcuts:
                    ShortcutsPanel(model: model, shortcuts: model.shortcuts).transition(.tabSlide)
                case .notifications:
                    NotificationsPanel(watcher: notifications).transition(.tabSlide)
                }
            }
            .frame(height: 126, alignment: .top)
            .padding(.top, 4)
            .animation(.spring(response: 0.38, dampingFraction: 0.85), value: model.tab)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, model.contentInset(for: .expanded))
        .background {
            if model.tab == .media && media.hasTrack {
                MusicAmbientGlow(color: media.accent, playing: media.isPlaying)
                    .transition(.opacity.animation(.easeInOut(duration: 0.4)))
            }
        }
    }

    // MARK: Başlık

    private var header: some View {
        HStack(spacing: 8) {
            tabSwitcher
            Spacer(minLength: model.geometry.hasNotch ? model.baseSize.width + 24 : 12)
            // Dar adada sığmazsa önce hava durumu / tarih düşer; yazılar asla iki satıra kırılmaz.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { weatherOrDate; batteryInfo }
                batteryInfo
                Color.clear.frame(width: 0)
            }
            Button {
                model.collapse()
                model.openSettings?()
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(.white.opacity(0.08)))
                    .overlay(Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.32), .white.opacity(0.04)],
                                                                  startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
                    .liquidGlassCircle(interactive: true)
                    .contentShape(Circle())
            }
            .buttonStyle(PressScaleStyle())
            .help(L10n.t(.settings))
        }
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(.white.opacity(0.6))
        .padding(.top, 2)
    }

    @ViewBuilder private var weatherOrDate: some View {
        if model.settings.showWeather, let w = model.weather.current {
            HStack(spacing: 4) {
                Image(systemName: w.symbol).symbolRenderingMode(.multicolor)
                Text("\(w.temperature)°")
            }
            .fixedSize()
            .help("\(w.city) · \(w.description)")
        } else {
            TimelineView(.everyMinute) { ctx in
                Text(Self.dateFormatter.string(from: ctx.date)).fixedSize()
            }
        }
    }

    @ViewBuilder private var batteryInfo: some View {
        if battery.hasBattery {
            HStack(spacing: 5) {
                Text("\(battery.level)%").monospacedDigit()
                BatteryGlyph(level: battery.level, charging: battery.isCharging)
            }
            .fixedSize()
        }
    }

    private var tabSwitcher: some View {
        HStack(spacing: 2) {
            ForEach(model.visibleTabs) { tab in
                let selected = model.tab == tab
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) { model.tab = tab }
                } label: {
                    ZStack {
                        if selected {
                            Capsule(style: .continuous)
                                .fill(.white.opacity(0.2))
                                .glassRim(0.9)
                                .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                                .matchedGeometryEffect(id: "tabPill", in: tabNS)
                        }
                        Image(systemName: tab.symbol)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(selected ? .white : .white.opacity(0.45))
                        if tab == .clock && (stopwatch.isRunning || model.timer.isActive) && !selected {
                            Circle().fill(Color.orange).frame(width: 5, height: 5).offset(x: 9, y: -7)
                        }
                        if tab == .notifications && !notifications.history.isEmpty && !selected {
                            Circle().fill(Color.red).frame(width: 5, height: 5).offset(x: 9, y: -7)
                        }
                    }
                    .frame(width: model.geometry.hasNotch ? 26 : 30, height: 24)
                    .contentShape(Capsule())
                }
                .buttonStyle(PressScaleStyle(scale: 0.9))
                .help(tab.title)
            }
        }
        .padding(2)
        // Cam arkada: önündeki simge ve renkli rozetler (turuncu / kırmızı nokta) soluklaşmaz.
        .background {
            Capsule(style: .continuous)
                .fill(.white.opacity(0.06))
                .liquidGlass(cornerRadius: 14, tint: media.hasTrack && model.tab == .media ? media.accent : nil)
        }
        .glassRim(0.7)
    }

    // MARK: Müzik sekmesi

    private var mediaTab: some View {
        VStack(spacing: 0) {
            Group {
                if media.hasTrack { nowPlaying } else { emptyState }
            }
            .frame(height: 80)
            controls
                .frame(height: 34)
                .padding(.top, 10)
        }
    }

    private var nowPlaying: some View {
        HStack(spacing: 14) {
            ArtworkView(image: media.artwork, cornerRadius: 16, tint: media.source?.tint ?? .pink)
                .matchedGeometryEffect(id: "artwork", in: ns)
                .frame(width: 76, height: 76)
                .shadow(color: media.accent.opacity(0.35), radius: 12, y: 5)
                .scaleEffect(media.isPlaying ? 1 : 0.92)
                .animation(.spring(response: 0.45, dampingFraction: 0.65), value: media.isPlaying)
                .onTapGesture { media.openPlayer() }
                .help(L10n.s("Open player", tr: "Oynatıcıyı aç", de: "Player öffnen", fr: "Ouvrir le lecteur", es: "Abrir reproductor", ja: "プレーヤーを開く", zh: "打开播放器"))

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(media.track?.title ?? "")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .id(media.track?.id)
                            .transition(.push(from: .bottom).combined(with: .opacity))
                        HStack(spacing: 6) {
                            Text(media.track?.artist ?? "")
                                .foregroundStyle(.white.opacity(0.55))
                                .lineLimit(1)
                            if let source = media.source {
                                Text(source.displayName)
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(source.tint)
                                    .padding(.horizontal, 5).padding(.vertical, 1.5)
                                    .background(Capsule().fill(source.tint.opacity(0.15)))
                            }
                        }
                        .font(.system(size: 13))
                    }
                    .animation(.island, value: media.track?.id)
                    Spacer(minLength: 0)
                    EqualizerView(color: model.accentColor, isPlaying: media.isPlaying, bars: 5, barWidth: 3,
                                  reactive: true, seed: media.track.map { Self.seed($0.id) } ?? 0)
                        .frame(width: 26, height: 20)
                        .padding(.top, 2)
                }
                Spacer(minLength: 0)
                ProgressScrubber(media: media, tint: media.accent)
            }
        }
    }

    private var emptyState: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(LinearGradient(colors: [Color(white: 0.22), Color(white: 0.12)], startPoint: .top, endPoint: .bottom))
                Image(systemName: "music.note")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.5))
            }
            .frame(width: 78, height: 78)

            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.t(.noTrackPlaying))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                Text(L10n.s("Choose an app to start listening", tr: "Dinlemeye başlamak için bir uygulama seç", de: "Wähle eine App, um Musik zu hören", fr: "Choisissez une app pour écouter", es: "Elige una app para empezar a escuchar", ja: "アプリを選んで再生を始めましょう", zh: "选择一个应用开始收听"))
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.5))
                HStack(spacing: 8) {
                    LaunchChip(title: "Spotify", symbol: "waveform", tint: MediaSource.spotify.tint) {
                        media.openPlayer(.spotify)
                    }
                    LaunchChip(title: L10n.s("Music", tr: "Müzik", de: "Musik", fr: "Musique", es: "Música", ja: "ミュージック", zh: "音乐"), symbol: "music.note", tint: MediaSource.music.tint) {
                        media.openPlayer(.music)
                    }
                }
                .padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
    }

    private var controls: some View {
        let tint = media.hasTrack ? media.accent : .white
        // Kaydırıcılar esnek: dar adada (ayarlardaki genişlik) taşmaz, ortadaki düğmeler hep ortada kalır.
        return HStack(spacing: 0) {
            GlassSlider(value: Double(volume.isMuted ? 0 : volume.volume), icon: "speaker.wave.3.fill", tint: tint) { v in
                volume.setVolume(Float(v))
            }
            .frame(minWidth: 64, maxWidth: 140)
            .frame(height: 30)

            Spacer(minLength: 10)

            // Apple'ın Dinamik Ada oynatıcısı gibi: arka plansız büyük beyaz simgeler; üstüne gelince cam daire.
            MusicTransportControls(media: media, size: 21, showModes: false, glass: true)
                .frame(width: 150, height: 34)
                .opacity(media.hasTrack ? 1 : 0.4)

            Spacer(minLength: 10)

            if brightness.isAvailable {
                GlassSlider(value: Double(brightness.brightness), icon: "sun.max.fill", iconVariable: false, tint: tint) { v in
                    brightness.setBrightness(Float(v))
                }
                .frame(minWidth: 64, maxWidth: 140)
                .frame(height: 30)
            } else {
                Color.clear.frame(minWidth: 64, maxWidth: 140).frame(height: 30)
            }
        }
    }
}

extension AnyTransition {
    static var tabSlide: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: BlurFade(blur: 6, opacity: 0, scale: 0.96),
                                 identity: BlurFade(blur: 0, opacity: 1, scale: 1)),
            removal: .opacity.animation(.easeOut(duration: 0.1))
        )
    }
}

// MARK: - Kronometre paneli

struct StopwatchPanel: View {
    @ObservedObject var stopwatch: Stopwatch
    private let orange = Color(red: 1, green: 0.62, blue: 0.04)

    var body: some View {
        HStack(alignment: .center, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                TimelineView(.animation(minimumInterval: 1 / 30, paused: !stopwatch.isRunning)) { ctx in
                    Text(Stopwatch.format(stopwatch.elapsed(at: ctx.date)))
                        .font(.system(size: 38, weight: .light).monospacedDigit())
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                }
                if stopwatch.laps.isEmpty {
                    Text(stopwatch.isRunning ? L10n.s("Running", tr: "Çalışıyor", de: "Läuft", fr: "En cours", es: "En marcha", ja: "実行中", zh: "运行中") : (stopwatch.hasStarted ? L10n.s("Paused", tr: "Duraklatıldı", de: "Pausiert", fr: "En pause", es: "En pausa", ja: "一時停止中", zh: "已暂停") : L10n.t(.stopwatchTab)))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.45))
                } else {
                    HStack(spacing: 14) {
                        ForEach(Array(stopwatch.laps.prefix(3).enumerated()), id: \.offset) { i, lap in
                            HStack(spacing: 4) {
                                Text("\(L10n.t(.lap)) \(stopwatch.laps.count - i)")
                                    .foregroundStyle(.white.opacity(0.45))
                                Text(Stopwatch.format(lap))
                                    .foregroundStyle(.white.opacity(0.8))
                                    .monospacedDigit()
                            }
                        }
                    }
                    .font(.system(size: 11, weight: .medium))
                    .transition(.opacity)
                }
            }
            Spacer(minLength: 0)
            ClockButton(title: stopwatch.isRunning ? L10n.t(.lap) : L10n.t(.resetBtn),
                        fg: .white, bg: Color(white: 0.2),
                        enabled: stopwatch.hasStarted) {
                withAnimation(.islandSnappy) {
                    if stopwatch.isRunning { stopwatch.lap() } else { stopwatch.reset() }
                }
            }
            ClockButton(title: stopwatch.isRunning ? L10n.s("Stop", tr: "Durdur", de: "Stopp", fr: "Arrêter", es: "Detener", ja: "停止", zh: "停止") : L10n.t(.start),
                        fg: stopwatch.isRunning ? Color(red: 1, green: 0.27, blue: 0.23) : Color(red: 0.2, green: 0.85, blue: 0.4),
                        bg: stopwatch.isRunning ? Color(red: 0.33, green: 0.08, blue: 0.07) : Color(red: 0.06, green: 0.26, blue: 0.11),
                        enabled: true) {
                withAnimation(.islandSnappy) { stopwatch.toggle() }
            }
        }
        .frame(maxHeight: .infinity)
        .padding(.bottom, 8)
    }
}

/// iOS Saat uygulamasındaki çift halkalı yuvarlak düğme.
struct ClockButton: View {
    let title: String
    let fg: Color
    let bg: Color
    var enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(bg)
                Circle().strokeBorder(Color.black, lineWidth: 2).padding(2)
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(fg)
                    .contentTransition(.interpolate)
            }
            .frame(width: 56, height: 56)
        }
        .buttonStyle(PressScaleStyle(scale: 0.9))
        .opacity(enabled ? 1 : 0.45)
        .disabled(!enabled)
        .animation(.islandSnappy, value: title)
    }
}

// MARK: - İlerleme çubuğu

struct ProgressScrubber: View {
    @ObservedObject var media: MediaController
    var barHeight: CGFloat = 5
    /// Dolgu rengi: verilirse şarkının renginden beyaza akan bir degrade.
    var tint: Color? = nil
    @State private var drag: Double?
    @State private var hovering = false
    @Environment(\.stageFrozen) private var frozen

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15, paused: !media.isPlaying || drag != nil || frozen)) { ctx in
            let duration = media.track?.duration ?? 0
            let pos = drag.map { $0 * duration } ?? media.currentPosition(at: ctx.date)
            let fraction = duration > 0 ? pos / duration : 0

            VStack(spacing: 5) {
                GeometryReader { g in
                    let active = drag != nil || hovering
                    let w = max(0, g.size.width * CGFloat(fraction))
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.16))
                        Capsule()
                            .fill(LinearGradient(colors: [(tint ?? .white).opacity(tint == nil ? 0.85 : 1),
                                                          .white.opacity(drag != nil ? 1 : 0.92)],
                                                 startPoint: .leading, endPoint: .trailing))
                            .frame(width: w)
                            .shadow(color: (tint ?? .white).opacity(tint == nil ? 0 : 0.6), radius: 5)
                        // Üstüne gelince tutamak belirir.
                        Circle()
                            .fill(.white)
                            .frame(width: barHeight + 7, height: barHeight + 7)
                            .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                            .offset(x: w - (barHeight + 7) / 2)
                            .scaleEffect(active ? 1 : 0.2)
                            .opacity(active ? 1 : 0)
                    }
                    .frame(height: active ? barHeight + 2 : barHeight)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { d in drag = min(1, max(0, Double(d.location.x / g.size.width))) }
                            .onEnded { _ in
                                if let drag { media.seek(to: drag * duration) }
                                withAnimation(.islandSnappy) { drag = nil }
                            }
                    )
                    .animation(.islandSnappy, value: drag != nil)
                    .animation(.spring(response: 0.3, dampingFraction: 0.75), value: hovering)
                    .onHover { hovering = $0 }
                }
                .frame(height: 10)

                HStack {
                    Text(Self.format(pos))
                    Spacer()
                    Text("-" + Self.format(max(0, duration - pos)))
                }
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.45))
            }
        }
    }

    static func format(_ s: Double) -> String {
        guard s.isFinite else { return "0:00" }
        let total = Int(s.rounded(.down))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

struct LaunchChip: View {
    let title: String
    let symbol: String
    let tint: Color
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 10, weight: .bold))
                Text(title).font(.system(size: 11.5, weight: .semibold))
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(tint.opacity(hovering ? 0.26 : 0.16)))
        }
        .buttonStyle(PressScaleStyle(scale: 0.92))
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
    }
}
