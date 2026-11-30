import AppKit
import SwiftUI

/// Geliştirme aracı: `--lock-bench` kilit ekranı widget'ını önizlemede açar ve işlemci kullanımını ölçer.
@MainActor
enum LockBench {
    static func cpuSeconds() -> Double {
        var u = rusage()
        getrusage(RUSAGE_SELF, &u)
        return Double(u.ru_utime.tv_sec) + Double(u.ru_utime.tv_usec) / 1e6
             + Double(u.ru_stime.tv_sec) + Double(u.ru_stime.tv_usec) / 1e6
    }

    static func measure(_ label: String, seconds: Double = 4) {
        RunLoop.main.run(until: Date().addingTimeInterval(1.0))
        let c0 = cpuSeconds(), t0 = Date()
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
        let pct = (cpuSeconds() - c0) / Date().timeIntervalSince(t0) * 100
        FileHandle.standardError.write(String(format: "bench %@: %.1f%% CPU\n", label, pct).data(using: .utf8)!)
    }

    /// Ana iş parçacığındaki takılmaları ölçer: 4 ms'lik bir zamanlayıcının gecikmeleri.
    final class HitchMonitor {
        var gaps: [Double] = []
        var last = CACurrentMediaTime()
        var timer: Timer?
        func start() {
            gaps = []; last = CACurrentMediaTime()
            let t = Timer(timeInterval: 0.004, repeats: true) { [unowned self] _ in
                let now = CACurrentMediaTime(); gaps.append(now - last); last = now
            }
            RunLoop.main.add(t, forMode: .common); timer = t
        }
        func report(_ label: String) {
            timer?.invalidate()
            let g = gaps.sorted()
            let over = g.filter { $0 > 0.0167 }.count
            let worst = g.suffix(5).map { String(format: "%.0f", $0 * 1000) }.joined(separator: ",")
            FileHandle.standardError.write("hitch \(label): >16ms=\(over) worst(ms)=\(worst)\n".data(using: .utf8)!)
        }
    }

    static func run() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let settings = AppSettings.shared
        let model = IslandViewModel(settings: settings, media: MediaController(settings: settings),
                                    volume: VolumeController(), brightness: BrightnessController(),
                                    battery: BatteryMonitor(), notifications: NotificationWatcher(),
                                    stopwatch: Stopwatch(), system: SystemMonitor())
        // Gerçek kapak gibi bit eşlemli görüntü (çizim bloğu her seferinde yeniden çizilirdi).
        let drawn = NSImage(size: NSSize(width: 300, height: 300), flipped: false) { r in
            NSGradient(colors: [.systemPurple, .systemPink, .systemOrange])!.draw(in: r, angle: -45); return true
        }
        let art = NSImage(data: drawn.tiffRepresentation!)!
        model.media.injectDemo(track: TrackInfo(id: "demo", title: "Şımarık", artist: "Tarkan", album: "Ölürüm Sana",
                                                artworkURL: nil, duration: 230), artwork: art, playing: true, position: 52)
        model.lyrics.load(title: "Şımarık", artist: "Tarkan", album: "Ölürüm Sana", duration: 230, key: "demo")
        RunLoop.main.run(until: Date().addingTimeInterval(3))
        for _ in 0..<3 {
            let t0 = Date()
            let a = FocusMonitor.intentsFocused()
            let t1 = Date()
            let b = FocusMonitor.menuBarFocused()
            let t2 = Date()
            FileHandle.standardError.write(String(format: "bench focus poll: intents %.1f ms (%@), menubar %.1f ms (%@)\n",
                t1.timeIntervalSince(t0) * 1000, String(describing: a), t2.timeIntervalSince(t1) * 1000, String(describing: b)).data(using: .utf8)!)
        }
        measure("idle (no lock window)")
        if CommandLine.arguments.contains("--hitch") {
            let lock = LockScreenManager(model: model)
            lock.preview()
            RunLoop.main.run(until: Date().addingTimeInterval(2))
            let h = HitchMonitor()
            for i in 0..<2 {
                h.start(); model.lockWidgetExpanded = true
                RunLoop.main.run(until: Date().addingTimeInterval(1.2)); h.report("lock open \(i)")
                h.start(); model.lockWidgetExpanded = false
                RunLoop.main.run(until: Date().addingTimeInterval(1.2)); h.report("lock close \(i)")
            }
            RunLoop.main.run(until: Date().addingTimeInterval(2.5))   // önizleme 8 sn'de kendiliğinden kapanır
            let lyricsCtl = LyricsWindowController(model: model)
            lyricsCtl.show()
            RunLoop.main.run(until: Date().addingTimeInterval(2))
            h.start()
            RunLoop.main.run(until: Date().addingTimeInterval(12))
            h.report("lyrics 12s")
            return
        }
        if let oi = CommandLine.arguments.firstIndex(of: "--lyrics-shots") {
            // Kendi söz penceremizin görüntülerini akış ve sarma sırasında kaydeder (ekran yakalama değil).
            let dir = CommandLine.arguments[oi + 1]
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            let lyricsCtl = LyricsWindowController(model: model)
            lyricsCtl.show()
            RunLoop.main.run(until: Date().addingTimeInterval(2.5))
            func shot(_ name: String) {
                guard let v = lyricsCtl.window?.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
                v.cacheDisplay(in: v.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
            }
            for k in 0..<6 { RunLoop.main.run(until: Date().addingTimeInterval(0.55)); shot("play-\(k)") }
            model.media.demoSeek(to: 150)
            for k in 0..<4 { RunLoop.main.run(until: Date().addingTimeInterval(0.2)); shot("seek150-\(k)") }
            model.media.demoSeek(to: 2)
            for k in 0..<4 { RunLoop.main.run(until: Date().addingTimeInterval(0.25)); shot("seek2-\(k)") }
            return
        }
        if CommandLine.arguments.contains("--seek") {
            LyricsDebug.enabled = true
            let lyricsCtl = LyricsWindowController(model: model)
            lyricsCtl.show()
            RunLoop.main.run(until: Date().addingTimeInterval(2.5))
            let h = HitchMonitor()
            for (i, p) in [150.0, 20, 200, 60, 110, 5].enumerated() {
                h.start(); model.media.demoSeek(to: p)
                RunLoop.main.run(until: Date().addingTimeInterval(1.4)); h.report("seek \(i) → \(Int(p))")
            }
            // Satır geçişi dalgası sırasında saniyedeki kare sayısı.
            for target in [70.0, 95, 120] {
                model.media.demoSeek(to: target)
                RunLoop.main.run(until: Date().addingTimeInterval(0.3))
                LyricsDebug.frames = 0
                let t0 = Date()
                RunLoop.main.run(until: Date().addingTimeInterval(1.0))
                FileHandle.standardError.write(String(format: "fps after seek %.0f: %.0f\n", target,
                    Double(LyricsDebug.frames) / Date().timeIntervalSince(t0)).data(using: .utf8)!)
            }
            // Elle kaydırma: 1,5 sn boyunca trackpad gibi küçük adımlar, sonra geri.
            h.start()
            for k in 0..<90 {
                LyricsDebug.scroll?(k < 45 ? -14 : 9)
                RunLoop.main.run(until: Date().addingTimeInterval(1.0 / 60))
            }
            h.report("user scroll")
            h.start(); RunLoop.main.run(until: Date().addingTimeInterval(3.5)); h.report("scroll return")
            // Bir satıra dokunma (demo kaynakta oynatıcıya komut gitmez; yerel sarma).
            h.start(); LyricsDebug.scroll?(-300); RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            LyricsDebug.tap?(40)
            model.media.demoSeek(to: model.lyrics.lines.first(where: { $0.id == 40 })?.time ?? 120)
            RunLoop.main.run(until: Date().addingTimeInterval(1.5)); h.report("tap line")
            return
        }
        if CommandLine.arguments.contains("--lyrics") {
            let lyricsCtl = LyricsWindowController(model: model)
            lyricsCtl.show()
            RunLoop.main.run(until: Date().addingTimeInterval(1.5))
            measure("lyrics window", seconds: 10)
            measure("lyrics window again", seconds: 10)
            return
        }
        let lock = LockScreenManager(model: model)
        lock.preview()
        measure("lock card")
        measure("lock card again")
        model.lockWidgetExpanded = true
        measure("lock expanded")
        model.lockWidgetExpanded = false
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        measure("lock card after collapse")
    }
}
