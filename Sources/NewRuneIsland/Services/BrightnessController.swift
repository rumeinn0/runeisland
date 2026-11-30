import CoreGraphics
import Foundation

/// Dahili ekranın parlaklığını DisplayServices (sistem çerçevesi) üzerinden okur/ayarlar.
final class BrightnessController: ObservableObject {
    @Published private(set) var brightness: Float = 0
    @Published private(set) var isAvailable = false
    var onChange: ((Float) -> Void)?

    private typealias GetFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetFn = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private var getFn: GetFn?
    private var setFn: SetFn?
    private var display: CGDirectDisplayID = CGMainDisplayID()
    private var timer: Timer?
    private var lastInternalSet = Date.distantPast
    private var lastHUD = Date.distantPast

    init() {
        if let h = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW) {
            if let g = dlsym(h, "DisplayServicesGetBrightness") { getFn = unsafeBitCast(g, to: GetFn.self) }
            if let s = dlsym(h, "DisplayServicesSetBrightness") { setFn = unsafeBitCast(s, to: SetFn.self) }
        }
        display = Self.builtinDisplay() ?? CGMainDisplayID()
        if let v = read() {
            brightness = v
            isAvailable = true
        }
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.poll() }
    }

    private static func builtinDisplay() -> CGDirectDisplayID? {
        var count: UInt32 = 0
        CGGetOnlineDisplayList(0, nil, &count)
        guard count > 0 else { return nil }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetOnlineDisplayList(count, &ids, &count)
        return ids.first { CGDisplayIsBuiltin($0) != 0 }
    }

    private func read() -> Float? {
        guard let getFn else { return nil }
        var v: Float = 0
        return getFn(display, &v) == 0 ? v : nil
    }

    private func poll() {
        guard let v = read() else { return }
        let delta = abs(v - brightness)
        guard delta > 0.002 else { return }
        brightness = v
        guard Date().timeIntervalSince(lastInternalSet) > 0.4 else { return }
        // Otomatik parlaklık çok yavaş değişir; klavye tuşları hızlı adımlar atar.
        // Böylece HUD sadece kullanıcı parlaklığı değiştirdiğinde açılır.
        if delta > 0.012 || Date().timeIntervalSince(lastHUD) < 1.0 {
            lastHUD = Date()
            onChange?(v)
        }
    }

    func setBrightness(_ value: Float) {
        let v = max(0, min(1, value))
        lastInternalSet = Date()
        _ = setFn?(display, v)
        brightness = v
    }
}
