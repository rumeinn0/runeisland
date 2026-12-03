import AppKit
import SwiftUI
import Combine

final class IslandPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Etkin olmayan pencerede ilk tıklamanın da işlenmesi için.
final class IslandHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Ekranın üst ortasına yapışık, şeffaf, tüm masaüstlerinde görünen panel.
final class IslandWindowController {
    private let model: IslandViewModel
    private let panel: IslandPanel
    private var trackingTimer: Timer?
    private var scrollMonitor: Any?
    private var bag = Set<AnyCancellable>()
    private(set) var currentScreen: NSScreen?
    private static let canvas = CGSize(width: 900, height: 400)

    init(model: IslandViewModel) {
        self.model = model
        panel = IslandPanel(contentRect: NSRect(origin: .zero, size: Self.canvas),
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.ignoresMouseEvents = true
        panel.animationBehavior = .none

        let host = IslandHostingView(rootView: IslandRootView(model: model, settings: model.settings))
        host.sizingOptions = []
        panel.contentView = host

        model.system.screenProvider = { [weak self] in self?.currentScreen }

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            self?.reposition()
        }
        // Masaüstü değişince / tam ekran uygulamaya geçince ada (ve içindeki göstergeler) yeni masaüstünde de en üstte kalsın.
        let wnc = NSWorkspace.shared.notificationCenter
        wnc.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.panel.isVisible || self.trackingTimer != nil else { return }
            self.panel.orderFrontRegardless()
        }
        model.settings.$display
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.reposition() }
            .store(in: &bag)
    }

    /// Kilit ekranı yöneticisi adayı kilit ekranı katmanına almak için kullanır.
    var window: NSWindow { panel }

    func show() {
        reposition()
        panel.orderFrontRegardless()
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in self?.trackMouse() }
        RunLoop.main.add(timer, forMode: .common)
        trackingTimer = timer

        // İki parmakla kaydırma: ada üzerindeyken ses / parlaklık.
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, event.window === self.panel, self.model.isHovering,
                  !self.model.isHiddenForFullscreen, self.model.settings.trackpadGestures else { return event }
            // Pano ve bildirim sekmelerinde kaydırma listeye gider (ses / parlaklık değişmez).
            if self.model.isExpanded, self.model.tab == .clipboard || self.model.tab == .notifications { return event }
            // Parmak kalktıktan sonraki "kayma" (momentum) olaylarını yut.
            if event.momentumPhase != [] { return nil }
            let inverted = event.isDirectionInvertedFromDevice
            let dy = event.scrollingDeltaY * (inverted ? -1 : 1)
            let dx = event.scrollingDeltaX * (inverted ? 1 : -1)
            let s = self.model.hitSize
            let left = self.panel.frame.midX - s.width / 2
            let rel = s.width > 0 ? (NSEvent.mouseLocation.x - left) / s.width : 0.5
            return self.model.handleScroll(dx: dx, dy: dy, precise: event.hasPreciseScrollingDeltas,
                                           relativeX: rel) ? nil : event
        }
    }

    private func reposition() {
        let screen = ScreenGeometry.preferredScreen(model.settings.display)
        currentScreen = screen
        model.geometry = ScreenGeometry.detect(screen)
        guard let f = screen?.frame else { return }
        let size = Self.canvas
        panel.setFrame(NSRect(x: f.midX - size.width / 2, y: f.maxY - size.height,
                              width: size.width, height: size.height), display: true)
        model.system.evaluate()
    }

    /// Fare adanın üzerindeyken paneli tıklanabilir yapar, değilse tıklamaları alttaki uygulamalara geçirir.
    private func trackMouse() {
        // Tam ekranda ada gizliyken hiçbir etkileşim olmasın.
        if model.isHiddenForFullscreen {
            if !panel.ignoresMouseEvents { panel.ignoresMouseEvents = true }
            model.setHovering(false)
            return
        }
        let mouse = NSEvent.mouseLocation
        let s = model.hitSize
        let top = model.topOffset
        let f = panel.frame
        let rect = NSRect(x: f.midX - s.width / 2, y: f.maxY - top - s.height,
                          width: s.width, height: s.height + top).insetBy(dx: -4, dy: -4)
        let inside = rect.contains(mouse)
        if panel.ignoresMouseEvents == inside { panel.ignoresMouseEvents = !inside }
        model.setHovering(inside)
    }
}
