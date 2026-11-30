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
            let b = max(0, min(bottomRadius, h - f, innerW / 2))
            p.move(to: CGPoint(x: x0, y: y0))
            p.addQuadCurve(to: CGPoint(x: left, y: y0 + f), control: CGPoint(x: left, y: y0))
            p.addLine(to: CGPoint(x: left, y: bottom - b))
            p.addArc(tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: left + b, y: bottom), radius: b)
            p.addLine(to: CGPoint(x: right - b, y: bottom))
            p.addArc(tangent1End: CGPoint(x: right, y: bottom), tangent2End: CGPoint(x: right, y: bottom - b), radius: b)
            p.addLine(to: CGPoint(x: right, y: y0 + f))
            p.addQuadCurve(to: CGPoint(x: x0 + w, y: y0), control: CGPoint(x: right, y: y0))
            p.closeSubpath()
        } else {
            let t = max(0, min(topRadius, h / 2, innerW / 2))
            let b = max(0, min(bottomRadius, h - t, innerW / 2))
            p.move(to: CGPoint(x: left, y: y0 + t))
            p.addArc(tangent1End: CGPoint(x: left, y: y0), tangent2End: CGPoint(x: left + t, y: y0), radius: t)
            p.addLine(to: CGPoint(x: right - t, y: y0))
            p.addArc(tangent1End: CGPoint(x: right, y: y0), tangent2End: CGPoint(x: right, y: y0 + t), radius: t)
            p.addLine(to: CGPoint(x: right, y: bottom - b))
            p.addArc(tangent1End: CGPoint(x: right, y: bottom), tangent2End: CGPoint(x: right - b, y: bottom), radius: b)
            p.addLine(to: CGPoint(x: left + b, y: bottom))
            p.addArc(tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: left, y: bottom - b), radius: b)
            p.closeSubpath()
        }
        return p
    }
}
