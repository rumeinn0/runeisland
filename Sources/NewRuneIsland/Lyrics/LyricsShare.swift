import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum LyricMenuAction { case copyImage, saveImage, copyText, edit }

// MARK: - Söz kartı (paylaşmak için)

/// Albüm renkleriyle, Apple Music'in söz paylaşma kartına benzer kare görsel.
struct LyricShareCard: View {
    let text: String
    let title: String
    let artist: String
    let artwork: NSImage?
    let color: Color

    var body: some View {
        ZStack {
            LinearGradient(colors: [color.darkened(0.15), color.darkened(0.6)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            if let artwork {
                Image(nsImage: artwork)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 1080, height: 1080)
                    .blur(radius: 90)
                    .opacity(0.55)
                    .clipped()
            }
            LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0.35)], startPoint: .top, endPoint: .bottom)

            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: "quote.opening")
                    .font(.system(size: 54, weight: .bold))
                    .foregroundStyle(.white.opacity(0.55))
                Spacer(minLength: 30)
                Text(text)
                    .font(.system(size: text.count > 70 ? 62 : 78, weight: .heavy))
                    .tracking(-1)
                    .foregroundStyle(.white)
                    .lineSpacing(6)
                    .minimumScaleFactor(0.5)
                    .shadow(color: .white.opacity(0.25), radius: 14)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 30)
                HStack(spacing: 22) {
                    Group {
                        if let artwork {
                            Image(nsImage: artwork).resizable().aspectRatio(contentMode: .fill)
                        } else {
                            Color.white.opacity(0.2)
                        }
                    }
                    .frame(width: 110, height: 110)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .shadow(color: .black.opacity(0.4), radius: 16, y: 8)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(title).font(.system(size: 34, weight: .bold)).foregroundStyle(.white).lineLimit(1)
                        Text(artist).font(.system(size: 28, weight: .medium)).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                    }
                    Spacer()
                    Text("RuneIsland")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
            .padding(90)
        }
        .frame(width: 1080, height: 1080)
        .environment(\.colorScheme, .dark)
    }
}

enum LyricsShare {
    @MainActor
    static func render(line: LyricLine, media: MediaController) -> NSImage? {
        let card = LyricShareCard(text: line.text, title: media.track?.title ?? "", artist: media.track?.artist ?? "",
                                  artwork: media.artwork, color: media.artworkColor)
        let r = ImageRenderer(content: card)
        r.scale = 1
        return r.nsImage
    }

    @MainActor
    static func copyImage(line: LyricLine, media: MediaController) {
        guard let img = render(line: line, media: media) else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects([img])
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
    }

    @MainActor
    static func saveImage(line: LyricLine, media: MediaController) {
        guard let img = render(line: line, media: media),
              let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        let name = (media.track?.title ?? "Söz").replacingOccurrences(of: "/", with: "-")
        panel.nameFieldStringValue = "\(name) – söz.png"
        panel.directoryURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
        panel.level = .modalPanel
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? png.write(to: url)
    }

    static func copyText(line: LyricLine, media: MediaController) {
        var s = "“\(line.text)”"
        if let t = media.track { s += "\n— \(t.artist), \(t.title)" }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s, forType: .string)
    }
}

// MARK: - Kendi sözünü ekle / düzenle

struct LyricsEditor: View {
    @ObservedObject var lyrics: LyricsService
    @ObservedObject var media: MediaController
    @State var text: String
    let done: () -> Void

    private var hasTimes: Bool { text.range(of: #"\[\d{1,2}:\d{2}"#, options: .regularExpression) != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(lyrics.isCustom ? "Sözleri düzenle" : "Kendi sözünü ekle")
                        .font(.system(size: 20, weight: .bold))
                    Text("\(media.track?.title ?? "") — \(media.track?.artist ?? "")")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
            }
            TextEditor(text: $text)
                .font(.system(size: 14, design: .rounded))
                .scrollContentBackground(.hidden)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.black.opacity(0.25)))
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("Her satıra bir söz yaz ya da yapıştır…")
                            .font(.system(size: 14, design: .rounded))
                            .foregroundStyle(.tertiary)
                            .padding(16)
                            .allowsHitTesting(false)
                    }
                }
            Label(hasTimes ? "Zaman etiketleri bulundu: sözler bu zamanlarla akacak."
                           : "Zaman yoksa satırlar şarkıya otomatik yayılır. Kaydırma ayarı (Ayarlar › Sözler) ile ince ayar yapabilirsin.",
                  systemImage: hasTimes ? "checkmark.circle.fill" : "wand.and.stars")
                .font(.system(size: 12))
                .foregroundStyle(hasTimes ? .green : .secondary)
            HStack {
                if lyrics.isCustom {
                    Button("Sözlerimi Sil", role: .destructive) {
                        lyrics.removeCustom()
                        done()
                    }
                }
                Spacer()
                Button("Vazgeç") { done() }
                    .keyboardShortcut(.cancelAction)
                Button("Kaydet") {
                    lyrics.saveCustom(text)
                    done()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 520, height: 520)
        .background(Color(white: 0.12))
        .environment(\.colorScheme, .dark)
    }
}
