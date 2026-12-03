import SwiftUI

// MARK: - Apple Music tarzı çalma denetimleri

/// Apple Music düğmesi: arka plan yok; basınca simge hafifçe küçülür ve arkasında yumuşak bir daire belirir.
struct TransportButtonStyle: ButtonStyle {
    var highlight: CGFloat
    /// true: üstüne gelince / basınca arkasında bir Liquid Glass daire belirir (iOS 26 / macOS 26 gibi).
    var glass = false
    func makeBody(configuration: Configuration) -> some View {
        TransportLabel(label: configuration.label, pressed: configuration.isPressed, highlight: highlight, glass: glass)
    }
}

private struct TransportLabel<L: View>: View {
    let label: L
    let pressed: Bool
    let highlight: CGFloat
    let glass: Bool
    @State private var hovering = false

    var body: some View {
        let on = pressed || (glass && hovering)
        label
            .background {
                if glass {
                    Circle()
                        .fill(.white.opacity(pressed ? 0.14 : 0.05))
                        .frame(width: highlight, height: highlight)
                        .overlay(Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.03), .white.opacity(0.12)],
                                                                      startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
                        .liquidGlassCircle(interactive: false)
                        .scaleEffect(on ? 1 : 0.6)
                        .opacity(on ? 1 : 0)
                } else {
                    Circle()
                        .fill(.white.opacity(pressed ? 0.16 : 0))
                        .frame(width: highlight, height: highlight)
                        .scaleEffect(pressed ? 1 : 0.7)
                }
            }
            .scaleEffect(pressed ? 0.86 : 1)
            .animation(pressed ? .spring(response: 0.18, dampingFraction: 0.85)
                               : .spring(response: 0.38, dampingFraction: 0.62), value: pressed)
            .animation(.spring(response: 0.3, dampingFraction: 0.75), value: hovering)
            .onHover { hovering = $0 }
    }
}

/// İleri / geri simgesi: dokununca Apple Music'teki gibi üçgenler kayar
/// (öndeki üçgen dışarı süzülür, arkadaki yerine geçer, yenisi arkadan büyür).
struct SkipGlyph: View {
    var forward: Bool
    var size: CGFloat
    var trigger: Int
    @State private var p: CGFloat = 0
    @State private var resetWork: DispatchWorkItem?

    var body: some View {
        let tw = size * 0.62          // tek üçgenin genişliği
        let slot = tw * 0.47          // iki üçgen arasındaki yarım mesafe
        ZStack {
            triangle.scaleEffect(p, anchor: .trailing).opacity(Double(p))
                .offset(x: -slot)
            triangle.offset(x: -slot + 2 * slot * p)
            triangle.scaleEffect(1 - p * 0.6, anchor: .leading).opacity(Double(1 - p))
                .offset(x: slot + slot * 1.1 * p)
        }
        .frame(width: tw * 2, height: size)
        .scaleEffect(x: forward ? 1 : -1, y: 1)
        .onChange(of: trigger) { _, _ in
            resetWork?.cancel()
            var still = Transaction(); still.disablesAnimations = true
            withTransaction(still) { p = 0 }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { p = 1 }
            // p = 1 görünümü p = 0 ile birebir aynı: sıfırlama görünmez.
            let w = DispatchWorkItem { withTransaction(still) { p = 0 } }
            resetWork = w
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: w)
        }
    }

    private var triangle: some View {
        Image(systemName: "play.fill")
            .font(.system(size: size * 0.78, weight: .black))
            .frame(width: size * 0.62)
    }
}

/// Karıştır, geri, oynat/duraklat, ileri, tekrar. `size`: oynat simgesinin punto boyutu.
struct MusicTransportControls: View {
    @ObservedObject var media: MediaController
    var size: CGFloat = 32
    var showModes = true
    var interactive = true
    /// Düğmelerin arkasında üstüne gelince cam daire.
    var glass = false
    @State private var backTaps = 0
    @State private var nextTaps = 0

    var body: some View {
        HStack(spacing: 0) {
            if showModes {
                modeButton(symbol: "shuffle", active: media.shuffle, help: L10n.s("Shuffle", tr: "Karıştır", de: "Zufall", fr: "Aléatoire", es: "Aleatorio", ja: "シャッフル", zh: "随机播放")) { media.toggleShuffle() }
            }
            Spacer(minLength: 0)
            HStack(spacing: size * 0.28) {
            Button {
                backTaps += 1
                media.previousTrack()
            } label: {
                SkipGlyph(forward: false, size: size * 0.78, trigger: backTaps)
                    .frame(width: size * 1.6, height: size * 1.5)
                    .contentShape(Rectangle())
            }
            .buttonStyle(TransportButtonStyle(highlight: size * 1.6, glass: glass))
            .help(L10n.s("Previous", tr: "Önceki", de: "Zurück", fr: "Précédent", es: "Anterior", ja: "前へ", zh: "上一首"))
            Button {
                if media.hasTrack { media.togglePlayPause() } else { media.openPlayer() }
            } label: {
                Image(systemName: media.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: size, weight: .black))
                    .contentTransition(.symbolEffect(.replace.byLayer.downUp))
                    .frame(width: size * 1.75, height: size * 1.5)
                    .contentShape(Rectangle())
            }
            .buttonStyle(TransportButtonStyle(highlight: size * 1.75, glass: glass))
            .help(media.isPlaying ? "Duraklat" : "Oynat")
            Button {
                nextTaps += 1
                media.nextTrack()
            } label: {
                SkipGlyph(forward: true, size: size * 0.78, trigger: nextTaps)
                    .frame(width: size * 1.6, height: size * 1.5)
                    .contentShape(Rectangle())
            }
            .buttonStyle(TransportButtonStyle(highlight: size * 1.6, glass: glass))
            .help(L10n.s("Next", tr: "Sonraki", de: "Weiter", fr: "Suivant", es: "Siguiente", ja: "次へ", zh: "下一首"))
            }
            Spacer(minLength: 0)
            if showModes {
                modeButton(symbol: media.repeatMode.symbol, active: media.repeatMode != .off,
                           help: media.repeatMode == .one ? L10n.s("Repeat One", tr: "Bir şarkıyı tekrarla", de: "Titel wiederholen", fr: "Répéter le titre", es: "Repetir una", ja: "1曲リピート", zh: "单曲循环") : L10n.s("Repeat", tr: "Tekrarla", de: "Wiederholen", fr: "Répéter", es: "Repetir", ja: "リピート", zh: "循环")) { media.cycleRepeat() }
            }
        }
        .foregroundStyle(.white)
        .allowsHitTesting(interactive)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: media.shuffle)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: media.repeatMode)
    }

    /// Karıştır / tekrar: kapalıyken soluk; açıkken simge açık bir yuvarlak kare içinde (Apple Music gibi).
    private func modeButton(symbol: String, active: Bool, help: String, action: @escaping () -> Void) -> some View {
        let s = size * 0.5
        return Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: s, weight: .bold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(active ? Color.black.opacity(0.78) : Color.white.opacity(0.6))
                .frame(width: s * 2.1, height: s * 1.75)
                .background(
                    RoundedRectangle(cornerRadius: s * 0.5, style: .continuous)
                        .fill(.white.opacity(active ? 0.92 : 0))
                )
                .frame(width: size * 1.3, height: size * 1.5)
                .contentShape(Rectangle())
        }
        .buttonStyle(TransportButtonStyle(highlight: size * 1.3))
        .disabled(!media.hasTrack)
        .help(help)
    }
}
