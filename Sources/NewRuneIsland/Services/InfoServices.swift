import AppKit
import EventKit
import CoreLocation
import IOBluetooth

// MARK: - Takvim

struct UpcomingEvent: Equatable {
    var id: String
    var title: String
    var start: Date
    var end: Date
    var color: NSColor?
    var location: String?

    var timeText: String {
        let f = DateFormatter()
        f.locale = L10n.locale
        f.dateFormat = Calendar.current.isDateInToday(start) ? "HH:mm" : "EEE HH:mm"
        return f.string(from: start)
    }

    var relativeText: String {
        let mins = Int(start.timeIntervalSinceNow / 60)
        if mins <= 0 { return L10n.t(.now) }
        if mins < 60 { return L10n.f(.minutesLater, mins) }
        return timeText
    }
}

final class CalendarService: ObservableObject {
    @Published private(set) var nextEvent: UpcomingEvent?
    /// Bugünün kalan etkinlikleri (en fazla 4).
    @Published private(set) var todayEvents: [UpcomingEvent] = []
    /// 10 dakika içinde başlayacak etkinlik: adada geri sayım olarak görünür.
    @Published private(set) var soonEvent: UpcomingEvent?
    @Published private(set) var authorized = false
    var onReminder: ((UpcomingEvent) -> Void)?

    private let store = EKEventStore()
    private var timer: Timer?
    private var reminded: Set<String> = []

    init() {
        updateAuthorization()
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            self?.refresh()
        }
        timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in self?.refresh() }
        refresh()
    }

    private func updateAuthorization() {
        let status = EKEventStore.authorizationStatus(for: .event)
        authorized = status == .fullAccess
    }

    func requestAccess() {
        store.requestFullAccessToEvents { [weak self] _, _ in
            DispatchQueue.main.async {
                self?.updateAuthorization()
                self?.refresh()
            }
        }
    }

    private var demoMode = false

    func refresh() {
        guard !demoMode else { return }
        updateAuthorization()
        guard authorized else {
            if nextEvent != nil { nextEvent = nil }
            if !todayEvents.isEmpty { todayEvents = [] }
            if soonEvent != nil { soonEvent = nil }
            return
        }
        let now = Date()
        let predicate = store.predicateForEvents(withStart: now.addingTimeInterval(-60),
                                                 end: now.addingTimeInterval(24 * 3600), calendars: nil)
        let events = store.events(matching: predicate)
            .filter { !$0.isAllDay && $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }
            .map {
                UpcomingEvent(id: $0.eventIdentifier ?? UUID().uuidString, title: $0.title ?? "Etkinlik",
                              start: $0.startDate, end: $0.endDate, color: $0.calendar?.color, location: $0.location)
            }
        let next = events.first
        if next != nextEvent { nextEvent = next }
        let today = Array(events.filter { Calendar.current.isDateInToday($0.start) || $0.start < now }.prefix(4))
        if today != todayEvents { todayEvents = today }
        let soon = next.flatMap { e -> UpcomingEvent? in
            let s = e.start.timeIntervalSince(now)
            return s > 0 && s <= 10 * 60 ? e : nil
        }
        if soon != soonEvent { soonEvent = soon }

        // Başlamadan 5 dakika önce hatırlat.
        if let next, !reminded.contains(next.id) {
            let mins = next.start.timeIntervalSince(now) / 60
            if mins <= 5 && mins > -1 {
                reminded.insert(next.id)
                onReminder?(next)
            }
        }
    }

    /// Yalnızca anlık görüntü testleri için.
    func injectDemo(_ events: [UpcomingEvent]) {
        demoMode = true
        todayEvents = events
        nextEvent = events.first
    }

    func openCalendar() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }
}

// MARK: - Hava durumu (Open-Meteo, ücretsiz ve anahtarsız)

struct WeatherNow: Equatable {
    var temperature: Int
    var code: Int
    var city: String
    var high: Int?
    var low: Int?

    var symbol: String {
        switch code {
        case 0: return "sun.max.fill"
        case 1, 2: return "cloud.sun.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...57: return "cloud.drizzle.fill"
        case 61...67, 80...82: return "cloud.rain.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }

    var description: String {
        switch code {
        case 0: return L10n.t(.weatherClear)
        case 1, 2: return L10n.t(.weatherPartlyCloudy)
        case 3: return L10n.t(.weatherCloudy)
        case 45, 48: return L10n.t(.weatherFog)
        case 51...57: return L10n.t(.weatherDrizzle)
        case 61...67, 80...82: return L10n.t(.weatherRain)
        case 71...77, 85, 86: return L10n.t(.weatherSnow)
        case 95...99: return L10n.t(.weatherStorm)
        default: return L10n.t(.weatherCloudy)
        }
    }
}

final class WeatherService: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var current: WeatherNow?
    @Published private(set) var authorization: CLAuthorizationStatus = .notDetermined

    private let manager = CLLocationManager()
    private var timer: Timer?
    private var lastLocation: CLLocation?
    private var city = ""

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyReduced
        authorization = manager.authorizationStatus
        timer = Timer.scheduledTimer(withTimeInterval: 30 * 60, repeats: true) { [weak self] _ in self?.refresh() }
        if isAuthorized { manager.requestLocation() }
    }

    var isAuthorized: Bool { authorization == .authorizedAlways || authorization == .authorized }

    func requestAccess() {
        manager.requestWhenInUseAuthorization()
        manager.requestLocation()
    }

    /// Yalnızca anlık görüntü testleri için.
    func injectDemo(_ w: WeatherNow) { current = w }

    func refresh() {
        guard isAuthorized else { return }
        manager.requestLocation()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorization = manager.authorizationStatus
        if isAuthorized { manager.requestLocation() }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        lastLocation = loc
        CLGeocoder().reverseGeocodeLocation(loc, preferredLocale: L10n.locale) { [weak self] marks, _ in
            if let name = marks?.first?.locality ?? marks?.first?.administrativeArea { self?.city = name }
            self?.fetch(loc)
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    private func fetch(_ loc: CLLocation) {
        let lat = String(format: "%.2f", loc.coordinate.latitude)
        let lon = String(format: "%.2f", loc.coordinate.longitude)
        guard let url = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=temperature_2m,weather_code&daily=temperature_2m_max,temperature_2m_min&forecast_days=1&timezone=auto") else { return }
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let self, let data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let cur = json["current"] as? [String: Any],
                  let temp = cur["temperature_2m"] as? Double else { return }
            let code = cur["weather_code"] as? Int ?? 3
            let daily = json["daily"] as? [String: Any]
            let hi = (daily?["temperature_2m_max"] as? [Double])?.first
            let lo = (daily?["temperature_2m_min"] as? [Double])?.first
            DispatchQueue.main.async {
                self.current = WeatherNow(temperature: Int(temp.rounded()), code: code, city: self.city,
                                          high: hi.map { Int($0.rounded()) }, low: lo.map { Int($0.rounded()) })
            }
        }.resume()
    }
}

// MARK: - Bluetooth ses aygıtları (AirPods vb.)

struct BluetoothEvent: Equatable {
    var name: String
    var symbol: String
    var battery: Int?
    var connected: Bool
    /// AirPods gibi parçalı kulaklıklarda ayrı ayrı piller (biliniyorsa).
    var left: Int? = nil
    var right: Int? = nil
    var caseLevel: Int? = nil

    /// Sol/sağ/kutu bilgisinden en az ikisi varsa ayrıntılı afiş gösterilir.
    var hasDetail: Bool { [left, right, caseLevel].compactMap { $0 }.count >= 2 }
}

final class BluetoothMonitor: NSObject, ObservableObject {
    @Published private(set) var lastEvent: BluetoothEvent?
    var onEvent: ((BluetoothEvent) -> Void)?
    private var connectNote: IOBluetoothUserNotification?
    private var disconnectNotes: [IOBluetoothUserNotification] = []
    private var startedAt = Date()

    /// Bluetooth izni gerektirdiği için yalnızca gerçek uygulama açılırken başlatılır.
    func start() {
        guard connectNote == nil else { return }
        startedAt = Date()
        connectNote = IOBluetoothDevice.register(forConnectNotifications: self, selector: #selector(connected(_:device:)))
    }

    @objc private func connected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        // Uygulama açılırken zaten bağlı olanları duyurma.
        guard Date().timeIntervalSince(startedAt) > 3, isAudio(device) else { return }
        if let d = device.register(forDisconnectNotification: self, selector: #selector(disconnected(_:device:))) {
            disconnectNotes.append(d)
        }
        // Pil bilgisi bağlantıdan biraz sonra gelir.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            self?.emit(device, connected: true)
        }
    }

    @objc private func disconnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        note.unregister()
        disconnectNotes.removeAll { $0 === note }
        emit(device, connected: false)
    }

    private func emit(_ device: IOBluetoothDevice, connected: Bool) {
        var e = BluetoothEvent(name: device.name ?? L10n.s("Bluetooth Device", tr: "Bluetooth Aygıtı", de: "Bluetooth-Gerät", fr: "Appareil Bluetooth", es: "Dispositivo Bluetooth", ja: "Bluetoothデバイス", zh: "蓝牙设备"), symbol: Self.symbol(for: device),
                               battery: connected ? Self.battery(of: device) : nil, connected: connected)
        if connected {
            e.left = Self.level(device, "batteryPercentLeft")
            e.right = Self.level(device, "batteryPercentRight")
            e.caseLevel = Self.level(device, "batteryPercentCase")
        }
        lastEvent = e
        onEvent?(e)
    }

    private func isAudio(_ d: IOBluetoothDevice) -> Bool {
        // Major class 0x04 = Ses/Video
        d.deviceClassMajor == 0x04 || (d.name ?? "").localizedCaseInsensitiveContains("airpods")
            || (d.name ?? "").localizedCaseInsensitiveContains("beats")
    }

    private static func symbol(for d: IOBluetoothDevice) -> String {
        let n = (d.name ?? "").lowercased()
        if n.contains("airpods max") { return "airpodsmax" }
        if n.contains("airpods pro") { return "airpodspro" }
        if n.contains("airpods") { return "airpods" }
        if n.contains("beats") { return "beats.headphones" }
        return "headphones"
    }

    private static func level(_ d: IOBluetoothDevice, _ key: String) -> Int? {
        guard d.responds(to: NSSelectorFromString(key)), let v = d.value(forKey: key) as? Int, v > 0 else { return nil }
        return min(100, v)
    }

    /// AirPods pil yüzdesi herkese açık API'de yok; IOBluetooth nesnesi destekliyorsa okunur.
    private static func battery(of d: IOBluetoothDevice) -> Int? {
        let keys = ["batteryPercentCombined", "batteryPercentSingle", "batteryPercentLeft", "batteryPercentRight"]
        var values: [Int] = []
        for k in keys where d.responds(to: NSSelectorFromString(k)) {
            if let v = d.value(forKey: k) as? Int, v > 0 { values.append(v) }
        }
        return values.min()
    }
}
