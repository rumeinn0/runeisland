import AppKit
import UniformTypeIdentifiers

// MARK: - Geri sayım zamanlayıcısı

final class CountdownTimer: ObservableObject {
    enum PomodoroPhase { case focus, rest }

    @Published private(set) var duration: TimeInterval = 25 * 60
    @Published private(set) var endDate: Date?
    @Published private(set) var pausedRemaining: TimeInterval?
    /// Pomodoro: 25 dk odak → 5 dk mola (her 4 turda 15 dk), kendiliğinden döner.
    @Published private(set) var pomodoro = false
    @Published private(set) var phase: PomodoroPhase = .focus
    /// Tamamlanan odak turu sayısı.
    @Published private(set) var round = 0
    var onFinish: (() -> Void)?
    private var ticker: Timer?

    var isRunning: Bool { endDate != nil }
    var isActive: Bool { endDate != nil || pausedRemaining != nil }

    func remaining(at date: Date = Date()) -> TimeInterval {
        if let endDate { return max(0, endDate.timeIntervalSince(date)) }
        return pausedRemaining ?? duration
    }

    func progress(at date: Date = Date()) -> Double {
        duration > 0 ? 1 - remaining(at: date) / duration : 0
    }

    func setDuration(minutes: Double) {
        guard !isActive else { return }
        pomodoro = false
        duration = max(60, minutes * 60)
    }

    func startPomodoro() {
        cancel()
        pomodoro = true
        phase = .focus
        round = 0
        duration = 25 * 60
        start()
    }

    func start() {
        let r = pausedRemaining ?? duration
        endDate = Date().addingTimeInterval(r)
        pausedRemaining = nil
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
    }

    func pause() {
        guard let endDate else { return }
        pausedRemaining = max(0, endDate.timeIntervalSinceNow)
        self.endDate = nil
        ticker?.invalidate()
    }

    func toggle() { isRunning ? pause() : start() }

    func cancel() {
        endDate = nil
        pausedRemaining = nil
        ticker?.invalidate()
    }

    /// Pomodoro'yu tamamen kapatır.
    func stopPomodoro() {
        cancel()
        pomodoro = false
        phase = .focus
        round = 0
        duration = 25 * 60
    }

    private func tick() {
        guard let endDate, endDate.timeIntervalSinceNow <= 0 else { return }
        cancel()
        if pomodoro {
            // Bir sonraki evreye kendiliğinden geç; afiş hangi evreye geçildiğini söyler.
            if phase == .focus {
                round += 1
                phase = .rest
                duration = (round % 4 == 0 ? 15 : 5) * 60
            } else {
                phase = .focus
                duration = 25 * 60
            }
            start()
        }
        onFinish?()
    }

    static func format(_ t: TimeInterval) -> String {
        let s = Int(t.rounded(.up))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
                         : String(format: "%02d:%02d", s / 60, s % 60)
    }
}

// MARK: - Dosya rafı

struct ShelfItem: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    var name: String { url.lastPathComponent }
    var icon: NSImage { NSWorkspace.shared.icon(forFile: url.path) }
}

final class ShelfModel: ObservableObject {
    @Published private(set) var items: [ShelfItem] = []

    func add(_ urls: [URL]) {
        let new = urls.filter { u in !items.contains { $0.url == u } }.map { ShelfItem(url: $0) }
        items.append(contentsOf: new)
    }

    func remove(_ item: ShelfItem) { items.removeAll { $0.id == item.id } }
    func clear() { items.removeAll() }

    func airDrop(_ only: ShelfItem? = nil) {
        let urls = only.map { [$0.url] } ?? items.map(\.url)
        guard !urls.isEmpty, let service = NSSharingService(named: .sendViaAirDrop) else { return }
        NSApp.activate(ignoringOtherApps: true)
        service.perform(withItems: urls)
    }

    func reveal(_ item: ShelfItem) { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
    func open(_ item: ShelfItem) { NSWorkspace.shared.open(item.url) }
}

// MARK: - Pano geçmişi

struct ClipItem: Identifiable, Equatable {
    var id = UUID()
    var text: String?
    var image: NSImage?
    var date = Date()
    /// Sabitlenen öğeler süre / sayı sınırına takılmaz, hep listenin başında durur.
    var pinned = false
    /// Görselin diskteki dosyası (Application Support/RuneIsland/Clipboard).
    var imageFile: String?

    static func == (a: ClipItem, b: ClipItem) -> Bool {
        a.id == b.id && a.pinned == b.pinned && a.date == b.date
    }

    enum Kind { case text, link, color, code, image }
    var kind: Kind {
        if image != nil || imageFile != nil { return .image }
        let t = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if t.range(of: #"^(https?://|www\.)\S+$"#, options: [.regularExpression, .caseInsensitive]) != nil { return .link }
        if t.range(of: #"^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$"#, options: .regularExpression) != nil { return .color }
        if t.contains("{") && t.contains("}") || t.contains("func ") || t.contains("=>") || t.hasPrefix("$ ") { return .code }
        return .text
    }
}

/// Pano geçmişi: uygulama kapansa da saklanır (30 gün, en fazla 300 öğe; sabitlenenler hep kalır).
final class ClipboardWatcher: ObservableObject {
    @Published private(set) var history: [ClipItem] = []
    @Published private(set) var lastCopiedID: UUID?
    var isEnabled = true
    private var changeCount = NSPasteboard.general.changeCount
    private var ignoreNext = false
    private var timer: Timer?
    private var saveWork: DispatchWorkItem?
    private let io = DispatchQueue(label: "island.clipboard.io", qos: .utility)

    static let maxItems = 300
    static let maxImages = 40
    static let keepDays = 30.0

    private static var dir: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("RuneIsland/Clipboard", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    private struct Record: Codable {
        var id: UUID; var text: String?; var imageFile: String?; var date: Date; var pinned: Bool
    }

    /// Ölçüm / görüntü testleri: diskteki gerçek geçmişe dokunma.
    static var persistenceDisabled = false

    init() {
        if !Self.persistenceDisabled { load() }
        timer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in self?.poll() }
    }

    private func poll() {
        let pb = NSPasteboard.general
        guard pb.changeCount != changeCount else { return }
        changeCount = pb.changeCount
        if ignoreNext { ignoreNext = false; return }
        guard isEnabled else { return }
        // Parola yöneticilerinin gizli işaretlediği öğeleri kaydetme.
        let types = pb.types ?? []
        if types.contains(NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")) ||
            types.contains(NSPasteboard.PasteboardType("org.nspasteboard.TransientType")) { return }

        var item: ClipItem?
        if let s = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
            let text = String(s.prefix(5000))
            // Aynı metin daha önce kopyalandıysa yenisini eklemek yerine onu en üste taşı.
            if let i = history.firstIndex(where: { $0.text == text }) {
                var old = history.remove(at: i)
                old.date = Date()
                insert(old)
                return
            }
            item = ClipItem(text: text)
        } else if let img = NSImage(pasteboard: pb) {
            var it = ClipItem(image: img)
            let name = "\(it.id.uuidString).png"
            it.imageFile = name
            let url = Self.dir.appendingPathComponent(name)
            io.async {
                guard let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
                      let png = rep.representation(using: .png, properties: [:]) else { return }
                try? png.write(to: url, options: .atomic)
            }
            item = it
        }
        guard let item else { return }
        insert(item)
    }

    /// Sabitlenenler başta, sonra en yeniler.
    private func insert(_ item: ClipItem) {
        let pinnedCount = history.prefix { $0.pinned }.count
        history.insert(item, at: item.pinned ? 0 : pinnedCount)
        trim()
        scheduleSave()
    }

    private func trim() {
        let cutoff = Date().addingTimeInterval(-Self.keepDays * 86400)
        var images = 0
        var kept: [ClipItem] = []
        var dropped: [ClipItem] = []
        for it in history {
            if it.pinned { kept.append(it); continue }
            let isImage = it.imageFile != nil || it.image != nil
            if isImage { images += 1 }
            if it.date < cutoff || kept.count >= Self.maxItems || (isImage && images > Self.maxImages) {
                dropped.append(it)
            } else {
                kept.append(it)
            }
        }
        if !dropped.isEmpty { history = kept; deleteFiles(of: dropped) }
    }

    private func deleteFiles(of items: [ClipItem]) {
        let files = items.compactMap(\.imageFile)
        guard !files.isEmpty else { return }
        let d = Self.dir
        io.async { for f in files { try? FileManager.default.removeItem(at: d.appendingPathComponent(f)) } }
    }

    // MARK: Kalıcılık

    private func load() {
        let d = Self.dir
        guard let data = try? Data(contentsOf: d.appendingPathComponent("history.json")),
              let recs = try? JSONDecoder().decode([Record].self, from: data) else { return }
        history = recs.map { r in
            var it = ClipItem(id: r.id, text: r.text, date: r.date, pinned: r.pinned, imageFile: r.imageFile)
            if let f = r.imageFile { it.image = NSImage(contentsOf: d.appendingPathComponent(f)) }
            return it
        }.filter { $0.text != nil || $0.image != nil }
        trim()
    }

    private func scheduleSave() {
        guard !Self.persistenceDisabled else { return }
        saveWork?.cancel()
        let recs = history.map { Record(id: $0.id, text: $0.text, imageFile: $0.imageFile, date: $0.date, pinned: $0.pinned) }
        let url = Self.dir.appendingPathComponent("history.json")
        let w = DispatchWorkItem { [io] in
            io.async { try? JSONEncoder().encode(recs).write(to: url, options: .atomic) }
        }
        saveWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: w)
    }

    // MARK: İşlemler

    func copy(_ item: ClipItem) {
        let pb = NSPasteboard.general
        pb.clearContents()
        if let t = item.text { pb.setString(t, forType: .string) }
        else if let i = item.image { pb.writeObjects([i]) }
        ignoreNext = true
        lastCopiedID = item.id
        // Kopyalanan öğeyi (sabit değilse) en üste taşı.
        if !item.pinned, let i = history.firstIndex(where: { $0.id == item.id }) {
            var it = history.remove(at: i)
            it.date = Date()
            insert(it)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in
            if self?.lastCopiedID == item.id { self?.lastCopiedID = nil }
        }
    }

    /// Görüntü testleri için örnek geçmiş.
    func injectDemo(_ items: [ClipItem]) { timer?.invalidate(); history = items }

    func togglePin(_ item: ClipItem) {
        guard let i = history.firstIndex(where: { $0.id == item.id }) else { return }
        var it = history.remove(at: i)
        it.pinned.toggle()
        insert(it)
    }

    func remove(_ item: ClipItem) {
        history.removeAll { $0.id == item.id }
        deleteFiles(of: [item])
        scheduleSave()
    }

    /// Sabitlenenler hariç hepsini siler.
    func clear() {
        let dropped = history.filter { !$0.pinned }
        history.removeAll { !$0.pinned }
        deleteFiles(of: dropped)
        scheduleSave()
    }
}
