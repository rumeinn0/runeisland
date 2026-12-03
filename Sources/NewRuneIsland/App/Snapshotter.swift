import AppKit
import SwiftUI

/// Geliştirme aracı: `RuneIsland --snapshot <klasör>` tüm durumları PNG olarak çizer.
@MainActor
enum Snapshotter {
    static func run(outputDir: String) {
        try? FileManager.default.createDirectory(atPath: outputDir, withIntermediateDirectories: true)
        func mark(_ m: String) { FileHandle.standardError.write(("» " + m + "\n").data(using: .utf8)!) }
        mark("start")
        ClipboardWatcher.persistenceDisabled = true
        NotificationWatcher.persistenceDisabled = true
        let settings = AppSettings.shared
        let stopwatch = Stopwatch()
        let model = IslandViewModel(settings: settings, media: MediaController(settings: settings),
                                    volume: VolumeController(), brightness: BrightnessController(),
                                    battery: BatteryMonitor(), notifications: NotificationWatcher(),
                                    stopwatch: stopwatch, system: SystemMonitor())
        mark("model ok")
        model.demoNotificationForSnapshot()
        stopwatch.start()
        let originalStyle = settings.style
        let cases: [(String, IslandPresentation)] = [
            ("idle", .idle), ("music", .music), ("volume", .hud(.volume)), ("stopwatch", .stopwatch),
            ("recording", .recording), ("charging", .charging), ("notification", .notification), ("expanded", .expanded)
        ]
        for style in IslandStyle.allCases {
            settings.style = style
            for notch in [true, false] {
                model.geometry = notch ? ScreenGeometry(hasNotch: true, notchSize: CGSize(width: 185, height: 32)) : .flat
                for (name, p) in cases {
                    model.forcedPresentation = p
                    let view = IslandRootView(model: model, settings: settings)
                        .frame(width: 760, height: 240)
                        .background(Wallpaper.gradient)
                    save(view, to: "\(outputDir)/\(style.rawValue)-\(notch ? "notch" : "flat")-\(name).png")
                }
            }
        }
        settings.style = originalStyle
        model.geometry = .flat
        mark("base snapshots ok")
        GlassRendering.disabled = true
        for (name, kind, v) in [("volume", HUDKind.volume, 0.62), ("brightness", .brightness, 0.35), ("mute", .volume, 0.0)] {
            model.sideHUD.show(kind, value: v, muted: false, duration: 60)
            save(SideHUDView(hud: model.sideHUD, settings: settings).frame(width: 200, height: 380).background(Wallpaper.gradient),
                 to: "\(outputDir)/sidehud-\(name).png")
        }
        let savedEdge = settings.hudEdge
        for e in HUDEdge.allCases {
            settings.hudEdge = e
            model.sideHUD.show(.volume, value: 0.62, muted: false, duration: 60)
            save(SideHUDView(hud: model.sideHUD, settings: settings).frame(width: 440, height: 380).background(Wallpaper.gradient),
                 to: "\(outputDir)/sidehud-edge-\(e.rawValue).png")
        }
        settings.hudEdge = savedEdge
        save(HUDEdgePicker(edge: .constant(.left)) {}.frame(width: 460).background(Color(white: 0.15)).environment(\.colorScheme, .dark),
             to: "\(outputDir)/sidehud-picker.png")
        GlassRendering.disabled = false

        // Demo şarkı + gerçek sözler
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 300, pixelsHigh: 300, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGradient(colors: [.systemPurple, .systemPink, .systemOrange])!.draw(in: NSRect(x: 0, y: 0, width: 300, height: 300), angle: -45)
        NSGraphicsContext.restoreGraphicsState()
        let art = NSImage(size: NSSize(width: 300, height: 300))
        art.addRepresentation(rep)
        // Örnek parça: kurgusal ad ve özgün söz satırları (README görselleri gerçek bir şarkıya ya da söze dayanmaz).
        model.media.injectDemo(track: TrackInfo(id: "demo", title: "Midnight Drive", artist: "Aurora Lane", album: "Neon Coast",
                                                artworkURL: nil, duration: 230),
                               artwork: art, playing: false, position: 52)
        let demoText = ["City lights are fading slow", "Engines hum a quiet song", "We chase the sunrise down the road",
                        "Where the night forgets its name", "Hold the wheel and hold on tight", "Every mile a brand new start",
                        "Windows down, the world is ours", "Echoes in the morning air", "Paint the sky in violet haze",
                        "Carry me beyond the noise", "Neon dreams along the coast", "Let the music take us home",
                        "Stars are spilling on the glass", "Time is slipping through my hands", "Say a word and I will stay",
                        "Dawn is breaking, here we are"]
        let demoLines = demoText.enumerated().map { i, text -> LyricLine in
            let start = 8 + Double(i) * 4.2, end = start + 3.8
            let ws = text.split(separator: " ").map(String.init)
            let step = (end - start) / Double(ws.count)
            let words = ws.enumerated().map { j, w in LyricWord(text: w, start: start + Double(j) * step, end: start + Double(j + 1) * step) }
            return LyricLine(id: i, time: start, end: end, text: text, words: words, exactWords: false)
        }
        model.lyrics.injectDemo(lines: demoLines, key: "\(model.media.source?.rawValue ?? ""):demo")
        print("lyrics state:", model.lyrics.state, model.lyrics.lines.count)
        model.timer.setDuration(minutes: 25)
        model.timer.start()
        model.shelf.add([URL(fileURLWithPath: "/Applications/Safari.app"), URL(fileURLWithPath: NSHomeDirectory() + "/Documents")])
        model.demo(.bluetooth)
        model.reminderEvent = UpcomingEvent(id: "x", title: "Haftalık toplantı", start: Date().addingTimeInterval(300),
                                            end: Date().addingTimeInterval(3600), location: "Zoom")
        for (name, p) in [("timer", IslandPresentation.timer), ("unlock", .unlock), ("locked", .locked), ("bluetooth", .bluetooth),
                          ("event", .event), ("timerDone", .timerDone), ("music", .music)] {
            model.forcedPresentation = p
            save(IslandRootView(model: model, settings: settings).frame(width: 760, height: 240).background(Wallpaper.gradient),
                 to: "\(outputDir)/new-\(name).png")
        }
        // Yeni görünümler (onAppear animasyonları çalışsın diye gerçek pencerede çizilir).
        model.weather.injectDemo(WeatherNow(temperature: 14, code: 2, city: "İstanbul", high: 17, low: 9))
        let now = Date()
        model.calendar.injectDemo([
            UpcomingEvent(id: "a", title: "Tasarım toplantısı", start: now.addingTimeInterval(8 * 60),
                          end: now.addingTimeInterval(68 * 60), color: .systemPurple),
            UpcomingEvent(id: "b", title: "Öğle yemeği · Ece", start: now.addingTimeInterval(3 * 3600),
                          end: now.addingTimeInterval(4 * 3600), color: .systemOrange),
            UpcomingEvent(id: "c", title: "Spor salonu", start: now.addingTimeInterval(6 * 3600),
                          end: now.addingTimeInterval(7 * 3600), color: .systemGreen)
        ])
        model.demoUpcoming = model.calendar.todayEvents.first
        for (name, p) in [("upcoming", IslandPresentation.upcoming), ("unlock", .unlock), ("locked", .locked)] {
            model.forcedPresentation = p
            saveViaWindow(IslandRootView(model: model, settings: settings).background(Wallpaper.gradient),
                          size: CGSize(width: 760, height: 120), to: "\(outputDir)/v2-\(name).png")
        }
        // Çentikli ekran + küçük kanat ölçeği: içerik (özellikle sağdaki yeşil tik) çentiğin altına girmemeli.
        let savedWing = settings.wingScale, savedStyle = settings.style
        settings.wingScale = 0.7
        settings.style = .notch
        model.geometry = ScreenGeometry(hasNotch: true, notchSize: CGSize(width: 185, height: 32))
        for (name, p) in [("unlock", IslandPresentation.unlock), ("locked", .locked), ("hud", .hud(.volume)), ("music", .music)] {
            model.forcedPresentation = p
            saveViaWindow(IslandRootView(model: model, settings: settings).background(Wallpaper.gradient),
                          size: CGSize(width: 760, height: 120), to: "\(outputDir)/notchwing-\(name).png", wait: 1.6)
        }
        settings.wingScale = savedWing
        settings.style = savedStyle
        model.geometry = .flat

        model.forcedPresentation = .expanded
        for tab in [ExpandedTab.today, .media, .shelf] {
            model.tab = tab
            saveViaWindow(IslandRootView(model: model, settings: settings).background(Wallpaper.gradient),
                          size: CGSize(width: 760, height: 240), to: "\(outputDir)/v2-tab-\(tab.rawValue).png")
        }
        // Pano ve bildirim geçmişi: örnek veriyle (gerçek geçmiş kullanılmaz).
        let clipNow = Date()
        var pinnedClip = ClipItem(text: "#FF6B6B", date: clipNow.addingTimeInterval(-3600 * 30))
        pinnedClip.pinned = true
        model.clipboard.injectDemo([
            pinnedClip,
            ClipItem(text: "https://developer.apple.com/documentation/swiftui", date: clipNow.addingTimeInterval(-40)),
            ClipItem(text: "Toplantı yarın 14:00'te, Kadıköy ofiste.\nNotları getirmeyi unutma.", date: clipNow.addingTimeInterval(-600)),
            ClipItem(text: "func greet() { print(\"Merhaba\") }", date: clipNow.addingTimeInterval(-7200)),
            ClipItem(text: "Merhaba dünya", date: clipNow.addingTimeInterval(-90000)),
        ])
        let mail = "/System/Applications/Mail.app", cal = "/System/Applications/Calendar.app"
        model.notifications.injectDemo([
            IslandNotification(appName: "Mail", title: "Ece Yılmaz", body: "Sunum dosyasını ekte gönderiyorum, akşama kadar bakabilir misin?",
                               icon: NSWorkspace.shared.icon(forFile: mail), date: clipNow.addingTimeInterval(-120), appPath: mail),
            IslandNotification(appName: "Takvim", title: "Tasarım incelemesi", body: "15 dakika sonra · Toplantı odası 3",
                               icon: NSWorkspace.shared.icon(forFile: cal), date: clipNow.addingTimeInterval(-1800), appPath: cal),
            IslandNotification(appName: "Mail", title: "Kargo", body: "Siparişin yola çıktı.",
                               icon: NSWorkspace.shared.icon(forFile: mail), date: clipNow.addingTimeInterval(-90000), appPath: mail),
        ])
        for tab in [ExpandedTab.clipboard, .notifications] {
            model.tab = tab
            saveViaWindow(IslandRootView(model: model, settings: settings).background(Wallpaper.gradient),
                          size: CGSize(width: 760, height: 240), to: "\(outputDir)/v5-tab-\(tab.rawValue).png")
        }
        model.media.injectDemo(track: model.media.track!, artwork: art, playing: true, position: 60)
        model.tab = .media
        saveViaWindow(IslandRootView(model: model, settings: settings).background(Wallpaper.gradient),
                      size: CGSize(width: 760, height: 240), to: "\(outputDir)/v2-tab-media-playing.png")
        // Dar ada (ayarlardaki en küçük genişliğe yakın): kontroller taşmamalı.
        let savedWidth = settings.expandedWidth
        settings.expandedWidth = 470
        saveViaWindow(IslandRootView(model: model, settings: settings).background(Wallpaper.gradient),
                      size: CGSize(width: 760, height: 240), to: "\(outputDir)/v5-media-narrow.png")
        settings.expandedWidth = savedWidth
        // Çentik modu (README görselleri): fiziksel çentiğe yapışan ada, müzik çalarken küçük ve açık hâli.
        let styleBeforeNotch = settings.style
        settings.style = .notch
        model.geometry = ScreenGeometry(hasNotch: true, notchSize: CGSize(width: 185, height: 32))
        for (name, p) in [("music", IslandPresentation.music), ("expanded", .expanded)] {
            model.forcedPresentation = p
            model.tab = .media
            saveViaWindow(IslandRootView(model: model, settings: settings).background(Wallpaper.gradient),
                          size: CGSize(width: 760, height: 240), to: "\(outputDir)/v6-notch-\(name).png", wait: 1.6)
        }
        settings.style = styleBeforeNotch
        model.geometry = .flat
        model.forcedPresentation = nil
        model.media.injectDemo(track: model.media.track!, artwork: art, playing: false, position: 52)
        model.forcedPresentation = .notification
        for t in [0.12, 0.3, 0.45, 1.6] {
            saveViaWindow(IslandRootView(model: model, settings: settings).background(Wallpaper.gradient),
                          size: CGSize(width: 760, height: 160), to: "\(outputDir)/v2-notification-\(t).png", wait: t)
        }
        model.currentNotification = IslandNotification(appName: "Bildirim", title: "Bilinmeyen uygulama", body: "Simgesi bulunamayan bildirim", icon: nil)
        saveViaWindow(IslandRootView(model: model, settings: settings).background(Wallpaper.gradient),
                      size: CGSize(width: 760, height: 160), to: "\(outputDir)/v2-notification-noicon.png", wait: 1.6)
        model.demoNotificationForSnapshot()
        for scheme in [ColorScheme.dark, .light] {
            NSApp.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
            defer { NSApp.appearance = nil }
            saveViaWindow(SettingsView(model: model, settings: settings).environment(\.colorScheme, scheme),
                          size: CGSize(width: 440, height: 740), to: "\(outputDir)/v2-settings-\(scheme == .dark ? "dark" : "light").png")
        }
        model.demoUpcoming = nil
        // v3: AirPods pilleri, Pomodoro, paylaşma kartı, söz düzenleyici
        model.demo(.airpods)
        model.forcedPresentation = .airpods
        saveViaWindow(IslandRootView(model: model, settings: settings).frame(width: 760, height: 240)
                        .background(Wallpaper.gradient), size: CGSize(width: 760, height: 240),
                      to: "\(outputDir)/v3-airpods.png", wait: 1.6)
        saveViaWindow(HStack(spacing: 30) {
                          EqualizerView(color: .pink, isPlaying: true, bars: 4, barWidth: 2.8).frame(width: 22, height: 16)
                          EqualizerView(color: .green, isPlaying: true, bars: 5, barWidth: 3, seed: 7).frame(width: 26, height: 20)
                          EqualizerView(color: .white, isPlaying: false, bars: 4, barWidth: 3).frame(width: 22, height: 16)
                      }.padding(20).background(.black), size: CGSize(width: 220, height: 70),
                      to: "\(outputDir)/v4-eq.png", wait: 0.7)
        model.demo(.screenshot)
        model.forcedPresentation = .screenshot
        saveViaWindow(IslandRootView(model: model, settings: settings).frame(width: 760, height: 240)
                        .background(Wallpaper.gradient), size: CGSize(width: 760, height: 240),
                      to: "\(outputDir)/v4-screenshot.png", wait: 1.6)
        model.forcedPresentation = .recording
        saveViaWindow(IslandRootView(model: model, settings: settings).frame(width: 760, height: 240)
                        .background(Wallpaper.gradient), size: CGSize(width: 760, height: 240),
                      to: "\(outputDir)/v4-recording.png", wait: 1.0)
        if let l = model.lyrics.lines.dropFirst(5).first {
            saveViaWindow(LyricShareCard(text: l.text, title: "Midnight Drive", artist: "Aurora Lane", artwork: art,
                                         color: model.media.artworkColor).scaleEffect(0.5).frame(width: 540, height: 540),
                          size: CGSize(width: 540, height: 540), to: "\(outputDir)/v3-sharecard.png", wait: 0.5)
        }
        saveViaWindow(LyricsEditor(lyrics: model.lyrics, media: model.media, text: "Birinci satır\nİkinci satır", done: {}),
                      size: CGSize(width: 520, height: 520), to: "\(outputDir)/v3-editor.png", wait: 0.5)
        model.timer.cancel()
        model.timer.startPomodoro()
        model.forcedPresentation = .expanded
        model.clockMode = .timer
        model.tab = .clock
        saveViaWindow(IslandRootView(model: model, settings: settings).frame(width: 760, height: 240)
                        .background(Wallpaper.gradient), size: CGSize(width: 760, height: 240),
                      to: "\(outputDir)/v3-pomodoro.png", wait: 1.0)
        model.tab = .shortcuts
        saveViaWindow(IslandRootView(model: model, settings: settings).frame(width: 760, height: 240)
                        .background(Wallpaper.gradient), size: CGSize(width: 760, height: 240),
                      to: "\(outputDir)/v3-shortcuts.png", wait: 1.2)
        model.timer.stopPomodoro()
        model.timer.start()
        model.forcedPresentation = .expanded
        model.clockMode = .timer
        for tab in ExpandedTab.allCases {
            model.tab = tab
            let view = IslandRootView(model: model, settings: settings)
                .frame(width: 760, height: 240).background(Wallpaper.gradient)
            save(view, to: "\(outputDir)/tab-\(tab.rawValue).png")
        }

        GlassRendering.disabled = true
        if model.lyrics.lines.count > 12 {
            // En uzun satırlardan birinin ortası (satır kırılmasını test etmek için)
            let l = model.lyrics.lines.prefix(30).max { $0.text.count < $1.text.count }!
            model.media.injectDemo(track: model.media.track!, artwork: art, playing: false,
                                   position: l.time + (l.end - l.time) * 0.55)
        }
        if model.lyrics.lines.count > 12 {
            let l = model.lyrics.lines[9]
            let pos = l.time + (l.end - l.time) * 0.55
            save(VStack(alignment: .leading, spacing: 20) {
                KaraokeLine(line: l, position: pos, fontSize: 40)
                KaraokeWord(text: "Tam", progress: 1, fontSize: 40)
                KaraokeWord(text: "Yarım", progress: 0.5, fontSize: 40)
                KaraokeWord(text: "Mevsim", progress: 0.6, fontSize: 48, duration: 2.0)
            }.padding(30).frame(width: 900).background(Color(red: 0.24, green: 0.2, blue: 0.18)), to: "\(outputDir)/karaoke-test.png")
        }
        saveViaWindow(LyricsWindowView(model: model, media: model.media, lyrics: model.lyrics),
                      size: CGSize(width: 560, height: 780), to: "\(outputDir)/lyrics-window.png")
        saveViaWindow(LyricsWindowView(model: model, media: model.media, lyrics: model.lyrics),
                      size: CGSize(width: 1440, height: 900), to: "\(outputDir)/lyrics-fullscreen.png")
        // Satır geçişi kare kare (satırlar birbirine binmemeli).
        if model.lyrics.lines.count > 14 {
            let ls = model.lyrics.lines
            let size = CGSize(width: 1440, height: 900)
            let win = NSWindow(contentRect: NSRect(origin: CGPoint(x: -4000, y: -4000), size: size),
                               styleMask: [.borderless], backing: .buffered, defer: false)
            let host = NSHostingView(rootView: LyricsWindowView(model: model, media: model.media, lyrics: model.lyrics)
                .frame(width: size.width, height: size.height))
            host.frame = NSRect(origin: .zero, size: size)
            win.contentView = host
            win.orderFrontRegardless()
            func grab(_ name: String) {
                host.layoutSubtreeIfNeeded()
                guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
                host.cacheDisplay(in: host.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(outputDir)/\(name).png"))
            }
            model.media.injectDemo(track: model.media.track!, artwork: art, playing: false, position: ls[11].time + 0.5)
            RunLoop.main.run(until: Date().addingTimeInterval(1.5))
            model.media.injectDemo(track: model.media.track!, artwork: art, playing: false, position: ls[12].time + 0.2)
            let t0 = Date()
            for t in [0.1, 0.25, 0.45, 0.9] {
                RunLoop.main.run(until: t0.addingTimeInterval(t))
                grab("step-fwd-\(t)")
            }
            model.media.injectDemo(track: model.media.track!, artwork: art, playing: false, position: ls[11].time + 0.2)
            let t1 = Date()
            for t in [0.1, 0.25, 0.45] {
                RunLoop.main.run(until: t1.addingTimeInterval(t))
                grab("step-back-\(t)")
            }
            win.orderOut(nil)
        }
        model.isLocked = true
        model.media.injectDemo(track: model.media.track!, artwork: art, playing: true, position: 52)
        model.lockArtLarge = true
        saveViaWindow(LockScreenWidgetRoot(model: model, settings: settings)
                        .background(ZStack { Wallpaper.gradient; Circle().fill(.cyan.opacity(0.4)).frame(width: 260).blur(radius: 50) }),
                      size: CGSize(width: 1440, height: 900), to: "\(outputDir)/lock-widget-art.png")
        model.lockArtLarge = false
        for expanded in [false, true] {
            model.lockWidgetExpanded = expanded
            saveViaWindow(Group {
                                if expanded {
                                    LockSceneView(model: model, media: model.media, lyrics: model.lyrics)
                                } else {
                                    LockScreenWidgetRoot(model: model, settings: settings)
                                }
                            }
                            .background(ZStack { Wallpaper.gradient; Circle().fill(.cyan.opacity(0.4)).frame(width: 260).blur(radius: 50) }),
                          size: CGSize(width: 1440, height: 900),
                          to: "\(outputDir)/lock-widget-\(expanded ? "big" : "small").png")
        }
        let f = model.lockFlight
        FileHandle.standardError.write("flight frames: artCard=\(f.artCard) ctrlCard=\(f.ctrlCard) artScene=\(f.artScene) ctrlScene=\(f.ctrlScene) titleCard=\(f.titleCard) titleScene=\(f.titleScene) artistCard=\(f.artistCard) artistScene=\(f.artistScene) ready=\(f.ready)\n".data(using: .utf8)!)

        // Söz penceresi aç/kapat testi
        let lyricsCtl = LyricsWindowController(model: model)
        lyricsCtl.show()
        let start = Date()
        for t in [0.0, 0.05, 0.1, 0.15, 0.2, 0.3, 0.4, 0.55, 0.8] {
            RunLoop.main.run(until: start.addingTimeInterval(t))
            FileHandle.standardError.write("open  t=\(t): \(lyricsCtl.animationSample)\n".data(using: .utf8)!)
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        let openOK = lyricsCtl.isOpen
        lyricsCtl.close()
        let cstart = Date()
        for t in [0.0, 0.15, 0.3, 0.45, 0.55, 0.62, 0.7, 0.8] {
            RunLoop.main.run(until: cstart.addingTimeInterval(t))
            FileHandle.standardError.write("close t=\(t): \(lyricsCtl.animationSample)\n".data(using: .utf8)!)
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        let closedOK = !lyricsCtl.isOpen
        lyricsCtl.show()
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        lyricsCtl.close()                    // açılış animasyonu sürerken kapat
        RunLoop.main.run(until: Date().addingTimeInterval(1.1))   // küçülme 0,62 + sönme 0,22 sn
        let fastCloseOK = !lyricsCtl.isOpen
        // Kapatma tuşu testi: aç, içerik belirsin, ✕'e tıkla
        lyricsCtl.show()
        RunLoop.main.run(until: Date().addingTimeInterval(1.4))
        lyricsCtl.clickCloseButtonForTest()
        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
        FileHandle.standardError.write("close button test: closed=\(!lyricsCtl.isOpen)\n".data(using: .utf8)!)
        FileHandle.standardError.write("lyrics window test: open=\(openOK) closed=\(closedOK) fastClose=\(fastCloseOK)\n".data(using: .utf8)!)
        // Küçült / geri getir testi
        lyricsCtl.show()
        RunLoop.main.run(until: Date().addingTimeInterval(1.4))
        let policyOpen = NSApp.activationPolicy() == .regular
        lyricsCtl.minimize()
        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
        let minimized = lyricsCtl.isMinimized
        let islandBack = !model.lyricsOpen
        _ = lyricsCtl.handleReopen()
        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
        let restored = lyricsCtl.isOpen && !lyricsCtl.isMinimized
        lyricsCtl.close()
        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
        FileHandle.standardError.write("minimize test: regular=\(policyOpen) minimized=\(minimized) islandBack=\(islandBack) restored=\(restored) closed=\(!lyricsCtl.isOpen) accessory=\(NSApp.activationPolicy() == .accessory)\n".data(using: .utf8)!)

        let home = SettingsHome(model: model, settings: settings, watcher: model.notifications) { _ in }
            .frame(width: 440).background(Color.groupedBackground).environment(\.colorScheme, .dark)
        save(home, to: "\(outputDir)/settings-home.png")
        for ph in 0...5 {
            let card = IslandPreviewCard(settings: settings, fixedPhase: ph).padding(20)
                .frame(width: 440).background(Color.groupedBackground).environment(\.colorScheme, .dark)
            save(card, to: "\(outputDir)/settings-preview-\(ph).png")
        }
        for page in SettingsPage.allCases {
            let view = SettingsPageView(page: page, model: model, settings: settings, watcher: model.notifications) {}
                .frame(width: 440).background(Color.groupedBackground).environment(\.colorScheme, .light)
            save(view, to: "\(outputDir)/settings-\(page.rawValue).png")
        }
    }

    /// Gerçek bir pencerede çizer (kaydırma listeleri ve cam efektleri için).
    private static func saveViaWindow<V: View>(_ view: V, size: CGSize, to path: String, wait: Double = 1.2) {
        let window = NSWindow(contentRect: NSRect(origin: CGPoint(x: -4000, y: -4000), size: size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        host.frame = NSRect(origin: .zero, size: size)
        window.contentView = host
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(wait))
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        window.orderOut(nil)
    }

    private static func save<V: View>(_ view: V, to path: String) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else {
            print("çizilemedi: \(path)"); return
        }
        try? png.write(to: URL(fileURLWithPath: path))
    }
}
