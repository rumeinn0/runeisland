import Combine
import Foundation

struct LyricWord: Equatable {
    let text: String
    let start: Double
    let end: Double
}

struct LyricLine: Identifiable, Equatable {
    let id: Int
    let time: Double
    /// Satırın söylenmesinin bittiği tahmini an.
    let end: Double
    let text: String
    /// Kelime kelime zamanlama. `exactWords` doğruysa kaynaktan gelir, değilse satır süresine göre tahmin edilir.
    let words: [LyricWord]
    let exactWords: Bool

    /// Verilen anda bu satırın ne kadarının söylendiği (0…1), harf sayısına göre.
    func progress(at t: Double) -> Double {
        guard t > time else { return 0 }
        guard t < end else { return 1 }
        return (t - time) / max(0.01, end - time)
    }

    /// Kelimenin söylenme oranı (0…1).
    func wordProgress(_ i: Int, at t: Double) -> Double {
        guard words.indices.contains(i) else { return 0 }
        let w = words[i]
        if t <= w.start { return 0 }
        if t >= w.end { return 1 }
        return (t - w.start) / max(0.01, w.end - w.start)
    }
}

/// Çalan şarkının sözlerini LRCLIB'den (lrclib.net — ücretsiz, açık söz veritabanı) getirir.
/// Zamanlı (LRC) söz varsa satır satır senkron gösterilir; yoksa düz metin gösterilir.
/// Gönderilen tek bilgi: şarkı adı, sanatçı, albüm ve süre.
final class LyricsService: ObservableObject {
    enum State: Equatable { case idle, loading, synced, plain, notFound }

    @Published private(set) var state: State = .idle
    @Published private(set) var lines: [LyricLine] = []
    @Published private(set) var plainText: String = ""
    @Published private(set) var trackKey: String?
    /// Şu anki sözler kullanıcının kendi eklediği sözler mi?
    @Published private(set) var isCustom = false
    private var trackDuration: Double = 0

    /// Bulunan sözler (bellekte). Kalıcı kopyası LyricsDiskCache'te.
    private var cache: [String: (lines: [LyricLine], plain: String)] = [:]
    /// Sözü olmadığı kesinleşen şarkılar: bir süre yeniden sorulmaz (ağ hatası burada TUTULMAZ).
    private var misses: [String: Date] = [:]
    private var tasks: [URLSessionDataTask] = []
    /// Yüklenen şarkının kimliği: anahtar + ad + sanatçı. Spotify şarkı değişirken kimliği önce, adı
    /// sonra güncelleyebiliyor; ad değişince sözler doğru şarkı için yeniden aranır.
    private var identity: String?
    private var retryWork: DispatchWorkItem?
    private var retries = 0
    /// Son aramanın bilgileri ("Yanlış sözler" ile yeniden aramak için).
    private var lastQuery: (title: String, artist: String, album: String, duration: Double, song: String)?

    // MARK: Yanlış sözler

    private static let rejectedKey = "rejectedLyrics"
    /// Kullanıcının "yanlış" dediği sözlerin parmak izleri (şarkı anahtarı → izler). Bir daha seçilmezler.
    private static var rejected: [String: [String]] {
        get { UserDefaults.standard.dictionary(forKey: rejectedKey) as? [String: [String]] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: rejectedKey) }
    }

    /// Söz metninin kalıcı parmak izi (yalnızca harfler; zaman etiketleri ve boşluklar önemsiz).
    static func fingerprint(_ text: String) -> String {
        let n = normalize(text)
        var h: UInt64 = 1469598103934665603
        for b in n.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return String(h, radix: 36)
    }

    private static func fingerprint(of j: [String: Any]) -> String {
        let synced = parseLRC(j["syncedLyrics"] as? String ?? "")
        let text = synced.isEmpty ? (j["plainLyrics"] as? String ?? "") : synced.map(\.text).joined(separator: " ")
        return fingerprint(text)
    }

    /// Şu anki sözler çalan şarkıya ait değil: bunları bir daha seçme ve başka bir aday ara.
    func rejectCurrent() {
        guard !isCustom, let q = lastQuery, let id = identity else { return }
        let text = lines.isEmpty ? plainText : lines.map(\.text).joined(separator: " ")
        guard !text.isEmpty else { return }
        var r = Self.rejected
        r[q.song, default: []].append(Self.fingerprint(text))
        Self.rejected = r
        cache[q.song] = nil
        misses[q.song] = nil
        LyricsDiskCache.remove(q.song)
        state = .loading
        lines = []
        plainText = ""
        fetchOnline(title: q.title, artist: q.artist, album: q.album, duration: q.duration, id: id, song: q.song)
    }

    var canReject: Bool { !isCustom && (isSynced || state == .plain) }

    var isSynced: Bool { state == .synced && !lines.isEmpty }

    /// Görüntü testleri / README için örnek sözler (ağa gitmez, gerçek şarkı sözü kullanılmaz).
    func injectDemo(lines: [LyricLine], key: String, title: String = "Midnight Drive", artist: String = "Aurora Lane") {
        tasks.forEach { $0.cancel() }; tasks.removeAll()
        retryWork?.cancel()
        trackKey = key
        identity = Self.identity(key, title, artist)
        isCustom = false
        self.lines = lines
        plainText = lines.map(\.text).joined(separator: "\n")
        state = .synced
    }

    /// Şarkı değişir değişmez eski sözleri kaldır (yenisi gelene kadar yanlış söz görünmesin).
    func prepare(title: String, artist: String, key: String) {
        guard Self.identity(key, title, artist) != identity else { return }
        tasks.forEach { $0.cancel() }; tasks.removeAll()
        retryWork?.cancel()
        identity = nil
        trackKey = nil
        state = .loading
        lines = []
        plainText = ""
    }

    func load(title: String, artist: String, album: String, duration: Double, key: String) {
        let id = Self.identity(key, title, artist)
        guard id != identity else { return }
        identity = id
        retries = 0
        retryWork?.cancel()
        trackKey = key
        trackDuration = duration
        tasks.forEach { $0.cancel() }; tasks.removeAll()
        // Kullanıcının kendi eklediği sözler her zaman önceliklidir.
        if let custom = CustomLyricsStore.load(key) {
            isCustom = true
            apply(Self.parseLRC(custom), "")
            return
        }
        isCustom = false
        let song = LyricsDiskCache.songKey(title: title, artist: artist)
        lastQuery = (title, artist, album, duration, song)
        var plainOnly = false
        var hasSyncedHit = false
        if let hit = cache[song] {
            apply(hit.lines, hit.plain)
            plainOnly = hit.lines.isEmpty
            hasSyncedHit = !hit.lines.isEmpty
        } else if let saved = LyricsDiskCache.load(song, duration: duration) {
            // Daha önce bulunan sözler diskte: ağ olmasa da ya da kaynak yavaşsa da hemen gelir.
            let synced = Self.parseLRC(saved.synced)
            cache[song] = (synced, saved.plain)
            apply(synced, saved.plain)
            plainOnly = synced.isEmpty
            hasSyncedHit = !synced.isEmpty
        }
        // Senkronlu sözler varsa iş bitti; yalnızca düz metin varsa arkada senkronlusu da aranır.
        if hasSyncedHit { return }
        if let miss = misses[song], Date().timeIntervalSince(miss) < 20 * 60 {
            if !plainOnly { apply([], "") }
            return
        }
        if !plainOnly {
            state = .loading
            lines = []
            plainText = ""
        }
        fetchOnline(title: title, artist: artist, album: album, duration: duration, id: id, song: song)
    }

    private func fetchOnline(title: String, artist: String, album: String, duration: Double, id: String, song: String) {
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
        var g = URLComponents(string: "https://lrclib.net/api/get")!
        g.queryItems = [
            URLQueryItem(name: "track_name", value: Self.clean(title)),
            URLQueryItem(name: "artist_name", value: artist),
            URLQueryItem(name: "album_name", value: album),
            URLQueryItem(name: "duration", value: String(Int(duration.rounded())))
        ]
        var s = URLComponents(string: "https://lrclib.net/api/search")!
        s.queryItems = [URLQueryItem(name: "track_name", value: Self.clean(title)),
                        URLQueryItem(name: "artist_name", value: artist)]
        var q = URLComponents(string: "https://lrclib.net/api/search")!
        q.queryItems = [URLQueryItem(name: "q", value: "\(Self.clean(title)) \(artist)")]

        // Üç sorgu aynı anda gider (biri yavaşsa diğerleri beklemez). Hepsi dönünce en iyi aday seçilir:
        // senkronlu olan ve süresi çalan şarkıya en yakın olan (başka sürümün sözleri kayık olur).
        var found: [[String: Any]] = []
        var failed = false
        var remaining = 3
        let group = { [weak self] (list: [[String: Any]], networkError: Bool) in
            guard let self, id == self.identity else { return }
            found += list
            failed = failed || networkError
            remaining -= 1
            // Tam eşleşme (get) senkronluysa diğerlerini beklemeye gerek yok.
            if remaining > 0 {
                if let exact = list.first, exact["_exact"] != nil, Self.hasSynced(exact),
                   !(Self.rejected[song] ?? []).contains(Self.fingerprint(of: exact)),
                   Self.matches(exact, title: title, artist: artist, duration: duration, tolerance: 3) {
                    self.tasks.forEach { $0.cancel() }
                    self.tasks.removeAll()
                    remaining = -1
                    self.finish(song: song, json: exact)
                }
                return
            }
            guard remaining == 0 else { return }
            self.tasks.removeAll()
            if let best = self.best(found, title: title, artist: artist, duration: duration, song: song) {
                self.retries = 0
                self.finish(song: song, json: best)
            } else if failed {
                // Bağlantı sorunu: "söz yok" diye hatırlama, biraz sonra yeniden dene.
                if self.lines.isEmpty && self.plainText.isEmpty { self.apply([], "") }
                self.scheduleRetry(title: title, artist: artist, album: album, duration: duration, id: id, song: song)
            } else {
                self.misses[song] = Date()
                if self.plainText.isEmpty { self.apply([], "") }
            }
        }
        fetch(g.url!) { json, err in
            var j = json
            j?["_exact"] = true
            group(j.map { [$0] } ?? [], err)
        }
        fetchList(s.url!) { list, err in group(list ?? [], err) }
        fetchList(q.url!) { list, err in group(list ?? [], err) }
    }

    private static func hasSynced(_ j: [String: Any]) -> Bool {
        (j["syncedLyrics"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
    }
    private static func hasPlain(_ j: [String: Any]) -> Bool {
        (j["plainLyrics"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
    }

    private func best(_ list: [[String: Any]], title: String, artist: String, duration: Double, song: String) -> [String: Any]? {
        // Sözü boş (enstrümantal / eksik) ve kullanıcının "yanlış" dediği kayıtlar aday değil.
        let rejected = Set(Self.rejected[song] ?? [])
        let usable = list.filter { (Self.hasSynced($0) || Self.hasPlain($0)) && !rejected.contains(Self.fingerprint(of: $0)) }
        func score(_ j: [String: Any]) -> Double {
            let d = abs(((j["duration"] as? Double) ?? duration) - duration)
            let exactTitle = LyricsService.normalize(Self.clean(j["trackName"] as? String ?? "")) == LyricsService.normalize(Self.clean(title))
            return d - (Self.hasSynced(j) ? 100 : 0) - (exactTitle ? 1 : 0) - (j["_exact"] != nil ? 2 : 0)
        }
        // Önce sıkı (±4 sn), bulunamazsa biraz gevşek (±9 sn) süre toleransı. Daha fazlası başka bir
        // sürümün (ya da başka bir şarkının) sözleri demek.
        for tol in [4.0, 9.0] {
            let c = usable.filter { Self.matches($0, title: title, artist: artist, duration: duration, tolerance: tol) }
            if let b = c.min(by: { score($0) < score($1) }) { return b }
        }
        return nil
    }

    private func scheduleRetry(title: String, artist: String, album: String, duration: Double, id: String, song: String) {
        // Bağlantı gelene kadar şarkı çaldıkça denemeye devam (aralık en fazla 90 sn).
        let delay = [4.0, 12, 30, 90][min(retries, 3)]
        retries += 1
        let work = DispatchWorkItem { [weak self] in
            guard let self, id == self.identity, !self.isSynced else { return }
            if self.state != .plain { self.state = .loading }
            self.fetchOnline(title: title, artist: artist, album: album, duration: duration, id: id, song: song)
        }
        retryWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private static func identity(_ key: String, _ title: String, _ artist: String) -> String {
        "\(key)|\(normalize(title))|\(normalize(artist))"
    }

    /// Kullanıcının yazdığı ya da yapıştırdığı sözleri kaydeder. Zaman etiketi ([01:23.45]) varsa aynen,
    /// yoksa satırlar harf sayısına göre şarkının süresine otomatik dağıtılır.
    func saveCustom(_ text: String) {
        guard let key = trackKey else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { removeCustom(); return }
        let lrc = trimmed.range(of: #"\[\d{1,2}:\d{2}"#, options: .regularExpression) != nil
            ? trimmed : Self.autoTime(trimmed, duration: trackDuration)
        CustomLyricsStore.save(key, lrc)
        isCustom = true
        apply(Self.parseLRC(lrc), "")
    }

    /// Kendi sözlerini siler ve çevrimiçi sözlere geri döner.
    func removeCustom() {
        guard let key = trackKey else { return }
        CustomLyricsStore.remove(key)
        isCustom = false
        let k = key
        trackKey = nil
        identity = nil
        // Aynı şarkıyı yeniden yükle (çevrimiçi kaynaktan).
        pendingReload?(k)
    }
    /// Yeniden yükleme için görünüm modeli bağlar (şarkı bilgisi orada).
    var pendingReload: ((String) -> Void)?

    /// Düzenleyicide gösterilecek metin: kendi sözleri (zamanlarıyla) ya da düz söz.
    var editableText: String {
        if let key = trackKey, let custom = CustomLyricsStore.load(key) { return custom }
        if !plainText.isEmpty { return plainText }
        return lines.map(\.text).joined(separator: "\n")
    }

    /// Zamansız sözleri şarkıya yayar: girişte ~%7, sonda ~%6 boşluk; satır süresi harf sayısıyla orantılı.
    static func autoTime(_ text: String, duration: Double) -> String {
        let rows = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !rows.isEmpty else { return "" }
        let d = duration > 10 ? duration : Double(rows.count) * 3.5
        let start = d * 0.07, usable = d * 0.87
        let weights = rows.map { Double($0.count) + 8 }
        let total = weights.reduce(0, +)
        var t = start
        var out: [String] = []
        for (i, r) in rows.enumerated() {
            let m = Int(t / 60), s = t - Double(m * 60)
            out.append(String(format: "[%02d:%05.2f] %@", m, s, r))
            t += usable * weights[i] / total
        }
        return out.joined(separator: "\n")
    }

    func clear() {
        tasks.forEach { $0.cancel() }; tasks.removeAll()
        retryWork?.cancel()
        identity = nil
        trackKey = nil
        state = .idle
        lines = []
        plainText = ""
    }

    /// Verilen konumda söylenen satırın sırası.
    func index(at position: Double) -> Int? {
        guard isSynced else { return nil }
        // Satır çok az erken geçer; önceki satırın ışığı bu andan önce tamamlanmış olur.
        let t = position + 0.08
        var lo = 0, hi = lines.count - 1, found: Int? = nil
        while lo <= hi {
            let mid = (lo + hi) / 2
            if lines[mid].time <= t { found = mid; lo = mid + 1 } else { hi = mid - 1 }
        }
        return found
    }

    // MARK: - Ağ

    private func request(_ url: URL) -> URLRequest {
        var r = URLRequest(url: url, timeoutInterval: 20)
        r.setValue("RuneIsland/1.0 (macOS)", forHTTPHeaderField: "User-Agent")
        return r
    }

    /// Bağlantı hatası mı (zaman aşımı, sunucu hatası, çok istek)? 404 "söz yok" demektir, hata değildir.
    private static func isNetworkError(_ response: URLResponse?, _ error: Error?) -> Bool {
        if let error = error as? URLError, error.code == .cancelled { return false }
        if error != nil { return true }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        return code == 0 || code == 429 || code >= 500
    }

    private func fetch(_ url: URL, completion: @escaping ([String: Any]?, Bool) -> Void) {
        let t = URLSession.shared.dataTask(with: request(url)) { data, response, error in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            let json = ok ? data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } : nil
            let netErr = Self.isNetworkError(response, error)
            DispatchQueue.main.async { completion(json, netErr) }
        }
        tasks.append(t)
        t.resume()
    }

    private func fetchList(_ url: URL, completion: @escaping ([[String: Any]]?, Bool) -> Void) {
        let t = URLSession.shared.dataTask(with: request(url)) { data, response, error in
            let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [[String: Any]] }
            let netErr = Self.isNetworkError(response, error)
            DispatchQueue.main.async { completion(json, netErr) }
        }
        tasks.append(t)
        t.resume()
    }

    private func finish(song: String, json: [String: Any]) {
        let raw = json["syncedLyrics"] as? String ?? ""
        let synced = Self.parseLRC(raw)
        let plain = (json["plainLyrics"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        // Boş sonuç bellekte "bulundu" diye tutulmaz: yoksa uygulama açık kaldıkça bir daha aranmıyordu.
        if !synced.isEmpty || !plain.isEmpty {
            cache[song] = (synced, plain)
            LyricsDiskCache.save(song, synced: raw, plain: plain, duration: json["duration"] as? Double ?? 0)
        }
        apply(synced, plain)
    }

    private func apply(_ synced: [LyricLine], _ plain: String) {
        lines = synced
        plainText = plain
        state = !synced.isEmpty ? .synced : (!plain.isEmpty ? .plain : .notFound)
    }

    // MARK: - Ayrıştırma

    /// LRC metnini satırlara çevirir. Hem "[01:23.45] satır" hem de kelime zamanlı
    /// "[01:23.45] <01:23.45> kelime <01:23.90> kelime" (Enhanced LRC) biçimini destekler.
    static func parseLRC(_ text: String) -> [LyricLine] {
        struct Raw { var time: Double; var text: String; var timedWords: [(Double, String)] }
        var raws: [Raw] = []
        for rawLine in text.components(separatedBy: .newlines) {
            var line = Substring(rawLine)
            var times: [Double] = []
            while line.hasPrefix("["), let close = line.firstIndex(of: "]") {
                if let t = parseTime(line[line.index(after: line.startIndex)..<close]) { times.append(t) }
                line = line[line.index(after: close)...]
            }
            guard !times.isEmpty else { continue }

            // Kelime zaman etiketleri: <mm:ss.xx>
            var timedWords: [(Double, String)] = []
            var plain = ""
            if line.contains("<") {
                var rest = line
                var currentTime: Double?
                while !rest.isEmpty {
                    if rest.hasPrefix("<"), let close = rest.firstIndex(of: ">") {
                        currentTime = parseTime(rest[rest.index(after: rest.startIndex)..<close])
                        rest = rest[rest.index(after: close)...]
                    } else {
                        let next = rest.firstIndex(of: "<") ?? rest.endIndex
                        let chunk = String(rest[..<next])
                        plain += chunk
                        let trimmed = chunk.trimmingCharacters(in: .whitespaces)
                        if let ct = currentTime, !trimmed.isEmpty {
                            for (k, w) in trimmed.split(separator: " ").enumerated() {
                                timedWords.append((ct + Double(k) * 0.01, String(w)))
                            }
                        }
                        rest = rest[next...]
                    }
                }
            } else {
                plain = String(line)
            }
            let words = plain.trimmingCharacters(in: .whitespaces)
            for t in times { raws.append(Raw(time: t, text: words.isEmpty ? "♪" : words, timedWords: timedWords)) }
        }
        raws.sort { $0.time < $1.time }

        // Şarkının kendi hızı: art arda gelen satırlarda "harf / satır süresi" oranlarının ortancası.
        // Yavaş şarkıda bu oran düşer → ışık yavaş ilerler; hızlı şarkıda tersi.
        var rates: [Double] = []
        for i in 0..<max(0, raws.count - 1) {
            let gap = raws[i + 1].time - raws[i].time
            let chars = Double(raws[i].text.count)
            if raws[i].text != "♪", chars >= 4, gap > 0.8, gap < 12 { rates.append(chars / gap) }
        }
        let slotRate: Double = {
            guard rates.count >= 4 else { return 8.5 }
            let s = rates.sorted()
            return max(3.0, min(20, s[s.count / 2]))
        }()

        return raws.enumerated().map { i, r in
            let next = i + 1 < raws.count ? raws[i + 1].time : r.time + 6
            let chars = Double(r.text.count)
            let gap = next - r.time
            // Bu şarkının hızında satırın söylenme süresi (satır aralığının ~%88'i söylenir).
            let estimated = max(0.8, chars / slotRate * 0.88)
            // Sonraki satır yakınsa ışık satırın tamamına yayılır ve geçişten hemen önce biter;
            // arada uzun bir müzik varsa şarkının kendi hızına göre biter.
            let end: Double = gap <= estimated * 1.45
                ? r.time + max(0.4, gap - 0.15)
                : r.time + estimated * 1.1

            var words: [LyricWord] = []
            let exact = r.timedWords.count >= 2
            if exact {
                for (k, w) in r.timedWords.enumerated() {
                    let wEnd = k + 1 < r.timedWords.count ? r.timedWords[k + 1].0 : end
                    words.append(LyricWord(text: w.1, start: w.0, end: max(w.0 + 0.05, wEnd)))
                }
            } else {
                let parts = r.text.split(separator: " ").map(String.init)
                // Harf sayısına göre; şarkıcılar satırın son kelimesini genelde uzatır.
                var weights = parts.map { Double($0.count) + 1.5 }
                if weights.count > 1 { weights[weights.count - 1] *= 1.45 }
                let total = max(1, weights.reduce(0, +))
                var cursor = r.time
                for (k, p) in parts.enumerated() {
                    let d = (end - r.time) * weights[k] / total
                    words.append(LyricWord(text: p, start: cursor, end: cursor + d))
                    cursor += d
                }
            }
            return LyricLine(id: i, time: r.time, end: exact ? max(end, words.last?.end ?? end) : end,
                             text: r.text, words: words, exactWords: exact)
        }
    }

    private static func parseTime(_ tag: Substring) -> Double? {
        let parts = tag.split(separator: ":")
        guard parts.count == 2, let m = Double(parts[0]),
              let s = Double(parts[1].replacingOccurrences(of: ",", with: ".")) else { return nil }
        return m * 60 + s
    }

    /// Harf dışını atar, küçük harfe ve aksansız biçime çevirir ("Şımarık" → "simarik").
    static func normalize(_ s: String) -> String {
        let folded = s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en"))
            .replacingOccurrences(of: "ı", with: "i")
        return String(folded.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init))
    }

    /// Sonucun çalan şarkıyla aynı olup olmadığı: ad, sanatçı ve süre birlikte uymalı.
    static func matches(_ j: [String: Any], title: String, artist: String, duration: Double, tolerance: Double = 6) -> Bool {
        let wantTitle = normalize(clean(title))
        let gotTitle = normalize(clean(j["trackName"] as? String ?? ""))
        guard !wantTitle.isEmpty, !gotTitle.isEmpty else { return false }
        if wantTitle != gotTitle {
            // Önek eşleşmesi yalnızca adların büyük kısmı ortaksa: "Love" ≠ "Love Story", ama
            // "Bohemian Rhapsody" ≈ "Bohemian Rhapsody Remastered".
            let short = min(wantTitle.count, gotTitle.count), long = max(wantTitle.count, gotTitle.count)
            let prefix = gotTitle.hasPrefix(wantTitle) || wantTitle.hasPrefix(gotTitle)
            guard prefix, short >= 5, Double(short) / Double(long) >= 0.6 else { return false }
        }
        // Sanatçılardan en az biri ortak olmalı ("A, B & C" / "A feat. B").
        func names(_ s: String) -> Set<String> {
            var t = s
            for sep in [" feat. ", " feat ", " ft. ", " & ", " x ", " X ", ";", " and ", " ve "] {
                t = t.replacingOccurrences(of: sep, with: ",")
            }
            return Set(t.split(separator: ",").map { normalize(String($0)) }.filter { !$0.isEmpty })
        }
        let want = names(artist), got = names(j["artistName"] as? String ?? "")
        let artistOK = want.isEmpty || !want.isDisjoint(with: got)
            || want.contains { w in got.contains { g in min(w.count, g.count) >= 4 && (g.contains(w) || w.contains(g)) } }
        guard artistOK else { return false }
        if duration > 0 {
            // Süresi bilinmeyen kayıt yalnızca tam eşleşme (get) ise kabul edilir.
            guard let d = j["duration"] as? Double, d > 0 else { return j["_exact"] != nil }
            if abs(d - duration) > tolerance { return false }
        }
        return true
    }

    /// "Şarkı - Remastered 2011" gibi ekleri temizler.
    static func clean(_ title: String) -> String {
        var t = title
        for sep in [" - ", " (feat", " [", " (Remaster", " (Live"] {
            if let r = t.range(of: sep) { t = String(t[..<r.lowerBound]) }
        }
        return t.trimmingCharacters(in: .whitespaces)
    }
}

/// Bulunan sözlerin kalıcı kopyası: ~/Library/Application Support/RuneIsland/lyrics-cache.json
/// Böylece bir kez bulunan şarkının sözleri ertesi gün de (kaynak yavaş ya da kapalı olsa bile) hemen gelir.
enum LyricsDiskCache {
    struct Entry: Codable { var synced: String; var plain: String; var duration: Double; var used: Date }

    private static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("RuneIsland", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("lyrics-cache.json")
    }
    private static var memory: [String: Entry]?
    private static var all: [String: Entry] {
        get {
            if let memory { return memory }
            let m = (try? JSONDecoder().decode([String: Entry].self, from: Data(contentsOf: url))) ?? [:]
            memory = m
            return m
        }
        set {
            memory = newValue
            let data = try? JSONEncoder().encode(newValue)
            DispatchQueue.global(qos: .utility).async { try? data?.write(to: url, options: .atomic) }
        }
    }

    /// Şarkı anahtarı: temizlenmiş ad + sanatçı (Spotify / Apple Müzik fark etmez).
    static func songKey(title: String, artist: String) -> String {
        "\(LyricsService.normalize(LyricsService.clean(title)))|\(LyricsService.normalize(artist))"
    }

    /// Ölçüm aracı (--lyrics-test) için: önbelleği atla, hep çevrimiçi ara.
    static var disabled = false

    static func load(_ key: String, duration: Double) -> Entry? {
        guard !disabled, var e = all[key] else { return nil }
        // Aynı adlı başka bir sürüm (canlı, uzun sürüm) olmasın.
        if duration > 0, e.duration > 0, abs(e.duration - duration) > 9 { return nil }
        e.used = Date()
        var a = all; a[key] = e; all = a
        return e
    }

    static func remove(_ key: String) {
        var a = all; a[key] = nil; all = a
    }

    static func save(_ key: String, synced: String, plain: String, duration: Double) {
        guard !disabled else { return }
        var a = all
        a[key] = Entry(synced: synced, plain: plain, duration: duration, used: Date())
        // En fazla 800 şarkı: en uzun süredir açılmayanlar silinir.
        if a.count > 800 {
            for (k, _) in a.sorted(by: { $0.value.used < $1.value.used }).prefix(a.count - 800) { a[k] = nil }
        }
        all = a
    }
}

/// Kullanıcının kendi eklediği sözler: ~/Library/Application Support/RuneIsland/custom-lyrics.json
enum CustomLyricsStore {
    private static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("RuneIsland", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("custom-lyrics.json")
    }
    private static var all: [String: String] {
        get { (try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))) ?? [:] }
        set { try? JSONEncoder().encode(newValue).write(to: url, options: .atomic) }
    }
    static func load(_ key: String) -> String? { all[key] }
    static func save(_ key: String, _ lrc: String) { var a = all; a[key] = lrc; all = a }
    static func remove(_ key: String) { var a = all; a[key] = nil; all = a }
}

/// O an söylenen satırı izler ve yalnızca satır değişince yayın yapar.
/// Böylece büyük söz listesi saniyede onlarca kez değil, sadece satır geçişlerinde yeniden çizilir.
final class LyricsLineTracker: ObservableObject {
    @Published private(set) var index: Int?
    /// Uzun bir ara müzikteyse: -1 = şarkı başı, i = i. satırdan sonraki ara. (Apple Music'teki "•••")
    @Published private(set) var interlude: Int?
    private var timer: Timer?
    private var lastPos: Double = -1

    /// Bu süreden uzun sözsüz aralarda noktalar görünür.
    static let interludeMinimum: Double = 4.5

    /// Satırdan sonraki (ya da i = -1 ise şarkı başındaki) ara: başlangıç ve bitiş.
    static func gap(after i: Int, in lines: [LyricLine]) -> (start: Double, end: Double)? {
        guard !lines.isEmpty else { return nil }
        if i < 0 { return lines[0].time > interludeMinimum ? (0.3, lines[0].time) : nil }
        guard i + 1 < lines.count else { return nil }
        let start = lines[i].end, end = lines[i + 1].time
        return end - start > interludeMinimum ? (start, end) : nil
    }

    private weak var lyrics: LyricsService?
    private weak var media: MediaController?
    private var precise: Timer?
    private var bag = Set<AnyCancellable>()

    init(lyrics: LyricsService, media: MediaController) {
        self.lyrics = lyrics
        self.media = media
        // Bir sonraki satırın başlayacağı ana tam isabetle kurulan tek seferlik zamanlayıcı + seyrek denetim
        // (sarma ve konum düzeltmeleri için). Boşta işlemci harcamaz, geçiş en fazla birkaç ms gecikir.
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.evaluate() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        // Konum, çalma durumu ya da sözler değişince hemen yeniden hesapla.
        media.$positionDate.combineLatest(media.$isPlaying, media.$trackOffset)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.evaluate() }
            .store(in: &bag)
        lyrics.$lines.receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.lastPos = -1; DispatchQueue.main.async { self?.evaluate() } }
            .store(in: &bag)
    }

    private func evaluate() {
        guard let lyrics, let media else { return }
        var pos = media.lyricsPosition()
        // Konum düzeltmelerindeki küçük geri kaymalar (≤ 0,6 sn) odağı bir satır geri atmasın.
        if media.isPlaying, pos < lastPos, lastPos - pos < 0.6 { pos = lastPos }
        lastPos = pos
        let i = lyrics.isSynced ? lyrics.index(at: pos) : nil
        if i != index { index = i }
        var gap: Int?
        if lyrics.isSynced {
            let k = i ?? -1
            if let g = Self.gap(after: k, in: lyrics.lines), pos >= g.start, pos < g.end { gap = k }
        }
        if gap != interlude { interlude = gap }
        scheduleNext(from: pos, lines: lyrics.lines, playing: media.isPlaying && lyrics.isSynced)
    }

    /// Bir sonraki olayın (satır başı ya da ara müzik başlangıcı) zamanına tek seferlik zamanlayıcı kurar.
    private func scheduleNext(from pos: Double, lines: [LyricLine], playing: Bool) {
        precise?.invalidate()
        precise = nil
        guard playing, !lines.isEmpty else { return }
        // index(at:) satırı 0,08 sn erken geçirir; olay zamanları da buna göre.
        var next = Double.infinity
        if let n = lines.first(where: { $0.time - 0.08 > pos + 0.001 }) { next = n.time - 0.08 }
        for i in -1..<lines.count {
            guard let g = Self.gap(after: i, in: lines) else { continue }
            if g.start > pos + 0.001 { next = min(next, g.start) }
            if g.end > pos + 0.001 { next = min(next, g.end) }
        }
        let wait = next - pos
        guard wait.isFinite, wait < 0.3 else { return }          // uzaksa seyrek denetim yakalar
        let t = Timer(timeInterval: max(0.001, wait + 0.002), repeats: false) { [weak self] _ in self?.evaluate() }
        t.tolerance = 0
        RunLoop.main.add(t, forMode: .common)
        precise = t
    }
}
