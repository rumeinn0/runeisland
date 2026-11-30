import CoreAudio
import Foundation

/// Ses çıkışının gecikmesi: oynatıcının bildirdiği konum ile sesin kulağa ulaştığı an arasındaki fark.
/// Bluetooth kulaklıklarda (AirPods vb.) bu fark 150–250 ms'yi bulur; sözler bu kadar erken kalmasın diye
/// çıkış aygıtı değiştikçe yeniden ölçülür.
final class AudioLatencyMonitor {
    /// Saniye cinsinden toplam çıkış gecikmesi.
    private(set) var seconds: Double = 0
    private(set) var isBluetooth = false
    var onChange: ((Double) -> Void)?

    init() {
        update()
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal,
                                              mElement: kAudioObjectPropertyElementMain)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, .main) { [weak self] _, _ in
            // Yeni aygıtın gecikme bilgisi bağlantıdan biraz sonra oturur.
            self?.update()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self?.update() }
        }
    }

    private func update() {
        let (s, bt) = Self.measure()
        isBluetooth = bt
        guard abs(s - seconds) > 0.002 else { return }
        seconds = s
        onChange?(s)
    }

    private static func value<T>(_ id: AudioObjectID, _ sel: AudioObjectPropertySelector,
                                 _ scope: AudioObjectPropertyScope, _ initial: T) -> T? {
        var addr = AudioObjectPropertyAddress(mSelector: sel, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        var v = initial
        var size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &v) == noErr ? v : nil
    }

    static func measure() -> (Double, Bool) {
        let global = kAudioObjectPropertyScopeGlobal, out = kAudioDevicePropertyScopeOutput
        guard let dev = value(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice,
                              global, AudioObjectID(0)), dev != 0 else { return (0, false) }
        let transport = value(dev, kAudioDevicePropertyTransportType, global, UInt32(0)) ?? 0
        let rate = value(dev, kAudioDevicePropertyNominalSampleRate, global, Float64(0)) ?? 0
        guard rate > 0 else { return (0, false) }
        var frames = Double(value(dev, kAudioDevicePropertyLatency, out, UInt32(0)) ?? 0)
        frames += Double(value(dev, kAudioDevicePropertySafetyOffset, out, UInt32(0)) ?? 0)
        frames += Double(value(dev, kAudioDevicePropertyBufferFrameSize, out, UInt32(0)) ?? 0)
        // İlk çıkış akışının gecikmesi
        var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: out,
                                              mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        if AudioObjectGetPropertyDataSize(dev, &addr, 0, nil, &size) == noErr, size >= 4 {
            var streams = [AudioStreamID](repeating: 0, count: Int(size) / 4)
            if AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &streams) == noErr, let s = streams.first {
                frames += Double(value(s, kAudioStreamPropertyLatency, global, UInt32(0)) ?? 0)
            }
        }
        var seconds = frames / rate
        let bluetooth = transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE
        // Bluetooth aygıtları kablosuz iletim gecikmesini çoğu zaman eksik bildirir: gerçekçi bir alt sınır.
        if bluetooth { seconds = max(seconds, 0.18) }
        return (min(0.5, seconds), bluetooth)
    }
}
