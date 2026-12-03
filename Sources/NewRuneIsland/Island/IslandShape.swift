import SwiftUI

/// Hem "Dynamic Island" (yuvarlak hap) hem "Çentik" (üstten sarkan, iç bükey kulaklı) şekli.
/// - flare > 0 ise çentik modu: üst köşeler dışa doğru iç bükey kıvrılır.
/// - flare == 0 ise ada modu: tüm köşeler dış bükey yuvarlaktır.
struct IslandShape: Shape {
    var flare: CGFloat
    var topRadius: CGFloat
    var bottomRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(flare, AnimatablePair(topRadius, bottomRadius)) }
        set {
            flare = newValue.first
            topRadius = newValue.second.first
            bottomRadius = newValue.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        let x0 = rect.minX, y0 = rect.minY
        let f = max(0, min(flare, w / 4, h / 2))
        let left = x0 + f, right = x0 + w - f
        let innerW = right - left
        let bottom = y0 + h

        if f > 0.01 {
            // Çentik modu: üstte çentiğe yapışan içbükey "kulaklar" (flare), altta yumuşak köşeler.
            let b = max(0, min(bottomRadius, h - f, innerW / 2))
            let eb = Self.extent(b, along: [h - f, innerW / 2], spare: max(0, h - f - b))
            p.move(to: CGPoint(x: x0, y: y0))
            Self.corner(&p, at: CGPoint(x: left, y: y0), from: CGVector(dx: 1, dy: 0), to: CGVector(dx: 0, dy: 1), e: f, r: f)
            p.addLine(to: CGPoint(x: left, y: bottom - eb))
            Self.corner(&p, at: CGPoint(x: left, y: bottom), from: CGVector(dx: 0, dy: 1), to: CGVector(dx: 1, dy: 0), e: eb, r: b)
            p.addLine(to: CGPoint(x: right - eb, y: bottom))
            Self.corner(&p, at: CGPoint(x: right, y: bottom), from: CGVector(dx: 1, dy: 0), to: CGVector(dx: 0, dy: -1), e: eb, r: b)
            p.addLine(to: CGPoint(x: right, y: y0 + f))
            Self.corner(&p, at: CGPoint(x: right, y: y0), from: CGVector(dx: 0, dy: -1), to: CGVector(dx: 1, dy: 0), e: f, r: f)
            p.closeSubpath()
        } else {
            let t = max(0, min(topRadius, h / 2, innerW / 2))
            let b = max(0, min(bottomRadius, h - t, innerW / 2))
            let vSpare = max(0, h - t - b)
            let et = Self.extent(t, along: [h, innerW / 2], spare: vSpare / 2, hSpare: max(0, innerW - 2 * t) / 2)
            let eb = Self.extent(b, along: [h, innerW / 2], spare: vSpare / 2, hSpare: max(0, innerW - 2 * b) / 2)
            p.move(to: CGPoint(x: left + et, y: y0))
            p.addLine(to: CGPoint(x: right - et, y: y0))
            Self.corner(&p, at: CGPoint(x: right, y: y0), from: CGVector(dx: 1, dy: 0), to: CGVector(dx: 0, dy: 1), e: et, r: t)
            p.addLine(to: CGPoint(x: right, y: bottom - eb))
            Self.corner(&p, at: CGPoint(x: right, y: bottom), from: CGVector(dx: 0, dy: 1), to: CGVector(dx: -1, dy: 0), e: eb, r: b)
            p.addLine(to: CGPoint(x: left + eb, y: bottom))
            Self.corner(&p, at: CGPoint(x: left, y: bottom), from: CGVector(dx: -1, dy: 0), to: CGVector(dx: 0, dy: -1), e: eb, r: b)
            p.addLine(to: CGPoint(x: left, y: y0 + et))
            Self.corner(&p, at: CGPoint(x: left, y: y0), from: CGVector(dx: 0, dy: -1), to: CGVector(dx: 1, dy: 0), e: et, r: t)
            p.closeSubpath()
        }
        return p
    }

    // MARK: - Sürekli (iOS tarzı) köşeler

    /// Köşenin kenar boyunca uzandığı mesafe: dairesel yarıçaptan (r) en çok 1,5 katı. Yer yoksa r'ye iner (daire / kapsül).
    private static func extent(_ r: CGFloat, along limits: [CGFloat], spare: CGFloat, hSpare: CGFloat = .infinity) -> CGFloat {
        guard r > 0.01 else { return 0 }
        return min(1.5 * r, r + spare, r + hSpare, limits.min() ?? .infinity)
    }

    /// Köşeye `(x,y)` noktasında gelen kenar `from` yönünde ilerler, giden kenar `to` yönündedir.
    /// Eğri süper elipstir: uçlarda eğrilik yavaşça artar (daire gibi aniden değil), böylece kenarlar "sert" görünmez.
    /// `e == r` ise tam daire olur.
    private static func corner(_ p: inout Path, at c: CGPoint, from d1: CGVector, to d2: CGVector, e: CGFloat, r: CGFloat) {
        guard e > 0.01, r > 0.01 else { p.addLine(to: c); return }
        let e = max(e, r)
        // Süper elips üssü: e / r oranından, köşenin çapraz kesişimi dairenin ki ile aynı kalacak şekilde.
        let ratio = 0.2928932 * r / e
        let n = e - r < 0.001 ? 2 : -0.6931472 / log(1 - ratio)
        let k = 2 / n
        let o = CGPoint(x: c.x - e * d1.dx + e * d2.dx, y: c.y - e * d1.dy + e * d2.dy)
        let steps = 20
        for i in 0...steps {
            let t = Double(i) / Double(steps) * .pi / 2
            let a = CGFloat(pow(cos(t), Double(k))), b = CGFloat(pow(sin(t), Double(k)))
            let pt = CGPoint(x: o.x + e * (-d2.dx * a + d1.dx * b), y: o.y + e * (-d2.dy * a + d1.dy * b))
            p.addLine(to: pt)
        }
    }
}
