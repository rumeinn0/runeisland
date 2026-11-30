// Uygulama simgesini çizer: swift Scripts/make_icon.swift <çıktı.iconset>
import AppKit

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

func draw(size: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = size / 1024
    let body = NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    let squircle = NSBezierPath(roundedRect: body, xRadius: 185 * s, yRadius: 185 * s)

    // Arka plan: mor → pembe → turuncu
    NSGradient(colors: [
        NSColor(red: 0.36, green: 0.22, blue: 0.85, alpha: 1),
        NSColor(red: 0.86, green: 0.30, blue: 0.62, alpha: 1),
        NSColor(red: 1.00, green: 0.62, blue: 0.40, alpha: 1)
    ])!.draw(in: squircle, angle: -60)

    // Ada (hap)
    let pill = NSRect(x: 190 * s, y: 560 * s, width: 644 * s, height: 170 * s)
    let pillPath = NSBezierPath(roundedRect: pill, xRadius: 85 * s, yRadius: 85 * s)
    NSGraphicsContext.current?.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    shadow.shadowBlurRadius = 30 * s
    shadow.shadowOffset = NSSize(width: 0, height: -12 * s)
    shadow.set()
    NSColor.black.setFill()
    pillPath.fill()
    NSGraphicsContext.current?.restoreGraphicsState()

    // Albüm kapağı
    let art = NSRect(x: 245 * s, y: 597 * s, width: 96 * s, height: 96 * s)
    NSGradient(colors: [NSColor.systemOrange, NSColor.systemPink])!
        .draw(in: NSBezierPath(roundedRect: art, xRadius: 24 * s, yRadius: 24 * s), angle: -90)

    // Ekolayzer çubukları
    let heights: [CGFloat] = [50, 92, 66, 104]
    for (i, h) in heights.enumerated() {
        let x = (640 + CGFloat(i) * 36) * s
        let r = NSRect(x: x, y: (645 - h / 2) * s, width: 20 * s, height: h * s)
        NSColor(red: 1.0, green: 0.45, blue: 0.62, alpha: 1).setFill()
        NSBezierPath(roundedRect: r, xRadius: 10 * s, yRadius: 10 * s).fill()
    }

    // Alt kısımda yumuşak "genişlemiş ada" silueti
    let card = NSRect(x: 190 * s, y: 230 * s, width: 644 * s, height: 270 * s)
    NSColor.black.withAlphaComponent(0.28).setFill()
    NSBezierPath(roundedRect: card, xRadius: 90 * s, yRadius: 90 * s).fill()
    NSColor.white.withAlphaComponent(0.85).setFill()
    NSBezierPath(roundedRect: NSRect(x: 270 * s, y: 380 * s, width: 300 * s, height: 30 * s), xRadius: 15 * s, yRadius: 15 * s).fill()
    NSColor.white.withAlphaComponent(0.45).setFill()
    NSBezierPath(roundedRect: NSRect(x: 270 * s, y: 320 * s, width: 200 * s, height: 26 * s), xRadius: 13 * s, yRadius: 13 * s).fill()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = CGFloat(base * scale)
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        let data = draw(size: px).representation(using: .png, properties: [:])!
        try! data.write(to: URL(fileURLWithPath: "\(out)/\(name)"))
    }
}
print("Simge oluşturuldu: \(out)")
