import Accelerate
import AudioToolbox
import CoreAudio
import Foundation

/// Çalan sesin frekans bantları (bas → tiz), ekolayzer çubukları için.
///
/// macOS 14.2+ "işlem dinleme" (process tap) ile sistemin çıkış sesini okur: ses kaydedilmez, saklanmaz,
/// yalnızca anlık olarak FFT'den geçirilip bant seviyelerine çevrilir. İlk kullanımda macOS
/// "Sistem sesini kaydetme" izni ister; izin yoksa sessizlik gelir ve çubuklar eski animasyona döner.
final class AudioSpectrum {
    static let shared = AudioSpectrum()
    static let bandCount = 16

    /// Çıkış gecikmesi (sn): çubuklar duyulan sesle aynı anda oynasın diye bantlar bu kadar geriden okunur.
    var delayProvider: () -> Double = { 0.04 }

    private let lock = NSLock()
    private var history: [(t: CFAbsoluteTime, v: [Float])] = []
    private var lastSound: CFAbsoluteTime = 0

    private var users = 0
    private var running = false
    private var stopWork: DispatchWorkItem?
    private let queue = DispatchQueue(label: "island.spectrum", qos: .userInteractive)

    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private var sampleRate: Double = 48_000
    private var channels = 2
    private var outputListener: AudioObjectPropertyListenerBlock?

    // FFT (yalnızca ses kuyruğunda kullanılır)
    private let n = 2048
    private let log2n = vDSP_Length(11)
    private let hop = 1024
    private let fft: FFTSetup?
    private var window: [Float]
    private var ring: [Float]
    private var ringFill = 0
    private var real: [Float]
    private var imag: [Float]
    private var mags: [Float]
    private var peaks = [Float](repeating: 1e-3, count: AudioSpectrum.bandCount)
    private var smooth = [Float](repeating: 0, count: AudioSpectrum.bandCount)

    private init() {
        fft = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))
        window = [Float](repeating: 0, count: n)
        vDSP_hann_window(&window, vDSP_Length(n), Int32(vDSP_HANN_NORM))
        ring = [Float](repeating: 0, count: n)
        real = [Float](repeating: 0, count: n / 2)
        imag = [Float](repeating: 0, count: n / 2)
        mags = [Float](repeating: 0, count: n / 2)
    }

    // MARK: - Kullanım sayacı (yalnızca ekolayzer görünürken çalışır)

    func retain() {
        dispatchPrecondition(condition: .onQueue(.main))
        users += 1
        stopWork?.cancel()
        stopWork = nil
        if !running { start() }
    }

    func release() {
        dispatchPrecondition(condition: .onQueue(.main))
        users = max(0, users - 1)
        guard users == 0, running else { return }
        // Kısa gizlenip yeniden görünmelerde (ada geçişleri) dinlemeyi kapatıp açmayalım.
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.users == 0 else { return }
            self.stop()
        }
        stopWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
    }

    /// Şu an duyulan bant seviyeleri (0…1, bas → tiz). Ses gelmiyorsa nil.
    func levels(at now: CFAbsoluteTime = CFAbsoluteTimeGetCurrent()) -> [Float]? {
        lock.lock(); defer { lock.unlock() }
        guard running, now - lastSound < 0.8, !history.isEmpty else { return nil }
        let target = now - delayProvider()
        for h in history.reversed() where h.t <= target { return h.v }
        return history.first?.v
    }

    // MARK: - Dinleme

    private func start() {
        guard #available(macOS 14.2, *) else { return }
        running = startTap()
        if running, outputListener == nil {
            // Çıkış aygıtı değişince (AirPods takıldı vb.) dinlemeyi yenile.
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                guard let self, self.running else { return }
                self.stop()
                self.start()
            }
            var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                  mScope: kAudioObjectPropertyScopeGlobal,
                                                  mElement: kAudioObjectPropertyElementMain)
            if AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, .main, block) == noErr {
                outputListener = block
            }
        }
    }

    private func stop() {
        if let procID, aggregateID != kAudioObjectUnknown {
            AudioDeviceStop(aggregateID, procID)
            AudioDeviceDestroyIOProcID(aggregateID, procID)
        }
        procID = nil
        if aggregateID != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(aggregateID) }
        aggregateID = AudioObjectID(kAudioObjectUnknown)
        if #available(macOS 14.2, *), tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
        tapID = AudioObjectID(kAudioObjectUnknown)
        running = false
        lock.lock(); history.removeAll(); lock.unlock()
    }

    @available(macOS 14.2, *)
    private func startTap() -> Bool {
        let desc = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        desc.uuid = UUID()
        desc.isPrivate = true
        desc.muteBehavior = .unmuted
        var tap = AudioObjectID(kAudioObjectUnknown)
        guard AudioHardwareCreateProcessTap(desc, &tap) == noErr, tap != kAudioObjectUnknown else { return false }
        tapID = tap

        var fmt = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var fa = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat, mScope: kAudioObjectPropertyScopeGlobal,
                                            mElement: kAudioObjectPropertyElementMain)
        if AudioObjectGetPropertyData(tap, &fa, 0, nil, &size, &fmt) == noErr {
            if fmt.mSampleRate > 0 { sampleRate = fmt.mSampleRate }
            channels = max(1, Int(fmt.mChannelsPerFrame))
        }

        var dict: [String: Any] = [
            kAudioAggregateDeviceNameKey: "RuneIsland Spectrum",
            kAudioAggregateDeviceUIDKey: "runeisland.spectrum." + UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: desc.uuid.uuidString,
                                               kAudioSubTapDriftCompensationKey: true]],
        ]
        if let out = Self.defaultOutputUID() {
            dict[kAudioAggregateDeviceMainSubDeviceKey] = out
            dict[kAudioAggregateDeviceSubDeviceListKey] = [[kAudioSubDeviceUIDKey: out]]
        }
        var agg = AudioObjectID(kAudioObjectUnknown)
        guard AudioHardwareCreateAggregateDevice(dict as CFDictionary, &agg) == noErr else { stop(); return false }
        aggregateID = agg

        var proc: AudioDeviceIOProcID?
        let ch = channels
        let status = AudioDeviceCreateIOProcIDWithBlock(&proc, agg, queue) { [weak self] _, input, _, _, _ in
            self?.consume(input, channels: ch)
        }
        guard status == noErr, let proc else { stop(); return false }
        procID = proc
        guard AudioDeviceStart(agg, proc) == noErr else { stop(); return false }
        return true
    }

    private static func defaultOutputUID() -> String? {
        var id = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal,
                                              mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id) == noErr
        else { return nil }
        var uid: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        addr.mSelector = kAudioDevicePropertyDeviceUID
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &uid) == noErr, let uid else { return nil }
        return uid.takeRetainedValue() as String
    }

    // MARK: - Analiz (ses kuyruğunda)

    private func consume(_ input: UnsafePointer<AudioBufferList>, channels: Int) {
        let abl = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        guard let first = abl.first, let data = first.mData else { return }
        let floats = data.assumingMemoryBound(to: Float.self)
        let interleaved = abl.count == 1
        let stride = interleaved ? max(1, Int(first.mNumberChannels)) : 1
        let frames = Int(first.mDataByteSize) / MemoryLayout<Float>.size / stride
        let second: UnsafeMutablePointer<Float>? = (!interleaved && abl.count > 1)
            ? abl[1].mData?.assumingMemoryBound(to: Float.self) : nil
        for i in 0..<frames {
            var s = floats[i * stride]
            if interleaved && stride > 1 { s = 0.5 * (s + floats[i * stride + 1]) }
            else if let second { s = 0.5 * (s + second[i]) }
            ring[ringFill] = s
            ringFill += 1
            if ringFill == n {
                analyze()
                // Yarım örtüşme: son yarıyı başa taşı.
                ring.withUnsafeMutableBufferPointer { p in
                    p.baseAddress!.update(from: p.baseAddress! + hop, count: n - hop)
                }
                ringFill = n - hop
            }
        }
    }

    private func analyze() {
        guard let fft else { return }
        var frame = [Float](repeating: 0, count: n)
        vDSP_vmul(ring, 1, window, 1, &frame, 1, vDSP_Length(n))
        let half = n / 2
        real.withUnsafeMutableBufferPointer { rp in
            imag.withUnsafeMutableBufferPointer { ip in
                var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                frame.withUnsafeBufferPointer { fp in
                    fp.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: half) {
                        vDSP_ctoz($0, 2, &split, 1, vDSP_Length(half))
                    }
                }
                vDSP_fft_zrip(fft, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                mags.withUnsafeMutableBufferPointer { mp in
                    vDSP_zvmags(&split, 1, mp.baseAddress!, 1, vDSP_Length(half))
                }
            }
        }

        // Logaritmik bantlar: 35 Hz … 14 kHz (kulağın duyduğu gibi; basa daha çok çubuk payı).
        let bins = Float(n) / Float(sampleRate)
        let lo: Float = 35, hi: Float = 14_000
        var raw = [Float](repeating: 0, count: Self.bandCount)
        var total: Float = 0
        for b in 0..<Self.bandCount {
            let f0 = lo * pow(hi / lo, Float(b) / Float(Self.bandCount))
            let f1 = lo * pow(hi / lo, Float(b + 1) / Float(Self.bandCount))
            let i0 = max(1, Int(f0 * bins)), i1 = min(half - 1, max(i0 + 1, Int(f1 * bins)))
            var sum: Float = 0
            for i in i0..<i1 { sum += mags[i] }
            let amp = sqrt(sum / Float(i1 - i0))
            raw[b] = amp
            total += amp
        }
        let now = CFAbsoluteTimeGetCurrent()
        let audible = total > 1e-3
        let loudest = raw.max() ?? 0
        for b in 0..<Self.bandCount {
            // Her bant kendi yakın geçmişteki tepesine göre ölçeklenir: tizler de görünür olsun.
            peaks[b] = max(raw[b], peaks[b] * 0.996, 1e-3)
            let ref = max(peaks[b], loudest * 0.35)
            var v = audible ? min(1, raw[b] / ref) : 0
            v = pow(v, 1.4)
            // Hızlı yükselme, yumuşak düşüş.
            smooth[b] = v > smooth[b] ? smooth[b] + (v - smooth[b]) * 0.75 : smooth[b] * 0.86 + v * 0.14
        }
        lock.lock()
        if audible { lastSound = now }
        history.append((now, smooth))
        if history.count > 60 { history.removeFirst(history.count - 60) }
        lock.unlock()
    }
}
