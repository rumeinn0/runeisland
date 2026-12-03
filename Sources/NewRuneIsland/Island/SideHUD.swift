import AppKit
import Combine
import SwiftUI

// MARK: - Model

/// Ses / parlaklık göstergesi: adada değil, ekranın sol ortasında dikey bir cam çubuk.
final class SideHUDModel: ObservableObject {
    @Published private(set) var kind: HUDKind = .volume
    @Published private(set) var value: Double = 0
    @Published private(set) var muted = false
    @Published private(set) var visible = false
    /// Her yeni değer artar: uçlara çarpınca "esneme" animasyonu için.
    @Published private(set) var bump = 0
    /// Kullanıcı çubuğu sürükleyince yeni değeri uygular.
    var onDrag: ((HUDKind, Double) -> Void)?

    private var hideWork: DispatchWorkItem?
    private var duration: TimeInterval = 1.7
    private(set) var dragging = false

    func show(_ kind: HUDKind, value: Double, muted: Bool, duration: TimeInterval) {
        let old = self.value
        if self.kind != kind { self.kind = kind }
        self.value = value
        self.muted = muted
        // Zaten uçtayken tekrar aynı yöne basıldıysa çubuk hafifçe esnesin.
        if visible, abs(old - value) < 0.0001, value <= 0.0001 || value >= 0.9999 { bump += 1 }
        if !visible { visible = true }
        self.duration = duration
        scheduleHide()
    }

    func setDragging(_ on: Bool) {
        dragging = on
        if on { hideWork?.cancel() } else { scheduleHide() }
    }

    func drag(to v: Double) {
        let v = min(1, max(0, v))
        value = v
        muted = false
        onDrag?(kind, v)
    }

    private func scheduleHide() {
        hideWork?.cancel()
        guard !dragging else { return }
        let work = DispatchWorkItem { [weak self] in self?.visible = false }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }
}

// MARK: - Görünüm

struct SideHUDView: View {
    @ObservedObject var hud: SideHUDModel
    @ObservedObject var settings: AppSettings

    /// Dikey hâldeki boyut; yatayda (üst / alt) en ve boy yer değiştirir.
    static let barSize = CGSize(width: 58, height: 236)
    static let margin: CGFloat = 22

    @State private var stretch: CGFloat = 0
    @State private var dragStart: Double?

    private var edge: HUDEdge { settings.hudEdge }
    private var vertical: Bool { edge.isVertical }
    private var shown: Double { hud.muted ? 0 : hud.value }
    private var length: CGFloat { Self.barSize.height }
    private var thickness: CGFloat { Self.barSize.width }

    var body: some View {
        let fillAlign: Alignment = vertical ? .bottom : .leading
        let filled = max(0, length * shown)
        ZStack(alignment: fillAlign) {
            Color.clear
            // Dolu kısım
            Rectangle()
                .fill(Color.white.gradient)
                .frame(width: vertical ? nil : filled, height: vertical ? filled : nil)
                .shadow(color: .white.opacity(0.35), radius: 10)
            // Simge: boşta beyaz, dolunun üstünde koyu (iki katman, dolunun içiyle maskelenir).
            icon.foregroundStyle(.white.opacity(0.92))
            icon.foregroundStyle(.black.opacity(0.62))
                .mask(alignment: fillAlign) {
                    Rectangle().frame(width: vertical ? nil : filled, height: vertical ? filled : nil)
                }
        }
        .frame(width: vertical ? thickness : length, height: vertical ? length : thickness)
        .clipShape(Capsule(style: .continuous))
        .liquidGlass(cornerRadius: thickness / 2, tint: .black)
        .overlay(alignment: vertical ? .top : .trailing) {
            percent.offset(x: vertical ? 0 : 34, y: vertical ? -28 : 0)
        }
        .scaleEffect(x: vertical ? 1 - stretch * 0.06 : 1 + stretch * 0.05,
                     y: vertical ? 1 + stretch * 0.05 : 1 - stretch * 0.06,
                     anchor: stretchAnchor)
        .shadow(color: .black.opacity(0.28), radius: 18, y: 8)
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: shown)
        .animation(.easeInOut(duration: 0.2), value: hud.kind)
        .gesture(dragGesture)
        // Giriş: kenardan kayarak, hafif büyüyerek ve bulanıklıktan netleşerek.
        .offset(hud.visible ? .zero : hiddenOffset)
        .scaleEffect(hud.visible ? 1 : 0.86, anchor: edgeAnchor)
        .blur(radius: hud.visible ? 0 : 8)
        .opacity(hud.visible ? 1 : 0)
        .animation(hud.visible ? .spring(response: 0.46, dampingFraction: 0.78)
                               : .spring(response: 0.42, dampingFraction: 0.95), value: hud.visible)
        .onChange(of: hud.bump) { _, _ in
            withAnimation(.spring(response: 0.14, dampingFraction: 0.6)) { stretch = 1 }
            withAnimation(.spring(response: 0.38, dampingFraction: 0.55).delay(0.12)) { stretch = 0 }
        }
        .padding(edgeSet, Self.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: edgeAlignment)
        .environment(\.colorScheme, .dark)
    }

    private var edgeAlignment: Alignment {
        switch edge { case .left: .leading; case .right: .trailing; case .top: .top; case .bottom: .bottom }
    }
    private var edgeSet: Edge.Set {
        switch edge { case .left: .leading; case .right: .trailing; case .top: .top; case .bottom: .bottom }
    }
    private var edgeAnchor: UnitPoint {
        switch edge { case .left: .leading; case .right: .trailing; case .top: .top; case .bottom: .bottom }
    }
    private var stretchAnchor: UnitPoint {
        if vertical { return hud.value >= 0.5 ? .bottom : .top }
        return hud.value >= 0.5 ? .leading : .trailing
    }
    private var hiddenOffset: CGSize {
        let d = thickness + Self.margin + 40
        switch edge {
        case .left: return CGSize(width: -d, height: 0)
        case .right: return CGSize(width: d, height: 0)
        case .top: return CGSize(width: 0, height: -d)
        case .bottom: return CGSize(width: 0, height: d)
        }
    }

    private var icon: some View {
        Image(systemName: symbol, variableValue: hud.kind == .volume ? shown : nil)
            .font(.system(size: 21, weight: .semibold))
            .contentTransition(.symbolEffect(.replace))
            .frame(width: vertical ? thickness : 58, height: vertical ? 54 : thickness)
    }

    private var symbol: String {
        switch hud.kind {
        case .volume: return shown <= 0.001 ? "speaker.slash.fill" : "speaker.wave.3.fill"
        case .brightness: return shown < 0.35 ? "sun.min.fill" : "sun.max.fill"
        }
    }

    private var percent: some View {
        Text("\(Int((shown * 100).rounded()))")
            .font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.5), radius: 4)
            .contentTransition(.numericText(value: shown))
            .frame(width: vertical ? thickness : 34)
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { g in
                if dragStart == nil { dragStart = shown; hud.setDragging(true) }
                let d = vertical ? -g.translation.height : g.translation.width
                hud.drag(to: (dragStart ?? 0) + Double(d / length))
            }
            .onEnded { _ in
                dragStart = nil
                hud.setDragging(false)
            }
    }
}

// MARK: - Pencere

final class SideHUDController {
    private let panel: NSPanel
    private let hud: SideHUDModel
    private let screen: () -> NSScreen?
    private var bag = Set<AnyCancellable>()
    private let settings: AppSettings
    /// Pencere çubuktan büyük: kayma, gölge ve yüzde yazısı sığsın.
    private static func size(for edge: HUDEdge) -> CGSize {
        let b = SideHUDView.barSize
        return edge.isVertical ? CGSize(width: 200, height: b.height + 140) : CGSize(width: b.height + 180, height: 200)
    }

    init(hud: SideHUDModel, settings: AppSettings, screen: @escaping () -> NSScreen?) {
        self.hud = hud
        self.screen = screen
        self.settings = settings
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: Self.size(for: settings.hudEdge)),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.ignoresMouseEvents = true
        let host = NSHostingView(rootView: SideHUDView(hud: hud, settings: settings))
        host.sizingOptions = []
        panel.contentView = host

        hud.$visible.removeDuplicates().receive(on: DispatchQueue.main)
            .sink { [weak self] v in v ? self?.appear() : self?.disappear() }
            .store(in: &bag)
        settings.$hudEdge.dropFirst().receive(on: DispatchQueue.main)
            .sink { [weak self] e in self?.place(e) }
            .store(in: &bag)

        // Panel hiç kapatılmaz (görünmezken saydam ve tıklanamaz). Kapatılıp yeniden açılan
        // pencereler masaüstü değişiminden ya da tam ekran uygulamadan sonra bazen eski
        // masaüstünde kalıyor, gösterge hiç görünmüyordu.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.place(settings.hudEdge)
            self.panel.orderFrontRegardless()
        }
        let wnc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            let o = wnc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.reassert() }
            observers.append(o)
        }
        let o = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                                       object: nil, queue: .main) { [weak self] _ in self?.reassert() }
        observers.append(o)
    }

    private var observers: [NSObjectProtocol] = []

    /// Etkin masaüstü / ekran değişince paneli yeniden yerleştirip öne al.
    private func reassert() {
        place(settings.hudEdge)
        panel.orderFrontRegardless()
    }

    /// Seçilen kenarın tam ortasına yerleştir.
    private func place(_ edge: HUDEdge) {
        guard let f = (screen() ?? NSScreen.main)?.visibleFrame else { return }
        let sz = Self.size(for: edge)
        let o: NSPoint
        switch edge {
        case .left: o = NSPoint(x: f.minX, y: f.midY - sz.height / 2)
        case .right: o = NSPoint(x: f.maxX - sz.width, y: f.midY - sz.height / 2)
        case .top: o = NSPoint(x: f.midX - sz.width / 2, y: f.maxY - sz.height - 18) // adanın altında kalsın
        case .bottom: o = NSPoint(x: f.midX - sz.width / 2, y: f.minY)
        }
        panel.setFrame(NSRect(origin: o, size: sz), display: true)
    }

    private func appear() {
        // Her gösterimde öne al: tam ekran uygulamanın masaüstünde de en üstte görünsün.
        place(settings.hudEdge)
        panel.orderFrontRegardless()
        panel.ignoresMouseEvents = false
    }

    private func disappear() {
        panel.ignoresMouseEvents = true
    }
}
