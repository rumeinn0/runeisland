import SwiftUI

struct IslandRootView: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var settings: AppSettings
    @Namespace private var ns

    var body: some View {
        let p = model.presentation
        let size = model.size(for: p)
        let shape = model.shape(for: p)
        let hidden = model.isHiddenWhenIdle || model.isHiddenForFullscreen
        let large = p == .expanded || p.isBanner
        // Çentikli ekranda ada fiziksel çentiğe yapışır: küçük hâllerinde gölge / çerçeve olmaz (kenarlar çentikle bütünleşir),
        // büyük hâllerde çerçeve üst kenarda (ekran kenarına bitişik kısımda) silikleşir.
        let hardwareNotch = settings.style == .notch && model.geometry.hasNotch
        let edgeFX = !(hardwareNotch && !large)
        let fade1 = min(0.5, 16 / max(size.height, 1)), fade2 = min(1, 48 / max(size.height, 1))
        let borderStops: [Gradient.Stop] = hardwareNotch
            ? [Gradient.Stop(color: .clear, location: 0), Gradient.Stop(color: .clear, location: fade1),
               Gradient.Stop(color: .black, location: fade2)]
            : [Gradient.Stop(color: .black, location: 0), Gradient.Stop(color: .black, location: 1)]
        // Bildirim, iPhone'daki gibi hafif yaylanarak aşağı açılır.
        let anim = p == .notification ? Animation.spring(response: 0.5, dampingFraction: 0.68, blendDuration: 0.1)
                                      : model.settings.islandAnimation(expanding: large)

        ZStack(alignment: .top) {
            shape.fill(Color.black)
            IslandContent(model: model, presentation: p, ns: ns)
                .frame(width: size.width, height: size.height, alignment: .top)
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .overlay(
            shape.stroke(
                LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom),
                lineWidth: 1)
                .mask(LinearGradient(stops: borderStops, startPoint: .top, endPoint: .bottom))
                .opacity(settings.showBorder && p != .idle && edgeFX ? 1 : 0)
        )
        .contentShape(shape)
        .background(
            shape.fill(Color.black)
                .shadow(color: .black.opacity(large ? 0.55 : 0.3), radius: large ? 26 : 8, y: large ? 14 : 3)
                .opacity(settings.showShadow && p != .idle && edgeFX ? 1 : 0)
        )
        .scaleEffect(hidden ? 0.55 : (model.isHovering && !large && p != .idle && !model.isLocked ? 1.045 : 1), anchor: .top)
        .opacity(hidden ? 0 : 1)
        .padding(.top, model.topOffset)
        .onTapGesture { model.handleTap() }
        .shelfDropTarget(model)
        .contextMenu {
            Button(L10n.t(.settingsEllipsis)) { model.openSettings?() }
            Picker("Stil", selection: $settings.style) {
                ForEach(IslandStyle.allCases) { Text($0.title).tag($0) }
            }
            Divider()
            Button(model.stopwatch.isRunning ? L10n.t(.stopStopwatch) : L10n.t(.startStopwatch)) {
                model.stopwatch.toggle()
            }
            Divider()
            Button(L10n.t(.quitApp)) { NSApp.terminate(nil) }
        }
        .animation(anim, value: p)
        .animation(anim, value: settings.style)
        .animation(anim, value: model.geometry)
        .animation(anim, value: hidden)
        .animation(.spring(response: 0.32, dampingFraction: 0.62), value: model.isHovering)
        .animation(anim, value: size)
        .animation(anim, value: settings.cornerRadius)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

struct IslandContent: View {
    @ObservedObject var model: IslandViewModel
    let presentation: IslandPresentation
    let ns: Namespace.ID

    var body: some View {
        ZStack(alignment: .top) {
            switch presentation {
            case .idle:
                Color.clear
            case .music:
                CompactMusicView(model: model, media: model.media, ns: ns)
                    .transition(.islandContent)
            case .stopwatch:
                CompactStopwatchView(model: model, stopwatch: model.stopwatch)
                    .transition(.islandContent)
            case .timer:
                CompactTimerView(model: model, timer: model.timer)
                    .transition(.islandContent)
            case .unlock:
                CompactUnlockView(model: model)
                    .transition(.islandContent)
            case .locked:
                CompactLockedView(model: model)
                    .id(model.lockAnimationToken)
                    .transition(.islandContent)
            case .dnd:
                CompactFocusView(model: model, focus: model.focus)
                    .transition(.islandContent)
            case .bluetooth:
                CompactBluetoothView(model: model)
                    .transition(.islandContent)
            case .airpods:
                AirPodsBannerView(model: model)
                    .transition(.islandContent)
            case .screenshot:
                ScreenshotBannerView(model: model)
                    .transition(.islandContent)
            case .event:
                EventBannerView(model: model)
                    .transition(.islandContent)
            case .upcoming:
                CompactUpcomingView(model: model)
                    .transition(.islandContent)
            case .timerDone:
                TimerDoneBannerView(model: model)
                    .transition(.islandContent)
            case .recording:
                CompactRecordingView(model: model, system: model.system)
                    .transition(.islandContent)
            case .hud(let kind):
                CompactHUDView(model: model, kind: kind)
                    .transition(.islandContent)
            case .charging:
                ChargingView(model: model, battery: model.battery)
                    .transition(.islandContent)
            case .notification:
                NotificationBannerView(model: model)
                    .transition(.asymmetric(insertion: .identity,
                                            removal: .opacity.combined(with: .scale(scale: 0.85, anchor: .top))))
            case .expanded:
                ExpandedIslandView(model: model, media: model.media, volume: model.volume,
                                   brightness: model.brightness, battery: model.battery,
                                   stopwatch: model.stopwatch, notifications: model.notifications, ns: ns)
                    .transition(.islandContent)
            }
        }
    }
}

// MARK: - Kompakt: Müzik (Canlı Etkinlik)

extension View {
    /// Şarkı kimliğinden sabit bir sayı (her açılışta aynı).
    static func seed(_ s: String) -> Int { s.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } }
}

struct CompactMusicView: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var media: MediaController
    let ns: Namespace.ID

    var body: some View {
        let h = model.baseSize.height
        let art = min(26, max(16, h - 12))
        HStack(spacing: 0) {
            ArtworkView(image: media.artwork, cornerRadius: art * 0.26, tint: media.source?.tint ?? .pink)
                .matchedGeometryEffect(id: "artwork", in: ns)
                .frame(width: art, height: art)
            Spacer(minLength: model.baseSize.width)
            // Sözler açıkken (ada sözlerin üstünde görünür) gerçek sese tepki verir.
            EqualizerView(color: model.accentColor, isPlaying: media.isPlaying, bars: 4, barWidth: 2.8,
                          reactive: model.lyricsOpen, seed: media.track.map { Self.seed($0.id) } ?? 0)
                .frame(width: art * 0.85, height: art * 0.62)
        }
        .padding(.horizontal, model.contentInset(for: .music))
        .frame(height: h)
    }
}

// MARK: - Kompakt: Kronometre

struct CompactStopwatchView: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var stopwatch: Stopwatch
    private let orange = Color(red: 1, green: 0.62, blue: 0.04)

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: "stopwatch.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(orange)
                .symbolEffect(.pulse, options: .repeating, isActive: stopwatch.isRunning)
            Spacer(minLength: model.baseSize.width)
            TimelineView(.animation(minimumInterval: 1 / 20, paused: !stopwatch.isRunning)) { ctx in
                Text(Stopwatch.format(stopwatch.elapsed(at: ctx.date)))
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(orange)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .padding(.horizontal, model.contentInset(for: .stopwatch))
        .frame(height: model.baseSize.height)
    }
}

// MARK: - Kompakt: Ekran kaydı

struct CompactRecordingView: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var system: SystemMonitor
    @State private var blink = false

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                Circle()
                    .fill(Color.red)
                    .frame(width: 9, height: 9)
                    .shadow(color: .red.opacity(0.8), radius: blink ? 5 : 1)
                    .opacity(blink ? 1 : 0.45)
                    .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: blink)
                Text(L10n.t(.recordingActive))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                    .fixedSize()
            }
            Spacer(minLength: model.baseSize.width)
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                Text(Stopwatch.format(ctx.date.timeIntervalSince(system.recordingStart ?? ctx.date), centiseconds: false))
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Color(red: 1, green: 0.35, blue: 0.35))
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .padding(.horizontal, model.contentInset(for: .recording))
        .frame(height: model.baseSize.height)
        .onAppear {
            DispatchQueue.main.async { blink = true }
        }
    }
}

// MARK: - Kompakt: Ses / Parlaklık

struct CompactHUDView: View {
    @ObservedObject var model: IslandViewModel
    let kind: HUDKind
    private let sun = Color(red: 1, green: 0.84, blue: 0.3)

    var body: some View {
        let value = model.hudMuted ? 0 : model.hudValue
        let colorful = model.settings.colorfulHUD
        HStack(spacing: 0) {
            icon(value)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(kind == .brightness && colorful ? sun : .white)
                .frame(width: 26, alignment: .leading)
            Spacer(minLength: model.baseSize.width)
            HStack(spacing: 7) {
                HUDBar(value: value, tint: kind == .brightness && colorful ? sun : (model.settings.accentTheme.color ?? .white))
                    .frame(width: 42 * min(1.3, CGFloat(model.settings.wingScale)), height: 5.5)
                Text("\(Int((value * 100).rounded()))")
                    .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.92))
                    .contentTransition(.numericText(value: value))
                    .animation(.islandSnappy, value: value)
                    .frame(width: 24, alignment: .trailing)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, model.contentInset(for: .hud(kind)))
        .frame(height: model.baseSize.height)
    }

    @ViewBuilder
    private func icon(_ v: Double) -> some View {
        switch kind {
        case .volume:
            Image(systemName: model.hudMuted || v < 0.001 ? "speaker.slash.fill" : "speaker.wave.3.fill",
                  variableValue: v)
                .contentTransition(.symbolEffect(.replace))
        case .brightness:
            Image(systemName: v < 0.45 ? "sun.min.fill" : "sun.max.fill")
                .contentTransition(.symbolEffect(.replace))
        }
    }
}

// MARK: - Kompakt: Şarj

struct ChargingView: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var battery: BatteryMonitor
    private let green = Color(red: 0.2, green: 0.85, blue: 0.4)

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "bolt.fill")
                    .foregroundStyle(green)
                    .symbolEffect(.pulse, options: .repeating)
                Text(L10n.s("Charging", tr: "Şarj", de: "Laden", fr: "Charge", es: "Carga", ja: "充電", zh: "充电"))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                    .fixedSize()
            }
            .font(.system(size: 13, weight: .semibold))
            Spacer(minLength: model.baseSize.width)
            HStack(spacing: 6) {
                Text("%\(battery.level)")
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(green)
                    .lineLimit(1)
                    .fixedSize()
                    .contentTransition(.numericText())
                BatteryGlyph(level: battery.level, charging: true, animateFill: true)
            }
        }
        .padding(.horizontal, model.contentInset(for: .charging))
        .frame(height: model.baseSize.height)
    }
}

// MARK: - Bildirim afişi

/// iPhone'daki gibi: uygulama simgesi adanın ortasından doğup yerine süzülür, rengi afişe yayılır,
/// yazılar soldan sağa açılır ve afişin üzerinden bir kez ışık geçer.
struct NotificationBannerView: View {
    @ObservedObject var model: IslandViewModel
    @State private var shown = false

    var body: some View {
        let n = model.currentNotification
        let size = model.size(for: .notification)
        let topBand = model.geometry.hasNotch ? model.baseSize.height : 0
        let iconSize: CGFloat = 40

        // iPhone'daki gibi: ada aşağı doğru esneyerek kart olur, içerik o sırada hafifçe büyüyüp bulanıklıktan netleşir.
        VStack(spacing: 0) {
            Color.clear.frame(height: topBand)
            HStack(spacing: 12) {
                NotificationIcon(image: n?.icon, size: iconSize, tint: n?.tint ?? Color(red: 1, green: 0.3, blue: 0.3))
                VStack(alignment: .leading, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(n?.title.isEmpty == false ? n!.title : (n?.appName ?? ""))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Spacer(minLength: 6)
                        Text(L10n.t(.now).lowercased(with: L10n.locale))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.45))
                            .fixedSize()
                    }
                    if let body = n?.body, !body.isEmpty {
                        Text(body)
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.78))
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, 20)
            .frame(maxHeight: .infinity)
        }
        .frame(width: size.width, height: size.height)
        .scaleEffect(shown ? 1 : 0.82, anchor: .top)
        .blur(radius: shown ? 0 : 7)
        .opacity(shown ? 1 : 0)
        .onAppear {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.78).delay(0.1)) { shown = true }
        }
        .id(n?.id)
    }
}

/// Yazı hafif bulanık ve biraz soldan süzülerek netleşir.
struct WipeReveal: ViewModifier {
    var on: Bool
    var delay: Double
    func body(content: Content) -> some View {
        content
            .blur(radius: on ? 0 : 5)
            .offset(x: on ? 0 : -16)
            .opacity(on ? 1 : 0)
            .animation(.spring(response: 0.55, dampingFraction: 0.86).delay(delay), value: on)
    }
}

struct NotificationIcon: View {
    var image: NSImage?
    var size: CGFloat
    var tint: Color = Color(red: 0.2, green: 0.85, blue: 0.4)

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
            } else {
                // Uygulama bilinmiyorsa: iOS tarzı zil simgesi.
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 1, green: 0.36, blue: 0.33), Color(red: 0.9, green: 0.16, blue: 0.2)],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                            .fill(LinearGradient(colors: [.white.opacity(0.3), .clear], startPoint: .top, endPoint: .center))
                    )
                    .overlay(
                        Image(systemName: "bell.fill")
                            .font(.system(size: size * 0.46, weight: .semibold))
                            .foregroundStyle(.white)
                    )
            }
        }
        .frame(width: size, height: size)
    }
}
