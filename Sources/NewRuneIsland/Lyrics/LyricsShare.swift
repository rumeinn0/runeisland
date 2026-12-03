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
        let name = (media.track?.title ?? L10n.s("Lyrics", tr: "Söz", de: "Liedtext", fr: "Paroles", es: "Letra", ja: "歌詞", zh: "歌词")).replacingOccurrences(of: "/", with: "-")
        panel.nameFieldStringValue = "\(name) – " + L10n.s("lyrics", tr: "söz", de: "Liedtext", fr: "paroles", es: "letra", ja: "歌詞", zh: "歌词") + ".png"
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
                    Text(lyrics.isCustom ? L10n.s("Edit Lyrics", tr: "Sözleri düzenle", de: "Liedtexte bearbeiten", fr: "Modifier les paroles", es: "Editar letras", ja: "歌詞を編集", zh: "编辑歌词") : L10n.s("Add Your Own Lyrics", tr: "Kendi sözünü ekle", de: "Eigene Liedtexte hinzufügen", fr: "Ajouter vos paroles", es: "Añadir tu propia letra", ja: "自分の歌詞を追加", zh: "添加自己的歌词"))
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
                        Text(L10n.s("Type or paste one lyric per line…", tr: "Her satıra bir söz yaz ya da yapıştır…", de: "Eine Zeile pro Liedtextzeile eingeben oder einfügen…", fr: "Saisissez ou collez une parole par ligne…", es: "Escribe o pega una frase por línea…", ja: "1行ごとに歌詞を入力または貼り付け…", zh: "每行输入或粘贴一句歌词…"))
                            .font(.system(size: 14, design: .rounded))
                            .foregroundStyle(.tertiary)
                            .padding(16)
                            .allowsHitTesting(false)
                    }
                }
            Label(hasTimes ? L10n.s("Time tags found: lyrics will follow these timings.", tr: "Zaman etiketleri bulundu: sözler bu zamanlarla akacak.", de: "Zeitmarken gefunden: Die Liedtexte folgen diesem Timing.", fr: "Balises de temps trouvées : les paroles suivront ce timing.", es: "Etiquetas de tiempo encontradas: la letra seguirá estos tiempos.", ja: "タイムタグが見つかりました。歌詞はこのタイミングで流れます。", zh: "找到时间标签：歌词将按此时间滚动。")
                           : L10n.s("Without timings, lines are spread across the song automatically. Fine-tune with the sync offset (Settings › Lyrics).", tr: "Zaman yoksa satırlar şarkıya otomatik yayılır. Kaydırma ayarı (Ayarlar › Sözler) ile ince ayar yapabilirsin.", de: "Ohne Zeitmarken werden die Zeilen automatisch auf den Song verteilt. Feinabstimmung über den Versatz (Einstellungen › Liedtexte).", fr: "Sans temps, les lignes sont réparties automatiquement sur le titre. Ajustez avec le décalage (Réglages › Paroles).", es: "Sin tiempos, las líneas se reparten automáticamente por la canción. Ajusta con el desfase (Ajustes › Letras).", ja: "タイミングがない場合、行は曲全体に自動で配分されます。オフセット設定（設定 › 歌詞）で微調整できます。", zh: "没有时间标签时，歌词会自动分布到整首歌。可通过偏移设置（设置 › 歌词）微调。"),
                  systemImage: hasTimes ? "checkmark.circle.fill" : "wand.and.stars")
                .font(.system(size: 12))
                .foregroundStyle(hasTimes ? .green : .secondary)
            HStack {
                if lyrics.isCustom {
                    Button(L10n.s("Delete My Lyrics", tr: "Sözlerimi Sil", de: "Meine Liedtexte löschen", fr: "Supprimer mes paroles", es: "Eliminar mi letra", ja: "自分の歌詞を削除", zh: "删除我的歌词"), role: .destructive) {
                        lyrics.removeCustom()
                        done()
                    }
                }
                Spacer()
                Button(L10n.s("Cancel", tr: "Vazgeç", de: "Abbrechen", fr: "Annuler", es: "Cancelar", ja: "キャンセル", zh: "取消")) { done() }
                    .keyboardShortcut(.cancelAction)
                Button(L10n.s("Save", tr: "Kaydet", de: "Sichern", fr: "Enregistrer", es: "Guardar", ja: "保存", zh: "保存")) {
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
