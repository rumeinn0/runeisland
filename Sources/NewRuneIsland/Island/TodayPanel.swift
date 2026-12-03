import SwiftUI

// MARK: - Bugün paneli (saat, hava durumu, takvim — iOS widget'ları gibi)

struct TodayPanel: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var calendar: CalendarService
    @ObservedObject var weather: WeatherService
    @State private var appeared = false

    var body: some View {
        HStack(spacing: 10) {
            card(0) { ClockCard() }
                .frame(width: 150)
            card(1) { WeatherCard(weather: weather) }
                .frame(width: 168)
            card(2) { EventsCard(calendar: calendar) }
        }
        .frame(height: 112)
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) { appeared = true }
            if weather.current == nil { weather.refresh() }
            calendar.refresh()
        }
    }

    /// Kartlar sırayla, hafif yukarı süzülerek belirir.
    private func card<C: View>(_ i: Int, @ViewBuilder _ content: () -> C) -> some View {
        content()
            .frame(maxHeight: .infinity)
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 10)
            .scaleEffect(appeared ? 1 : 0.94, anchor: .top)
            .animation(.spring(response: 0.5, dampingFraction: 0.8).delay(0.05 + Double(i) * 0.06), value: appeared)
    }
}

/// Widget kartı zemini: hafif cam parıltısı ve üstten ince ışık kenarı.
struct WidgetCardBackground: View {
    var colors: [Color]? = nil
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        ZStack {
            if let colors {
                shape.fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            } else {
                shape.fill(LinearGradient(colors: [.white.opacity(0.1), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom))
            }
            shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.03)],
                                              startPoint: .top, endPoint: .bottom), lineWidth: 0.8)
        }
    }
}

private var trLocale: Locale { L10n.locale }

struct ClockCard: View {
    private static var time: DateFormatter { let f = DateFormatter(); f.locale = trLocale; f.dateFormat = "HH:mm"; return f }
    private static var weekday: DateFormatter { let f = DateFormatter(); f.locale = trLocale; f.dateFormat = "EEEE"; return f }
    private static var day: DateFormatter { let f = DateFormatter(); f.locale = trLocale; f.dateFormat = "d MMMM"; return f }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            VStack(alignment: .leading, spacing: 0) {
                Text(Self.weekday.string(from: ctx.date).uppercased(with: trLocale))
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(Color(red: 1, green: 0.38, blue: 0.35))
                Text(Self.day.string(from: ctx.date))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.75))
                Spacer(minLength: 0)
                Text(Self.time.string(from: ctx.date))
                    .font(.system(size: 40, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                    .animation(.spring(response: 0.5, dampingFraction: 0.8), value: Self.time.string(from: ctx.date))
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                SecondsBar(date: ctx.date)
                    .frame(height: 3)
                    .padding(.top, 4)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(WidgetCardBackground())
        }
    }
}

/// Dakikanın ilerleyişini gösteren ince çizgi.
private struct SecondsBar: View {
    let date: Date
    var body: some View {
        let s = Calendar.current.component(.second, from: date)
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.12))
                Capsule().fill(.white.opacity(0.7))
                    .frame(width: max(3, g.size.width * CGFloat(s) / 59))
                    .animation(s == 0 ? nil : .linear(duration: 1), value: s)
            }
        }
    }
}

struct WeatherCard: View {
    @ObservedObject var weather: WeatherService

    var body: some View {
        Group {
            if let w = weather.current {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(w.city.isEmpty ? "Konum" : w.city)
                                .font(.system(size: 12.5, weight: .semibold))
                                .lineLimit(1)
                            Text("\(w.temperature)°")
                                .font(.system(size: 36, weight: .light, design: .rounded))
                                .contentTransition(.numericText(value: Double(w.temperature)))
                        }
                        Spacer(minLength: 0)
                        WeatherSymbol(symbol: w.symbol)
                            .font(.system(size: 24))
                            .padding(.top, 2)
                    }
                    Spacer(minLength: 0)
                    Text(w.description)
                        .font(.system(size: 11.5, weight: .semibold))
                    if let hi = w.high, let lo = w.low {
                        Text("Y:\(hi)°  D:\(lo)°")
                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.75))
                    }
                }
                .foregroundStyle(.white)
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background(WidgetCardBackground(colors: Self.sky(for: w.code)))
            } else {
                PermissionCard(symbol: "location.fill", tint: .cyan,
                               title: weather.isAuthorized ? L10n.t(.weatherLoading) : L10n.t(.weatherTitle),
                               action: weather.isAuthorized ? nil : L10n.t(.grantLocation)) { weather.requestAccess() }
            }
        }
    }

    /// iOS Hava Durumu gibi: koşula ve gündüz/geceye göre gökyüzü rengi.
    static func sky(for code: Int) -> [Color] {
        let hour = Calendar.current.component(.hour, from: Date())
        let night = hour < 6 || hour >= 19
        switch code {
        case 0, 1:
            return night ? [Color(red: 0.1, green: 0.14, blue: 0.34), Color(red: 0.03, green: 0.05, blue: 0.16)]
                         : [Color(red: 0.25, green: 0.56, blue: 0.95), Color(red: 0.13, green: 0.36, blue: 0.78)]
        case 2, 3, 45, 48:
            return night ? [Color(red: 0.2, green: 0.23, blue: 0.3), Color(red: 0.09, green: 0.1, blue: 0.15)]
                         : [Color(red: 0.45, green: 0.55, blue: 0.67), Color(red: 0.28, green: 0.36, blue: 0.47)]
        case 71...77, 85, 86:
            return [Color(red: 0.5, green: 0.6, blue: 0.72), Color(red: 0.3, green: 0.38, blue: 0.5)]
        case 95...99:
            return [Color(red: 0.25, green: 0.22, blue: 0.35), Color(red: 0.1, green: 0.09, blue: 0.16)]
        default:
            return [Color(red: 0.27, green: 0.35, blue: 0.47), Color(red: 0.13, green: 0.18, blue: 0.27)]
        }
    }
}

/// Hava simgesi: yavaşça süzülür (bulut) ya da döner gibi parlar (güneş).
private struct WeatherSymbol: View {
    let symbol: String
    @State private var drift = false
    var body: some View {
        Image(systemName: symbol)
            .symbolRenderingMode(.multicolor)
            .offset(y: drift ? -1.5 : 1.5)
            .shadow(color: .white.opacity(0.25), radius: 6)
            .onAppear {
                withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) { drift = true }
            }
    }
}

struct EventsCard: View {
    @ObservedObject var calendar: CalendarService
    private static var time: DateFormatter { let f = DateFormatter(); f.locale = trLocale; f.dateFormat = "HH:mm"; return f }

    var body: some View {
        if !calendar.authorized && calendar.todayEvents.isEmpty {
            PermissionCard(symbol: "calendar", tint: .red, title: L10n.t(.calendarTitle),
                           action: L10n.t(.grantCalendar)) { calendar.requestAccess() }
        } else {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(calendar.todayEvents.isEmpty ? L10n.s("TODAY", tr: "BUGÜN", de: "HEUTE", fr: "AUJOURD’HUI", es: "HOY", ja: "今日", zh: "今天") : L10n.s("UP NEXT", tr: "SIRADAKİ", de: "ALS NÄCHSTES", fr: "À SUIVRE", es: "A CONTINUACIÓN", ja: "次の予定", zh: "接下来"))
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(Color(red: 1, green: 0.38, blue: 0.35))
                    Spacer()
                    if let first = calendar.todayEvents.first, first.start > Date(),
                       first.start.timeIntervalSinceNow < 3600 {
                        Text(first.relativeText)
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(Color(red: 1, green: 0.62, blue: 0.2))
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                if calendar.todayEvents.isEmpty {
                    Spacer(minLength: 0)
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 20))
                            .foregroundStyle(Color(red: 0.2, green: 0.85, blue: 0.4))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(L10n.t(.noUpcomingEvents))
                                .font(.system(size: 12.5, weight: .semibold))
                            Text(L10n.t(.calendarEmptySub))
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.5))
                        }
                    }
                    Spacer(minLength: 0)
                } else {
                    ForEach(calendar.todayEvents.prefix(3), id: \.id) { e in
                        row(e)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    Spacer(minLength: 0)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(WidgetCardBackground())
            .contentShape(Rectangle())
            .onTapGesture { calendar.openCalendar() }
            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: calendar.todayEvents)
        }
    }

    private func row(_ e: UpcomingEvent) -> some View {
        let tint = e.color.map { Color(nsColor: $0) } ?? .red
        let now = e.start <= Date()
        return HStack(spacing: 8) {
            Capsule().fill(tint).frame(width: 3.5)
            VStack(alignment: .leading, spacing: 0) {
                Text(e.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .lineLimit(1)
                Text(now ? String(format: L10n.s("Now · until %@", tr: "Şimdi · %@'a kadar", de: "Jetzt · bis %@", fr: "Maintenant · jusqu’à %@", es: "Ahora · hasta %@", ja: "今 · %@まで", zh: "现在 · 至 %@"), Self.time.string(from: e.end))
                         : "\(Self.time.string(from: e.start)) – \(Self.time.string(from: e.end))")
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(now ? tint : .white.opacity(0.5))
                    .lineLimit(1)
            }
        }
        .frame(height: 23)
        .padding(.leading, 1)
    }
}

/// İzin gerektiren kartın boş hali.
struct PermissionCard: View {
    let symbol: String
    let tint: Color
    let title: String
    var action: String?
    let perform: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(Circle().fill(tint.opacity(0.16)))
            Text(title)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
            if let action {
                LaunchChip(title: action, symbol: "hand.raised.fill", tint: tint, action: perform)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(WidgetCardBackground())
    }
}

// MARK: - Kompakt: Toplantı geri sayımı

struct CompactUpcomingView: View {
    @ObservedObject var model: IslandViewModel
    @State private var appeared = false

    var body: some View {
        let e = model.upcomingEvent
        let tint = e?.color.map { Color(nsColor: $0) } ?? Color(red: 1, green: 0.38, blue: 0.35)
        HStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous).fill(tint.gradient)
                Image(systemName: "calendar")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 19, height: 19)
            .scaleEffect(appeared ? 1 : 0.4)
            .shadow(color: tint.opacity(0.6), radius: appeared ? 5 : 0)
            Spacer(minLength: model.baseSize.width)
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let left = max(0, (e?.start ?? ctx.date).timeIntervalSince(ctx.date))
                let mins = Int((left / 60).rounded(.up))
                Text(left < 60 ? L10n.t(.now) : "\(mins) \(L10n.t(.minutesShort))")
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(tint)
                    .lineLimit(1)
                    .fixedSize()
                    .contentTransition(.numericText(countsDown: true))
                    .animation(.spring(response: 0.4, dampingFraction: 0.8), value: mins)
            }
        }
        .padding(.horizontal, model.contentInset(for: .upcoming))
        .frame(height: model.baseSize.height)
        .help(e?.title ?? "")
        .onAppear { withAnimation(.spring(response: 0.45, dampingFraction: 0.6).delay(0.1)) { appeared = true } }
    }
}

// MARK: - Kilit simgesi (halkası kalkıp açılan)

/// iPhone'daki kilit gibi: `progress` 0 = kapalı, 1 = açık. Açılırken halka yukarı kalkar ve sol bacağı gövdeden çıkar;
/// sağ bacak gövdede kalır. (Eskiden halka döndürülüyordu: sol bacağın ucu gövdenin köşesinden taşıp yamuk görünüyordu.)
struct LockGlyph: View {
    var progress: CGFloat
    var size: CGFloat = 15
    var color: Color = .white

    var body: some View {
        let bodyW = size * 0.78, bodyH = size * 0.56
        ZStack(alignment: .bottom) {
            Shackle(progress: progress, size: size, bodyH: bodyH)
                .stroke(color, style: StrokeStyle(lineWidth: size * 0.13, lineCap: .round, lineJoin: .round))
            RoundedRectangle(cornerRadius: size * 0.15, style: .continuous)
                .fill(color)
                .frame(width: bodyW, height: bodyH)
        }
        .frame(width: size, height: size * 1.1, alignment: .bottom)
    }

    /// Halka, simgenin tüm çerçevesinde çizilir; `progress` yola göre değiştiği için yay ile birlikte akıcı canlanır.
    private struct Shackle: Shape {
        var progress: CGFloat
        let size: CGFloat
        let bodyH: CGFloat

        var animatableData: CGFloat {
            get { progress }
            set { progress = newValue }
        }

        func path(in r: CGRect) -> Path {
            let s = size
            let p = progress
            let half = s * 0.25                         // yay yarıçapı (bacaklar arası 0,5 s)
            let bodyTop = r.maxY - bodyH
            let cx = r.midX
            // Halka açılırken yukarı kalkar.
            let arcCY = bodyTop - s * 0.10 - s * 0.15 * p
            let rightX = cx + half, leftX = cx - half
            // Sağ bacak gövdenin içinde sabit; sol bacak yukarı çekilir ve gövdenin üstünde serbest kalır.
            let legBottom = bodyTop + s * 0.2
            let leftTip = min(legBottom, max(arcCY, legBottom - (legBottom - (arcCY + s * 0.05)) * p))
            var path = Path()
            path.move(to: CGPoint(x: rightX, y: legBottom))
            path.addLine(to: CGPoint(x: rightX, y: arcCY))
            path.addArc(center: CGPoint(x: cx, y: arcCY), radius: half,
                        startAngle: .degrees(0), endAngle: .degrees(180), clockwise: true)
            path.addLine(to: CGPoint(x: leftX, y: leftTip))
            return path
        }
    }
}

// MARK: - Müzik sekmesi: albüm renginden canlı parıltı

struct MusicAmbientGlow: View {
    var color: Color
    var playing: Bool
    @State private var breathe = false

    var body: some View {
        GeometryReader { g in
            // Parıltı adadan taşacak kadar büyük çizilir (ada şekli keser): nefes alırken küçülse de
            // kenarlarda (sol alt köşe gibi) boşluk kalmaz.
            let w = g.size.width
            ZStack {
                RadialGradient(colors: [color.opacity(0.42), color.opacity(0.14), .clear],
                               center: UnitPoint(x: 0.16, y: 0.6), startRadius: 0, endRadius: w * 0.62)
                    .animation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) {
                        $0.scaleEffect(breathe ? 1.1 : 0.97, anchor: UnitPoint(x: 0.16, y: 0.6))
                    }
                RadialGradient(colors: [color.opacity(0.18), .clear],
                               center: UnitPoint(x: 0.88, y: 0.95), startRadius: 0, endRadius: w * 0.45)
                    .animation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) {
                        $0.opacity(breathe ? 1 : 0.5)
                    }
            }
            .padding(-48)
        }
        // Nefes animasyonu yalnızca ölçek / saydamlığa uygulanır; adanın açılış hareketine (boyuta) bulaşmaz.
        // Eskiden sonsuz animasyon boyut değişimini de yakalıyor, parıltı açılışta geride kalıp boşluk bırakıyordu.
        .animation(.easeInOut(duration: 0.8), value: playing)
        .opacity(playing ? 1 : 0.55)
        .animation(.easeInOut(duration: 0.9), value: color)
        .allowsHitTesting(false)
        .onAppear { breathe = true }
    }
}
