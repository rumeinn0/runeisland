import AppKit
import IOKit
import CoreGraphics
import SwiftUI
import Combine

/// macOS'un kilit ekranı normal pencerelerin üstünde durur. Kilit ekranında çizim yapabilmek için
/// pencere sunucusunda (SkyLight) çok yüksek seviyeli özel bir "space" oluşturup pencereleri oraya taşıyoruz.
final class SkyLightSpace {
    static let shared = SkyLightSpace()

    private typealias MainConnFn = @convention(c) () -> Int32
    private typealias SpaceCreateFn = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias SetLevelFn = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias ShowSpacesFn = @convention(c) (Int32, CFArray) -> Int32
    private typealias AddWindowsFn = @convention(c) (Int32, Int32, CFArray, Int32) -> Int32

    private var connection: Int32 = 0
    private var space: Int32 = 0
    private var addWindows: AddWindowsFn?
    private(set) var isAvailable = false

    private init() {
        guard let h = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW),
              let mc = dlsym(h, "SLSMainConnectionID"), let sc = dlsym(h, "SLSSpaceCreate"),
              let sl = dlsym(h, "SLSSpaceSetAbsoluteLevel"), let ss = dlsym(h, "SLSShowSpaces"),
              let aw = dlsym(h, "SLSSpaceAddWindowsAndRemoveFromSpaces") else { return }
        connection = unsafeBitCast(mc, to: MainConnFn.self)()
        space = unsafeBitCast(sc, to: SpaceCreateFn.self)(connection, 1, 0)
        // Pencere sunucusu seviyeleri: 300 = kilit ekranı, 400 = kilit ekranındaki bildirimler.
        _ = unsafeBitCast(sl, to: SetLevelFn.self)(connection, space, 400)
        _ = unsafeBitCast(ss, to: ShowSpacesFn.self)(connection, [space] as CFArray)
        addWindows = unsafeBitCast(aw, to: AddWindowsFn.self)
        isAvailable = space != 0
    }

    func attach(_ window: NSWindow) {
        guard isAvailable, let addWindows else { return }
        _ = addWindows(connection, space, [window.windowNumber] as CFArray, 7)
    }
}

/// Kilit ekranı penceresi: büyük söz ekranı açıkken klavyeyi alabilsin (herhangi bir tuş kapatır).
final class LockPanel: NSPanel {
    override var canBecomeKey: Bool { false }
}

final class LockScreenManager {
    private let model: IslandViewModel
    private let skyLight = SkyLightSpace.shared
    private var window: NSPanel?
    private var bag = Set<AnyCancellable>()
    /// Ada penceresini kilit ekranı katmanına almak için (IslandWindowController verir).
    var islandWindow: (() -> NSWindow?)?

    /// Widget büyüyünce yukarı doğru açılabilsin diye pencere büyük tutulur; içerik alta yaslıdır.
    private static let margin: CGFloat = 50
    private static let maxContentHeight: CGFloat = 560
    private static let compactHeight: CGFloat = 290

    init(model: IslandViewModel) {
        self.model = model
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            self?.locked()
        }
        dnc.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            self?.unlocked()
        }
        let s = model.settings
        Publishers.MergeMany(s.$lockWidgetScale.map { _ in () }.eraseToAnyPublisher(),
                             s.$lockWidgetWidth.map { _ in () }.eraseToAnyPublisher(),
                             s.$lockWidgetVertical.map { _ in () }.eraseToAnyPublisher(),
                             s.$display.map { _ in () }.eraseToAnyPublisher())
            .debounce(for: .milliseconds(30), scheduler: DispatchQueue.main)
            .sink { [weak self] in self?.position() }
            .store(in: &bag)
        model.$lockWidgetExpanded.dropFirst().removeDuplicates().receive(on: DispatchQueue.main)
            .sink { [weak self] e in self?.setSceneExpanded(e) }
            .store(in: &bag)
        // Pencere hep tam ekran; tıklamalar yalnızca kart / sahne üzerindeyken alınır.
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in self?.trackMouse() }
        RunLoop.main.add(t, forMode: .common)
        tracker = t
    }

    private var tracker: Timer?
    private var sceneView: MorphHost?
    /// Kartın son dikdörtgeni (SwiftUI üst-sol koordinatı): sahne buradan doğar, buraya döner.
    private var lastCardRect: CGRect = .zero

    private func cardRectBottomLeft() -> CGRect {
        guard let b = sceneView?.bounds, lastCardRect != .zero else {
            let b = sceneView?.bounds ?? .zero
            return CGRect(x: b.midX - 220, y: b.midY - 120, width: 440, height: 240)
        }
        return CGRect(x: lastCardRect.minX, y: b.height - lastCardRect.maxY,
                      width: lastCardRect.width, height: lastCardRect.height)
    }

    private var flightWork: DispatchWorkItem?

    private func setSceneExpanded(_ expanded: Bool) {
        guard let scene = sceneView else { return }
        let corner = CGFloat(model.settings.lockWidgetCorner * model.settings.lockCardScale)
        let flight = model.lockFlight
        flightWork?.cancel()
        var still = Transaction()
        still.disablesAnimations = true

        setKeyCapture(expanded)

        if expanded {
            if model.lockCardRect != .zero { lastCardRect = model.lockCardRect }
            // Uçuş kartın konumundan başlar; gerçek kapak ve düğmeler gizlenir.
            withTransaction(still) {
                flight.toScene = false
                flight.active = true
            }
            scene.isHidden = false
            scene.layoutSubtreeIfNeeded()
            scene.morphIn(from: cardRectBottomLeft(), corner: corner)
            // Sahnenin büyüme yayıyla aynı eğri (CASpring: sertlik 120, sönüm 22 ≈ tepki 0,574 sn, kritik sönüm).
            DispatchQueue.main.async {
                withAnimation(.spring(response: 0.574, dampingFraction: 1.0)) { flight.toScene = true }
            }
            let w = DispatchWorkItem { withTransaction(still) { flight.active = false } }
            flightWork = w
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.85, execute: w)
        } else if !scene.isHidden {
            withTransaction(still) {
                flight.toScene = true
                flight.active = true
            }
            // Sahnenin küçülme eğrisiyle aynı (0.2, 0, 0, 1 — 0,62 sn).
            withAnimation(.timingCurve(0.2, 0, 0, 1, duration: 0.62)) { flight.toScene = false }
            scene.morphOut(to: cardRectBottomLeft(), corner: corner) { [weak scene] in
                scene?.isHidden = true
            }
            let w = DispatchWorkItem { withTransaction(still) { flight.active = false } }
            flightWork = w
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: w)
        }
    }

    // MARK: - Klavyeden bir tuş tam ekranı kapatır
    //
    // Kilit ekranında klavye parola alanındadır ve macOS tuşları başka uygulamalardan gizler.
    // Bu yüzden tuşun kendisi değil, sistemin YALNIZCA KLAVYEYE ait "son tuş basışından beri geçen süre"
    // sayacı izlenir. Fare/trackpad bu sayacı etkilemez. İzin gerektirmez; pencere klavyeyi almaz.

    private var keyWatch: Timer?

    private static func secondsSinceKey() -> Double {
        min(CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown),
            CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .flagsChanged))
    }

    /// Fare/trackpad ya da klavyeden son girişten beri geçen süre.
    private static func secondsSinceInput() -> Double {
        let types: [CGEventType] = [.mouseMoved, .leftMouseDown, .rightMouseDown, .scrollWheel, .keyDown]
        return types.map { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) }.min() ?? 0
    }

    private var sleepWatch: Timer?

    /// Sözler açıkken 20 sn hiçbir giriş olmazsa uyku moduna geçer; fare kıpırdayınca uyanır.
    private func setSleepWatch(_ on: Bool) {
        sleepWatch?.invalidate()
        sleepWatch = nil
        if model.lockLyricsDimmed { model.lockLyricsDimmed = false }
        guard on, model.settings.lockLyricsSleep else { return }
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self, self.model.lockWidgetExpanded else { return }
            let idle = Self.secondsSinceInput()
            let dim = idle > 20
            if dim != self.model.lockLyricsDimmed { self.model.lockLyricsDimmed = dim }
        }
        RunLoop.main.add(t, forMode: .common)
        sleepWatch = t
    }

    private func setKeyCapture(_ on: Bool) {
        setSleepWatch(on)
        keyWatch?.invalidate()
        keyWatch = nil
        guard on else { return }
        var last = Self.secondsSinceKey()
        let t = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            guard let self, self.model.lockWidgetExpanded else { return }
            let now = Self.secondsSinceKey()
            defer { last = now }
            // Sayaç geriye düştüyse yeni bir tuşa basıldı.
            if now + 0.02 < last { self.model.lockWidgetExpanded = false }
        }
        RunLoop.main.add(t, forMode: .common)
        keyWatch = t
    }

    /// Kartın dışındaki şeffaf alan (ör. parola alanı) tıklamaları kilit ekranına geçirsin.
    private func trackMouse() {
        guard let window, window.isVisible else { return }
        let f = window.frame
        let m = NSEvent.mouseLocation
        let local = CGPoint(x: m.x - f.minX, y: f.maxY - m.y)       // SwiftUI koordinatı (üst-sol)
        let inside = model.lockInteractiveRect.contains(local)
        if window.ignoresMouseEvents == inside { window.ignoresMouseEvents = !inside }
    }

    var isSupported: Bool { skyLight.isAvailable }

    private func makeWindow() -> NSPanel {
        let panel = LockPanel(contentRect: NSRect(x: 0, y: 0, width: 600, height: 600),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .screenSaver
        // AppKit pencereyi kendi masaüstlerine geri taşımasın; pencere yalnızca SkyLight katmanında yaşar.
        panel.collectionBehavior = [.ignoresCycle]
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        let root = NSView(frame: panel.contentRect(forFrameRect: panel.frame))
        let host = IslandHostingView(rootView: LockScreenWidgetRoot(model: model, settings: model.settings))
        host.sizingOptions = []
        host.frame = root.bounds
        host.autoresizingMask = [.width, .height]
        root.addSubview(host)

        // Büyük söz sahnesi: kendi katmanında, karttan tam ekrana Core Animation ile dönüşür.
        let scene = MorphHost(frame: root.bounds)
        scene.shadesToBlack = false             // kilit ekranında cam karttan doğar, siyaha dönmez
        scene.autoresizingMask = [.width, .height]
        let sceneHost = IslandHostingView(rootView: LockSceneView(model: model, media: model.media, lyrics: model.lyrics))
        sceneHost.sizingOptions = []
        sceneHost.frame = scene.bounds
        sceneHost.autoresizingMask = [.width, .height]
        scene.addSubview(sceneHost)
        scene.isHidden = true
        root.addSubview(scene)
        sceneView = scene

        // En üstte: kart ⇄ sahne geçişinde uçan kapak ve düğmeler (tıklamaları geçirir).
        let flightHost = PassthroughHostingView(rootView: LockFlightView(flight: model.lockFlight, media: model.media, model: model))
        flightHost.sizingOptions = []
        flightHost.frame = root.bounds
        flightHost.autoresizingMask = [.width, .height]
        root.addSubview(flightHost)

        panel.contentView = root
        skyLight.attach(panel)
        return panel
    }

    private func position() {
        guard let window, let screen = ScreenGeometry.preferredScreen(model.settings.display) else { return }
        let s = model.settings
        let f = screen.frame
        _ = s
        // Pencere tüm ekranı kaplar; kartın yeri SwiftUI içinde hesaplanır. Böylece kart → sahne geçişi
        // pencere boyutu zıplamadan, tek parça akıcı bir animasyonla olur.
        if window.frame != f { window.setFrame(f, display: true) }
    }

    private func locked() {
        model.isLocked = true
        sceneView?.isHidden = true          // önceki oturumdan açık kalmışsa animasyonsuz kapat
        model.lockFlight.active = false
        model.lockWidgetExpanded = false
        bringIslandToLockScreen()
        // Kilit ekranı belirdikten sonra adadaki kilitlenme animasyonu görünür şekilde baştan oynar.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
            guard let self, self.model.isLocked else { return }
            self.model.lockAnimationToken += 1
        }
        guard model.settings.lockScreenWidget, skyLight.isAvailable else { return }
        if window == nil { window = makeWindow() }
        position()
        window?.alphaValue = 1
        window?.orderFrontRegardless()
        reattach()
        bringIslandToLockScreen()           // ada her zaman kilit ekranı penceresinin önünde
        model.media.refresh()
        // Kilit animasyonu sırasında sistem pencereleri taşırsa yeniden katmana al.
        for delay in [0.3, 1.0, 2.0, 4.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.model.isLocked else { return }
                self.window?.orderFrontRegardless()
                self.reattach()
                self.bringIslandToLockScreen()
            }
        }
    }

    /// Adanın normal seviyesi (masaüstünde menü çubuğunun hemen üstü).
    private static let islandNormalLevel = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
    /// Kilitliyken: kilit ekranı penceresinin (ekran koruyucu seviyesi) ve büyük söz sahnesinin de önünde.
    private static let islandLockLevel = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)

    private func bringIslandToLockScreen() {
        guard model.settings.lockShowIsland, let island = islandWindow?() else { return }
        if island.level != Self.islandLockLevel { island.level = Self.islandLockLevel }
        island.orderFrontRegardless()
        skyLight.attach(island)
    }

    private func restoreIslandLevel() {
        guard let island = islandWindow?(), island.level != Self.islandNormalLevel else { return }
        island.level = Self.islandNormalLevel
    }

    private func reattach() {
        if let window { skyLight.attach(window) }
    }

    private func unlocked() {
        setKeyCapture(false)
        model.isLocked = false
        restoreIslandLevel()
        if let window {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.25
                window.animator().alphaValue = 0
            }, completionHandler: { [weak window] in
                window?.orderOut(nil)
            })
        }
        model.showUnlock()
    }

    /// Ayarlardan önizleme: widget'ı 8 saniyeliğine masaüstünde gösterir.
    func preview() {
        guard skyLight.isAvailable else { return }
        if window == nil { window = makeWindow() }
        position()
        window?.alphaValue = 1
        window?.orderFrontRegardless()
        reattach()
        model.isLocked = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            guard let self else { return }
            self.model.isLocked = false
            self.model.lockWidgetExpanded = false
            self.window?.orderOut(nil)
        }
    }
}

// MARK: - Cam yüzeyler

/// Anlık görüntü modunda gerçek cam yakalanamadığından yedek görünüm kullanılır.
enum GlassRendering { static var disabled = false }

extension View {
    /// Kilit ekranı için ayarlanabilir Liquid Glass yüzeyi.
    @ViewBuilder
    func glassSurface(_ style: LockGlassStyle, tint: Color, intensity: Double,
                      cornerRadius: CGFloat, interactive: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), !GlassRendering.disabled {
            let glass: Glass = {
                var g: Glass = style == .clear ? .clear : .regular
                if style == .tinted { g = g.tint(tint.opacity(intensity)) }
                if interactive { g = g.interactive() }
                return g
            }()
            self.glassEffect(glass, in: .rect(cornerRadius: cornerRadius))
        } else {
            glassSurfaceFallback(style, tint: tint, intensity: intensity, cornerRadius: cornerRadius)
        }
        #else
        glassSurfaceFallback(style, tint: tint, intensity: intensity, cornerRadius: cornerRadius)
        #endif
    }

    private func glassSurfaceFallback(_ style: LockGlassStyle, tint: Color, intensity: Double, cornerRadius: CGFloat) -> some View {
        self.background {
            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(style == .clear ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(.regularMaterial))
                if style == .tinted {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(tint.opacity(intensity * 0.6))
                }
            }
        }
    }

    @ViewBuilder
    func glassCircle(_ style: LockGlassStyle, tint: Color, intensity: Double, emphasized: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), !GlassRendering.disabled {
            let glass: Glass = {
                var g: Glass = style == .clear ? .clear : .regular
                if style == .tinted || emphasized { g = g.tint(tint.opacity(emphasized ? max(0.45, intensity) : intensity * 0.7)) }
                return g.interactive()
            }()
            self.glassEffect(glass, in: .circle)
        } else {
            glassCircleFallback(tint: tint, emphasized: emphasized)
        }
        #else
        glassCircleFallback(tint: tint, emphasized: emphasized)
        #endif
    }

    private func glassCircleFallback(tint: Color, emphasized: Bool) -> some View {
        self.background(Circle().fill(.ultraThinMaterial))
            .background(Circle().fill(tint.opacity(emphasized ? 0.45 : 0)))
    }

    /// Camın kenarına düşen ışık (üstte parlak, altta sönük).
    func glassRim(cornerRadius: CGFloat, opacity: Double = 1) -> some View {
        overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(
                    LinearGradient(stops: [
                        .init(color: .white.opacity(0.55 * opacity), location: 0),
                        .init(color: .white.opacity(0.08 * opacity), location: 0.45),
                        .init(color: .white.opacity(0.04 * opacity), location: 0.7),
                        .init(color: .white.opacity(0.28 * opacity), location: 1)
                    ], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1)
                .allowsHitTesting(false)
        )
    }
}

/// macOS 26+ üzerinde cam parçalarını tek bir "sıvı" grupta birleştirir.
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat
    @ViewBuilder var content: () -> Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), !GlassRendering.disabled {
            GlassEffectContainer(spacing: spacing) { content() }
        } else {
            content()
        }
        #else
        content()
        #endif
    }
}

// MARK: - Kilit ekranı widget'ı

struct LockScreenWidgetRoot: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var settings: AppSettings
    @ObservedObject var media: MediaController
    @Namespace private var ns
    @State private var cardHeight: CGFloat = 230

    init(model: IslandViewModel, settings: AppSettings) {
        self.model = model
        self.settings = settings
        self.media = model.media
    }

    /// Apple tarzı, hafif esnek tek parça dönüşüm.
    private let morph = Animation.spring(response: 0.62, dampingFraction: 0.86)
    /// Kapak büyütme: iOS kilit ekranındaki gibi yumuşak, çok hafif esneyen yay.
    static let artSpring = Animation.spring(response: 0.52, dampingFraction: 0.84)

    var body: some View {
        GeometryReader { g in
            let W = g.size.width, H = g.size.height
            let scale = CGFloat(settings.lockCardScale)
            let expanded = model.lockWidgetExpanded
            let large = model.lockArtLarge && media.hasTrack && !expanded
            let cardW = CGFloat(settings.lockWidgetWidth) * scale
            let cardH = cardHeight * scale
            let base = CGPoint(x: W / 2, y: H * CGFloat(settings.lockWidgetVertical))
            // Büyük kapak kartın üstüne oturur; saatin altına taşmasın diye gerekirse kart aşağı kayar.
            let artSize = min(cardW, H * 0.34)
            let gap: CGFloat = 16 * scale
            let artTopWanted = base.y - cardH / 2 - gap - artSize
            let push = large ? max(0, H * 0.25 - artTopWanted) : 0
            let center = CGPoint(x: base.x, y: base.y + push)
            let artCenter = CGPoint(x: center.x, y: center.y - cardH / 2 - gap - artSize / 2)
            let corner = CGFloat(settings.lockWidgetCorner) * scale
            let showCard = media.hasTrack

            ZStack(alignment: .topLeading) {
                // 0) Kapak büyüyünce ekran kapağın renklerine bürünür (saat ve parola alanında söner).
                if large {
                    LockSceneBackground(media: media)
                        .opacity(0.72)
                        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.22),
                                                     .init(color: .black, location: 0.8), .init(color: .clear, location: 0.96)],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(width: W, height: H)
                        .allowsHitTesting(false)
                        .transition(.opacity.animation(.easeInOut(duration: 0.45)))
                }

                // 1) Kapak ışıltısı (küçük kartta)
                if showCard && !expanded && !large && settings.lockGlow {
                    glow(width: cardW, height: cardH)
                        .position(x: center.x, y: center.y + 16)
                        .transition(.opacity)
                }

                // 2) Büyük kapak: karttaki küçük kapaktan büyüyerek gelir (matchedGeometry).
                if large {
                    ArtworkView(image: media.artwork, cornerRadius: 14 * scale, tint: media.source?.tint ?? .pink)
                        .matchedGeometryEffect(id: "lockArt", in: ns)
                        .frame(width: artSize, height: artSize)
                        .shadow(color: .black.opacity(0.4), radius: 30, y: 16)
                        .scaleEffect(media.isPlaying ? 1 : 0.9)
                        .animation(.spring(response: 0.5, dampingFraction: 0.72), value: media.isPlaying)
                        .contentShape(Rectangle())
                        .onTapGesture { withAnimation(Self.artSpring) { model.lockArtLarge = false } }
                        .position(artCenter)
                        .zIndex(2)
                }

                // 3) Kart: iPhone'daki gibi buzlu cam.
                if showCard && !expanded {
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .fill(.clear)
                        .glassSurface(settings.lockGlassStyle, tint: model.accentColor,
                                      intensity: settings.lockGlassTint, cornerRadius: corner)
                        .glassRim(cornerRadius: corner, opacity: 0.7)
                        .frame(width: cardW, height: cardH)
                        .shadow(color: .black.opacity(0.18), radius: 20, y: 10)
                        .position(center)
                        .transition(.opacity)
                }

                // 4) İçerik
                if !expanded {
                    if media.hasTrack {
                        LockScreenWidget(model: model, media: model.media, lyrics: model.lyrics,
                                         weather: model.weather, calendar: model.calendar, battery: model.battery,
                                         settings: settings, artNS: ns, flight: model.lockFlight, artLarge: large,
                                         onArtTap: { withAnimation(Self.artSpring) { model.lockArtLarge.toggle() } }) {
                            withAnimation(morph) { model.lockWidgetExpanded = true }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .background(GeometryReader { c in
                            Color.clear
                                .onAppear { cardHeight = c.size.height }
                                .onChange(of: c.size.height) { _, h in cardHeight = h }
                        })
                        .scaleEffect(scale)
                        .position(center)
                        .zIndex(1)
                        .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.3).delay(0.15)),
                                                removal: .opacity.animation(.easeIn(duration: 0.12))))
                    }
                    if settings.lockShowInfo && !large {
                        LockInfoChips(model: model, weather: model.weather, calendar: model.calendar,
                                      battery: model.battery, settings: settings)
                            .scaleEffect(scale)
                            .position(x: center.x, y: media.hasTrack ? center.y + cardH / 2 + 34 * scale : center.y)
                            .transition(.opacity)
                    }
                }
            }
            .frame(width: W, height: H)
            .animation(Self.artSpring, value: large)
            .onAppear { updateHitRect(W: W, H: H, cardW: cardW, cardH: cardH, center: center, art: large ? artCenter : nil, artSize: artSize) }
            .onChange(of: expanded) { _, _ in updateHitRect(W: W, H: H, cardW: cardW, cardH: cardH, center: center, art: large ? artCenter : nil, artSize: artSize) }
            .onChange(of: large) { _, _ in updateHitRect(W: W, H: H, cardW: cardW, cardH: cardH, center: center, art: large ? artCenter : nil, artSize: artSize) }
            .onChange(of: cardH) { _, _ in updateHitRect(W: W, H: H, cardW: cardW, cardH: cardH, center: center, art: large ? artCenter : nil, artSize: artSize) }
            .onChange(of: center) { _, _ in updateHitRect(W: W, H: H, cardW: cardW, cardH: cardH, center: center, art: large ? artCenter : nil, artSize: artSize) }
            .onChange(of: media.hasTrack) { _, has in
                if !has { model.lockArtLarge = false }
                updateHitRect(W: W, H: H, cardW: cardW, cardH: cardH, center: center, art: large ? artCenter : nil, artSize: artSize)
            }
        }
        .ignoresSafeArea()
        .animation(.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.5), value: model.lockWidgetExpanded)
        .animation(morph, value: media.hasTrack)
        .opacity(model.isLocked ? 1 : 0)
        .animation(.easeOut(duration: 0.4), value: model.isLocked)
        .onChange(of: model.isLocked) { _, locked in if !locked { model.lockArtLarge = false } }
        .preferredColorScheme(.dark)
    }

    private func updateHitRect(W: CGFloat, H: CGFloat, cardW: CGFloat, cardH: CGFloat, center: CGPoint,
                               art: CGPoint?, artSize: CGFloat) {
        let card = CGRect(x: center.x - cardW / 2, y: center.y - cardH / 2, width: cardW, height: cardH)
        model.lockCardRect = media.hasTrack ? card : .zero
        if model.lockWidgetExpanded {
            model.lockInteractiveRect = CGRect(x: 0, y: 0, width: W, height: H)
        } else if media.hasTrack {
            if let art {
                model.lockInteractiveRect = card.union(CGRect(x: art.x - artSize / 2, y: art.y - artSize / 2,
                                                              width: artSize, height: artSize))
            } else {
                model.lockInteractiveRect = card
            }
        } else {
            model.lockInteractiveRect = .zero
        }
    }

    private func glow(width: CGFloat, height: CGFloat) -> some View {
        Group {
            if let art = media.artwork {
                Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
            } else {
                model.accentColor
            }
        }
        .frame(width: width * 0.85, height: height * 0.7)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .blur(radius: 50)
        .opacity(0.6)
        .allowsHitTesting(false)
    }
}

/// Büyük sahnenin opak zemini: koyu taban + akan albüm renkleri. Altta parola alanı için yumuşak geçiş.
struct LockSceneBackground: View {
    @ObservedObject var media: MediaController
    /// Yavaş "nefes" hareketi; küçük kartta kapalı (her karede gölge ve büyük görsel yeniden çizilmesin).
    var animated = false

    var body: some View {
        // Tamamen opak, tamamen albüm renginde: arkadaki duvar kâğıdı hiç görünmez.
        ArtworkBackdrop(image: media.artwork, tint: media.source?.tint ?? .pink,
                        base: media.artwork == nil ? Color(white: 0.12) : media.artworkColor, animated: animated)
    }
}

struct LockInfoChips: View {
    let model: IslandViewModel
    @ObservedObject var weather: WeatherService
    @ObservedObject var calendar: CalendarService
    @ObservedObject var battery: BatteryMonitor
    @ObservedObject var settings: AppSettings

    var body: some View {
        GlassGroup(spacing: 10) {
            HStack(spacing: 10) {
                if settings.showWeather, let w = weather.current {
                    chip(symbol: w.symbol, text: "\(w.temperature)° \(w.city)", multicolor: true)
                }
                if settings.showCalendar, let e = calendar.nextEvent {
                    chip(symbol: "calendar", text: "\(e.title) · \(e.timeText)", multicolor: false)
                }
                if battery.hasBattery {
                    chip(symbol: battery.isCharging ? "battery.100percent.bolt" : "battery.75percent",
                         text: "%\(battery.level)", multicolor: false)
                }
            }
        }
    }

    private func chip(symbol: String, text: String, multicolor: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).symbolRenderingMode(multicolor ? .multicolor : .hierarchical)
            Text(text).lineLimit(1)
        }
        .font(.system(size: 12.5, weight: .semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 13)
        .padding(.vertical, 8)
        .glassSurface(settings.lockGlassStyle == .tinted ? .regular : settings.lockGlassStyle,
                      tint: model.accentColor, intensity: 0, cornerRadius: 17)
        .glassRim(cornerRadius: 17, opacity: 0.6)
    }
}

extension View {
    /// İsteğe bağlı matchedGeometryEffect.
    @ViewBuilder
    func matched(_ id: String, in ns: Namespace.ID?) -> some View {
        if let ns { self.matchedGeometryEffect(id: id, in: ns) } else { self }
    }
}

/// Kilit ekranında kart ⇄ sahne geçişinde uçan "kahraman" öğelerin durumu.
final class LockFlight: ObservableObject {
    @Published var active = false
    @Published var toScene = false
    // Ölçülen konumlar (pencerenin üst-sol orijinli koordinatı)
    var artCard: CGRect = .zero
    var artScene: CGRect = .zero
    var ctrlCard: CGRect = .zero
    var ctrlScene: CGRect = .zero
    var titleCard: CGRect = .zero
    var titleScene: CGRect = .zero
    var artistCard: CGRect = .zero
    var artistScene: CGRect = .zero
    var ready: Bool { artCard != .zero && artScene != .zero && ctrlCard != .zero && ctrlScene != .zero }
}

extension View {
    /// Görünümün pencere içindeki konumunu bildirir.
    func reportFrame(_ set: @escaping (CGRect) -> Void) -> some View {
        onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }, action: set)
    }
}

struct LockScreenWidget: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var media: MediaController
    @ObservedObject var lyrics: LyricsService
    @ObservedObject var weather: WeatherService
    @ObservedObject var calendar: CalendarService
    @ObservedObject var battery: BatteryMonitor
    @ObservedObject var settings: AppSettings
    var artNS: Namespace.ID? = nil
    @ObservedObject var flight: LockFlight
    /// Kapak kartın üstünde büyük gösteriliyor (iPhone kilit ekranı gibi).
    var artLarge = false
    var onArtTap: () -> Void = {}
    var onExpand: () -> Void = {}

    /// Küçük kart her zaman küçük kalır; sözler büyük sahnede gösterilir.
    private var expanded: Bool { false }
    private var corner: CGFloat { CGFloat(settings.lockWidgetCorner) }
    private var width: CGFloat { CGFloat(settings.lockWidgetWidth) }
    private var tint: Color { model.accentColor }
    private var springy: Animation { .spring(response: 0.55, dampingFraction: 0.78) }
    /// Karttaki oynat simgesinin boyutu (sahnede `LyricsStage.controlSize`).
    static let controlSize: CGFloat = 28

    var body: some View {
        card
    }

    /// Kapak renklerinden camın arkasına vuran yumuşak ışık.
    private var glow: some View {
        ZStack {
            if let art = media.artwork {
                Image(nsImage: art)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: width * 0.85, height: expanded ? 360 : 150)
                    .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: corner, style: .continuous).fill(tint)
                    .frame(width: width * 0.8, height: expanded ? 340 : 140)
            }
        }
        .blur(radius: 50)
        .opacity(0.65)
        .offset(y: 16)
        .allowsHitTesting(false)
    }

    private var card: some View {
        VStack(spacing: 0) {
            header
            ProgressScrubber(media: media, barHeight: 6)
                .padding(.top, 16)
            controls
                .padding(.top, 6)
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 12)
        .frame(width: width)
    }

    /// iPhone kilit ekranı oynatıcısı: solda küçük kapak, yanında şarkı ve sanatçı, sağda ses dalgası.
    /// Kapak büyütülünce küçük kapak karttan çıkar ve yazılar ortalanır.
    private var header: some View {
        HStack(spacing: 12) {
            if !artLarge {
                ArtworkView(image: media.artwork, cornerRadius: 9, tint: media.source?.tint ?? .pink)
                    .matched("lockArt", in: artNS)
                    .reportFrame { [flight] r in flight.artCard = r }
                    .opacity(flight.active ? 0 : 1)
                    .frame(width: 50, height: 50)
                    .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
                    .contentShape(Rectangle())
                    .onTapGesture { onArtTap() }
                    .help(L10n.s("Tap to enlarge artwork", tr: "Kapağı büyütmek için dokun", de: "Tippen, um das Cover zu vergrößern", fr: "Touchez pour agrandir la pochette", es: "Toca para ampliar la portada", ja: "タップしてアートワークを拡大", zh: "轻点放大封面"))
            } else {
                // Sağdaki ses dalgasıyla dengelemek için boşluk: yazılar tam ortada durur.
                Color.clear.frame(width: 26, height: 20)
            }
            VStack(alignment: artLarge ? .center : .leading, spacing: 2) {
                Text(media.track?.title ?? "")
                    .font(.system(size: 15.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .reportFrame { [flight] r in flight.titleCard = r }
                Text(media.track?.artist ?? "")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(.white.opacity(0.62))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .reportFrame { [flight] r in flight.artistCard = r }
            }
            .frame(maxWidth: .infinity, alignment: artLarge ? .center : .leading)
            EqualizerView(color: .white.opacity(0.75), isPlaying: media.isPlaying, bars: 5, barWidth: 2.5,
                          seed: media.track.map { Self.seed($0.id) } ?? 0)
                .frame(width: 26, height: 16)
        }
        .frame(height: 50)
    }

    private var lyricsBlock: some View {
        Group {
            if lyrics.isSynced {
                TimelineView(.periodic(from: .now, by: 0.1)) { ctx in
                    let cur = lyrics.index(at: media.lyricsPosition(at: ctx.date)) ?? -1
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(cur - 1 ... cur + 3, id: \.self) { i in
                            let text = (i >= 0 && i < lyrics.lines.count) ? lyrics.lines[i].text : " "
                            let isCur = i == cur
                            if isCur, i >= 0, i < lyrics.lines.count {
                                TimelineView(.animation(minimumInterval: 1 / 45, paused: !media.isPlaying)) { c in
                                    KaraokeLine(line: lyrics.lines[i], position: media.lyricsPosition(at: c.date), fontSize: 24)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id("\(i)-\(text)")
                                .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                                        removal: .move(edge: .top).combined(with: .opacity)))
                            } else {
                            Text(text)
                                .font(.system(size: isCur ? 24 : 19, weight: .heavy))
                                .foregroundStyle(.white.opacity(isCur ? 1 : (i < cur ? 0.25 : 0.38)))
                                .blur(radius: isCur ? 0 : (i < cur ? 1.2 : 0.6))
                                .shadow(color: .white.opacity(isCur ? 0.3 : 0), radius: 10)
                                .lineLimit(2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id("\(i)-\(text)")
                                .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                                        removal: .move(edge: .top).combined(with: .opacity)))
                            }
                        }
                    }
                    .animation(.spring(response: 0.55, dampingFraction: 0.85), value: cur)
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: lyrics.state == .loading ? "ellipsis" : "quote.bubble")
                        .font(.system(size: 24, weight: .semibold))
                        .symbolEffect(.variableColor.iterative, isActive: lyrics.state == .loading)
                    Text(lyrics.state == .loading ? L10n.s("Searching lyrics…", tr: "Sözler aranıyor…", de: "Liedtexte werden gesucht…", fr: "Recherche des paroles…", es: "Buscando letras…", ja: "歌詞を検索中…", zh: "正在搜索歌词…") : L10n.s("No timed lyrics for this song", tr: "Bu şarkı için zamanlı söz yok", de: "Keine zeitgesteuerten Liedtexte für diesen Song", fr: "Pas de paroles synchronisées pour ce titre", es: "Sin letra sincronizada para esta canción", ja: "この曲の同期歌詞はありません", zh: "这首歌没有同步歌词"))
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(.white.opacity(0.6))
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 210, alignment: .top)
        .clipped()
        .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.75),
                                     .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
    }

    /// Alt sıra: solda sözler, ortada önceki / oynat / sonraki, sağda karıştır (iPhone'daki yıldız ve AirPlay yerine).
    private var controls: some View {
        HStack(spacing: 0) {
            sideButton(symbol: "quote.bubble", active: false, enabled: settings.lockShowLyrics,
                       help: L10n.s("Show lyrics larger", tr: "Sözleri büyük göster", de: "Liedtexte groß anzeigen", fr: "Afficher les paroles en grand", es: "Mostrar letras en grande", ja: "歌詞を大きく表示", zh: "放大显示歌词"),
                       action: toggle)
            Spacer(minLength: 0)
            MusicTransportControls(media: media, size: Self.controlSize, showModes: false)
                .fixedSize()
                .reportFrame { [flight] r in flight.ctrlCard = r }
                .opacity(flight.active ? 0 : 1)
            Spacer(minLength: 0)
            sideButton(symbol: "shuffle", active: media.shuffle, enabled: true,
                       help: L10n.s("Shuffle", tr: "Karıştır", de: "Zufall", fr: "Aléatoire", es: "Aleatorio", ja: "シャッフル", zh: "随机播放"),
                       action: { media.toggleShuffle() })
        }
    }

    private func sideButton(symbol: String, active: Bool, enabled: Bool, help: String,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(active ? tint : .white.opacity(enabled ? 0.75 : 0.25))
                .frame(width: 34, height: 34)
                .contentShape(Circle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.86))
        .disabled(!enabled)
        .help(help)
    }

    private func glassButton(_ symbol: String, size: CGFloat, diameter: CGFloat, emphasized: Bool = false,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .bold))
                .foregroundStyle(.white)
                .contentTransition(.symbolEffect(.replace.downUp))
                .frame(width: diameter, height: diameter)
                // Sahnedeki ve uçan düğmelerle birebir aynı cam: geçişte renk sıçramaz.
                .glassCircle(.regular, tint: emphasized ? tint : .white, intensity: emphasized ? 0.45 : 0,
                             emphasized: emphasized)
                .contentShape(Circle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.86))
    }

    private func toggle() {
        guard settings.lockShowLyrics else { return }
        onExpand()
    }

    private var infoChips: some View {
        GlassGroup(spacing: 10) {
            HStack(spacing: 10) {
                if settings.showWeather, let w = weather.current {
                    chip(symbol: w.symbol, text: "\(w.temperature)° \(w.city)", multicolor: true)
                }
                if settings.showCalendar, let e = calendar.nextEvent {
                    chip(symbol: "calendar", text: "\(e.title) · \(e.timeText)", multicolor: false)
                }
                if battery.hasBattery {
                    chip(symbol: battery.isCharging ? "battery.100percent.bolt" : "battery.75percent",
                         text: "%\(battery.level)", multicolor: false)
                }
            }
        }
    }

    private func chip(symbol: String, text: String, multicolor: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .symbolRenderingMode(multicolor ? .multicolor : .hierarchical)
            Text(text).lineLimit(1)
        }
        .font(.system(size: 12.5, weight: .semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 13)
        .padding(.vertical, 8)
        .glassSurface(settings.lockGlassStyle == .tinted ? .regular : settings.lockGlassStyle,
                      tint: tint, intensity: 0, cornerRadius: 17)
        .glassRim(cornerRadius: 17, opacity: 0.6)
    }
}


/// Köşe yarıçapı animasyonlu kırpma (geçişlerde yuvarlak ⇄ düz köşe).
struct CornerClip: ViewModifier, Animatable {
    var radius: CGFloat
    var animatableData: CGFloat {
        get { radius }
        set { radius = newValue }
    }
    func body(content: Content) -> some View {
        content.clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

// MARK: - Kilit ekranı büyük söz sahnesi (MorphHost içinde)

struct LockSceneView: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var media: MediaController
    @ObservedObject var lyrics: LyricsService
    @ObservedObject var flight: LockFlight
    @State private var contentReady = false
    @State private var measured = false

    init(model: IslandViewModel, media: MediaController, lyrics: LyricsService) {
        self.model = model
        self.media = media
        self.lyrics = lyrics
        self.flight = model.lockFlight
    }

    var body: some View {
        GeometryReader { g in
            ZStack {
                LockSceneBackground(media: media, animated: model.lockWidgetExpanded)
                    .zIndex(-1)
                // Sahne hep kurulu durur: açılış anında sıfırdan kurmak ~90 ms takılmaya yol açıyordu.
                // Kapalıyken donar: zamanlayıcıları ve kaydırma animasyonları çalışmaz, kilit ekranı yorulmaz.
                LyricsStage(model: model, media: media, lyrics: lyrics, close: {
                    model.lockWidgetExpanded = false
                }, onLockScreen: true, flight: flight, heroHidden: flight.active)
                .padding(LyricsStage.insets(for: g.size))
                .opacity(contentReady ? 1 : 0)
                .allowsHitTesting(contentReady)
                .environment(\.stageFrozen, !(model.lockWidgetExpanded || flight.active))
                .environment(\.stageDimmed, model.lockLyricsDimmed)
                // Uyku modu: zemin yavaşça kararır.
                Color.black.opacity(model.lockLyricsDimmed ? 0.5 : 0)
                    .allowsHitTesting(false)
                    .animation(.easeInOut(duration: 1.6), value: model.lockLyricsDimmed)
                    .zIndex(-0.5)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .onAppear {
            if model.lockWidgetExpanded { contentReady = true }
            // Hedefler ölçüldükten sonra gizli sahneyi boşalt.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { measured = flight.ready && flight.titleScene != .zero }
        }
        .onChange(of: flight.active) { _, a in
            if !a { measured = flight.ready && flight.titleScene != .zero }
        }
        .onChange(of: model.lockWidgetExpanded) { _, e in
            if e {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    guard model.lockWidgetExpanded else { return }
                    withAnimation(.easeOut(duration: 0.35)) { contentReady = true }
                }
            } else {
                withAnimation(.easeIn(duration: 0.18)) { contentReady = false }
            }
        }
    }
}

// MARK: - Uçan kapak ve düğmeler (kart ⇄ sahne)

struct LockFlightView: View {
    @ObservedObject var flight: LockFlight
    @ObservedObject var media: MediaController
    let model: IslandViewModel

    var body: some View {
        ZStack(alignment: .topLeading) {
            if flight.active && flight.ready {
                let art = flight.toScene ? flight.artScene : flight.artCard
                ArtworkView(image: media.artwork, cornerRadius: flight.toScene ? 12 : 14,
                            tint: media.source?.tint ?? .pink)
                    .frame(width: art.width, height: art.height)
                    .shadow(color: .black.opacity(0.35),
                            radius: flight.toScene ? 30 : 10, y: flight.toScene ? 14 : 5)
                    .position(x: art.midX, y: art.midY)

                // Düğmeler sahnedeki boyutlarında çizilir; yüksekliğe göre ölçeklenir, genişlik
                // aradaki boşluklarla karşılanır → karttaki ve sahnedeki dizilimle birebir aynı.
                let c = flight.toScene ? flight.ctrlScene : flight.ctrlCard
                let k = flight.ctrlScene.height > 0 ? c.height / flight.ctrlScene.height : 1
                MusicTransportControls(media: media, size: LyricsStage.controlSize, interactive: false)
                    .frame(width: c.width / max(k, 0.01), height: flight.ctrlScene.height)
                    .scaleEffect(k)
                    .position(x: c.midX, y: c.midY)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .preferredColorScheme(.dark)
    }

    private func flightButton(_ symbol: String, _ size: CGFloat, _ d: CGFloat, _ tint: Color?) -> some View {
        Image(systemName: symbol)
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: d, height: d)
            .glassCircle(.regular, tint: tint ?? .white, intensity: tint == nil ? 0 : 0.45, emphasized: tint != nil)
    }
}

/// Tıklamaları alttaki görünümlere geçiren SwiftUI katmanı.
final class PassthroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Yazı boyutunu animasyonla değiştirebilen yazı tipi.
struct AnimatableSystemFont: ViewModifier, Animatable {
    var size: CGFloat
    var weight: Font.Weight
    var animatableData: CGFloat {
        get { size }
        set { size = newValue }
    }
    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight))
    }
}
