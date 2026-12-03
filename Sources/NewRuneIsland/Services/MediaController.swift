import AppKit
import SwiftUI
import CoreImage

enum MediaSource: String {
    case spotify, music

    var bundleID: String { self == .spotify ? "com.spotify.client" : "com.apple.Music" }
    var scriptName: String { self == .spotify ? "Spotify" : "Music" }
    var displayName: String { self == .spotify ? "Spotify" : "Apple Music" }
    var tint: Color {
        self == .spotify ? Color(red: 0.12, green: 0.84, blue: 0.38) : Color(red: 0.98, green: 0.26, blue: 0.36)
    }
}

enum RepeatMode: String {
    case off, all, one
    var symbol: String { self == .one ? "repeat.1" : "repeat" }
}

struct TrackInfo: Equatable {
    var id: String
    var title: String
    var artist: String
    var album: String
    var artworkURL: String?
    var duration: Double
}

/// Spotify ve Apple Müzik'i AppleScript ile okur / kontrol eder.
/// Uygulamalar kapalıyken asla script çalıştırmaz (yani onları kendiliğinden açmaz).
final class MediaController: ObservableObject {
    @Published private(set) var source: MediaSource?
    @Published private(set) var track: TrackInfo?
    @Published private(set) var isPlaying = false
    @Published private(set) var artwork: NSImage?
    @Published private(set) var artworkColor: Color = .white
    @Published private(set) var position: Double = 0
    @Published private(set) var positionDate = Date()
    @Published private(set) var shuffle = false
    @Published private(set) var repeatMode: RepeatMode = .off
    /// Kullanıcı değiştirdikten hemen sonra eski okunan değer düğmeyi geri çevirmesin.
    private var modesHoldUntil = Date.distantPast
    /// Spotify'ın AppleScript'i "şarkıyı tekrarla"yı desteklemez: bu modu RuneIsland kendisi uygular.
    private var spotifyRepeatOne = false
    private var loopWork: DispatchWorkItem?
    private var lastLoopAt = Date.distantPast
    private var userSkipAt = Date.distantPast
    /// Son okumaların yerel saate göre farkları (gürültü süzme).
    private var positionErrors: [Double] = []

    private let settings: AppSettings
    private let queue = DispatchQueue(label: "island.media.applescript", qos: .userInitiated)
    private var compiled: [String: NSAppleScript] = [:]   // yalnızca `queue` üzerinde
    private var timer: Timer?
    private var artworkKey: String?

    private struct Snapshot {
        var source: MediaSource
        var track: TrackInfo?
        var isPlaying: Bool
        var position: Double
        var shuffle = false
        var repeatMode: RepeatMode = .off
        /// Konumun okunduğu an (AppleScript sorgusunun ortası): gecikme telafisi için.
        var sampledAt = Date()
        /// Sorgunun başladığı an: bir komuttan önce başlamış okumalar eski sayılır.
        var startedAt = Date()
    }

    /// Sözlerin şarkıya göre ne kadar erken gösterileceği (saniye). Ayarlardan değişir.
    var lyricsOffset: Double = 0
    /// Bu şarkıya özel ek ayar ([ ] tuşları): şarkı değişince kendi değeri yüklenir.
    @Published private(set) var trackOffset: Double = 0
    /// Ses çıkışının gecikmesi (hoparlöre göre fazlası): Bluetooth kulaklıkta sözler sesle birlikte aksın.
    private(set) var outputDelay: Double = 0
    private let latency = AudioLatencyMonitor()
    /// Yerleşik hoparlörün gecikmesi: varsayılan söz ayarı buna göre yapıldı, yalnızca fazlası düşülür.
    private static let referenceLatency = 0.04

    /// Söz senkronu için kullanılan konum.
    func lyricsPosition(at date: Date = Date()) -> Double {
        currentPosition(at: date) + lyricsOffset + trackOffset - outputDelay
    }

    // MARK: Şarkıya özel söz zamanlaması

    private static let trackOffsetsKey = "trackLyricsOffsets"

    /// "Dokunarak eşitle" açık: sıradaki söz satırı dokunuşu şarkıyı sarmaz, sözleri o ana hizalar.
    @Published var lyricsSyncArmed = false

    /// Dokunulan satır şu an söyleniyor: şarkıya özel kaydırmayı buna göre ayarlar (0,1 sn'lik adımlarla uğraşmadan).
    func syncLyrics(toLineAt lineTime: Double) {
        lyricsSyncArmed = false
        // Satır, söylenmeye başladıktan ~0,25 sn sonra fark edilip dokunulur.
        let reaction = 0.25
        let base = lyricsPosition() - trackOffset
        setTrackOffset(lineTime - base + reaction)
    }

    func nudgeTrackOffset(_ delta: Double) { setTrackOffset(trackOffset + delta) }

    private func setTrackOffset(_ value: Double) {
        guard let id = track?.id else { return }
        let v = min(15, max(-15, (value * 100).rounded() / 100))
        trackOffset = v
        var all = UserDefaults.standard.dictionary(forKey: Self.trackOffsetsKey) as? [String: Double] ?? [:]
        all[id] = v == 0 ? nil : v
        UserDefaults.standard.set(all, forKey: Self.trackOffsetsKey)
    }

    func resetTrackOffset() { nudgeTrackOffset(-trackOffset) }

    /// Tüm şarkıların özel söz kaydırmalarını siler.
    func resetAllTrackOffsets() {
        UserDefaults.standard.removeObject(forKey: Self.trackOffsetsKey)
        if trackOffset != 0 { trackOffset = 0 }
    }

    private func loadTrackOffset(_ id: String?) {
        let all = UserDefaults.standard.dictionary(forKey: Self.trackOffsetsKey) as? [String: Double] ?? [:]
        let v = id.flatMap { all[$0] } ?? 0
        if v != trackOffset { trackOffset = v }
    }

    /// Sözler ekranda açıkken oynatıcıya daha sık sorulur: konum daha hızlı ve hassas oturur.
    var fastPolling = false {
        didSet {
            guard fastPolling != oldValue else { return }
            scheduleTimer()
            if fastPolling { refresh() }
        }
    }

    private func scheduleTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: fastPolling ? 0.5 : 1.0, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        timer?.tolerance = 0.05
    }

    init(settings: AppSettings) {
        self.settings = settings
        let dnc = DistributedNotificationCenter.default()
        for name in ["com.spotify.client.PlaybackStateChanged", "com.apple.Music.playerInfo"] {
            dnc.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                self?.refresh(after: 0.12)
            }
        }
        scheduleTimer()
        outputDelay = max(0, latency.seconds - Self.referenceLatency)
        latency.onChange = { [weak self] s in self?.outputDelay = max(0, s - Self.referenceLatency) }
        refresh()
    }

    var accent: Color { settings.useAlbumColors && artwork != nil ? artworkColor : (source?.tint ?? .white) }
    var hasTrack: Bool { track != nil }

    func currentPosition(at date: Date = Date()) -> Double {
        guard let track else { return 0 }
        var p = position
        if isPlaying { p += date.timeIntervalSince(positionDate) }
        return min(max(0, p), max(track.duration, 0))
    }

    // MARK: - Durum okuma

    func refresh(after delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.refresh() }
    }

    private var frozen = false

    /// Okuma sürerken yeni okuma istekleri birikmez: biri bitince en fazla bir tane daha yapılır.
    /// (Spotify yavaş cevap verdiğinde kuyruk dolup sarma komutları ve sözler geride kalıyordu.)
    private var fetching = false
    private var refreshPending = false
    /// Komutlar (sarma, oynat/duraklat) okumalardan AYRI bir kuyrukta: okuma beklerken bekletilmez.
    private let commandQueue = DispatchQueue(label: "island.media.commands", qos: .userInteractive)
    /// Son sarma komutunun oynatıcıda tamamlandığı an.
    private var lastSeekDoneAt = Date.distantPast
    /// Oynatıcıya giden komutlar (oynat/duraklat, sonraki şarkı…): sürerken ya da komuttan önce başlamış
    /// okumalar yok sayılır. Yoksa duraklatınca eski "çalıyor" okuması durumu geri çevirip titretiyordu.
    private var commandsInFlight = 0
    private var lastCommandStartAt = Date.distantPast
    private var lastCommandDoneAt = Date.distantPast
    /// Duraklat/oynat sonrası oynatıcı yeni durumu bir an geç bildirebilir: bu süre boyunca beklenen durum korunur.
    private var expectedPlaying: Bool?
    private var expectUntil = Date.distantPast

    func refresh() {
        guard !frozen else { return }
        if fetching { refreshPending = true; return }
        let candidates: [MediaSource]
        switch settings.mediaSource {
        case .automatic: candidates = [.spotify, .music]
        case .spotify: candidates = [.spotify]
        case .music: candidates = [.music]
        }
        let running = candidates.filter(Self.isRunning)
        guard !running.isEmpty else { apply(nil); return }

        fetching = true
        queue.async { [weak self] in
            guard let self else { return }
            let snaps = running.compactMap { self.fetch($0) }
            let chosen = snaps.first(where: { $0.isPlaying }) ?? snaps.first(where: { $0.track != nil })
            DispatchQueue.main.async {
                self.fetching = false
                self.apply(chosen)
                if self.refreshPending {
                    self.refreshPending = false
                    self.refresh()
                }
            }
        }
    }

    static func isRunning(_ s: MediaSource) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: s.bundleID).isEmpty
    }

    private func apply(_ snap: Snapshot?) {
        guard !frozen else { return }
        guard let snap, let newTrack = snap.track else {
            if track != nil || isPlaying || source != nil {
                track = nil; isPlaying = false; source = snap?.source
                artwork = nil; artworkKey = nil
            }
            return
        }
        let now = Date()
        // Komut sürerken (en fazla 3 sn) ya da komut bitmeden başlamış okuma: eski bilgi, tamamen yok say.
        if commandsInFlight > 0, now.timeIntervalSince(lastCommandStartAt) < 3 { return }
        if snap.startedAt < lastCommandDoneAt { return }
        if let exp = expectedPlaying {
            if now < expectUntil, snap.isPlaying != exp, snap.track?.id == track?.id { refresh(after: 0.2); return }
            expectedPlaying = nil
        }
        let trackChanged = newTrack.id != track?.id
        let previousTrackID = track?.id
        if source != snap.source { source = snap.source }
        if track != newTrack { track = newTrack }
        if trackChanged {
            loadTrackOffset(newTrack.id)
            // Geçişte bilgiler yarım gelmiş olabilir: kısa süre sonra bir kez daha oku.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.refresh() }
        }

        // Konum takibi: yerel saat akar; oynatıcıdan okunan değerler yalnızca ortanca hatayla, yumuşakça
        // düzeltir. Tek tek okumalardaki gürültü (AppleScript gecikmesi) sözleri ileri-geri zıplatmaz.
        // Sarmadan önce (ya da hemen ardından, oynatıcı henüz yeni konumu bildirmeden) okunan konum eskidir.
        // Sarma komutu oynatıcıda henüz bitmediyse ya da okuma ondan önce yapıldıysa konum eskidir.
        let seekPending = lastSeekDoneAt < lastSeekAt
        let staleAfterSeek = !trackChanged && (seekPending || snap.sampledAt < lastSeekDoneAt.addingTimeInterval(0.05))
            || !trackChanged && snap.sampledAt < lastSeekAt.addingTimeInterval(0.35)
            || (!trackChanged && now.timeIntervalSince(lastSeekAt) < 1.5
                && abs(snap.position + now.timeIntervalSince(snap.sampledAt) - currentPosition(at: now)) > 1.0)
        let actual = snap.position + (snap.isPlaying ? now.timeIntervalSince(snap.sampledAt) : 0)
        let predicted = currentPosition(at: now)
        let err = actual - predicted
        if staleAfterSeek {
            // Eski okuma: yok say, yerel saat akmaya devam etsin.
        } else if !trackChanged, !snap.isPlaying, !isPlaying, abs(err) < 0.35 {
            // Duraklatılmışken küçük farklar sözleri geri-ileri oynatmasın.
        } else if trackChanged || snap.isPlaying != isPlaying || !snap.isPlaying || abs(err) > 1.0 {
            // Şarkı değişti, durdu/başladı ya da ileri-geri sarıldı: doğrudan eşitle.
            position = snap.position
            positionDate = snap.sampledAt
            positionErrors.removeAll()
        } else {
            positionErrors.append(err)
            if positionErrors.count > 5 { positionErrors.removeFirst() }
            let sorted = positionErrors.sorted()
            let median = sorted[sorted.count / 2]
            // En az 3 okuma birikince ve fark anlamlıysa farkın yarısı kadar düzelt (kayma 50 ms'nin altında kalır).
            // Ortanca fark 30 ms'yi geçerse farkın %70'i kadar düzelt: hata hızla 20 ms'nin altına iner,
            // tek tek gürültülü okumalar yine sözleri zıplatmaz.
            if positionErrors.count >= 3, abs(median) > 0.03 {
                let step = max(-0.25, min(0.25, median * 0.7))
                position = predicted + step
                positionDate = now
                positionErrors = positionErrors.map { $0 - step }
            }
        }
        if isPlaying != snap.isPlaying { isPlaying = snap.isPlaying }
        if now > modesHoldUntil {
            if shuffle != snap.shuffle { shuffle = snap.shuffle }
            var mode = snap.repeatMode
            if snap.source == .spotify {
                if mode == .off { spotifyRepeatOne = false }          // Spotify'da kapatıldı
                else if spotifyRepeatOne { mode = .one }
            }
            if repeatMode != mode { repeatMode = mode }
        }
        handleSpotifyRepeatOne(trackChanged: trackChanged, previousTrackID: previousTrackID)

        // Kapak anahtarı adı ve kapak adresini de içerir: Spotify geçişte kimliği önce, kapağı sonra
        // güncellerse yeni şarkıda eski kapak takılı kalmaz.
        let key = "\(snap.source.rawValue):\(newTrack.id):\(newTrack.title):\(newTrack.artworkURL ?? "")"
        if key != artworkKey {
            artworkKey = key
            loadArtwork(for: snap.source, track: newTrack, key: key)
        }
    }

    private func fetch(_ source: MediaSource) -> Snapshot? {
        let script: String
        switch source {
        case .spotify:
            script = """
            tell application "Spotify"
                try
                    set t to current track
                    set sh to false
                    set rp to false
                    try
                        set sh to shuffling
                        set rp to repeating
                    end try
                    return {player state as string, name of t, artist of t, album of t, artwork url of t, duration of t, player position, id of t, sh, rp}
                on error
                    return {"stopped"}
                end try
            end tell
            """
        case .music:
            script = """
            tell application "Music"
                try
                    set t to current track
                    set sh to false
                    set rp to "off"
                    try
                        set sh to shuffle enabled
                        set rp to (song repeat as string)
                    end try
                    return {player state as string, name of t, artist of t, album of t, "", duration of t, player position, (persistent ID of t) as string, sh, rp}
                on error
                    return {"stopped"}
                end try
            end tell
            """
        }
        let t0 = Date()
        guard let d = run(script), d.numberOfItems >= 1 else { return nil }
        let sampledAt = t0.addingTimeInterval(Date().timeIntervalSince(t0) / 2)
        let state = d.atIndex(1)?.stringValue ?? "stopped"
        guard d.numberOfItems >= 8 else { return Snapshot(source: source, track: nil, isPlaying: false, position: 0) }

        var duration = d.atIndex(6)?.doubleValue ?? 0
        if source == .spotify { duration /= 1000 }   // Spotify milisaniye döndürür
        let track = TrackInfo(
            id: d.atIndex(8)?.stringValue ?? UUID().uuidString,
            title: d.atIndex(2)?.stringValue ?? "Bilinmeyen",
            artist: d.atIndex(3)?.stringValue ?? "",
            album: d.atIndex(4)?.stringValue ?? "",
            artworkURL: d.atIndex(5)?.stringValue,
            duration: duration
        )
        var shuffle = false
        var repeatMode = RepeatMode.off
        if d.numberOfItems >= 10 {
            shuffle = d.atIndex(9)?.booleanValue ?? false
            if source == .spotify {
                repeatMode = (d.atIndex(10)?.booleanValue ?? false) ? .all : .off
            } else {
                repeatMode = RepeatMode(rawValue: d.atIndex(10)?.stringValue ?? "off") ?? .off
            }
        }
        return Snapshot(source: source, track: track, isPlaying: state == "playing",
                        position: d.atIndex(7)?.doubleValue ?? 0, shuffle: shuffle, repeatMode: repeatMode,
                        sampledAt: sampledAt, startedAt: t0)
    }

    @discardableResult
    private func run(_ source: String) -> NSAppleEventDescriptor? {
        let script: NSAppleScript
        if let cached = compiled[source] {
            script = cached
        } else {
            guard let s = NSAppleScript(source: source) else { return nil }
            var err: NSDictionary?
            s.compileAndReturnError(&err)
            compiled[source] = s
            script = s
        }
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        return error == nil ? result : nil
    }

    // MARK: - Albüm kapağı

    private func loadArtwork(for source: MediaSource, track: TrackInfo, key: String) {
        let finish: (NSImage?) -> Void = { [weak self] image in
            DispatchQueue.main.async {
                guard let self, self.artworkKey == key else { return }
                withAnimation(.easeInOut(duration: 0.35)) {
                    self.artwork = image
                    if let image, let c = Self.vibrantAverageColor(of: image) { self.artworkColor = c }
                }
            }
        }
        switch source {
        case .spotify:
            guard let s = track.artworkURL, let url = URL(string: s) else { finish(nil); return }
            URLSession.shared.dataTask(with: url) { data, _, _ in
                finish(data.flatMap(NSImage.init(data:)))
            }.resume()
        case .music:
            queue.async { [weak self] in
                let d = self?.run("tell application \"Music\" to get raw data of artwork 1 of current track")
                finish(d.flatMap { NSImage(data: $0.data) })
            }
        }
    }

    /// Kapağın ortalama rengini alır ve koyu arka planda parlayacak şekilde canlandırır.
    static func vibrantAverageColor(of image: NSImage) -> Color? {
        guard let tiff = image.tiffRepresentation, let ci = CIImage(data: tiff),
              let filter = CIFilter(name: "CIAreaAverage", parameters: [
                kCIInputImageKey: ci, kCIInputExtentKey: CIVector(cgRect: ci.extent)
              ]),
              let output = filter.outputImage else { return nil }
        var px = [UInt8](repeating: 0, count: 4)
        CIContext(options: [.workingColorSpace: NSNull()])
            .render(output, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                    format: .RGBA8, colorSpace: nil)
        let base = NSColor(red: CGFloat(px[0]) / 255, green: CGFloat(px[1]) / 255, blue: CGFloat(px[2]) / 255, alpha: 1)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        base.usingColorSpace(.deviceRGB)?.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return Color(hue: Double(h), saturation: Double(min(1, s * 1.35 + 0.1)), brightness: Double(max(0.82, b)))
    }

    /// Ölçüm aracı için: oynatıcıya dokunmadan sarma.
    func demoSeek(to seconds: Double) {
        lastSeekAt = Date()
        lastSeekDoneAt = lastSeekAt
        position = seconds; positionDate = Date()
    }

    /// Yalnızca anlık görüntü (snapshot) modu için.
    func injectDemo(track: TrackInfo, artwork: NSImage?, playing: Bool, position: Double) {
        timer?.invalidate()
        frozen = true
        source = .spotify
        self.track = track
        self.artwork = artwork
        if let artwork, let c = Self.vibrantAverageColor(of: artwork) { artworkColor = c }
        isPlaying = playing
        self.position = position
        positionDate = Date()
    }

    // MARK: - Kontroller

    func togglePlayPause() {
        position = currentPosition(); positionDate = Date()
        positionErrors.removeAll()
        isPlaying.toggle()
        expectedPlaying = isPlaying
        expectUntil = Date().addingTimeInterval(1.5)
        send("playpause")
    }

    func nextTrack() { userSkipAt = Date(); send("next track") }

    /// Karıştır aç/kapat.
    func toggleShuffle() {
        guard let source else { return }
        shuffle.toggle()
        modesHoldUntil = Date().addingTimeInterval(2)
        send(source == .spotify ? "set shuffling to \(shuffle)" : "set shuffle enabled to \(shuffle)")
    }

    /// Tekrar (Spotify ve Apple Müzik gibi): kapalı → listeyi tekrarla → şarkıyı tekrarla → kapalı.
    func cycleRepeat() {
        guard let source else { return }
        switch repeatMode {
        case .off: repeatMode = .all
        case .all: repeatMode = .one
        case .one: repeatMode = .off
        }
        modesHoldUntil = Date().addingTimeInterval(2)
        if source == .spotify {
            spotifyRepeatOne = repeatMode == .one
            send("set repeating to \(repeatMode != .off)")
            handleSpotifyRepeatOne(trackChanged: false, previousTrackID: nil)
        } else {
            send("set song repeat to \(repeatMode.rawValue)")
        }
    }
    func previousTrack() { userSkipAt = Date(); send("previous track") }

    /// Spotify'da "şarkıyı tekrarla": şarkı bitmeden hemen önce başa sarar. Bu an kaçırılır ve Spotify
    /// kendiliğinden sonraki şarkıya geçerse (kullanıcı atlamadıysa) bir önceki şarkıya geri döner.
    private func handleSpotifyRepeatOne(trackChanged: Bool, previousTrackID: String?) {
        loopWork?.cancel()
        loopWork = nil
        guard source == .spotify, repeatMode == .one, spotifyRepeatOne, let t = track else { return }
        let now = Date()
        if trackChanged, previousTrackID != nil,
           now.timeIntervalSince(userSkipAt) > 3, now.timeIntervalSince(lastLoopAt) > 3 {
            lastLoopAt = now
            send("previous track")
            return
        }
        guard isPlaying, t.duration > 2 else { return }
        let remaining = t.duration - currentPosition(at: now)
        guard remaining < 6 else { return }
        let w = DispatchWorkItem { [weak self] in
            guard let self, self.source == .spotify, self.repeatMode == .one, self.isPlaying,
                  self.track?.id == t.id else { return }
            self.lastLoopAt = Date()
            self.seek(to: 0)
        }
        loopWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, remaining - 0.3), execute: w)
    }

    /// Son sarma anı: ondan önce başlamış sorguların eski konumu sözleri geri atmasın.
    private var lastSeekAt = Date.distantPast

    func seek(to seconds: Double) {
        lastSeekAt = Date()
        positionErrors.removeAll()
        position = seconds; positionDate = Date()
        let seekAt = lastSeekAt
        send("set player position to \(String(format: "%.2f", seconds))") { [weak self] in
            // Yalnızca en son sarma tamamlanınca: araya giren eski okumalar artık yok sayılmaz.
            guard let self, self.lastSeekAt == seekAt else { return }
            self.lastSeekDoneAt = Date()
        }
    }

    private func send(_ command: String, done: (() -> Void)? = nil) {
        guard !frozen, let source, Self.isRunning(source) else { done?(); return }
        let script = "tell application \"\(source.scriptName)\" to \(command)"
        commandsInFlight += 1
        lastCommandStartAt = Date()
        commandQueue.async { [weak self] in
            var err: NSDictionary?
            NSAppleScript(source: script)?.executeAndReturnError(&err)
            DispatchQueue.main.async {
                if let self {
                    self.commandsInFlight = max(0, self.commandsInFlight - 1)
                    self.lastCommandDoneAt = Date()
                }
                done?()
                self?.refresh(after: 0.12)
            }
        }
    }

    func openPlayer(_ s: MediaSource? = nil) {
        let target = s ?? source ?? .spotify
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: target.bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        refresh(after: 1.5)
    }

    static func isInstalled(_ s: MediaSource) -> Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: s.bundleID) != nil
    }
}
