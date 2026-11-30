import AppKit

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--snapshot") {
    MainActor.assumeIsolated { Snapshotter.run(outputDir: i + 1 < args.count ? args[i + 1] : "snapshots") }
    exit(0)
}

if let i = args.firstIndex(of: "--focus-probe") {
    FocusMonitor.probe(to: i + 1 < args.count ? args[i + 1] : NSTemporaryDirectory() + "focus-probe.txt")
    exit(0)
}

if let i = args.firstIndex(of: "--lyrics-test"), i + 1 < args.count {
    // Geliştirme: "ad|sanatçı|albüm|süre" listesi (;; ile ayrılmış) için sözleri çevrimiçi ara.
    LyricsDiskCache.disabled = true
    for spec in args[i + 1].components(separatedBy: ";;") {
        let p = spec.components(separatedBy: "|")
        guard p.count == 4 else { continue }
        let svc = LyricsService()
        let t0 = Date()
        svc.load(title: p[0], artist: p[1], album: p[2], duration: Double(p[3]) ?? 0, key: "test:\(spec)")
        while svc.state == .loading || svc.state == .idle, Date().timeIntervalSince(t0) < 25 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        print("lyrics: \(p[0]) | \(svc.state) | \(svc.lines.count) satır | \(String(format: "%.1f", Date().timeIntervalSince(t0))) sn")
    }
    exit(0)
}

if args.contains("--spectrum-test") {
    // Geliştirme: 8 sn boyunca bant seviyelerini yazdır (bas → tiz).
    AudioSpectrum.shared.retain()
    let end = Date().addingTimeInterval(8)
    while Date() < end {
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        if let v = AudioSpectrum.shared.levels() {
            print(v.map { String(Int(($0 * 9).rounded())) }.joined())
        } else { print("—") }
    }
    exit(0)
}

if args.contains("--eq-test") {
    // Geliştirme: Core Animation çubuklarının gerçekten oynadığını yükseklikleri okuyarak doğrula.
    MainActor.assumeIsolated {
        let v = EqualizerLayerView.BarsView(frame: NSRect(x: 0, y: 0, width: 22, height: 16))
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 22, height: 16), styleMask: .borderless, backing: .buffered, defer: false)
        w.contentView = v
        w.orderFrontRegardless()
        v.configure(color: .systemPink, playing: true, bars: 4, barWidth: 2.8, seed: 3, live: args.contains("--live"))
        v.layoutSubtreeIfNeeded()
        for _ in 0..<8 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.12))
            let hs = (v.layer?.sublayers ?? []).map { String(format: "%4.1f", ($0.presentation() ?? $0).bounds.height) }
            print(hs.joined(separator: " "))
        }
    }
    exit(0)
}

if let i = args.firstIndex(of: "--settings-jitter"), i + 1 < args.count {
    // Geliştirme: gerçek ayarlar penceresini açar, 16 sn boyunca kareler kaydeder (önizleme evreleri sırasında kayma testi).
    let dir = args[i + 1]
    MainActor.assumeIsolated {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        ClipboardWatcher.persistenceDisabled = true
        NotificationWatcher.persistenceDisabled = true
        let settings = AppSettings.shared
        let model = IslandViewModel(settings: settings, media: MediaController(settings: settings),
                                    volume: VolumeController(), brightness: BrightnessController(),
                                    battery: BatteryMonitor(), notifications: NotificationWatcher(),
                                    stopwatch: Stopwatch(), system: SystemMonitor())
        let ctl = SettingsWindowController(model: model)
        ctl.show()
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for k in 0..<40 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.4))
            guard let w = NSApp.windows.first(where: { $0.title == "RuneIsland Ayarları" }), let v = w.contentView,
                  let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { continue }
            v.cacheDisplay(in: v.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/f\(k).png"))
            print(k, w.frame.size, v.fittingSize)
        }
    }
    exit(0)
}

if args.contains("--lock-bench") {
    MainActor.assumeIsolated { LockBench.run() }
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
