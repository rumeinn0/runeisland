import SwiftUI
import AppKit
import CoreImage

// MARK: - Liquid Glass

extension View {
    /// macOS 26+ üzerinde gerçek Liquid Glass, daha eskilerde buzlu cam.
    @ViewBuilder
    func liquidGlass(cornerRadius: CGFloat, tint: Color? = nil, interactive: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), !GlassRendering.disabled {
            let glass: Glass = {
                var g = Glass.regular
                if let tint { g = g.tint(tint.opacity(0.25)) }
                if interactive { g = g.interactive() }
                return g
            }()
            self.glassEffect(glass, in: .rect(cornerRadius: cornerRadius))
        } else {
            liquidGlassFallback(cornerRadius: cornerRadius)
        }
        #else
        liquidGlassFallback(cornerRadius: cornerRadius)
        #endif
    }

    private func liquidGlassFallback(cornerRadius: CGFloat) -> some View {
        self.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(.white.opacity(0.18), lineWidth: 0.8))
    }

    @ViewBuilder
    func liquidGlassCircle(interactive: Bool = true) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), !GlassRendering.disabled {
            self.glassEffect(interactive ? Glass.regular.interactive() : .regular, in: .circle)
        } else {
            self.background(.ultraThinMaterial, in: Circle())
        }
        #else
        self.background(.ultraThinMaterial, in: Circle())
        #endif
    }
}

// MARK: - Akan albüm kapağı arka planı (Apple Music gibi)

extension Color {
    /// Rengi siyaha doğru karıştırır (0 = aynı, 1 = siyah).
    func darkened(_ amount: CGFloat) -> Color {
        Color(nsColor: NSColor(self).usingColorSpace(.deviceRGB)?.blended(withFraction: amount, of: .black) ?? .black)
    }
}

/// Apple Music'teki gibi akan kapak zemini: bulanık kapağın birkaç kopyası farklı hız ve yönlerde
/// yavaşça döner ve süzülür; üst üste binen renkler canlı, sürekli değişen bir renk alanı oluşturur.
/// Tüm hareket Core Animation'da (render sunucusunda) çalışır: SwiftUI her karede hiçbir şey hesaplamaz.
private struct FlowingArtwork: NSViewRepresentable {
    let image: NSImage
    let flowing: Bool

    /// (boyut: ekranın uzun kenarına oran, merkez x/y oranı, dönüş süresi sn (− ters yön), saydamlık, süzülme süresi)
    private static let blobs: [(size: CGFloat, x: CGFloat, y: CGFloat, spin: Double, alpha: Float, drift: Double)] = [
        (1.7, 0.5, 0.5, 90, 1.0, 0),
        (1.15, 0.22, 0.28, -64, 0.9, 23),
        (1.05, 0.8, 0.74, 52, 0.85, 29),
        (0.85, 0.74, 0.2, -46, 0.75, 19),
        (0.8, 0.3, 0.82, 38, 0.7, 31),
    ]

    final class Host: NSView {
        var layersList: [CALayer] = []
        var isFlowing = false
        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            layer?.masksToBounds = true
            for (i, _) in FlowingArtwork.blobs.enumerated() {
                let l = CALayer()
                l.contentsGravity = .resizeAspectFill
                l.minificationFilter = .trilinear
                l.magnificationFilter = .linear
                // Maske yok: küçük lekelerin yumuşak kenarı görüntünün içine önceden işlenir (softImage).
                // Dönen katmanlarda maske her karede ekran dışı çizim gerektiriyor, açılışı kastırıyordu.
                layer?.addSublayer(l)
                layersList.append(l)
            }
        }
        required init?(coder: NSCoder) { nil }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func layout() {
            super.layout()
            let S = max(bounds.width, bounds.height)
            CATransaction.begin(); CATransaction.setDisableActions(true)
            for (i, b) in FlowingArtwork.blobs.enumerated() {
                let l = layersList[i]
                l.bounds = CGRect(x: 0, y: 0, width: S * b.size, height: S * b.size)
                l.position = CGPoint(x: bounds.width * b.x, y: bounds.height * b.y)
                l.opacity = b.alpha
            }
            CATransaction.commit()
        }

        func setFlowing(_ on: Bool) {
            guard on != isFlowing else { return }
            isFlowing = on
            let S = max(bounds.width, bounds.height)
            for (i, b) in FlowingArtwork.blobs.enumerated() {
                let l = layersList[i]
                if on {
                    let r = CABasicAnimation(keyPath: "transform.rotation.z")
                    r.fromValue = 0
                    r.toValue = (b.spin > 0 ? 1 : -1) * Double.pi * 2
                    r.duration = abs(b.spin)
                    r.repeatCount = .infinity
                    l.add(r, forKey: "spin")
                    if b.drift > 0 {
                        let d = CABasicAnimation(keyPath: "position")
                        let p = l.position
                        d.fromValue = NSValue(point: CGPoint(x: p.x - S * 0.07, y: p.y + S * 0.05))
                        d.toValue = NSValue(point: CGPoint(x: p.x + S * 0.07, y: p.y - S * 0.05))
                        d.duration = b.drift
                        d.autoreverses = true
                        d.repeatCount = .infinity
                        d.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                        l.add(d, forKey: "drift")
                    }
                } else {
                    // Durdururken o anki halinde dondur (sıçrama olmasın).
                    if let p = l.presentation() {
                        CATransaction.begin(); CATransaction.setDisableActions(true)
                        l.transform = p.transform
                        CATransaction.commit()
                    }
                    l.removeAnimation(forKey: "spin")
                    l.removeAnimation(forKey: "drift")
                }
            }
        }
    }

    func makeNSView(context: Context) -> Host { Host() }

    /// Görüntünün kenarlarını dairesel olarak saydamlaştırır (lekeler birbirine yumuşakça karışsın).
    private static let softCache = NSCache<CGImage, CGImage>()
    static func softEdged(_ cg: CGImage) -> CGImage? {
        if let hit = softCache.object(forKey: cg) { return hit }
        let w = cg.width, h = cg.height
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let r = CGFloat(min(w, h)) / 2
        let center = CGPoint(x: CGFloat(w) / 2, y: CGFloat(h) / 2)
        guard let g = CGGradient(colorSpace: CGColorSpaceCreateDeviceGray(),
                                 colorComponents: [1, 1, 1, 0.6, 1, 0] as [CGFloat],
                                 locations: [0, 0.45, 1], count: 3) else { return nil }
        // Önce alfa maskesi olarak degrade, sonra görüntü yalnızca o alfaya çizilir.
        ctx.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: r, options: [])
        ctx.setBlendMode(.sourceIn)
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        let out = ctx.makeImage()
        if let out { softCache.setObject(out, forKey: cg) }
        return out
    }

    func updateNSView(_ v: Host, context: Context) {
        let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        if (v.layersList.first?.contents as AnyObject?) !== cg {
            let soft = cg.flatMap(Self.softEdged)
            let fade = CATransition()
            fade.duration = 0.9
            fade.type = .fade
            for (i, l) in v.layersList.enumerated() {
                l.add(fade, forKey: "contents")
                l.contents = i == 0 ? cg : (soft ?? cg)
            }
        }
        v.layoutSubtreeIfNeeded()
        v.setFlowing(flowing)
    }
}

struct ArtworkBackdrop: View {
    var image: NSImage?
    var tint: Color
    /// Albümün ana rengi: zemin bundan türetilir (siyah yerine).
    var base: Color? = nil
    /// false: hareketsiz (ucuz).
    var animated = true
    @State private var blurred: NSImage?
    @State private var flow = false

    init(image: NSImage?, tint: Color, base: Color? = nil, animated: Bool = true) {
        self.image = image
        self.tint = tint
        self.base = base
        self.animated = animated
        // Önceden hazırlanmışsa ilk karede hazır olsun (açılışta renk sıçraması olmasın).
        _blurred = State(initialValue: image.flatMap { Self.cache.object(forKey: $0) })
    }

    /// Şarkı değişince arka planı önceden hazırlar.
    static func warm(_ image: NSImage?) {
        guard let image, cache.object(forKey: image) == nil else { return }
        DispatchQueue.global(qos: .utility).async {
            if let r = makeBlurred(image) { cache.setObject(r, forKey: image) }
        }
    }

    var body: some View {
        GeometryReader { g in
            ZStack {
                if let base {
                    LinearGradient(colors: [base.darkened(0.2), base.darkened(0.5)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                } else {
                    Color.black
                }
                if let blurred {
                    FlowingArtwork(image: blurred, flowing: flow)
                        .frame(width: g.size.width, height: g.size.height)
                        .transition(.opacity)
                } else {
                    LinearGradient(colors: [tint.opacity(0.7), .black], startPoint: .topLeading, endPoint: .bottomTrailing)
                }
                // Okunabilirlik: renkleri öldürmeden hafif karartma, alta doğru biraz daha koyu.
                LinearGradient(colors: [.black.opacity(0.06), .black.opacity(0.26)], startPoint: .top, endPoint: .bottom)
            }
            .frame(width: g.size.width, height: g.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.8), value: blurred)
        .onAppear {
            prepare()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { flow = animated }
        }
        .onChange(of: animated) { _, a in
            // Açılış dönüşümü bitince akmaya başlar: geçiş sırasında ekran kartına ek iş binmesin.
            DispatchQueue.main.asyncAfter(deadline: .now() + (a ? 0.8 : 0)) { flow = animated }
        }
        .onChange(of: image) { _, _ in prepare() }
    }

    private func prepare() {
        guard let image else { blurred = nil; return }
        if let hit = Self.cache.object(forKey: image) { blurred = hit; return }
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Self.makeBlurred(image)
            DispatchQueue.main.async {
                if let result { Self.cache.setObject(result, forKey: image) }
                blurred = result
            }
        }
    }

    private static let cache = NSCache<NSImage, NSImage>()

    /// Küçült, bulanıklaştır, renkleri canlandır: Apple Music'teki gibi doygun ama yumuşak renk alanı.
    private static func makeBlurred(_ image: NSImage) -> NSImage? {
        guard let tiff = image.tiffRepresentation, let ci = CIImage(data: tiff) else { return nil }
        let scale = 96 / max(ci.extent.width, ci.extent.height)
        let small = ci.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let blurred = small.clampedToExtent()
            .applyingGaussianBlur(sigma: 7)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.75,
                                                            kCIInputBrightnessKey: 0.04,
                                                            kCIInputContrastKey: 1.08])
            .applyingFilter("CIVibrance", parameters: ["inputAmount": 0.6])
            .cropped(to: small.extent)
        let ctx = CIContext()
        guard let cg = ctx.createCGImage(blurred, from: blurred.extent) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }
}

// MARK: - Büyük senkron söz listesi

struct LyricsScrollView: View {
    @ObservedObject var lyrics: LyricsService
    @ObservedObject var media: MediaController
    @ObservedObject var tracker: LyricsLineTracker
    var fontSize: CGFloat = 30
    var horizontalPadding: CGFloat = 36
    @State private var editing = false

    var body: some View {
        content
            .sheet(isPresented: $editing) {
                LyricsEditor(lyrics: lyrics, media: media, text: lyrics.editableText) { editing = false }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch lyrics.state {
        case .synced:
            // Liste yalnızca satır değiştiğinde yeniden çizilir (takipçi sadece o zaman yayın yapar).
            SyncedLyricsList(lines: lyrics.lines, current: tracker.index, interlude: tracker.interlude,
                             fontSize: fontSize, horizontalPadding: horizontalPadding, media: media,
                             onTap: { line in
                                 // "Dokunarak eşitle" açıksa dokunulan satır şu an söyleniyor demektir.
                                 if media.lyricsSyncArmed { media.syncLyrics(toLineAt: line.time) }
                                 else { media.seek(to: line.time) }
                             },
                             onEdit: { editing = true })
        case .plain:
            ScrollView(showsIndicators: false) {
                Text(lyrics.plainText)
                    .font(.system(size: fontSize * 0.8, weight: .bold))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineSpacing(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, horizontalPadding)
                    .padding(.vertical, 40)
            }
            .overlay(alignment: .bottom) {
                pill(L10n.s("Sync lyrics", tr: "Sözleri zamanla", de: "Liedtexte synchronisieren", fr: "Synchroniser les paroles", es: "Sincronizar letras", ja: "歌詞のタイミング調整", zh: "调整歌词时间"), symbol: "waveform.badge.plus") { editing = true }
                    .padding(.bottom, 18)
            }
        case .loading:
            message(symbol: nil, L10n.s("Searching lyrics…", tr: "Sözler aranıyor…", de: "Liedtexte werden gesucht…", fr: "Recherche des paroles…", es: "Buscando letras…", ja: "歌詞を検索中…", zh: "正在搜索歌词…"))
        case .notFound:
            VStack(spacing: 18) {
                message(symbol: "quote.bubble", L10n.s("No lyrics found for this song", tr: "Bu şarkı için söz bulunamadı", de: "Keine Liedtexte für diesen Song gefunden", fr: "Aucune parole trouvée pour ce titre", es: "No se encontró la letra de esta canción", ja: "この曲の歌詞が見つかりません", zh: "未找到这首歌的歌词"))
                    .frame(maxHeight: 120)
                if media.hasTrack {
                    pill(L10n.s("Add your own lyrics", tr: "Kendi sözünü ekle", de: "Eigene Liedtexte hinzufügen", fr: "Ajouter vos paroles", es: "Añadir tu propia letra", ja: "自分の歌詞を追加", zh: "添加自己的歌词"), symbol: "plus.bubble.fill") { editing = true }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .idle:
            message(symbol: "music.note", media.hasTrack ? L10n.s("Loading lyrics…", tr: "Sözler yükleniyor…", de: "Liedtexte werden geladen…", fr: "Chargement des paroles…", es: "Cargando letras…", ja: "歌詞を読み込み中…", zh: "正在加载歌词…") : L10n.s("Nothing playing", tr: "Şu an çalan yok", de: "Keine Wiedergabe", fr: "Aucune lecture en cours", es: "Nada en reproducción", ja: "再生中の曲はありません", zh: "当前没有播放"))
        }
    }

    private func pill(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 16).padding(.vertical, 9)
                .background(Capsule().fill(.white.opacity(0.16)))
                .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
        }
        .buttonStyle(PressScaleStyle(scale: 0.94))
    }

    private func message(symbol: String?, _ text: String) -> some View {
        VStack(spacing: 12) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 34, weight: .semibold))
            } else {
                ProgressView().controlSize(.large).tint(.white)
            }
            Text(text).font(.system(size: 17, weight: .semibold))
        }
        .foregroundStyle(.white.opacity(0.6))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Kilit ekranındaki kapalı sahne: hazır bekler (açılış anında kurulmasın diye) ama hiçbir zamanlayıcı çalışmaz.
private struct StageFrozenKey: EnvironmentKey { static let defaultValue = false }
private struct StageDimmedKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// Kilit ekranı uyku modu: denetimler söner, yalnızca söylenen satır parlak kalır.
    var stageDimmed: Bool {
        get { self[StageDimmedKey.self] }
        set { self[StageDimmedKey.self] = newValue }
    }
    var stageFrozen: Bool {
        get { self[StageFrozenKey.self] }
        set { self[StageFrozenKey.self] = newValue }
    }
}

/// Söz listesinin kaydırma motoru: her satırın konumu zamana bağlı bir yay formülüyle hesaplanır.
/// Her hedef değişimi bir "adım" olarak eklenir; adımlar üst üste toplanır (süperpozisyon), böylece
/// bir geçiş sürerken yenisi gelse de hiçbir satır zıplamaz. Dalga: hareketin önündeki satırlar önce,
/// arkadakiler biraz geriden gelir; satır sırası hiçbir anda bozulmaz.
final class LyricsScrollAnimator {
    struct Step { let delta: CGFloat; let start: Double; let focus: Int; let wave: Bool }
    private(set) var base: CGFloat = 0
    private(set) var steps: [Step] = []
    private var last: CGFloat?
    var snapUntil: Double = 0

    /// Apple tarzı yumuşak yay: tepki ~0,75 sn, hafif esnek (sönüm 0,86).
    private static let omega = 2 * Double.pi / 0.75
    private static let zeta = 0.86
    static let settle: Double = 1.5
    static let lagPerRow: Double = 0.045

    static func progress(_ t: Double) -> Double {
        guard t > 0 else { return 0 }
        guard t < settle else { return 1 }
        let wd = omega * (1 - zeta * zeta).squareRoot()
        return 1 - exp(-zeta * omega * t) * (cos(wd * t) + zeta / (1 - zeta * zeta).squareRoot() * sin(wd * t))
    }

    func reset() { base = 0; steps = []; last = nil }

    func update(target: CGFloat, focus: Int, wave: Bool, now: Double) {
        guard let l = last, now >= snapUntil else {
            base = target; steps = []; last = target
            return
        }
        let d = target - l
        guard abs(d) > 0.5 else { return }
        steps.append(Step(delta: d, start: now, focus: focus, wave: wave))
        last = target
    }

    /// Elle kaydırmadan dönüş: kaydırılan miktar yumuşakça sıfırlanır.
    func absorb(userOffset u: CGFloat, now: Double) {
        guard u != 0 else { return }
        base -= u
        steps.append(Step(delta: u, start: now, focus: 0, wave: false))
    }

    func lag(_ order: Int, _ s: Step) -> Double {
        guard s.wave else { return 0 }
        // İleri (yukarı kayma): odağın altındakiler gecikir. Geri: üsttekiler gecikir.
        let k = s.delta > 0 ? order - s.focus : s.focus - order
        return Double(min(max(k, 0), 7)) * Self.lagPerRow
    }

    func value(order: Int, now: Double) -> CGFloat {
        var v = base
        for s in steps { v += s.delta * CGFloat(Self.progress(now - s.start - lag(order, s))) }
        return v
    }

    /// Biten adımları tabana katar. Animasyon sürüyorsa true.
    @discardableResult
    func prune(now: Double) -> Bool {
        steps.removeAll { s in
            let done = now - s.start > Self.settle + 7 * Self.lagPerRow
            if done { base += s.delta }
            return done
        }
        return !steps.isEmpty
    }

    var endTime: Double { steps.map { $0.start + Self.settle + 7 * Self.lagPerRow }.max() ?? 0 }
}

/// Apple Music tarzı söz listesi:
/// - satır değişince satırlar dalga gibi akıcı kayar (konumlar zamana bağlı yayla hesaplanır),
/// - uzun ara müziklerde üç nokta dolarak nefes alır,
/// - elle kaydırılabilir; kaydırırken tüm satırlar netleşir, bir süre sonra söylenen satıra döner.
struct SyncedLyricsList: View {
    let lines: [LyricLine]
    let current: Int?
    var interlude: Int? = nil
    let fontSize: CGFloat
    let horizontalPadding: CGFloat
    @ObservedObject var media: MediaController
    let onTap: (LyricLine) -> Void
    var onEdit: (() -> Void)? = nil
    @State private var hovered: Int?
    @State private var rowH: [Int: CGFloat] = [:]
    @State private var userOffset: CGFloat = 0
    @State private var userScrolling = false
    @State private var returnWork: DispatchWorkItem?
    @State private var scrollMonitor: Any?
    @State private var frameInWindow: CGRect = .zero
    @State private var animator = LyricsScrollAnimator()
    @State private var animating = false
    @State private var stopWork: DispatchWorkItem?
    /// Kaydırma dinleyicisinin her karede güncel bilgiye ulaşması için (kapanış eski struct'ı yakalar).
    @State private var scrollBox = ScrollBox()
    @Environment(\.stageFrozen) private var frozen
    @Environment(\.stageDimmed) private var sleeping

    final class ScrollBox {
        weak var window: NSWindow?
        var minOffset: CGFloat = -4000
        var maxOffset: CGFloat = 4000
    }

    /// Ara müzik satırlarının kimliği (söz satırlarıyla çakışmasın).
    private static func dotsID(_ i: Int) -> Int { 1_000_000 + i }

    /// Listedeki bir öğe (söz satırı ya da ara müzik noktaları) ve listenin başından uzaklığı.
    private struct Item: Identifiable {
        let id: Int
        let order: Int
        let y: CGFloat
        let line: LyricLine?
        let gap: (start: Double, end: Double)?
    }

    /// Tüm öğelerin konumları (yalnızca girdiler değişince hesaplanır, her karede değil).
    private func layoutItems() -> [Item] {
        var out: [Item] = []
        out.reserveCapacity(lines.count * 2)
        var y: CGFloat = 0
        let spacing = fontSize * 1.15
        let dotsH = fontSize * 0.34 * 1.6
        if let gap = LyricsLineTracker.gap(after: -1, in: lines) {
            out.append(Item(id: Self.dotsID(-1), order: -1, y: y, line: nil, gap: gap))
            y += dotsH + fontSize * 0.7   // girişteki noktalar ilk satıra yakın dursun (koca boşluk olmasın)
        }
        for l in lines {
            out.append(Item(id: l.id, order: l.id, y: y, line: l, gap: nil))
            y += (rowH[l.id] ?? fontSize * 1.3) + spacing
            if let gap = LyricsLineTracker.gap(after: l.id, in: lines) {
                out.append(Item(id: Self.dotsID(l.id), order: l.id, y: y, line: nil, gap: gap))
                y += dotsH + spacing
            }
        }
        return out
    }

    var body: some View {
        GeometryReader { g in
            let anchor = g.size.height * 0.3
            let items = layoutItems()
            let focusID = interlude.map(Self.dotsID) ?? current ?? Self.dotsID(-1)
            // Liste yukarıdan başlar; odak satırı %30 hizasına gelene kadar kaymaz. Her şarkıda aynı, küçük bir
            // üst boşluk: üstteki solma bölgesinin hemen altı (sözler kenara yapışmaz, koca boşluk da kalmaz).
            let topPad = min(anchor, max(fontSize * 0.9, g.size.height * 0.1))
            let focusY = items.first(where: { $0.id == focusID })?.y ?? 0
            let target = max(0, focusY - (anchor - topPad))
            let _ = feed(target: target)
            // Elle kaydırma sınırları: ilk satır üst boşluğun altına, son satır odak hizasının üstüne geçmez.
            let _ = {
                scrollBox.maxOffset = target
                scrollBox.minOffset = min(0, anchor - topPad - (items.last?.y ?? 0) + target)
            }()
            let width = max(10, g.size.width - 2 * horizontalPadding)
            ZStack(alignment: .topLeading) {
                // Henüz ölçülmemiş satırlar görünmeden bir kez ölçülür: konumlar baştan doğru olur.
                let unmeasured = lines.filter { rowH[$0.id] == nil }
                if !unmeasured.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(unmeasured) { l in
                            KaraokeLine(line: l, position: -.infinity, fontSize: fontSize, dimOpacity: 0.3, plain: true)
                                .frame(width: width, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .background(GeometryReader { r in
                                    Color.clear.preference(key: RowYKey.self, value: [l.id: r.size.height])
                                })
                        }
                    }
                    .opacity(0)
                    .allowsHitTesting(false)
                    .frame(width: width, height: 1, alignment: .top)
                    .clipped()
                }
                TimelineView(.animation(minimumInterval: 1 / 60, paused: !animating || frozen)) { ctx in
                    let now = animating ? ctx.date.timeIntervalSinceReferenceDate : Date().timeIntervalSinceReferenceDate
                    // Yalnızca ekranda görünebilecek satırlar her karede kurulur (eskiden tüm şarkı).
                    // Pencere listenin EKRANDA görünen yerini izler (kayma animasyonu sürerken de).
                    let shift = (target - animator.value(order: focusOrder, now: now)) + userOffset
                    let range = visibleRange(height: g.size.height, anchor: topPad + focusY - target, shift: shift)
                    let _ = LyricsDebug.enabled ? (LyricsDebug.frames += 1) : ()
                    ZStack(alignment: .topLeading) {
                        ForEach(items.filter { range.contains($0.order) }) { it in
                            itemView(it)
                                .frame(width: width, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .background(GeometryReader { r in
                                    Color.clear.preference(key: RowYKey.self, value: [it.id: r.size.height])
                                })
                                .offset(x: horizontalPadding,
                                        y: topPad + it.y - animator.value(order: it.order, now: now) + userOffset)
                        }
                    }
                    .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
                }
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
            .onPreferenceChange(RowYKey.self) { new in
                // Yalnızca gerçekten değişen yükseklikler durumu günceller (gereksiz yeniden çizim yok).
                let changed = new.filter { k, v in abs((rowH[k] ?? -1) - v) > 0.5 }
                if !changed.isEmpty { rowH.merge(changed) { $1 } }
            }
            // Üst ve alt kenarda yumuşak kaybolma.
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.1),
                                         .init(color: .black, location: 0.82), .init(color: .clear, location: 1)],
                                 startPoint: .top, endPoint: .bottom))
            .contentShape(Rectangle())
            .background(WindowReader { scrollBox.window = $0 })
            .onAppear {
                frameInWindow = g.frame(in: .global)
                // İlk ölçümler gelirken liste kaymasın, doğrudan yerine otursun.
                animator.snapUntil = Date().timeIntervalSinceReferenceDate + 0.5
                installScrollMonitor()
            }
            .onChange(of: g.frame(in: .global)) { _, f in frameInWindow = f }
            .onChange(of: lines) { _, _ in
                // Yeni şarkı: eski ölçüler geçersiz.
                rowH = [:]
                animator.reset()
                animator.snapUntil = Date().timeIntervalSinceReferenceDate + 0.5
            }
            .onDisappear { removeScrollMonitor() }
        }
    }

    /// Yeni hedefi kaydırma motoruna bildirir; animasyon gerekiyorsa zamanlayıcıyı başlatır.
    private func feed(target: CGFloat) {
        let now = Date().timeIntervalSinceReferenceDate
        // Donmuş (görünmeyen) sahnede kaydırma animasyonu yok: doğrudan yerine oturur.
        if frozen { animator.snapUntil = now + 0.05 }
        let before = animator.steps.count
        // Büyük atlamada (ileri/geri sarma) dalga yok, tüm liste birlikte kayar.
        let bigJump = abs(target - animator.value(order: focusOrder, now: now)) > fontSize * 9
        animator.update(target: target, focus: focusOrder, wave: !bigJump && !userScrolling, now: now)
        guard animator.steps.count != before else { return }
        DispatchQueue.main.async { startAnimating() }
    }

    private func startAnimating() {
        if !animating { animating = true }
        stopWork?.cancel()
        let w = DispatchWorkItem { [animator] in
            if !animator.prune(now: Date().timeIntervalSinceReferenceDate) { animating = false }
            else { startAnimating() }
        }
        stopWork = w
        let wait = max(0.05, animator.endTime - Date().timeIntervalSinceReferenceDate + 0.02)
        DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: w)
    }

    /// Ekranda görünebilecek satırlar: odağın üstünde ve altında ekranı dolduracak kadar (+ pay).
    /// Elle kaydırırken pencere kaydırılan yere taşınır; böylece kaydırmaya başlayınca TÜM satırlar
    /// bir anda çizilmez (eskiden 75+ satır aynı karede kuruluyordu).
    private func visibleRange(height: CGFloat, anchor: CGFloat, shift: CGFloat) -> ClosedRange<Int> {
        let spacing = fontSize * 1.15
        let measured = rowH.values
        let avg = (measured.isEmpty ? fontSize * 1.3 : measured.reduce(0, +) / CGFloat(measured.count)) + spacing
        let center = focusOrder - Int((shift / max(1, avg)).rounded())
        let above = Int((anchor / avg).rounded(.up)) + 2
        let below = Int(((height - anchor) / avg).rounded(.up)) + 2
        return (center - above)...(center + below)
    }

    /// Odak satırının sırası (ara müzikte o aradan önceki satır).
    private var focusOrder: Int { interlude ?? current ?? -1 }

    @ViewBuilder
    private func itemView(_ it: Item) -> some View {
        if let line = it.line {
            row(line)
        } else if let gap = it.gap {
            InterludeDots(start: gap.start, end: gap.end, active: interlude == (it.order),
                          fontSize: fontSize, media: media)
        }
    }

    /// Her satır aynı kelime düzeniyle çizilir; böylece bir satır "o an söylenen" olunca
    /// yüksekliği değişmez ve satırlar asla birbirinin üstüne binmez.
    private func row(_ line: LyricLine) -> some View {
        let isCurrent = line.id == current && interlude == nil
        // 8'den uzak satırlar aynı görünür: mesafeyi sınırla ki satır geçişinde tüm liste yeniden çizilmesin.
        let distance = min(8, current.map { abs(line.id - $0) } ?? 3)
        let isPast = current.map { line.id < $0 } ?? false
        let isHovered = hovered == line.id
        return LyricRow(line: line, isCurrent: isCurrent, distance: distance, isPast: isPast,
                        isHovered: isHovered, userScrolling: userScrolling, frozen: frozen, sleeping: sleeping,
                        fontSize: fontSize, media: media,
                        onTap: { endUserScroll(animated: true); onTap(line) },
                        menu: { [media, onEdit] action in
                            switch action {
                            case .copyImage: LyricsShare.copyImage(line: line, media: media)
                            case .saveImage: LyricsShare.saveImage(line: line, media: media)
                            case .copyText: LyricsShare.copyText(line: line, media: media)
                            case .edit: onEdit?()
                            }
                        },
                        onHover: { h in withAnimation(.easeOut(duration: 0.15)) { hovered = h ? line.id : (hovered == line.id ? nil : hovered) } })
            .equatable()
    }

    // MARK: Elle kaydırma

    private func installScrollMonitor() {
        guard scrollMonitor == nil else { return }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { e in
            // Yalnızca bu listenin penceresindeki kaydırmalar (kilit ekranındaki gizli liste olayları yutmasın).
            guard let win = e.window, win === scrollBox.window, win.isVisible,
                  let h = win.contentView?.bounds.height else { return e }
            let p = CGPoint(x: e.locationInWindow.x, y: h - e.locationInWindow.y)
            guard frameInWindow.contains(p) else { return e }
            let dy = e.hasPreciseScrollingDeltas ? e.scrollingDeltaY : e.scrollingDeltaY * 12
            guard dy != 0 else { return nil }
            userScroll(by: dy)
            return nil
        }
        if LyricsDebug.enabled {
            LyricsDebug.scroll = { userScroll(by: $0) }
            LyricsDebug.tap = { i in if let l = lines.first(where: { $0.id == i }) { endUserScroll(animated: true); onTap(l) } }
        }
    }

    private func userScroll(by dy: CGFloat) {
        if !userScrolling { userScrolling = true }
        // Sözlerin başı/sonu geçilmez: eskiden binlerce piksel öteye gidip orada takılı kalabiliyordu.
        let lo = scrollBox.minOffset, hi = max(lo, scrollBox.maxOffset)
        userOffset = max(lo, min(hi, userOffset + dy))
        returnWork?.cancel()
        let w = DispatchWorkItem { endUserScroll(animated: true) }
        returnWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8, execute: w)
    }

    private func removeScrollMonitor() {
        if let m = scrollMonitor { NSEvent.removeMonitor(m) }
        scrollMonitor = nil
        returnWork?.cancel()
        stopWork?.cancel()
    }

    private func endUserScroll(animated: Bool) {
        returnWork?.cancel()
        guard userScrolling || userOffset != 0 else { return }
        if animated {
            animator.absorb(userOffset: userOffset, now: Date().timeIntervalSinceReferenceDate)
            startAnimating()
        }
        userOffset = 0
        withAnimation(.easeOut(duration: 0.35)) { userScrolling = false }
    }
}

/// Tek bir söz satırı. Girdileri değişmedikçe yeniden çizilmez (kaydırma sırasında 60 kare/sn
/// yalnızca konumlar değişir, satırların içi değil).
struct LyricRow: View, Equatable {
    let line: LyricLine
    let isCurrent: Bool
    let distance: Int
    let isPast: Bool
    let isHovered: Bool
    let userScrolling: Bool
    var frozen = false
    var sleeping = false
    let fontSize: CGFloat
    let media: MediaController
    let onTap: () -> Void
    var menu: (LyricMenuAction) -> Void = { _ in }
    let onHover: (Bool) -> Void
    /// Satır bitince aydınlanmış sözler bir anda sönmesin: beyaz katman yavaşça kaybolur.
    @State private var litFade: Double = 0

    static func == (a: LyricRow, b: LyricRow) -> Bool {
        a.line == b.line && a.isCurrent == b.isCurrent && a.distance == b.distance && a.isPast == b.isPast
            && a.isHovered == b.isHovered && a.userScrolling == b.userScrolling && a.fontSize == b.fontSize
            && a.frozen == b.frozen && a.sleeping == b.sleeping
    }

    var body: some View {
        let sharp = isCurrent || isHovered || userScrolling
        let dim = isHovered ? 0.75 : (userScrolling ? 0.45 : (isPast ? 0.24 : (distance > 4 ? 0.28 : 0.36)))
        Group {
            if isCurrent {
                TimelineView(.animation(minimumInterval: 1 / 60, paused: !media.isPlaying || frozen)) { ctx in
                    KaraokeLine(line: line, position: media.lyricsPosition(at: ctx.date), fontSize: fontSize)
                }
            } else {
                // Aynı kelime düzeni, efektsiz düz metin: ucuz ve yüksekliği aynı.
                KaraokeLine(line: line, position: -.infinity, fontSize: fontSize, dimOpacity: dim, plain: true)
                    .overlay(alignment: .topLeading) {
                        if litFade > 0.001 {
                            KaraokeLine(line: line, position: -.infinity, fontSize: fontSize, dimOpacity: 1, plain: true)
                                .shadow(color: .white.opacity(0.3), radius: fontSize * 0.1)
                                .opacity(litFade)
                        }
                    }
                    .animation(.easeOut(duration: 1.1), value: litFade)
            }
        }
        .transaction { $0.animation = nil }
        .onChange(of: isCurrent) { was, now in
            guard was, !now, isPast else { return }
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { litFade = 1 }   // anında yan (önceki kare zaten aydınlıktı)
            DispatchQueue.main.async { litFade = 0 }   // sonra yavaşça sön
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .scaleEffect(isCurrent ? 1 : 0.955, anchor: .leading)
        // Apple Music: o anki satır net, diğerleri uzaklaştıkça yumuşakça bulanıklaşır.
        // Ekranın çok dışındaki satırlar bulanıklaştırılmaz (görünmezler; işlemciyi korur).
        .blur(radius: sharp || distance > 7 ? 0 : min(5, 1.4 + CGFloat(max(0, distance - 1)) * 1.1))
        .contentShape(Rectangle())
        .onTapGesture { onTap() }
        .onHover { onHover($0) }
        .contextMenu {
            Button { menu(.copyImage) } label: { Label(L10n.s("Copy as Card", tr: "Kart olarak kopyala", de: "Als Karte kopieren", fr: "Copier en carte", es: "Copiar como tarjeta", ja: "カードとしてコピー", zh: "复制为卡片"), systemImage: "photo.on.rectangle") }
            Button { menu(.saveImage) } label: { Label(L10n.s("Save Card…", tr: "Kartı kaydet…", de: "Karte sichern…", fr: "Enregistrer la carte…", es: "Guardar tarjeta…", ja: "カードを保存…", zh: "保存卡片…"), systemImage: "square.and.arrow.down") }
            Button { menu(.copyText) } label: { Label(L10n.s("Copy Lyric", tr: "Sözü kopyala", de: "Zeile kopieren", fr: "Copier la parole", es: "Copiar letra", ja: "歌詞をコピー", zh: "复制歌词"), systemImage: "doc.on.doc") }
            Divider()
            Button { menu(.edit) } label: { Label(L10n.s("Edit Lyrics…", tr: "Sözleri düzenle…", de: "Liedtexte bearbeiten…", fr: "Modifier les paroles…", es: "Editar letras…", ja: "歌詞を編集…", zh: "编辑歌词…"), systemImage: "pencil") }
        }
        .animation(.spring(response: 0.55, dampingFraction: 0.82), value: isCurrent)
        .animation(.easeOut(duration: 0.3), value: userScrolling)
        // Uyku modunda söylenmeyen satırlar neredeyse kaybolur.
        .opacity(sleeping && !isCurrent ? (distance <= 1 ? 0.45 : 0.15) : 1)
        .animation(.easeInOut(duration: 1.6), value: sleeping)
    }
}

/// Ölçüm aracının (--lock-bench --seek) elle kaydırma ve dokunmayı taklit etmesi için.
enum LyricsDebug {
    static var enabled = false
    static var scroll: ((CGFloat) -> Void)?
    static var tap: ((Int) -> Void)?
    static var frames = 0
}

private struct RowYKey: PreferenceKey {
    static var defaultValue: [Int: CGFloat] = [:]
    static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
        value.merge(nextValue()) { $1 }
    }
}

/// Ara müzikte Apple Music'teki üç nokta: sırayla dolar, hafifçe nefes alır, bitmeden küçülüp kaybolur.
struct InterludeDots: View {
    let start: Double
    let end: Double
    let active: Bool
    let fontSize: CGFloat
    @ObservedObject var media: MediaController
    @Environment(\.stageFrozen) private var frozen

    var body: some View {
        let d = fontSize * 0.34
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !active || !media.isPlaying || frozen)) { ctx in
            let pos = media.lyricsPosition(at: ctx.date)
            let p = max(0, min(1, (pos - start) / max(0.1, end - start)))
            let t = ctx.date.timeIntervalSinceReferenceDate
            // Son 0,6 sn'de küçülerek kaybolur.
            let outro = max(0, min(1, (end - pos) / 0.6))
            let breathe = 1 + 0.12 * sin(t * 2.6)
            HStack(spacing: d * 0.7) {
                ForEach(0..<3, id: \.self) { i in
                    let fill = max(0, min(1, p * 3 - Double(i)))
                    Circle()
                        .fill(.white.opacity(0.28 + 0.72 * fill))
                        .frame(width: d, height: d)
                        .scaleEffect(0.82 + 0.18 * fill)
                        .shadow(color: .white.opacity(0.5 * fill), radius: d * 0.4)
                }
            }
            .scaleEffect(active ? breathe * outro : 0.4, anchor: .leading)
            .opacity(active ? outro : 0)
            .animation(.spring(response: 0.5, dampingFraction: 0.7), value: active)
        }
        .frame(height: d * 1.6, alignment: .leading)
        .padding(.leading, 2)
    }
}

// MARK: - Ortak Apple Music tarzı söz sahnesi

/// Tam ekran söz penceresi ve kilit ekranı büyük görünümü aynı sahneyi kullanır.
struct LyricsStage: View {
    let model: IslandViewModel
    @ObservedObject var media: MediaController
    @ObservedObject var lyrics: LyricsService
    var close: () -> Void
    /// Kilit ekranında kontroller ve kapat düğmesi cam görünümlü olur.
    var onLockScreen = false
    /// Kilit ekranında küçük karttaki kapakla aynı kimlik: kapak yerinden büyüyerek akar.
    var artNS: Namespace.ID? = nil
    /// Kilit ekranı geçişi: kapak ve düğmelerin konumunu bildirir; uçuş sırasında gizler.
    var flight: LockFlight? = nil
    var heroHidden = false
    /// Verilirse kapatmanın yanında "küçült" (Dock'a) düğmesi görünür.
    var minimize: (() -> Void)? = nil
    @ObservedObject private var settings = AppSettings.shared
    @Environment(\.stageDimmed) private var dimmed
    @State private var showOffset = false
    @State private var offsetWork: DispatchWorkItem?
    /// Sahnedeki oynat simgesinin boyutu (Apple Music gibi sade ve orta boy).
    static let controlSize: CGFloat = 31

    /// Tam ekran sahnenin kenar boşlukları (kilit ekranı ve adadan açılan pencere aynı).
    static func insets(for size: CGSize) -> EdgeInsets {
        guard size.width >= 820 else { return EdgeInsets() }
        return EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)
    }

    var body: some View {
        GeometryReader { g in
            let wide = g.size.width >= 820
            ZStack(alignment: .topLeading) {
                if wide {
                    // Apple Music: solda kapak ve denetimler (ekranın ilk yarısında ortalı), sağda sözler.
                    HStack(spacing: 0) {
                        nowPlayingColumn(width: min(g.size.width * 0.31, g.size.height * 0.52))
                            .frame(width: g.size.width * 0.5)
                            .opacity(dimmed ? 0.14 : 1)
                            .blur(radius: dimmed ? 6 : 0)
                        lyricsColumn(fontSize: min(56, max(34, min(g.size.width / 30, g.size.height / 17))))
                            .frame(maxWidth: .infinity)
                            .padding(.trailing, g.size.width * 0.06)
                    }
                } else {
                    compactLayout
                }

                // Sol üst: kapat / küçült (cam kapsül)
                HStack(spacing: 2) {
                    CapsuleIconButton(symbol: "xmark", help: L10n.s("Close (Esc)", tr: "Kapat (Esc)", de: "Schließen (Esc)", fr: "Fermer (Esc)", es: "Cerrar (Esc)", ja: "閉じる (Esc)", zh: "关闭 (Esc)"), action: close)
                    if let minimize {
                        CapsuleIconButton(symbol: "minus", help: L10n.s("Minimize (⌘M)", tr: "Küçült (⌘M)", de: "Minimieren (⌘M)", fr: "Réduire (⌘M)", es: "Minimizar (⌘M)", ja: "最小化 (⌘M)", zh: "最小化 (⌘M)"), action: minimize)
                    }
                }
                .padding(3)
                .liquidGlass(cornerRadius: 18)
                .glassRim(cornerRadius: 18, opacity: 0.55)
                .padding(.top, wide ? 0 : 12)
                .padding(.leading, wide ? 0 : 12)
                .opacity(dimmed ? 0 : 1)

                // Sağ üst: ses
                if wide {
                    GlassVolumeControl(volume: model.volume)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .opacity(dimmed ? 0 : 1)
                }

                // "Dokunarak eşitle" açıkken yönerge
                if media.lyricsSyncArmed {
                    HStack(spacing: 10) {
                        Image(systemName: "hand.tap.fill")
                            .symbolEffect(.pulse, options: .repeating)
                        Text(L10n.s("Tap the line being sung right now", tr: "Şu an söylenen satıra dokun", de: "Tippe auf die Zeile, die gerade gesungen wird", fr: "Touchez la ligne chantée en ce moment", es: "Toca la línea que se canta ahora", ja: "今歌われている行をタップ", zh: "点按正在演唱的那一行"))
                        Button {
                            withAnimation(.easeOut(duration: 0.25)) { media.lyricsSyncArmed = false }
                        } label: {
                            Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
                                .frame(width: 22, height: 22)
                                .background(Circle().fill(.white.opacity(0.18)))
                        }
                        .buttonStyle(.plain)
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.leading, 16).padding(.trailing, 8).padding(.vertical, 8)
                    .liquidGlass(cornerRadius: 20)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 30)
                    .transition(.move(edge: .top).combined(with: .opacity))
                } else if showOffset {
                    HStack(spacing: 8) {
                        Image(systemName: "metronome.fill")
                        Text(media.trackOffset == 0 ? L10n.s("This song: default timing", tr: "Bu şarkı: varsayılan zamanlama", de: "Dieser Song: Standard-Timing", fr: "Ce titre : synchro par défaut", es: "Esta canción: sincronización predeterminada", ja: "この曲：デフォルトのタイミング", zh: "本歌曲：默认时间")
                             : media.trackOffset > 0
                             ? String(format: L10n.s("This song: lyrics %.1f s early", tr: "Bu şarkı: sözler %.1f sn erken", de: "Dieser Song: Liedtext %.1f s früher", fr: "Ce titre : paroles %.1f s en avance", es: "Esta canción: letra %.1f s antes", ja: "この曲：歌詞を%.1f秒早く", zh: "本歌曲：歌词提前 %.1f 秒"), media.trackOffset)
                             : String(format: L10n.s("This song: lyrics %.1f s late", tr: "Bu şarkı: sözler %.1f sn geç", de: "Dieser Song: Liedtext %.1f s später", fr: "Ce titre : paroles %.1f s en retard", es: "Esta canción: letra %.1f s después", ja: "この曲：歌詞を%.1f秒遅く", zh: "本歌曲：歌词延后 %.1f 秒"), -media.trackOffset))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Text("[  ]").foregroundStyle(.white.opacity(0.5))
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .liquidGlass(cornerRadius: 20)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 30)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: dimmed ? 1.6 : 0.5), value: dimmed)
            .onChange(of: media.trackOffset) { _, _ in
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { showOffset = true }
                offsetWork?.cancel()
                let w = DispatchWorkItem { withAnimation(.easeOut(duration: 0.3)) { showOffset = false } }
                offsetWork = w
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.4, execute: w)
            }
        }
    }

    private func nowPlayingColumn(width: CGFloat) -> some View {
        let titleSize = min(19, max(14, width * 0.042))
        return VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 0)
            ArtworkView(image: media.artwork, cornerRadius: 12, tint: media.source?.tint ?? .pink)
                .matched("lockArt", in: artNS)
                .frame(width: width, height: width)
                .reportFrame { [flight] r in flight?.artScene = r }
                .opacity(heroHidden ? 0 : 1)
                .shadow(color: .black.opacity(0.35), radius: 30, y: 14)
                .scaleEffect(media.isPlaying ? 1 : 0.94)
                .animation(.spring(response: 0.55, dampingFraction: 0.78), value: media.isPlaying)
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(media.track?.title ?? L10n.s("Nothing playing", tr: "Şu an çalan yok", de: "Keine Wiedergabe", fr: "Aucune lecture en cours", es: "Nada en reproducción", ja: "再生中の曲はありません", zh: "当前没有播放"))
                        .font(.system(size: titleSize, weight: .semibold))
                        .lineLimit(1)
                        .reportFrame { [flight] r in flight?.titleScene = r }
                    Text(subtitle)
                        .font(.system(size: titleSize * 0.93))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                        .reportFrame { [flight] r in flight?.artistScene = r }
                }
                Spacer(minLength: 6)
                moreMenu(size: titleSize * 1.55)
            }
            .foregroundStyle(.white)
            .padding(.top, width * 0.05)
            ProgressScrubber(media: media, barHeight: 4)
                .padding(.top, width * 0.04)
            MusicTransportControls(media: media, size: Self.controlSize)
                .reportFrame { [flight] r in flight?.ctrlScene = r }
                .opacity(heroHidden ? 0 : 1)
                .padding(.top, 2)
            Spacer(minLength: 0)
        }
        .frame(width: width)
    }

    /// "Sanatçı — Albüm"
    private var subtitle: String {
        guard let t = media.track else { return "" }
        return t.album.isEmpty || t.album == t.title ? t.artist : "\(t.artist) — \(t.album)"
    }

    /// Apple Music'teki "•••" düğmesi.
    private func moreMenu(size: CGFloat) -> some View {
        Menu {
            Button(String(format: L10n.s("Open in %@", tr: "%@ Uygulamasında Aç", de: "In %@ öffnen", fr: "Ouvrir dans %@", es: "Abrir en %@", ja: "%@で開く", zh: "在 %@ 中打开"), media.source?.displayName ?? L10n.s("Player", tr: "Oynatıcı", de: "Player", fr: "Lecteur", es: "Reproductor", ja: "プレーヤー", zh: "播放器"))) { media.openPlayer() }
            Divider()
            Section(L10n.s("This Song", tr: "Bu şarkı", de: "Dieser Song", fr: "Ce titre", es: "Esta canción", ja: "この曲", zh: "本歌曲")) {
                Button {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { media.lyricsSyncArmed = true }
                } label: {
                    Label(L10n.s("Sync by Tapping the Current Line", tr: "Söylenen Satıra Dokunarak Eşitle", de: "Durch Tippen auf die aktuelle Zeile synchronisieren", fr: "Synchroniser en touchant la ligne chantée", es: "Sincronizar tocando la línea actual", ja: "今歌っている行をタップして同期", zh: "点按正在唱的歌词行来同步"), systemImage: "hand.tap")
                }
                .disabled(!lyrics.isSynced)
                Button(L10n.s("Lyrics Earlier (0.5 s)", tr: "Sözler Daha Erken (0,5 sn)", de: "Liedtext früher (0,5 s)", fr: "Paroles plus tôt (0,5 s)", es: "Letra antes (0,5 s)", ja: "歌詞を早く（0.5秒）", zh: "歌词提前（0.5 秒）")) { media.nudgeTrackOffset(0.5) }
                Button(L10n.s("Lyrics Later (0.5 s)", tr: "Sözler Daha Geç (0,5 sn)", de: "Liedtext später (0,5 s)", fr: "Paroles plus tard (0,5 s)", es: "Letra después (0,5 s)", ja: "歌詞を遅く（0.5秒）", zh: "歌词延后（0.5 秒）")) { media.nudgeTrackOffset(-0.5) }
                Button(L10n.s("Reset Timing for This Song", tr: "Bu Şarkının Zamanlamasını Sıfırla", de: "Timing für diesen Song zurücksetzen", fr: "Réinitialiser la synchro de ce titre", es: "Restablecer sincronización de esta canción", ja: "この曲のタイミングをリセット", zh: "重置本歌曲的时间")) { media.resetTrackOffset() }
                    .disabled(media.trackOffset == 0)
                Divider()
                Button {
                    lyrics.rejectCurrent()
                } label: {
                    Label(L10n.s("Wrong Lyrics? Find Others", tr: "Sözler Yanlış mı? Başkasını Bul", de: "Falscher Liedtext? Andere suchen", fr: "Mauvaises paroles ? En chercher d’autres", es: "¿Letra incorrecta? Buscar otra", ja: "歌詞が違う？別の歌詞を探す", zh: "歌词不对？查找其他"), systemImage: "arrow.triangle.2.circlepath")
                }
                .disabled(!lyrics.canReject)
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(Circle().fill(.white.opacity(0.14)))
                .contentShape(Circle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(L10n.s("More", tr: "Diğer", de: "Mehr", fr: "Plus", es: "Más", ja: "その他", zh: "更多"))
    }

    private func controlsBox(width: CGFloat) -> some View {
        VStack(spacing: 10) {
            ProgressScrubber(media: media, barHeight: 4)
            MusicTransportControls(media: media, size: Self.controlSize)
        }
        .frame(maxWidth: width)
    }

    private func lyricsColumn(fontSize: CGFloat) -> some View {
        LyricsScrollView(lyrics: lyrics, media: media, tracker: model.lineTracker, fontSize: fontSize, horizontalPadding: 10)
            .mask(
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.14),
                                       .init(color: .black, location: 0.8), .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            )
    }

    private var compactLayout: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                ArtworkView(image: media.artwork, cornerRadius: 10, tint: media.source?.tint ?? .pink)
                    .frame(width: 58, height: 58)
                    .shadow(color: .black.opacity(0.4), radius: 10, y: 4)
                VStack(alignment: .leading, spacing: 3) {
                    Text(media.track?.title ?? L10n.s("Nothing playing", tr: "Şu an çalan yok", de: "Keine Wiedergabe", fr: "Aucune lecture en cours", es: "Nada en reproducción", ja: "再生中の曲はありません", zh: "当前没有播放"))
                        .font(.system(size: 17, weight: .bold)).lineLimit(1)
                    Text(media.track?.artist ?? "")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                }
                .foregroundStyle(.white)
                Spacer()
            }
            .padding(.leading, 28).padding(.trailing, 80).padding(.top, 44).padding(.bottom, 8)

            LyricsScrollView(lyrics: lyrics, media: media, tracker: model.lineTracker, fontSize: 32, horizontalPadding: 32)
                .mask(
                    LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.08),
                                           .init(color: .black, location: 0.85), .init(color: .clear, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                )
            controlsBox(width: .infinity)
                .padding(.horizontal, 22)
                .padding(.bottom, 22)
        }
    }
}

struct GlassMediaButton: View {
    let symbol: String
    var size: CGFloat
    var diameter: CGFloat
    var tint: Color? = nil
    let action: () -> Void
    @State private var taps = 0

    var body: some View {
        Button {
            taps += 1
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .bold))
                .foregroundStyle(.white)
                .contentTransition(.symbolEffect(.replace.downUp))
                .symbolEffect(.bounce.down, value: taps)
                .frame(width: diameter, height: diameter)
                .glassCircle(.regular, tint: tint ?? .white, intensity: tint == nil ? 0 : 0.45, emphasized: tint != nil)
                .contentShape(Circle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.86))
    }
}

/// Cam kapsül içindeki küçük simge düğmesi. İlk tıklamada çalışır (DragGesture).
struct CapsuleIconButton: View {
    let symbol: String
    var help = ""
    let action: () -> Void
    @State private var hovering = false
    @State private var pressed = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 12.5, weight: .bold))
            .foregroundStyle(.white.opacity(hovering ? 1 : 0.85))
            .frame(width: 30, height: 30)
            .background(Circle().fill(.white.opacity(pressed ? 0.22 : (hovering ? 0.12 : 0))))
            .scaleEffect(pressed ? 0.9 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.75), value: pressed)
            .animation(.easeOut(duration: 0.15), value: hovering)
            .contentShape(Circle())
            .onHover { hovering = $0 }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in pressed = true }
                    .onEnded { v in
                        pressed = false
                        if abs(v.translation.width) < 30 && abs(v.translation.height) < 30 { action() }
                    }
            )
            .help(help)
    }
}

/// Sağ üstteki ses kapsülü (Apple Music'teki gibi).
struct GlassVolumeControl: View {
    @ObservedObject var volume: VolumeController
    @State private var drag: Double?

    var body: some View {
        let v = drag ?? Double(volume.isMuted ? 0 : volume.volume)
        HStack(spacing: 9) {
            Image(systemName: v < 0.01 ? "speaker.slash.fill" : "speaker.fill")
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 14)
                .contentTransition(.symbolEffect(.replace))
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.22))
                    Capsule().fill(.white.opacity(0.9))
                        .frame(width: max(4, g.size.width * v))
                    Circle().fill(.white)
                        .frame(width: drag != nil ? 13 : 11, height: drag != nil ? 13 : 11)
                        .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                        .offset(x: max(0, min(g.size.width - 11, g.size.width * v - 5.5)))
                }
                .frame(height: 4)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { d in
                            let nv = min(1, max(0, Double(d.location.x / g.size.width)))
                            drag = nv
                            volume.setVolume(Float(nv))
                        }
                        .onEnded { _ in withAnimation(.islandSnappy) { drag = nil } }
                )
            }
            .frame(width: 92, height: 16)
            Image(systemName: "speaker.wave.3.fill")
                .font(.system(size: 11, weight: .semibold))
        }
        .foregroundStyle(.white.opacity(0.85))
        .padding(.horizontal, 13)
        .frame(height: 36)
        .liquidGlass(cornerRadius: 18)
        .glassRim(cornerRadius: 18, opacity: 0.55)
        .animation(.islandSnappy, value: drag != nil)
    }
}

struct CloseGlassButton: View {
    var symbol = "xmark"
    var help = "Kapat (Esc)"
    let action: () -> Void
    @State private var hovering = false
    @State private var pressed = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 42, height: 42)
            // Etkileşimli cam tıklamayı kendi efekti için yutabildiğinden sade cam kullanılır.
            .liquidGlassCircle(interactive: false)
            .scaleEffect(pressed ? 0.88 : (hovering ? 1.08 : 1))
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: pressed)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: hovering)
            .padding(10)                                   // geniş tıklama alanı
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            // Doğrudan basma hareketi: ilk tıklamada, düğme stillerinden bağımsız çalışır.
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in pressed = true }
                    .onEnded { v in
                        pressed = false
                        if abs(v.translation.width) < 30 && abs(v.translation.height) < 30 { action() }
                    }
            )
            .help(help)
    }
}

// MARK: - Söz penceresi (kenardan kenara tam ekran)

/// Çerçevesiz pencerenin klavye (Esc, Boşluk) alabilmesi için.
final class LyricsPanel: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Söz ekranının görünür olup olmadığını SwiftUI'ye bildirir (açılış/kapanış animasyonu için).
final class LyricsPresentation: ObservableObject {
    @Published var visible: Bool
    init(visible: Bool = false) { self.visible = visible }
}

final class LyricsWindowController: NSObject, NSWindowDelegate {
    private let model: IslandViewModel
    private let presentation = LyricsPresentation()
    private(set) var window: NSWindow?
    /// Animasyonu taşıyan katman (Core Animation: ekran kartında, ana iş parçacığından bağımsız akar).
    private var container: MorphHost?
    private var windowIsFullscreen = false
    private var keyMonitor: Any?
    private var closing = false

    /// Adanın ekrandaki dikdörtgeni (pencerenin alt-sol orijinli koordinatında).
    private func islandRect(for p: IslandPresentation) -> CGRect {
        guard let b = container?.bounds else { return .zero }
        let size = model.size(for: p)
        let top: CGFloat = model.settings.style == .island
            ? (p == .expanded || !model.geometry.hasNotch ? max(CGFloat(model.settings.topMargin), 4) : 0)
            : 0
        return CGRect(x: b.midX - size.width / 2, y: b.maxY - top - size.height, width: size.width, height: size.height)
    }

    private func islandCorner(for p: IslandPresentation) -> CGFloat {
        let sh = model.shape(for: p)
        return max(sh.bottomRadius, sh.topRadius)
    }

    init(model: IslandViewModel) {
        self.model = model
        super.init()
    }

    var isOpen: Bool { window?.isVisible ?? false }

    /// Fare hangi ekrandaysa orada açılır.
    private var targetScreen: NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
    }

    private func makeWindow(fullscreen: Bool) -> NSWindow {
        // İlk tıklama da düğmelere ulaşsın (✕ tek tıkla çalışsın).
        let hosting = IslandHostingView(rootView: LyricsWindowView(model: model, media: model.media, lyrics: model.lyrics,
                                                               close: { [weak self] in self?.close() },
                                                               minimize: fullscreen ? { [weak self] in self?.minimize() } : nil,
                                                               presentation: presentation))
        let w: NSWindow
        if fullscreen {
            // Menü çubuğu ve Dock dahil tüm ekranı kaplayan çerçevesiz pencere.
            let frame = targetScreen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            // Sıradan bir uygulama penceresi gibi: ⌘Tab ile arkaya/öne geçer, Dock'a küçülür.
            // Etkinken menü çubuğu ve Dock otomatik gizlenir → tam ekran görünüm.
            w = LyricsPanel(contentRect: frame, styleMask: [.borderless, .miniaturizable], backing: .buffered, defer: false)
            w.level = .normal
            w.collectionBehavior = [.moveToActiveSpace]
            w.setFrame(frame, display: false)
            w.isOpaque = false
            w.backgroundColor = .clear
            w.hasShadow = false
            let box = MorphHost(frame: NSRect(origin: .zero, size: frame.size))
            hosting.frame = box.bounds
            hosting.autoresizingMask = [.width, .height]
            box.addSubview(hosting)
            w.contentView = box
            container = box
        } else {
            w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 820),
                         styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                         backing: .buffered, defer: false)
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.minSize = NSSize(width: 460, height: 560)
            w.backgroundColor = .black
            w.contentView = hosting
            w.center()
            container = nil
        }
        w.title = L10n.s("Lyrics", tr: "Şarkı Sözleri", de: "Liedtexte", fr: "Paroles", es: "Letras", ja: "歌詞", zh: "歌词")
        w.isReleasedWhenClosed = false
        w.delegate = self
        return w
    }

    func show() {
        let full = model.settings.lyricsFullscreen
        if window == nil || windowIsFullscreen != full {
            window?.orderOut(nil)
            window = makeWindow(fullscreen: full)
            windowIsFullscreen = full
        }
        guard let w = window else { return }
        closing = false
        if full, let f = targetScreen?.frame { w.setFrame(f, display: false) }
        presentation.visible = true                     // içerik zemin büyüdükten sonra belirir
        becomeRegularApp()
        NSApp.activate(ignoringOtherApps: true)

        guard let box = container else {
            // Pencereli mod: yumuşak belirme
            w.alphaValue = 0
            w.makeKeyAndOrderFront(nil)
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.3
                w.animator().alphaValue = 1
            }
            installKeys()
            return
        }

        // Ada anında gizlenir; söz ekranı genişlemiş adanın tam şeklinden doğar → "ada sözlere dönüşür".
        var noAnim = Transaction()
        noAnim.disablesAnimations = true
        withTransaction(noAnim) { model.lyricsOpen = true }

        box.layoutSubtreeIfNeeded()
        w.alphaValue = 1
        w.makeKeyAndOrderFront(nil)
        w.displayIfNeeded()
        // Ada görünür kalır: söz ekranı adanın o anki şeklinden doğar, ada da küçük haline döner.
        let origin = model.presentation
        box.morphIn(from: islandRect(for: origin), corner: islandCorner(for: origin))
        if origin == .expanded { DispatchQueue.main.async { [model] in model.collapse() } }
        installKeys()
    }

    private func installKeys() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, e.window === self.window else { return e }
            switch e.keyCode {
            case 53: self.close(); return nil                       // Esc
            case 49: self.model.media.togglePlayPause(); return nil // Boşluk
            case 123: self.model.media.previousTrack(); return nil  // ←
            case 124: self.model.media.nextTrack(); return nil      // →
            case 33: self.nudgeOffset(-0.1); return nil              // [  sözler daha geç
            case 30: self.nudgeOffset(0.1); return nil               // ]  sözler daha erken
            default: return e
            }
        }
    }

    /// [ ] tuşları: yalnızca bu şarkının zamanlamasını değiştirir (şarkıya özel hatırlanır).
    private func nudgeOffset(_ delta: Double) {
        model.media.nudgeTrackOffset(delta)
    }

    /// Test: animasyonun o anki ölçeği, köşe yarıçapı ve saydamlığı.
    var animationSample: String { container?.sample ?? "-" }

    /// Test: sağ üstteki kapatma tuşuna tek bir fare tıklaması gönderir.
    func clickCloseButtonForTest() {
        guard let w = window, let v = w.contentView else { return }
        let ins = LyricsStage.insets(for: v.bounds.size)
        let p = NSPoint(x: ins.leading + 3 + 15, y: v.bounds.maxY - ins.top - 3 - 15)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            if let e = NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                          windowNumber: w.windowNumber, context: nil, eventNumber: 0,
                                          clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0) {
                w.sendEvent(e)
            }
        }
    }

    /// Test: pencerenin o anki görüntüsünü PNG olarak kaydeder.
    func captureFrame(to path: String) {
        guard let v = window?.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
        v.cacheDisplay(in: v.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }

    // MARK: - Uygulama gibi davranış (⌘Tab, Dock, küçültme)

    private var appObservers: [NSObjectProtocol] = []
    private lazy var lyricsMenu: NSMenu = makeMenu()
    private var previousMenu: NSMenu?

    /// Söz ekranı açıkken RuneIsland Dock'ta ve ⌘Tab listesinde görünür.
    private func becomeRegularApp() {
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        if NSApp.mainMenu !== lyricsMenu { previousMenu = NSApp.mainMenu; NSApp.mainMenu = lyricsMenu }
        guard appObservers.isEmpty else { return }
        let nc = NotificationCenter.default
        for name in [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification] {
            appObservers.append(nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.updateCovering()
            })
        }
    }

    private func becomeAccessoryApp() {
        appObservers.forEach { NotificationCenter.default.removeObserver($0) }
        appObservers.removeAll()
        NSApp.presentationOptions = []
        if NSApp.mainMenu === lyricsMenu { NSApp.mainMenu = previousMenu }
        NSApp.setActivationPolicy(.accessory)
    }

    /// Söz ekranı öndeyken ada gizlenir ve menü çubuğu/Dock saklanır; başka uygulamaya geçince ada geri gelir.
    private func updateCovering() {
        guard let w = window, windowIsFullscreen, !closing else { return }
        let front = w.isVisible && !w.isMiniaturized && NSApp.isActive
        if model.lyricsOpen != front {
            if front {
                var t = Transaction(); t.disablesAnimations = true
                withTransaction(t) { model.lyricsOpen = true }
            } else {
                model.lyricsOpen = false
            }
        }
        if NSApp.isActive {
            NSApp.presentationOptions = front ? [.autoHideMenuBar, .autoHideDock] : []
        }
    }

    func windowDidMiniaturize(_ notification: Notification) { updateCovering() }
    func windowDidDeminiaturize(_ notification: Notification) { updateCovering() }
    func windowDidBecomeKey(_ notification: Notification) { updateCovering() }

    @objc func minimize() {
        guard let w = window, w.isVisible else { return }
        NSApp.presentationOptions = []
        w.miniaturize(nil)
    }

    /// Dock simgesine tıklanınca: küçültülmüşse geri getir, açıksa öne al.
    func handleReopen() -> Bool {
        guard let w = window, windowIsFullscreen || w.isVisible || w.isMiniaturized else { return false }
        if w.isMiniaturized { w.deminiaturize(nil); NSApp.activate(ignoringOtherApps: true); return true }
        if w.isVisible { w.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true); return true }
        return false
    }

    @objc private func closeFromMenu() { close() }
    @objc private func openSettingsFromMenu() { model.openSettings?() }

    private func makeMenu() -> NSMenu {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu(title: "RuneIsland")
        func item(_ title: String, _ action: Selector, _ key: String, target: AnyObject?) -> NSMenuItem {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
            i.target = target
            return i
        }
        appMenu.addItem(item(L10n.s("Settings…", tr: "Ayarlar…", de: "Einstellungen…", fr: "Réglages…", es: "Ajustes…", ja: "設定…", zh: "设置…"), #selector(openSettingsFromMenu), ",", target: self))
        appMenu.addItem(.separator())
        appMenu.addItem(item(L10n.s("Hide RuneIsland", tr: "RuneIsland'ı Gizle", de: "RuneIsland ausblenden", fr: "Masquer RuneIsland", es: "Ocultar RuneIsland", ja: "RuneIslandを隠す", zh: "隐藏 RuneIsland"), #selector(NSApplication.hide(_:)), "h", target: NSApp))
        appMenu.addItem(.separator())
        // ⌘Q yalnızca söz ekranını kapatır; ada çalışmaya devam eder.
        appMenu.addItem(item(L10n.s("Close Lyrics", tr: "Sözleri Kapat", de: "Liedtexte schließen", fr: "Fermer les paroles", es: "Cerrar letras", ja: "歌詞を閉じる", zh: "关闭歌词"), #selector(closeFromMenu), "q", target: self))
        appItem.submenu = appMenu
        main.addItem(appItem)

        let winItem = NSMenuItem()
        let winMenu = NSMenu(title: L10n.s("Window", tr: "Pencere", de: "Fenster", fr: "Fenêtre", es: "Ventana", ja: "ウインドウ", zh: "窗口"))
        winMenu.addItem(item(L10n.s("Minimize", tr: "Küçült", de: "Minimieren", fr: "Réduire", es: "Minimizar", ja: "しまう", zh: "最小化"), #selector(minimize), "m", target: self))
        winMenu.addItem(item(L10n.s("Close", tr: "Kapat", de: "Schließen", fr: "Fermer", es: "Cerrar", ja: "閉じる", zh: "关闭"), #selector(closeFromMenu), "w", target: self))
        winItem.submenu = winMenu
        main.addItem(winItem)
        NSApp.windowsMenu = winMenu
        return main
    }

    var isMinimized: Bool { window?.isMiniaturized ?? false }

    func close() {
        guard let w = window, !closing else { return }
        if w.isMiniaturized {
            // Dock'taki küçük pencereden kapatma: animasyonsuz.
            w.orderOut(nil)
            presentation.visible = false
            model.lyricsOpen = false
            becomeAccessoryApp()
            return
        }
        guard w.isVisible else { return }
        closing = true
        presentation.visible = false                    // içerik hızlıca söner

        let finish: () -> Void = { [weak self, weak w] in
            guard let self else { return }
            self.closing = false
            w?.orderOut(nil)
            self.model.lyricsOpen = false
            self.becomeAccessoryApp()
            // Odağı önceki uygulamaya geri ver (ayarlar penceresi açık değilse).
            if !NSApp.windows.contains(where: { $0.isVisible && $0.styleMask.contains(.titled) }) {
                NSApp.deactivate()
            }
        }

        guard let box = container else {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.25
                w.animator().alphaValue = 0
            }, completionHandler: finish)
            return
        }
        // Adanın şu anki şekline doğru küçül ve rengi adanın siyahına dönsün; varınca ada altında
        // animasyonsuz belirir, kart da onun üstünde sessizce söner → kesintisiz geçiş.
        let target = model.presentation
        box.morphOut(to: islandRect(for: target), corner: islandCorner(for: target), arrived: { [weak self] in
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { self?.model.lyricsOpen = false }
        }, completion: finish)
    }
}

struct LyricsWindowView: View {
    let model: IslandViewModel
    @ObservedObject var media: MediaController
    @ObservedObject var lyrics: LyricsService
    var close: () -> Void = {}
    var minimize: (() -> Void)? = nil
    @ObservedObject var presentation = LyricsPresentation(visible: true)
    @State private var contentReady = false

    var body: some View {
        let v = presentation.visible
        ZStack {
            ArtworkBackdrop(image: media.artwork, tint: media.source?.tint ?? .pink,
                            base: media.artwork == nil ? nil : media.artworkColor)
            // Sözler ve kontroller zemin büyüdükten SONRA belirir: animasyon sırasında ağır içerik çizilmez.
            // (Pencerenin büyüme/küçülme animasyonu Core Animation ile katmanda yapılır.)
            if contentReady {
                // Tam ekranda kilit ekranındaki büyük görünümle birebir aynı yerleşim (aynı kenar boşlukları).
                GeometryReader { g in
                    LyricsStage(model: model, media: media, lyrics: lyrics, close: close, minimize: minimize)
                        .padding(LyricsStage.insets(for: g.size))
                }
                .ignoresSafeArea()
                .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 12)), removal: .opacity))
            }
        }
        .onAppear { if v { schedule(true) } }
        .onChange(of: v) { _, nv in schedule(nv) }
        .frame(minWidth: 460, minHeight: 560)
        .preferredColorScheme(.dark)
    }

    private func schedule(_ visible: Bool) {
        if visible {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
                guard presentation.visible else { return }
                withAnimation(.timingCurve(0.2, 0, 0, 1, duration: 0.45)) { contentReady = true }
            }
        } else {
            withAnimation(.easeIn(duration: 0.1)) { contentReady = false }
        }
    }
}

// MARK: - Adadaki küçük söz paneli (3 satır)

struct LyricsIslandPanel: View {
    @ObservedObject var lyrics: LyricsService
    @ObservedObject var media: MediaController
    var openFull: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if lyrics.isSynced {
                    TimelineView(.periodic(from: .now, by: 0.1)) { ctx in
                        let i = lyrics.index(at: media.lyricsPosition(at: ctx.date))
                        threeLines(i)
                    }
                } else {
                    VStack(spacing: 6) {
                        Image(systemName: lyrics.state == .loading ? "ellipsis" : "quote.bubble")
                            .font(.system(size: 22, weight: .semibold))
                            .symbolEffect(.variableColor.iterative, isActive: lyrics.state == .loading)
                        Text(statusText)
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(.white.opacity(0.55))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            Button(action: openFull) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(.white.opacity(0.12)))
            }
            .buttonStyle(PressScaleStyle())
            .help(L10n.s("Show lyrics larger", tr: "Sözleri büyük göster", de: "Liedtexte groß anzeigen", fr: "Afficher les paroles en grand", es: "Mostrar letras en grande", ja: "歌詞を大きく表示", zh: "放大显示歌词"))
        }
    }

    private var statusText: String {
        switch lyrics.state {
        case .loading: return L10n.s("Searching lyrics…", tr: "Sözler aranıyor…", de: "Liedtexte werden gesucht…", fr: "Recherche des paroles…", es: "Buscando letras…", ja: "歌詞を検索中…", zh: "正在搜索歌词…")
        case .plain: return L10n.s("No timed lyrics — read in large view", tr: "Zamanlı söz yok — büyük görünümde oku", de: "Keine zeitgesteuerten Liedtexte — in Großansicht lesen", fr: "Pas de paroles synchronisées — lire en grand", es: "Sin letra sincronizada — leer en vista grande", ja: "同期歌詞なし — 大きな表示で読む", zh: "无同步歌词 — 请在大视图中阅读")
        case .notFound: return L10n.s("No lyrics found for this song", tr: "Bu şarkı için söz bulunamadı", de: "Keine Liedtexte für diesen Song gefunden", fr: "Aucune parole trouvée pour ce titre", es: "No se encontró la letra de esta canción", ja: "この曲の歌詞が見つかりません", zh: "未找到这首歌的歌词")
        default: return media.hasTrack ? L10n.s("Preparing lyrics", tr: "Sözler hazırlanıyor", de: "Liedtexte werden vorbereitet", fr: "Préparation des paroles", es: "Preparando letras", ja: "歌詞を準備中", zh: "正在准备歌词") : L10n.s("Nothing playing", tr: "Şu an çalan yok", de: "Keine Wiedergabe", fr: "Aucune lecture en cours", es: "Nada en reproducción", ja: "再生中の曲はありません", zh: "当前没有播放")
        }
    }

    private func threeLines(_ i: Int?) -> some View {
        let lines = lyrics.lines
        let cur = i ?? -1
        return VStack(alignment: .leading, spacing: 6) {
            ForEach([cur - 1, cur, cur + 1], id: \.self) { idx in
                let text = (idx >= 0 && idx < lines.count) ? lines[idx].text : " "
                if idx == cur, idx >= 0, idx < lines.count {
                    TimelineView(.animation(minimumInterval: 1 / 45, paused: !media.isPlaying)) { ctx in
                        KaraokeSingleLine(line: lines[idx], position: media.lyricsPosition(at: ctx.date), fontSize: 19)
                    }
                    .id("\(idx)-\(text)")
                    .transition(.lyricLineSwap)
                } else {
                Text(text)
                    .font(.system(size: idx == cur ? 19 : 14, weight: idx == cur ? .heavy : .bold))
                    .foregroundStyle(.white.opacity(idx == cur ? 1 : 0.32))
                    .blur(radius: idx == cur ? 0 : 0.6)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .id("\(idx)-\(text)")
                    .transition(.lyricLineSwap)
                }
            }
        }
        .padding(.trailing, 30)
        .frame(maxHeight: .infinity)
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: cur)
    }
}

/// Görünümün bulunduğu pencereyi bildirir.
struct WindowReader: NSViewRepresentable {
    let onWindow: (NSWindow?) -> Void
    func makeNSView(context: Context) -> V { let v = V(); v.onWindow = onWindow; return v }
    func updateNSView(_ v: V, context: Context) { v.onWindow = onWindow }
    final class V: NSView {
        var onWindow: ((NSWindow?) -> Void)?
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); onWindow?(window) }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

extension AnyTransition {
    /// Adadaki söz satırları: alttan bulanıktan netleşerek gelir, yukarı bulanıklaşarak gider.
    static var lyricLineSwap: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: BlurFade(blur: 7, opacity: 0, scale: 0.94),
                                 identity: BlurFade(blur: 0, opacity: 1, scale: 1))
                .combined(with: .offset(y: 14)),
            removal: .modifier(active: BlurFade(blur: 6, opacity: 0, scale: 0.96),
                               identity: BlurFade(blur: 0, opacity: 1, scale: 1))
                .combined(with: .offset(y: -12))
        )
    }
}
