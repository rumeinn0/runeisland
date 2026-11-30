import SwiftUI

// MARK: - Geçişler

/// Bulanıklaşarak + küçülerek beliren/kaybolan içerik (iOS'taki ada geçişi gibi).
struct BlurFade: ViewModifier {
    var blur: CGFloat
    var opacity: Double
    var scale: CGFloat
    func body(content: Content) -> some View {
        content.blur(radius: blur).opacity(opacity).scaleEffect(scale, anchor: .top)
    }
}

extension AnyTransition {
    static var islandContent: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: BlurFade(blur: 10, opacity: 0, scale: 0.88),
                                 identity: BlurFade(blur: 0, opacity: 1, scale: 1))
                .animation(.spring(response: 0.44, dampingFraction: 0.86).delay(0.06)),
            removal: .modifier(active: BlurFade(blur: 8, opacity: 0, scale: 0.94),
                               identity: BlurFade(blur: 0, opacity: 1, scale: 1))
                .animation(.timingCurve(0.4, 0, 1, 1, duration: 0.13))
        )
    }
}

// MARK: - Ekolayzer

struct EqualizerView: View {
    var color: Color
    var isPlaying: Bool
    var bars = 4
    var barWidth: CGFloat = 3

    private static let speeds: [Double] = [7.1, 9.3, 6.2, 8.4, 7.7]
    private static let phases: [Double] = [0, 1.7, 3.1, 0.9, 2.4]

    /// Gerçek sese tepki (bas solda, tiz sağda). Yalnızca ada açıkken / sözler açıkken verilir:
    /// macOS dinleme sürdükçe menü çubuğunda mor kayıt simgesi gösterir.
    /// Dinlenmezken (ya da izin yoksa) sesi dinlemeyen ama bas/tiz gibi davranan bir taklit oynar.
    var reactive = false
    /// Şarkıya göre biraz farklı tempo (taklit animasyon için).
    var seed = 0
    @AppStorage("reactiveEqualizer") private var reactiveSetting = true
    @State private var holding = false

    private var listening: Bool { reactive && reactiveSetting && isPlaying }

    var body: some View {
        Group {
            if listening {
                // Gerçek ses: seviyeler her karede doğrudan katmanlara yazılır. SwiftUI her karede yeniden
                // çizmez (önceden ada / sözler açıkken tüm pencere 60 kare/sn yeniden düzenleniyordu).
                EqualizerLayerView(color: NSColor(color), isPlaying: isPlaying, bars: bars, barWidth: barWidth,
                                   seed: seed, live: true)
            } else {
                // Dinlemiyorken: animasyon Core Animation'a bir kez verilir, sistem oynatır.
                // Uygulama her karede yeniden çizim yapmaz (adanın tamamı 60 kare/sn yeniden düzenlenmiyordu).
                EqualizerLayerView(color: NSColor(color), isPlaying: isPlaying, bars: bars, barWidth: barWidth, seed: seed)
            }
        }
        .onAppear { hold(listening) }
        .onDisappear { hold(false) }
        .onChange(of: listening) { _, on in hold(on) }
    }

    private func hold(_ on: Bool) {
        guard on != holding else { return }
        holding = on
        if on { AudioSpectrum.shared.retain() } else { AudioSpectrum.shared.release() }
    }

    /// Döngüsel taklit: 8 vuruşta bir kendini tekrarlar (Core Animation'da kesintisiz döngü için).
    /// u: 0…8 vuruş konumu.
    static func loopSim(_ u: Double, _ i: Int, _ bars: Int) -> CGFloat {
        let x = bars > 1 ? Double(i) / Double(bars - 1) : 0.5
        let fi = Double(i)
        let ph = u - floor(u)
        let n = Int(floor(u))
        let w = 2 * Double.pi / 8
        let kick = exp(-ph * 6.5) * (n % 2 == 0 ? 1 : 0.72) * (0.8 + 0.2 * sin(w * u + fi))
        let snare = (n % 2 == 1 ? exp(-ph * 8) : exp(-ph * 14) * 0.25) * 0.85 + 0.2 * abs(sin(w * 3 * u + fi))
        let eighth = u * 2 - floor(u * 2)
        let hat = exp(-eighth * 11) * 0.5
        let jitter = 0.5 + 0.5 * sin(w * Double(13 + 3 * i) * u + fi) * sin(w * Double(9 + 2 * i) * u)
        let treble = hat + jitter * 0.45
        let wBass = max(0, 1 - x * 1.7)
        let wMid = max(0, 1 - abs(x - 0.5) * 2.4)
        let wTreb = max(0, x * 1.7 - 0.7)
        let v = (kick * wBass + snare * wMid + treble * wTreb) / max(0.001, wBass + wMid + wTreb)
        return CGFloat(0.18 + 0.8 * min(1, v))
    }

    /// Dinlemeden "bas solda, tiz sağda" hissi: soldakiler vuruşla ağır ağır zıplar,
    /// ortadakiler trampet gibi ara vuruşta, sağdakiler hızlı ve titrek (zil / hi-hat).
    static func sim(_ t: Double, _ i: Int, _ bars: Int, _ seed: Int) -> CGFloat {
        let x = bars > 1 ? Double(i) / Double(bars - 1) : 0.5
        let bpm = 100 + Double(abs(seed) % 29)
        let beat = t * bpm / 60
        let ph = beat - floor(beat)
        let n = Int(floor(beat))
        let fi = Double(i)
        let kick = exp(-ph * 6.5) * (n % 2 == 0 ? 1 : 0.72) * (0.8 + 0.2 * sin(beat * 0.37 + fi))
        let snare = (n % 2 == 1 ? exp(-ph * 8) : exp(-ph * 14) * 0.25) * 0.85 + 0.2 * abs(sin(t * 2.9 + fi))
        let eighth = beat * 2 - floor(beat * 2)
        let hat = exp(-eighth * 11) * 0.5
        let jitter = 0.5 + 0.5 * sin(t * (17 + fi * 5.3) + fi) * sin(t * (11.7 + fi * 3.1))
        let treble = hat + jitter * 0.45
        let wBass = max(0, 1 - x * 1.7)
        let wMid = max(0, 1 - abs(x - 0.5) * 2.4)
        let wTreb = max(0, x * 1.7 - 0.7)
        let v = (kick * wBass + snare * wMid + treble * wTreb) / max(0.001, wBass + wMid + wTreb)
        return CGFloat(0.18 + 0.8 * min(1, v))
    }

    /// 16 bandı çubuk sayısına böler; her çubuk kendi bandının en güçlüsünü gösterir.
    static func band(_ v: [Float], _ i: Int, _ bars: Int) -> CGFloat {
        let per = Double(v.count) / Double(bars)
        let a = Int((Double(i) * per).rounded()), b = max(a + 1, Int((Double(i + 1) * per).rounded()))
        let m = v[min(a, v.count - 1)..<min(b, v.count)].max() ?? 0
        return CGFloat(0.16 + 0.84 * Double(m))
    }

    private static func level(_ t: Double, _ i: Int) -> CGFloat {
        let s = speeds[i % speeds.count], p = phases[i % phases.count]
        let v = 0.55 * abs(sin(t * s * 0.5 + p)) + 0.45 * abs(sin(t * s * 0.23 + p * 1.9))
        return CGFloat(0.22 + 0.78 * v)
    }
}

/// Ekolayzer çubukları CALayer olarak: taklit animasyon önceden hesaplanıp döngüsel bir
/// anahtar kare animasyonu olarak verilir; çalarken uygulamanın ana iş parçacığı hiç çalışmaz.
struct EqualizerLayerView: NSViewRepresentable {
    var color: NSColor
    var isPlaying: Bool
    var bars: Int
    var barWidth: CGFloat
    var seed: Int
    var live = false

    func makeNSView(context: Context) -> BarsView { BarsView() }
    func updateNSView(_ v: BarsView, context: Context) {
        v.configure(color: color, playing: isPlaying, bars: bars, barWidth: barWidth, seed: seed, live: live)
    }
    static func dismantleNSView(_ v: BarsView, coordinator: ()) { v.stopLink() }

    final class BarsView: NSView {
        private var barLayers: [CAGradientLayer] = []
        private var config: (color: NSColor, playing: Bool, bars: Int, width: CGFloat, seed: Int, size: CGSize)?
        private var want: (color: NSColor, playing: Bool, bars: Int, width: CGFloat, seed: Int) =
            (.white, false, 4, 3, 0)
        private var live = false
        private var link: CADisplayLink?
        private var heights: [CGFloat] = []

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            layer?.masksToBounds = false
        }
        required init?(coder: NSCoder) { fatalError() }
        override var isFlipped: Bool { true }

        func configure(color: NSColor, playing: Bool, bars: Int, barWidth: CGFloat, seed: Int, live: Bool) {
            want = (color, playing, bars, barWidth, seed)
            if live != self.live { self.live = live; config = nil }
            rebuildIfNeeded()
            updateLink()
        }

        // MARK: Canlı mod (gerçek ses)

        private func updateLink() {
            let need = live && want.playing && window != nil
            if need, link == nil {
                let l = displayLink(target: self, selector: #selector(tick))
                l.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
                l.add(to: .main, forMode: .common)
                link = l
            } else if !need {
                stopLink()
            }
        }

        func stopLink() {
            link?.invalidate()
            link = nil
        }

        @objc private func tick() {
            guard let c = config, barLayers.count == c.bars else { return }
            let t = Date().timeIntervalSinceReferenceDate
            let levels = AudioSpectrum.shared.levels()
            if heights.count != c.bars { heights = Array(repeating: c.size.height * 0.2, count: c.bars) }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for (i, b) in barLayers.enumerated() {
                let level = levels.map { EqualizerView.band($0, i, c.bars) } ?? EqualizerView.sim(t, i, c.bars, c.seed)
                let target = max(c.width, c.size.height * level)
                // Hafif yumuşatma: titremesin ama vuruşu kaçırmasın.
                heights[i] += (target - heights[i]) * (target > heights[i] ? 0.7 : 0.35)
                b.bounds.size.height = heights[i]
            }
            CATransaction.commit()
        }

        override func layout() {
            super.layout()
            rebuildIfNeeded()
        }

        /// Pencereden çıkıp geri gelince (ada geçişleri) Core Animation animasyonları silinmiş olabilir: yeniden kur.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            config = nil
            rebuildIfNeeded()
            updateLink()
        }

        private func rebuildIfNeeded() {
            let size = bounds.size
            guard size.width > 0, size.height > 0 else { return }
            if let c = config, c.color == want.color, c.playing == want.playing, c.bars == want.bars,
               c.width == want.width, c.seed == want.seed, c.size == size { return }
            let oldPlaying = config?.playing
            config = (want.color, want.playing, want.bars, want.width, want.seed, size)

            if barLayers.count != want.bars {
                barLayers.forEach { $0.removeFromSuperlayer() }
                barLayers = (0..<want.bars).map { _ in CAGradientLayer() }
                barLayers.forEach { layer?.addSublayer($0) }
            }
            let n = want.bars, w = want.width
            let gap = max(1.5, (size.width - CGFloat(n) * w) / CGFloat(max(n - 1, 1)))
            let rest = max(w, size.height * 0.2)
            CATransaction.begin()
            CATransaction.setDisableActions(oldPlaying == nil || oldPlaying == want.playing)
            CATransaction.setAnimationDuration(0.3)
            for (i, b) in barLayers.enumerated() {
                b.colors = [want.color.cgColor, want.color.withAlphaComponent(0.65).cgColor]
                b.startPoint = CGPoint(x: 0.5, y: 0)
                b.endPoint = CGPoint(x: 0.5, y: 1)
                b.cornerRadius = w / 2
                b.shadowColor = want.color.cgColor
                b.shadowRadius = 2.5
                b.shadowOffset = .zero
                b.shadowOpacity = want.playing ? 0.55 : 0
                b.position = CGPoint(x: CGFloat(i) * (w + gap) + w / 2, y: size.height / 2)
                b.bounds = CGRect(x: 0, y: 0, width: w, height: rest)
                b.removeAnimation(forKey: "eq")
                guard want.playing, !live else { continue }
                // 8 vuruşluk döngü, 30 örnek/sn; şarkıya göre tempo.
                let bpm = 100 + Double(abs(want.seed) % 29)
                let period = 8 * 60 / bpm
                let samples = Int(period * 30)
                let values: [NSNumber] = (0...samples).map { k in
                    let u = Double(k) / Double(samples) * 8
                    let h = max(w, size.height * EqualizerView.loopSim(u, i, n))
                    return NSNumber(value: Double(h))
                }
                let a = CAKeyframeAnimation(keyPath: "bounds.size.height")
                a.values = values
                a.duration = period
                a.repeatCount = .infinity
                a.calculationMode = .linear
                a.isRemovedOnCompletion = false
                // Tüm çubuklar aynı saate bağlı: döngüler birbirinden kaymaz.
                a.beginTime = 0
                b.add(a, forKey: "eq")
            }
            CATransaction.commit()
        }
    }
}

// MARK: - Albüm kapağı

struct ArtworkView: View {
    var image: NSImage?
    var cornerRadius: CGFloat
    var tint: Color = .pink

    var body: some View {
        ZStack {
            if let image {
                // Şarkı değişince kapak yumuşakça bulanıklaşarak yenisine geçer.
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .id(ObjectIdentifier(image))
                    .transition(.asymmetric(
                        insertion: .modifier(active: BlurFade(blur: 8, opacity: 0, scale: 1.08),
                                             identity: BlurFade(blur: 0, opacity: 1, scale: 1)),
                        removal: .opacity))
            } else {
                LinearGradient(colors: [tint.opacity(0.9), tint.opacity(0.45)], startPoint: .topLeading, endPoint: .bottomTrailing)
                GeometryReader { g in
                    Image(systemName: "music.note")
                        .font(.system(size: g.size.width * 0.42, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .animation(.easeInOut(duration: 0.5), value: image.map(ObjectIdentifier.init))
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(.white.opacity(0.08), lineWidth: 0.5)
        )
    }
}

// MARK: - Butonlar

struct PressScaleStyle: ButtonStyle {
    var scale: CGFloat = 0.82
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(configuration.isPressed ? .spring(response: 0.2, dampingFraction: 0.8)
                                               : .spring(response: 0.34, dampingFraction: 0.6),
                       value: configuration.isPressed)
    }
}

struct MediaButton: View {
    let symbol: String
    var size: CGFloat = 17
    let action: () -> Void
    @State private var hovering = false
    @State private var taps = 0

    var body: some View {
        Button {
            taps += 1
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .contentTransition(.symbolEffect(.replace.downUp))
                .symbolEffect(.bounce.down, value: taps)
                .foregroundStyle(.white)
                .frame(width: size * 2.1, height: size * 2.1)
                .background(Circle().fill(.white.opacity(hovering ? 0.12 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(PressScaleStyle())
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
    }
}

// MARK: - Kontrol Merkezi tarzı kaydırıcı

struct PillSlider: View {
    var value: Double
    var icon: String
    var iconVariable: Bool = true
    var onChange: (Double) -> Void
    @State private var dragValue: Double?
    @State private var hovering = false

    var body: some View {
        GeometryReader { g in
            let v = dragValue ?? value
            ZStack(alignment: .leading) {
                Rectangle().fill(.white.opacity(hovering || dragValue != nil ? 0.18 : 0.13))
                Rectangle()
                    .fill(.white)
                    .frame(width: g.size.width * CGFloat(v))
                let fillWidth = g.size.width * CGFloat(v)
                let glyph = Image(systemName: icon, variableValue: iconVariable ? v : nil)
                    .font(.system(size: 11.5, weight: .semibold))
                    .padding(.leading, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                glyph.foregroundStyle(Color.white.opacity(0.85))
                // Dolgunun üstündeki kısım koyu görünür (Kontrol Merkezi gibi).
                glyph.foregroundStyle(Color.black.opacity(0.72))
                    .mask(alignment: .leading) { Rectangle().frame(width: fillWidth) }
            }
            .clipShape(Capsule(style: .continuous))
            .contentShape(Capsule(style: .continuous))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { d in
                        let nv = min(1, max(0, Double(d.location.x / g.size.width)))
                        dragValue = nv
                        onChange(nv)
                    }
                    .onEnded { _ in
                        withAnimation(.islandSnappy) { dragValue = nil }
                    }
            )
        }
        .scaleEffect(dragValue != nil ? 1.05 : 1)
        .animation(.islandSnappy, value: dragValue != nil)
        .onHover { hovering = $0 }
    }
}

// MARK: - Cam kaydırıcı

/// Liquid Glass kapsül kaydırıcı: zemin cam (arkadaki şarkı rengini kırar), dolgu beyaz.
struct GlassSlider: View {
    var value: Double
    var icon: String
    var iconVariable: Bool = true
    var tint: Color = .white
    var onChange: (Double) -> Void
    @State private var dragValue: Double?
    @State private var hovering = false

    var body: some View {
        GeometryReader { g in
            let v = dragValue ?? value
            let h = g.size.height
            // Dolgu kapsül içinde kırpılır: düşük değerde yuvarlak bir nokta değil, gerçek oranda ince şerit.
            let fillWidth = g.size.width * CGFloat(min(1, max(0, v)))
            let active = hovering || dragValue != nil
            ZStack(alignment: .leading) {
                Color.white.opacity(hovering || dragValue != nil ? 0.16 : 0.1)
                Capsule(style: .continuous)
                    .fill(LinearGradient(colors: [.white, .white.opacity(0.88)], startPoint: .top, endPoint: .bottom))
                    .frame(width: fillWidth)
                let glyph = Image(systemName: icon, variableValue: iconVariable ? v : nil)
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.leading, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                glyph.foregroundStyle(Color.white.opacity(0.9))
                glyph.foregroundStyle(Color.black.opacity(0.7))
                    .mask(alignment: .leading) { Rectangle().frame(width: fillWidth) }
                // Üzerine gelince / sürüklerken yüzde görünür; dolguyla kesişen kısım koyu yazılır.
                let pct = Text("\(Int((v * 100).rounded()))")
                    .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                    .padding(.trailing, 11)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                Group {
                    pct.foregroundStyle(Color.white.opacity(0.9))
                    pct.foregroundStyle(Color.black.opacity(0.7))
                        .mask(alignment: .leading) { Rectangle().frame(width: fillWidth) }
                }
                .opacity(active && g.size.width > 70 ? 1 : 0)
                .animation(.easeOut(duration: 0.15), value: active)
            }
            .clipShape(Capsule(style: .continuous))
            .glassRim()
            .liquidGlass(cornerRadius: h / 2, tint: tint)
            .contentShape(Capsule(style: .continuous))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { d in
                        let nv = min(1, max(0, Double(d.location.x / g.size.width)))
                        dragValue = nv
                        onChange(nv)
                    }
                    .onEnded { _ in withAnimation(.islandSnappy) { dragValue = nil } }
            )
        }
        .scaleEffect(dragValue != nil ? 1.06 : (hovering ? 1.02 : 1))
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: dragValue != nil)
        .animation(.easeOut(duration: 0.18), value: hovering)
        .onHover { hovering = $0 }
    }
}

extension View {
    /// Camın ışık alan kenarı: üstte parlak, altta sönük ince çizgi (koyu zeminde de cam belli olsun).
    func glassRim(_ strength: Double = 1) -> some View {
        overlay(
            Capsule(style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white.opacity(0.32 * strength), .white.opacity(0.04 * strength),
                                                      .white.opacity(0.12 * strength)],
                                             startPoint: .top, endPoint: .bottom), lineWidth: 0.8)
                .allowsHitTesting(false)
        )
    }
}

// MARK: - HUD çubuğu

struct HUDBar: View {
    var value: Double
    var tint: Color = .white
    var body: some View {
        GeometryReader { g in
            // Dolgu kanalın içinde kırpılır: düşük değerde nokta değil, soldan ince bir şerit görünür.
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.18))
                Rectangle().fill(tint)
                    .frame(width: g.size.width * CGFloat(min(1, max(0, value))))
            }
            .clipShape(Capsule())
        }
        .animation(.islandSnappy, value: value)
    }
}

// MARK: - Pil simgesi

struct BatteryGlyph: View {
    var level: Int
    var charging: Bool
    var animateFill = false
    @State private var shown: CGFloat = 0

    var body: some View {
        HStack(spacing: 1.5) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .strokeBorder(.white.opacity(0.4), lineWidth: 1)
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(fillColor)
                    .padding(2)
                    .frame(width: 26 * (animateFill ? shown : CGFloat(level) / 100))
                if charging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.5), radius: 1)
                        .frame(width: 26)
                }
            }
            .frame(width: 26, height: 13)
            Capsule().fill(.white.opacity(0.4)).frame(width: 1.8, height: 4.5)
        }
        .onAppear {
            guard animateFill else { return }
            withAnimation(.easeOut(duration: 1.1).delay(0.25)) { shown = max(0.12, CGFloat(level) / 100) }
        }
    }

    private var fillColor: Color {
        if charging { return Color(red: 0.2, green: 0.85, blue: 0.4) }
        if level <= 20 { return .red }
        return .white
    }
}
