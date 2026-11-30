import SwiftUI

// MARK: - Kelimeleri satır satır dizen akış düzeni

struct FlowLayout: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat
    /// İçeriği tanımlayan anahtar (satır metni): değişmedikçe kelimeler yeniden ölçülmez.
    var key: String = ""

    /// Kelime boyutları bir kez ölçülür ve saklanır. SwiftUI düzeni aynı satırı bir karede onlarca kez
    /// sorabiliyor (yığın öncelikleri, eşleşen geometri…); her seferinde her kelimeyi yeniden ölçmek
    /// kilit ekranı açılışında ve satır geçişlerinde takılmaya yol açıyordu.
    struct Cache {
        var sizes: [CGSize]
        var key: String
        var spacing: CGFloat
        /// Son hesaplanan genişlik → yükseklik/genişlik sonucu.
        var fit: [CGFloat: CGSize] = [:]
    }

    func makeCache(subviews: Subviews) -> Cache {
        Cache(sizes: subviews.map { $0.sizeThatFits(.unspecified) }, key: key, spacing: spacing)
    }

    func updateCache(_ cache: inout Cache, subviews: Subviews) {
        // Aynı satır, aynı yazı boyutu: ölçüler aynı (kelime efektleri boyutu değiştirmez).
        guard key.isEmpty || cache.key != key || cache.spacing != spacing || cache.sizes.count != subviews.count
        else { return }
        cache = makeCache(subviews: subviews)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        // Genişlik bilinmiyorsa (ölçüm aşaması) makul bir sınır kullan; aksi halde satır
        // tek sıra sanılır ve sonra kırılınca alttaki satırın üstüne taşar.
        let maxWidth = proposal.width ?? 900
        if let hit = cache.fit[maxWidth] { return CGSize(width: proposal.width ?? hit.width, height: hit.height) }
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for s in cache.sizes {
            if x > 0 && x + s.width > maxWidth {
                y += rowHeight + lineSpacing
                x = 0
                rowHeight = 0
            }
            x += s.width + spacing
            rowHeight = max(rowHeight, s.height)
            widest = max(widest, x - spacing)
        }
        let r = CGSize(width: widest, height: y + rowHeight)
        if cache.fit.count > 8 { cache.fit.removeAll() }
        cache.fit[maxWidth] = r
        return CGSize(width: proposal.width ?? widest, height: r.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for (v, s) in zip(subviews, cache.sizes) {
            if x > bounds.minX && x + s.width > bounds.maxX {
                y += rowHeight + lineSpacing
                x = bounds.minX
                rowHeight = 0
            }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowHeight = max(rowHeight, s.height)
        }
    }
}

// MARK: - Tek kelime: harf harf dolan ışık

/// Soldan sağa ilerleyen, yumuşak kenarlı ışık maskesi.
struct SweepMask: View {
    /// 0…1 arası ilerleme
    let progress: Double
    /// Kenar yumuşaklığı (genişliğin oranı)
    var soft: Double = 0.22

    var body: some View {
        // Kenar, kelimenin dışından başlayıp dışında biter: başta tamamen sönük, sonda tamamen dolu.
        let edge = progress * (1 + 2 * soft) - soft
        LinearGradient(stops: [
            .init(color: .white, location: max(0, edge - soft)),
            .init(color: .white.opacity(0.6), location: min(1, max(0.0001, edge))),
            .init(color: .clear, location: min(1, max(0.0002, edge + soft)))
        ], startPoint: .leading, endPoint: .trailing)
    }
}

/// Apple Music gibi söylenen kelime:
/// • Işık harflerin içinden yumuşak bir kenarla soldan sağa dolar.
/// • Kelime söylenirken hafifçe yükselir ve yerinde kalır.
/// • Uzun tutulan kelimeler (≥ 0,9 sn) "parlar": hafifçe büyür ve etrafına yumuşak bir ışık yayılır.
/// • Söylenmiş kelimeler satır bitene kadar hafif bir ışıkla parlamaya devam eder.
struct KaraokeWord: View, Equatable {
    let text: String
    /// 0 = henüz söylenmedi, 1 = tamamen söylendi
    let progress: Double
    let fontSize: CGFloat
    var dimOpacity: Double = 0.32
    /// Satır bitince parıltının sönmesi için çarpan (1 = tam, 0 = yok).
    var glow: Double = 1
    /// Kelimenin söylenme süresi (saniye): uzun kelimeler vurgulanır.
    var duration: Double = 0.4

    static let weight: Font.Weight = .bold

    var body: some View {
        let raw = min(1, max(0, progress))
        let p = raw * raw * (3 - 2 * raw)                         // yumuşak giriş/çıkış
        let lift = 1 - pow(1 - raw, 3)                            // hızlı başlar, yumuşak oturur
        // Uzun kelimelerde vurgu: kelimenin ortasında en güçlü, iki uçta sıfır (sürekli, sıçramasız).
        let emphasisStrength = min(1, max(0, (duration - 0.9) / 0.8))
        let bell = sin(.pi * raw)
        let e = emphasisStrength * bell * bell
        let font = Font.system(size: fontSize, weight: Self.weight)
        let lit = Text(text).font(font).foregroundStyle(.white)

        Text(text)
            .font(font)
            .foregroundStyle(.white.opacity(dimOpacity))
            .overlay {
                // Dolan harfler ve ışıkları. Işık bulanıklık (blur) yerine harflerin gölgesiyle çizilir:
                // blur'un dikdörtgen sınırı arka planda kutu gibi açık bir alan bırakıyordu; gölgenin sınırı yoktur.
                // Parıltı her yerde sürekli: başta yumuşakça açılır, söylenirken hafifçe artar,
                // kelime bitince sıçramadan söylenmiş kelime düzeyine iner.
                let halo = (min(1, raw / 0.15) * 0.36 + 0.14 * bell + 0.22 * e) * glow
                lit.mask { SweepMask(progress: p) }
                    .shadow(color: .white.opacity(0.8 * halo), radius: fontSize * 0.1)
                    .shadow(color: .white.opacity(0.32 * e * glow), radius: fontSize * 0.26)
                    .opacity(raw > 0 ? 1 : 0)
                .allowsHitTesting(false)
            }
            .scaleEffect(1 + 0.04 * e, anchor: .bottom)
            .offset(y: -fontSize * 0.04 * lift)
            .fixedSize()
    }
}

// MARK: - Karaoke satırı

/// O an söylenen satır: her kelime zamanına göre soldan sağa aydınlanır.
struct KaraokeLine: View {
    let line: LyricLine
    let position: Double
    let fontSize: CGFloat
    var dimOpacity: Double = 0.34
    /// true: efektsiz düz metin (söylenmeyen satırlar için, çok daha hafif).
    var plain = false

    /// Satır bittikten sonra parıltı ~0,9 sn'de yavaşça söner.
    private var glowFade: Double {
        guard position > line.end else { return 1 }
        return max(0, 1 - (position - line.end) / 0.9)
    }

    var body: some View {
        FlowLayout(spacing: fontSize * 0.27, lineSpacing: fontSize * 0.12, key: line.text) {
            ForEach(Array(line.words.enumerated()), id: \.offset) { i, w in
                if plain {
                    Text(w.text)
                        .font(.system(size: fontSize, weight: KaraokeWord.weight))
                        .foregroundStyle(.white.opacity(dimOpacity))
                        .fixedSize()
                } else {
                    // Değeri değişmeyen kelimeler (henüz söylenmemiş / bitmiş) her karede yeniden çizilmez.
                    KaraokeWord(text: w.text, progress: min(1, max(0, line.wordProgress(i, at: position))),
                                fontSize: fontSize, dimOpacity: dimOpacity,
                                glow: (glowFade * 120).rounded() / 120, duration: w.end - w.start)
                        .equatable()
                }
            }
        }
    }
}

/// Tek satıra sığması gereken yerler (ada, kilit ekranı) için: tüm satır boyunca süzülen ışık.
struct KaraokeSingleLine: View {
    let line: LyricLine
    let position: Double
    let fontSize: CGFloat
    var alignment: Alignment = .leading

    var body: some View {
        // Kelime zamanlarını harf konumuna çevir
        let chars = Double(max(1, line.text.count))
        var sungChars = 0.0
        var offset = 0.0
        for (i, w) in line.words.enumerated() {
            let wp = line.wordProgress(i, at: position)
            sungChars = offset + Double(w.text.count) * wp
            if wp < 1 { break }
            offset += Double(w.text.count) + 1
        }
        let p = line.words.isEmpty ? line.progress(at: position) : min(1, sungChars / chars)
        let font = Font.system(size: fontSize, weight: .heavy)
        let lit = Text(line.text).font(font).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)

        return Text(line.text)
            .font(font)
            .foregroundStyle(.white.opacity(0.35))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .overlay {
                lit.mask { SweepMask(progress: p, soft: 0.08) }
                    .shadow(color: .white.opacity(p > 0 && p < 1 ? 0.55 : 0.2), radius: fontSize * 0.14)
                .allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity, alignment: alignment)
    }
}
