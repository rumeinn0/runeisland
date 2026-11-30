import Foundation

/// iPhone Saat uygulamasındaki gibi kronometre.
final class Stopwatch: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var accumulated: TimeInterval = 0
    @Published private(set) var startDate: Date?
    @Published private(set) var laps: [TimeInterval] = []

    var hasStarted: Bool { isRunning || accumulated > 0 }

    func elapsed(at date: Date = Date()) -> TimeInterval {
        accumulated + (startDate.map { date.timeIntervalSince($0) } ?? 0)
    }

    func toggle() { isRunning ? pause() : start() }

    func start() {
        guard !isRunning else { return }
        startDate = Date()
        isRunning = true
    }

    func pause() {
        guard isRunning else { return }
        accumulated = elapsed()
        startDate = nil
        isRunning = false
    }

    func reset() {
        pause()
        accumulated = 0
        laps.removeAll()
    }

    func lap() {
        guard isRunning else { return }
        laps.insert(elapsed(), at: 0)
    }

    /// "1:02,34" veya "12,34" biçimi
    static func format(_ t: TimeInterval, centiseconds: Bool = true) -> String {
        let total = max(0, t)
        let h = Int(total) / 3600
        let m = (Int(total) % 3600) / 60
        let s = Int(total) % 60
        let cs = Int((total - floor(total)) * 100)
        let base = h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
        return centiseconds ? base + String(format: ",%02d", cs) : base
    }
}
