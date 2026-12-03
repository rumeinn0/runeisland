import AppKit
import CoreImage
import QuartzCore

/// Tıklamaları geçiren, yalnızca renk örtüsü olarak kullanılan katman.
private final class PassthroughView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// İçeriğini bir dikdörtgenden tam boyuta (ve geri) Core Animation ile dönüştüren görünüm.
/// Animasyon ekran kartında çalışır; uygulama meşgul olsa bile kare atlamaz.
final class MorphHost: NSView {
    /// Ada siyahı ⇄ içerik geçişi için üstte duran siyah örtü.
    private let shade = PassthroughView()
    /// true: küçülürken rengi siyaha döner (adaya dönüşüyormuş gibi).
    var shadesToBlack = true
    /// true: kaynak kart farklı görünümde (ör. cam kart); sahne büyürken belirir, küçülürken yol boyunca
    /// yumuşakça erir — kart boyutuna varınca bir anda saydamlaşmaz.
    var dissolves = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        // Açılış / kapanışta bulanıklık için Core Image süzgeci (yalnızca animasyon sürerken takılı).
        layerUsesCoreImageFilters = true
        layer?.masksToBounds = true
        layer?.cornerCurve = .continuous
        shade.wantsLayer = true
        shade.layer?.backgroundColor = NSColor.black.cgColor
        shade.layer?.opacity = 0
        shade.autoresizingMask = [.width, .height]
        shade.frame = bounds
    }

    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Örtü her zaman en üstte kalsın.
    override func didAddSubview(_ subview: NSView) {
        super.didAddSubview(subview)
        if subview !== shade {
            shade.removeFromSuperview()
            shade.frame = bounds
            addSubview(shade)
        }
    }

    /// Görünümün tamamını `rect` (alt-sol orijinli yerel koordinat) içine sığdıran dönüşüm.
    /// Katmanın gerçek bağlantı noktasına (anchorPoint) göre hesaplanır.
    func transform(mapping rect: CGRect) -> CATransform3D {
        guard let l = layer, bounds.width > 0, bounds.height > 0 else { return CATransform3DIdentity }
        let sx = rect.width / bounds.width
        let sy = rect.height / bounds.height
        let a = CGPoint(x: l.anchorPoint.x * bounds.width, y: l.anchorPoint.y * bounds.height)
        var t = CATransform3DMakeTranslation(rect.minX + sx * a.x - a.x, rect.minY + sy * a.y - a.y, 0)
        t = CATransform3DScale(t, sx, sy, 1)
        return t
    }

    private func cornerScale(for rect: CGRect) -> CGFloat {
        max(0.05, min(rect.width / max(bounds.width, 1), rect.height / max(bounds.height, 1)))
    }

    // Apple'ın yumuşak eğrileri
    private let softEase = CAMediaTimingFunction(controlPoints: 0.25, 0.1, 0.25, 1.0)
    private let settle = CAMediaTimingFunction(controlPoints: 0.2, 0.0, 0.0, 1.0)

    private func spring(_ key: String, _ from: Any, _ to: Any) -> CASpringAnimation {
        let a = CASpringAnimation(keyPath: key)
        a.fromValue = from
        a.toValue = to
        a.mass = 1
        a.stiffness = 150      // akıcı, acelesiz
        a.damping = 21         // çok hafif bir esneyerek yerine oturur (Apple'ın ada yayları gibi)
        a.duration = a.settlingDuration
        return a
    }

    // MARK: Bulanıklık

    private var blurWork: DispatchWorkItem?

    /// Bulanıklık süzgecini takar ve yarıçapını animasyonla değiştirir; bitince süzgeci söker (performans).
    private func animateBlur(from: CGFloat, to: CGFloat, duration: CFTimeInterval, delay: CFTimeInterval = 0,
                             timing: CAMediaTimingFunction, keep: Bool = false) {
        guard let l = layer, let f = CIFilter(name: "CIGaussianBlur") else { return }
        blurWork?.cancel()
        f.name = "blur"
        f.setValue(to, forKey: kCIInputRadiusKey)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        l.filters = [f]
        l.setValue(to, forKeyPath: "filters.blur.inputRadius")
        CATransaction.commit()
        let a = CABasicAnimation(keyPath: "filters.blur.inputRadius")
        a.fromValue = from
        a.toValue = to
        a.duration = duration
        a.beginTime = CACurrentMediaTime() + delay
        a.fillMode = .backwards
        a.timingFunction = timing
        l.add(a, forKey: "morph.blur")
        guard !keep else { return }
        let w = DispatchWorkItem { [weak self] in
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self?.layer?.filters = nil
            CATransaction.commit()
        }
        blurWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + delay + duration + 0.05, execute: w)
    }

    /// `rect`'ten tam boyuta yumuşak açılış. `corner`: başlangıçta görünen köşe yarıçapı (pt).
    func morphIn(from rect: CGRect, corner: CGFloat) {
        guard let l = layer else { return }
        let from = transform(mapping: rect)
        let startCorner = corner / cornerScale(for: rect)

        l.removeAllAnimations()
        shade.layer?.removeAllAnimations()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        l.transform = CATransform3DIdentity
        l.cornerRadius = 0
        l.opacity = 1
        shade.layer?.opacity = 0
        CATransaction.commit()

        l.add(spring("transform", NSValue(caTransform3D: from), NSValue(caTransform3D: CATransform3DIdentity)), forKey: "morph.t")
        l.add(spring("cornerRadius", startCorner, 0), forKey: "morph.c")
        // Adadan doğarken içerik bulanıktan netleşir: sahne "odaklanıyormuş" gibi belirir.
        // Cam karttan doğarken (kilit ekranı) bulanıklık yerine saydamlıkla belirir: tam ekran canlı
        // bulanıklık süzgeci her karede pahalı, açılışı kastırıyordu.
        if !dissolves { animateBlur(from: 42, to: 0, duration: 0.55, timing: settle) }

        if shadesToBlack {
            // Siyah adadan doğar, büyüdükçe albüm rengine boyanır.
            let s = CABasicAnimation(keyPath: "opacity")
            s.fromValue = 1
            s.toValue = 0
            s.duration = 0.5
            s.timingFunction = softEase
            shade.layer?.add(s, forKey: "morph.shade")
        }
        // shadesToBlack == false: kart zaten aynı zemine sahip; sahne solmadan, kartın kendisi olarak büyür.
        if dissolves {
            let f = CABasicAnimation(keyPath: "opacity")
            f.fromValue = 0
            f.toValue = 1
            f.duration = 0.34
            f.timingFunction = softEase
            l.add(f, forKey: "morph.in.o")
        }
    }

    /// Şu anki görünümden `rect`'e yumuşak kapanış.
    /// `arrived`: kart hedef şekle vardığında (son sönmeden hemen önce) çağrılır — ada burada belirir.
    func morphOut(to rect: CGRect, corner: CGFloat, arrived: (() -> Void)? = nil, completion: @escaping () -> Void) {
        guard let l = layer else { completion(); return }
        let to = transform(mapping: rect)
        let endCorner = corner / cornerScale(for: rect)
        // Yarıda kapatılırsa o anki halden başla: sıçrama olmaz.
        let p = l.presentation()
        let fromT = p?.transform ?? l.transform
        let fromC = p?.cornerRadius ?? l.cornerRadius
        let fromO = p?.opacity ?? l.opacity
        let fromS = shade.layer?.presentation()?.opacity ?? 0
        l.removeAllAnimations()
        shade.layer?.removeAllAnimations()

        let move: CFTimeInterval = 0.62
        // Erirken: küçülmenin ilk üçte birinden sonra başlayıp karta varırken biter.
        let fadeStart: CFTimeInterval = dissolves ? move * 0.28 : move - 0.05
        let fadeDur: CFTimeInterval = dissolves ? move * 0.72 + 0.04 : 0.22
        let now = CACurrentMediaTime()

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { [weak self] in
            self?.layer?.filters = nil
            completion()
        }
        l.transform = to
        l.cornerRadius = endCorner
        l.opacity = 0
        shade.layer?.opacity = shadesToBlack ? 1 : 0

        let t = CABasicAnimation(keyPath: "transform")
        t.fromValue = NSValue(caTransform3D: fromT)
        t.toValue = NSValue(caTransform3D: to)
        t.duration = move
        t.timingFunction = settle
        let c = CABasicAnimation(keyPath: "cornerRadius")
        c.fromValue = fromC
        c.toValue = endCorner
        c.duration = move
        c.timingFunction = settle
        l.add(t, forKey: "morph.t")
        l.add(c, forKey: "morph.c")
        // Kapanırken içerik bulanıklaşarak adaya çekilir.
        if !dissolves { animateBlur(from: 0, to: 34, duration: move * 0.8, timing: softEase, keep: true) }

        if shadesToBlack {
            // Küçülürken rengi yavaşça adanın siyahına döner.
            let s = CABasicAnimation(keyPath: "opacity")
            s.fromValue = fromS
            s.toValue = 1
            s.beginTime = now + 0.08
            s.duration = move - 0.12
            s.fillMode = .backwards
            s.timingFunction = softEase
            shade.layer?.add(s, forKey: "morph.shade")
        }

        // En sonda, ada altında belirdikten sonra kart sessizce söner.
        let o = CABasicAnimation(keyPath: "opacity")
        o.fromValue = fromO
        o.toValue = 0
        // Karta / adaya vardıktan sonra, aynı görünümdeki kartın üstünde sessizce söner.
        o.beginTime = now + fadeStart
        o.duration = fadeDur
        o.fillMode = .backwards
        o.timingFunction = dissolves ? CAMediaTimingFunction(name: .easeInEaseOut) : softEase
        l.add(o, forKey: "morph.o")
        CATransaction.commit()

        if let arrived {
            DispatchQueue.main.asyncAfter(deadline: .now() + fadeStart - 0.02) { arrived() }
        }
    }

    /// Test: animasyonun o anki görünür dikdörtgeni (alt-sol orijinli), köşe, saydamlık ve siyah örtü.
    var sample: String {
        guard let l = layer?.presentation() ?? layer else { return "-" }
        let a = CGPoint(x: l.anchorPoint.x * bounds.width, y: l.anchorPoint.y * bounds.height)
        let t = l.transform
        func map(_ p: CGPoint) -> CGPoint {
            let q = CGPoint(x: p.x - a.x, y: p.y - a.y)
            return CGPoint(x: a.x + t.m11 * q.x + t.m21 * q.y + t.m41, y: a.y + t.m12 * q.x + t.m22 * q.y + t.m42)
        }
        let o = map(.zero), e = map(CGPoint(x: bounds.width, y: bounds.height))
        let sh = shade.layer?.presentation()?.opacity ?? shade.layer?.opacity ?? 0
        return String(format: "rect=(x %.0f, y %.0f, w %.0f, h %.0f) corner=%.0f opacity=%.2f black=%.2f",
                      o.x, o.y, e.x - o.x, e.y - o.y, l.cornerRadius, l.opacity, sh)
    }
}
