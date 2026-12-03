import AppKit
import IOKit

enum HapticStrength: String, CaseIterable, Identifiable {
    case light, medium, strong
    var id: String { rawValue }
    var title: String {
        switch self {
        case .light: return L10n.t(.hapticLight)
        case .medium: return L10n.t(.hapticMedium)
        case .strong: return L10n.t(.hapticStrong)
        }
    }
    /// MultitouchSupport titreşim desen numaraları
    var actuationID: Int32 {
        switch self {
        case .light: return 3
        case .medium: return 4
        case .strong: return 6
        }
    }
}

/// Trackpad'in Taptic motorunu doğrudan sürer.
/// `NSHapticFeedbackManager` yalnızca öndeki uygulama için titreşim verir; ada ise hiç öne
/// gelmeyen bir panel olduğundan sistemin MultitouchSupport çerçevesini kullanıyoruz.
final class Haptics {
    static let shared = Haptics()

    private typealias CreateFn = @convention(c) (UInt64) -> Unmanaged<AnyObject>?
    private typealias OpenFn = @convention(c) (AnyObject) -> Int32
    private typealias ActuateFn = @convention(c) (AnyObject, Int32, UInt32, Float, Float) -> Int32

    private var create: CreateFn?
    private var open: OpenFn?
    private var actuate: ActuateFn?
    private var actuators: [AnyObject] = []
    private var lastFire = Date.distantPast

    private init() {
        guard let h = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW) else { return }
        if let s = dlsym(h, "MTActuatorCreateFromDeviceID") { create = unsafeBitCast(s, to: CreateFn.self) }
        if let s = dlsym(h, "MTActuatorOpen") { open = unsafeBitCast(s, to: OpenFn.self) }
        if let s = dlsym(h, "MTActuatorActuate") { actuate = unsafeBitCast(s, to: ActuateFn.self) }
        connect()
    }

    var isAvailable: Bool { !actuators.isEmpty }

    /// Bağlı tüm Force Touch trackpad'leri (dahili + Magic Trackpad) bulur.
    private func connect() {
        guard let create, let open else { return }
        actuators.removeAll()
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleMultitouchDevice"), &iterator) == KERN_SUCCESS else { return }
        defer { IOObjectRelease(iterator) }
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            let supported = IORegistryEntryCreateCFProperty(service, "ActuationSupported" as CFString, nil, 0)?
                .takeRetainedValue() as? Bool ?? false
            guard supported,
                  let id = IORegistryEntryCreateCFProperty(service, "Multitouch ID" as CFString, nil, 0)?
                    .takeRetainedValue() as? NSNumber,
                  let actuator = create(id.uint64Value)?.takeRetainedValue(),
                  open(actuator) == 0 else { continue }
            actuators.append(actuator)
        }
    }

    func play(_ strength: HapticStrength) {
        // Çok sık art arda titreşimi engelle.
        guard Date().timeIntervalSince(lastFire) > 0.04 else { return }
        lastFire = Date()
        if actuators.isEmpty { connect() }
        guard let actuate, !actuators.isEmpty else {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            return
        }
        var ok = false
        for a in actuators where actuate(a, strength.actuationID, 0, 0, 0) == 0 { ok = true }
        // Trackpad yeniden bağlandıysa (ör. uyku sonrası) bağlantıyı yenile.
        if !ok {
            connect()
            for a in actuators { _ = actuate(a, strength.actuationID, 0, 0, 0) }
        }
    }
}
