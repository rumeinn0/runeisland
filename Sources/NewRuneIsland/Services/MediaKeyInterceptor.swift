import AppKit
import CoreGraphics

/// Ses ve parlaklık tuşlarını sistemden önce yakalar: değeri kendimiz değiştirir, olayı yutarız.
/// Böylece macOS'un ekranın altındaki kendi göstergesi çıkmaz; yalnızca RuneIsland'ın yan çubuğu görünür.
/// Erişilebilirlik izni gerekir (bildirimler için zaten istenen izin).
final class MediaKeyInterceptor {
    enum Key { case volumeUp, volumeDown, mute, brightnessUp, brightnessDown }

    /// Tuşu işle; true dönerse olay yutulur (macOS göstergesi çıkmaz).
    /// fine: ⌥⇧ ile basıldıysa (çeyrek adım).
    var handler: ((Key, _ fine: Bool) -> Bool)?
    var enabled = true { didSet { update() } }

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var retryTimer: Timer?

    // NX_KEYTYPE_* değerleri (IOKit/hidsystem/ev_keymap.h)
    private static let soundUp = 0, soundDown = 1, brightnessUp = 2, brightnessDown = 3, mute = 7

    init() {
        update()
        // İzin sonradan verilirse kendiliğinden devreye girsin.
        retryTimer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in
            guard let self, self.enabled, self.tap == nil else { return }
            self.install()
        }
    }

    private func update() {
        if enabled { install() } else { uninstall() }
    }

    private func install() {
        guard tap == nil, AXIsProcessTrusted() else { return }
        let mask = CGEventMask(1 << 14) // NSEvent.EventType.systemDefined
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let me = Unmanaged<MediaKeyInterceptor>.fromOpaque(refcon).takeUnretainedValue()
            return me.handle(type: type, event: event)
        }
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                        eventsOfInterest: mask, callback: callback,
                                        userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return }
        let src = CFMachPortCreateRunLoopSource(nil, t, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
        tap = t
        source = src
    }

    private func uninstall() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        guard enabled, type.rawValue == 14, let ns = NSEvent(cgEvent: event), ns.subtype.rawValue == 8 else {
            return Unmanaged.passUnretained(event)
        }
        let data = ns.data1
        let code = (data & 0xFFFF0000) >> 16
        let state = (data & 0xFF00) >> 8          // 0xA: basıldı, 0xB: bırakıldı
        let key: Key
        switch code {
        case Self.soundUp: key = .volumeUp
        case Self.soundDown: key = .volumeDown
        case Self.mute: key = .mute
        case Self.brightnessUp: key = .brightnessUp
        case Self.brightnessDown: key = .brightnessDown
        default: return Unmanaged.passUnretained(event)
        }
        let fine = ns.modifierFlags.contains(.option) && ns.modifierFlags.contains(.shift)
        if state == 0xA {
            swallowedLast = handler?(key, fine) == true
            return swallowedLast ? nil : Unmanaged.passUnretained(event)
        }
        // Bırakma olayı: basmayı yuttuysak bunu da yut (macOS yarım olay görmesin).
        return swallowedLast ? nil : Unmanaged.passUnretained(event)
    }

    private var swallowedLast = false
}
