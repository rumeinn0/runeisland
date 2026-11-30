import SwiftUI
import AppKit

// MARK: - iOS gruplu liste renkleri

extension Color {
    static let groupedBackground = Color(nsColor: NSColor(name: nil) { a in
        a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 0.0, alpha: 1)
            : NSColor(red: 0.949, green: 0.949, blue: 0.969, alpha: 1)
    })
    static let groupedCell = Color(nsColor: NSColor(name: nil) { a in
        a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.11, green: 0.11, blue: 0.118, alpha: 1)
            : NSColor.white
    })
    static let iosGreen = Color(red: 0.204, green: 0.78, blue: 0.349)
    static let iosBlue = Color(red: 0.0, green: 0.48, blue: 1.0)
}

// MARK: - Liquid Glass ayarlar zemini

extension View {
    /// Ayar kartları: macOS 26'da gerçek Liquid Glass, öncesinde buzlu cam.
    @ViewBuilder
    func settingsGlass(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), !GlassRendering.disabled {
            // Cam ayrı bir katman olarak arkada: yazı renkleri camdan etkilenmez.
            self.background {
                ZStack {
                    Color.clear.glassEffect(.regular, in: shape)
                    shape.fill(Color.groupedCell.opacity(0.42))
                }
            }
            .clipShape(shape)
        } else {
            settingsGlassFallback(shape: shape)
        }
        #else
        settingsGlassFallback(shape: shape)
        #endif
    }

    private func settingsGlassFallback(shape: RoundedRectangle) -> some View {
        self.background(.regularMaterial, in: shape)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.6))
    }
}

/// Ayarların arkasında yavaşça süzülen renkli ışıklar; cam kartlar bunları kırarak gösterir.
struct SettingsBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    @State private var drift = false

    var body: some View {
        let dark = scheme == .dark
        GeometryReader { g in
            ZStack {
                Color.groupedBackground
                blob(Color(red: 0.25, green: 0.45, blue: 1.0), size: g.size.width * 0.95)
                    .offset(x: drift ? -g.size.width * 0.3 : -g.size.width * 0.12, y: drift ? -g.size.height * 0.32 : -g.size.height * 0.2)
                blob(Color(red: 0.75, green: 0.35, blue: 1.0), size: g.size.width * 0.85)
                    .offset(x: drift ? g.size.width * 0.32 : g.size.width * 0.18, y: drift ? -g.size.height * 0.02 : g.size.height * 0.1)
                blob(Color(red: 1.0, green: 0.4, blue: 0.55), size: g.size.width * 0.8)
                    .offset(x: drift ? -g.size.width * 0.1 : -g.size.width * 0.28, y: drift ? g.size.height * 0.36 : g.size.height * 0.26)
                blob(Color(red: 0.2, green: 0.85, blue: 0.8), size: g.size.width * 0.6)
                    .offset(x: drift ? g.size.width * 0.25 : g.size.width * 0.35, y: drift ? g.size.height * 0.42 : g.size.height * 0.5)
            }
            // Sonsuz animasyon yalnızca ışıklara uygulanır. withAnimation ile başlatılınca pencere açılırkenki
            // yerleşim değişiklikleri de döngüye giriyor, ayar satırlarındaki yazılar sağa sola gidip geliyordu.
            .animation(.easeInOut(duration: 9).repeatForever(autoreverses: true), value: drift)
            .opacity(1)
            .compositingGroup()
            .saturation(dark ? 1.1 : 1.0)
            .opacity(dark ? 0.85 : 0.6)
            .background(Color.groupedBackground)
        }
        .ignoresSafeArea()
        .onAppear {
            DispatchQueue.main.async { drift = true }
        }
    }

    private func blob(_ c: Color, size: CGFloat) -> some View {
        Circle()
            .fill(RadialGradient(colors: [c.opacity(0.55), c.opacity(0)], center: .center, startRadius: 0, endRadius: size / 2))
            .frame(width: size, height: size)
    }
}

// MARK: - iOS anahtarı

struct IOSToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Spacer(minLength: 8)
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                Capsule(style: .continuous)
                    .fill(configuration.isOn ? Color.iosGreen : Color.secondary.opacity(0.28))
                    .frame(width: 44, height: 26)
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.22), radius: 2.5, y: 1.5)
                    .frame(width: 22, height: 22)
                    .padding(2)
            }
            .contentShape(Capsule())
            .onTapGesture {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.72)) { configuration.isOn.toggle() }
            }
        }
    }
}

// MARK: - Satır parçaları

struct IconTile: View {
    let symbol: String
    let color: Color
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7.5, style: .continuous)
        shape
            .fill(color.gradient)
            .overlay(
                // Üstten vuran ışık (iOS 26 simgeleri gibi).
                shape.fill(LinearGradient(colors: [.white.opacity(0.32), .clear], startPoint: .top, endPoint: .center))
            )
            .overlay(shape.strokeBorder(.white.opacity(0.25), lineWidth: 0.5))
            .frame(width: 28, height: 28)
            .shadow(color: color.opacity(0.35), radius: 3, y: 1.5)
            .overlay(
                Image(systemName: symbol)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.15), radius: 0.5, y: 0.5)
            )
    }
}

struct SettingsRow<Trailing: View>: View {
    let symbol: String
    let color: Color
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol, color: color)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13.5))
                if let subtitle {
                    Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(minHeight: 46)
        .contentShape(Rectangle())
    }
}

struct ToggleRow: View {
    let symbol: String
    let color: Color
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        SettingsRow(symbol: symbol, color: color, title: title, subtitle: subtitle) {
            Toggle("", isOn: $isOn).toggleStyle(IOSToggleStyle()).labelsHidden()
        }
    }
}

struct SliderRow: View {
    let symbol: String
    let color: Color
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let format: (Double) -> String

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 12) {
                IconTile(symbol: symbol, color: color)
                Text(title).font(.system(size: 13.5))
                Spacer(minLength: 8)
                Text(format(value))
                    .font(.system(size: 12.5).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
            IOSSlider(value: $value, range: range)
                .padding(.leading, 40)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

struct RowDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.1))
            .frame(height: 0.5)
            .padding(.leading, 54)
    }
}

struct SettingsSection<Content: View>: View {
    var header: String? = nil
    var footer: String? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let header {
                Text(header.uppercased(with: Locale(identifier: "tr_TR")))
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 14)
            }
            VStack(spacing: 0, content: content)
                .settingsGlass(cornerRadius: 18)
            if let footer {
                Text(footer)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// iOS'taki ">" ile biten, tıklanabilir satır.
struct NavigationRow: View {
    let symbol: String
    let color: Color
    let title: String
    var value: String? = nil
    var titleColor: Color = .primary
    let action: () -> Void
    @State private var pressed = false

    var body: some View {
        Button(action: action) {
            SettingsRow(symbol: symbol, color: color, title: title) {
                HStack(spacing: 6) {
                    if let value { Text(value).foregroundStyle(.secondary) }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .font(.system(size: 13.5))
            }
            .foregroundStyle(titleColor)
        }
        .buttonStyle(RowPressStyle())
    }
}

struct RowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Color.primary.opacity(configuration.isPressed ? 0.08 : 0))
    }
}

/// iOS tarzı kaydırıcı: ince mavi iz + gölgeli beyaz topuz.
struct IOSSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    @State private var dragging = false
    private let knob: CGFloat = 22

    var body: some View {
        GeometryReader { g in
            let span = range.upperBound - range.lowerBound
            let frac = CGFloat(span > 0 ? (value - range.lowerBound) / span : 0)
            let usable = g.size.width - knob
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.12)).frame(height: 4)
                Capsule().fill(Color.iosBlue).frame(width: knob / 2 + usable * frac, height: 4)
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.22), radius: 3, y: 1.5)
                    .overlay(Circle().strokeBorder(Color.black.opacity(0.06), lineWidth: 0.5))
                    .frame(width: knob, height: knob)
                    .scaleEffect(dragging ? 1.12 : 1)
                    .offset(x: usable * frac)
            }
            .frame(height: g.size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { d in
                        if !dragging { withAnimation(.islandSnappy) { dragging = true } }
                        let f = min(1, max(0, Double((d.location.x - knob / 2) / max(usable, 1))))
                        value = range.lowerBound + f * span
                    }
                    .onEnded { _ in withAnimation(.islandSnappy) { dragging = false } }
            )
        }
        .frame(height: 26)
    }
}
