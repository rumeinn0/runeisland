import CoreAudio
import AudioToolbox
import Foundation

/// Sistem ses seviyesini CoreAudio üzerinden dinler ve ayarlar.
final class VolumeController: ObservableObject {
    @Published private(set) var volume: Float = 0
    @Published private(set) var isMuted = false
    var onChange: ((Float, Bool) -> Void)?

    private var deviceID = AudioObjectID(kAudioObjectUnknown)
    private var volumeListener: AudioObjectPropertyListenerBlock?
    private var muteListener: AudioObjectPropertyListenerBlock?
    private var lastInternalSet = Date.distantPast

    private static var defaultDeviceAddress: AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                   mScope: kAudioObjectPropertyScopeGlobal,
                                   mElement: kAudioObjectPropertyElementMain)
    }
    private static var volumeAddress: AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                                   mScope: kAudioDevicePropertyScopeOutput,
                                   mElement: kAudioObjectPropertyElementMain)
    }
    private static var muteAddress: AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute,
                                   mScope: kAudioDevicePropertyScopeOutput,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    init() {
        attachToDefaultDevice()
        var addr = Self.defaultDeviceAddress
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, .main) { [weak self] _, _ in
            self?.attachToDefaultDevice()
        }
    }

    private func attachToDefaultDevice() {
        detach()
        var id = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var addr = Self.defaultDeviceAddress
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id) == noErr else { return }
        deviceID = id
        readState(notify: false)

        let vl: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.readState(notify: true) }
        var va = Self.volumeAddress
        if AudioObjectAddPropertyListenerBlock(id, &va, .main, vl) == noErr { volumeListener = vl }

        let ml: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.readState(notify: true) }
        var ma = Self.muteAddress
        if AudioObjectAddPropertyListenerBlock(id, &ma, .main, ml) == noErr { muteListener = ml }
    }

    private func detach() {
        if let vl = volumeListener {
            var va = Self.volumeAddress
            AudioObjectRemovePropertyListenerBlock(deviceID, &va, .main, vl)
        }
        if let ml = muteListener {
            var ma = Self.muteAddress
            AudioObjectRemovePropertyListenerBlock(deviceID, &ma, .main, ml)
        }
        volumeListener = nil
        muteListener = nil
    }

    private func readState(notify: Bool) {
        var v = Float32(volume)
        var size = UInt32(MemoryLayout<Float32>.size)
        var va = Self.volumeAddress
        if AudioObjectHasProperty(deviceID, &va) {
            AudioObjectGetPropertyData(deviceID, &va, 0, nil, &size, &v)
        }
        var m = UInt32(0)
        size = UInt32(MemoryLayout<UInt32>.size)
        var ma = Self.muteAddress
        if AudioObjectHasProperty(deviceID, &ma) {
            AudioObjectGetPropertyData(deviceID, &ma, 0, nil, &size, &m)
        }
        let muted = m != 0
        let changed = abs(v - volume) > 0.001 || muted != isMuted
        volume = v
        isMuted = muted
        if notify, changed, Date().timeIntervalSince(lastInternalSet) > 0.35 {
            onChange?(v, muted)
        }
    }

    /// Bu çıkış aygıtının sesi yazılımla ayarlanabiliyor mu (HDMI gibi bazı aygıtlarda olmaz).
    var canSetVolume: Bool {
        var va = Self.volumeAddress
        var settable: DarwinBoolean = false
        return AudioObjectHasProperty(deviceID, &va)
            && AudioObjectIsPropertySettable(deviceID, &va, &settable) == noErr && settable.boolValue
    }

    func setVolume(_ value: Float) {
        var v = Float32(max(0, min(1, value)))
        // Kaydırıcı/hareket nadiren tam 0 verir; ve bazı çıkışlar (dahili hoparlör, AirPods)
        // VirtualMainVolume 0'da bile hafifçe ses verir. macOS gibi: dipte sıfırla ve sustur.
        if v < 0.01 { v = 0 }
        if v > 0.995 { v = 1 }
        lastInternalSet = Date()
        var va = Self.volumeAddress
        AudioObjectSetPropertyData(deviceID, &va, 0, nil, UInt32(MemoryLayout<Float32>.size), &v)
        if v == 0 {
            if !isMuted { setMuted(true) }
        } else if isMuted {
            setMuted(false)
        }
        volume = v
    }

    func setMuted(_ muted: Bool) {
        var m = UInt32(muted ? 1 : 0)
        lastInternalSet = Date()
        var ma = Self.muteAddress
        AudioObjectSetPropertyData(deviceID, &ma, 0, nil, UInt32(MemoryLayout<UInt32>.size), &m)
        isMuted = muted
    }
}
