import AppKit
import SwiftUI

// MARK: - Ortak parçalar

/// Panel başlığı: ad, sayı rozeti, sağda eylemler.
private struct PanelHeader<Trailing: View>: View {
    let title: String
    let count: Int
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
            Text("\(count)")
                .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white.opacity(0.6))
                .padding(.horizontal, 6)
                .frame(height: 16)
                .background(Capsule().fill(.white.opacity(0.1)))
                .contentTransition(.numericText(value: Double(count)))
            Spacer(minLength: 6)
            trailing()
        }
        .frame(height: 20)
        .animation(.islandSnappy, value: count)
    }
}

/// İki adımlı temizle: ilk dokunuşta "Emin misin?" olur, 2,5 sn içinde ikinci dokunuş siler.
private struct ClearButton: View {
    let action: () -> Void
    @State private var armed = false
    @State private var work: DispatchWorkItem?

    var body: some View {
        Button {
            if armed {
                work?.cancel()
                withAnimation(.islandSnappy) { armed = false; action() }
            } else {
                withAnimation(.islandSnappy) { armed = true }
                let w = DispatchWorkItem { withAnimation(.islandSnappy) { armed = false } }
                work = w
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: w)
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: armed ? "exclamationmark.circle.fill" : "trash")
                    .contentTransition(.symbolEffect(.replace))
                Text(armed ? "Emin misin?" : "Temizle")
            }
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(armed ? Color(red: 1, green: 0.42, blue: 0.4) : .white.opacity(0.55))
            .padding(.horizontal, 8)
            .frame(height: 20)
            .background(Capsule().fill(armed ? Color.red.opacity(0.18) : .white.opacity(0.07)))
        }
        .buttonStyle(PressScaleStyle(scale: 0.92))
    }
}

/// Küçük filtre düğmesi.
private struct FilterChip: View {
    let title: String
    let symbol: String
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 9, weight: .bold))
                Text(title)
            }
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(on ? .black : .white.opacity(0.6))
            .padding(.horizontal, 8)
            .frame(height: 20)
            .background(Capsule().fill(on ? Color.white.opacity(0.9) : Color.white.opacity(0.07)))
        }
        .buttonStyle(PressScaleStyle(scale: 0.92))
    }
}

/// Liste: üst ve alt kenarda yumuşak kaybolma, kaydırma çubuğu yok.
private struct FadingScroll<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            content()
                .padding(.vertical, 6)
        }
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.07),
                                     .init(color: .black, location: 0.86), .init(color: .clear, location: 1)],
                             startPoint: .top, endPoint: .bottom))
    }
}

private struct EmptyState: View {
    let symbol: String
    let title: String
    let subtitle: String
    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(LinearGradient(colors: [Color(white: 0.22), Color(white: 0.12)], startPoint: .top, endPoint: .bottom))
                Image(systemName: symbol)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.5))
            }
            .frame(width: 78, height: 78)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                Text(subtitle).font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
            }
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

enum RelativeTime {
    private static var fmt: RelativeDateTimeFormatter {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        f.locale = L10n.locale
        return f
    }
    private static var day: DateFormatter {
        let f = DateFormatter()
        f.locale = L10n.locale
        f.setLocalizedDateFormatFromTemplate("d MMMM EEEE")
        return f
    }

    static func short(_ d: Date) -> String {
        Date().timeIntervalSince(d) < 60 ? L10n.t(.now).lowercased(with: L10n.locale) : fmt.localizedString(for: d, relativeTo: Date())
    }

    static func dayTitle(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return L10n.t(.today) }
        if cal.isDateInYesterday(d) { return L10n.t(.yesterday) }
        return day.string(from: d)
    }
}

// MARK: - Pano

struct ClipboardPanel: View {
    @ObservedObject var clipboard: ClipboardWatcher
    @State private var pinnedOnly = false

    var body: some View {
        if clipboard.history.isEmpty {
            EmptyState(symbol: "doc.on.clipboard", title: L10n.t(.clipboardEmptyTitle),
                       subtitle: L10n.t(.clipboardEmptySub))
        } else {
            let items = pinnedOnly ? clipboard.history.filter(\.pinned) : clipboard.history
            VStack(spacing: 2) {
                PanelHeader(title: "Pano", count: clipboard.history.count) {
                    if clipboard.history.contains(where: \.pinned) {
                        FilterChip(title: "Sabitlenen", symbol: "pin.fill", on: pinnedOnly) {
                            withAnimation(.islandSnappy) { pinnedOnly.toggle() }
                        }
                    }
                    ClearButton { clipboard.clear(); pinnedOnly = false }
                }
                FadingScroll {
                    LazyVStack(spacing: 4) {
                        ForEach(items) { item in
                            ClipRow(item: item, copied: clipboard.lastCopiedID == item.id,
                                    copy: { clipboard.copy(item) },
                                    pin: { withAnimation(.islandSnappy) { clipboard.togglePin(item) } },
                                    delete: { withAnimation(.islandSnappy) { clipboard.remove(item) } })
                                .transition(.asymmetric(insertion: .move(edge: .top).combined(with: .opacity),
                                                        removal: .scale(scale: 0.9).combined(with: .opacity)))
                        }
                    }
                    .animation(.islandSnappy, value: items.map(\.id))
                }
            }
        }
    }
}

struct ClipRow: View {
    let item: ClipItem
    let copied: Bool
    let copy: () -> Void
    let pin: () -> Void
    let delete: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 9) {
            tile
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(meta)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.4))
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            if copied {
                Label(L10n.s("Copied", tr: "Kopyalandı", de: "Kopiert", fr: "Copié", es: "Copiado", ja: "コピーしました", zh: "已复制"), systemImage: "checkmark.circle.fill")
                    .labelStyle(.iconOnly)
                    .font(.system(size: 14))
                    .foregroundStyle(Color(red: 0.2, green: 0.85, blue: 0.4))
                    .transition(.scale.combined(with: .opacity))
            } else if hovering {
                HStack(spacing: 2) {
                    rowButton(item.pinned ? "pin.slash.fill" : "pin.fill", help: item.pinned ? L10n.s("Unpin", tr: "Sabitlemeyi kaldır", de: "Loslösen", fr: "Détacher", es: "Desfijar", ja: "固定を解除", zh: "取消固定") : L10n.s("Pin", tr: "Sabitle", de: "Anheften", fr: "Épingler", es: "Fijar", ja: "固定", zh: "固定"), action: pin)
                    rowButton("xmark", help: L10n.s("Delete", tr: "Sil", de: "Löschen", fr: "Supprimer", es: "Eliminar", ja: "削除", zh: "删除"), action: delete)
                }
                .transition(.opacity.combined(with: .scale(scale: 0.8)))
            } else if item.pinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.orange.opacity(0.9))
                    .rotationEffect(.degrees(30))
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 38)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.white.opacity(hovering ? 0.12 : 0.06))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(.white.opacity(item.pinned ? 0.14 : 0), lineWidth: 1))
        )
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onTapGesture(perform: copy)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
        .animation(.islandSnappy, value: copied)
        .contextMenu {
            Button { copy() } label: { Label(L10n.s("Copy", tr: "Kopyala", de: "Kopieren", fr: "Copier", es: "Copiar", ja: "コピー", zh: "拷贝"), systemImage: "doc.on.doc") }
            Button { pin() } label: { Label(item.pinned ? L10n.s("Unpin", tr: "Sabitlemeyi Kaldır", de: "Loslösen", fr: "Détacher", es: "Desfijar", ja: "固定を解除", zh: "取消固定") : L10n.s("Pin", tr: "Sabitle", de: "Anheften", fr: "Épingler", es: "Fijar", ja: "固定", zh: "固定"), systemImage: "pin") }
            if item.kind == .link, let t = item.text, let url = URL(string: t.hasPrefix("www.") ? "https://" + t : t) {
                Button { NSWorkspace.shared.open(url) } label: { Label(L10n.s("Open Link", tr: "Bağlantıyı Aç", de: "Link öffnen", fr: "Ouvrir le lien", es: "Abrir enlace", ja: "リンクを開く", zh: "打开链接"), systemImage: "safari") }
            }
            Divider()
            Button(role: .destructive) { delete() } label: { Label(L10n.s("Delete", tr: "Sil", de: "Löschen", fr: "Supprimer", es: "Eliminar", ja: "削除", zh: "删除"), systemImage: "trash") }
        }
        .help(item.text.map { String($0.prefix(400)) } ?? "")
    }

    private var title: String {
        if item.kind == .image {
            if let img = item.image { return String(format: L10n.s("Image · %d×%d", tr: "Görsel · %d×%d", de: "Bild · %d×%d", fr: "Image · %d×%d", es: "Imagen · %d×%d", ja: "画像 · %d×%d", zh: "图片 · %d×%d"), Int(img.size.width), Int(img.size.height)) }
            return L10n.s("Image", tr: "Görsel", de: "Bild", fr: "Image", es: "Imagen", ja: "画像", zh: "图片")
        }
        // Çok satırlı metnin ilk anlamlı satırı.
        let t = item.text ?? ""
        return t.split(whereSeparator: \.isNewline).first.map(String.init)?
            .trimmingCharacters(in: .whitespaces) ?? t
    }

    private var meta: String {
        var parts: [String] = []
        switch item.kind {
        case .link: parts.append(URL(string: item.text ?? "")?.host ?? L10n.s("Link", tr: "Bağlantı", de: "Link", fr: "Lien", es: "Enlace", ja: "リンク", zh: "链接"))
        case .color: parts.append(L10n.s("Color", tr: "Renk", de: "Farbe", fr: "Couleur", es: "Color", ja: "カラー", zh: "颜色"))
        case .code: parts.append(L10n.s("Code", tr: "Kod", de: "Code", fr: "Code", es: "Código", ja: "コード", zh: "代码"))
        case .image: parts.append(L10n.s("Image", tr: "Görsel", de: "Bild", fr: "Image", es: "Imagen", ja: "画像", zh: "图片"))
        case .text:
            let t = item.text ?? ""
            let lines = t.split(whereSeparator: \.isNewline).count
            parts.append(lines > 1
                         ? String(format: L10n.s("%d lines", tr: "%d satır", de: "%d Zeilen", fr: "%d lignes", es: "%d líneas", ja: "%d行", zh: "%d 行"), lines)
                         : String(format: L10n.s("%d characters", tr: "%d karakter", de: "%d Zeichen", fr: "%d caractères", es: "%d caracteres", ja: "%d文字", zh: "%d 个字符"), t.count))
        }
        parts.append(RelativeTime.short(item.date))
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private var tile: some View {
        let r = RoundedRectangle(cornerRadius: 7, style: .continuous)
        switch item.kind {
        case .image:
            Group {
                if let img = item.image {
                    Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                } else { Color.white.opacity(0.1) }
            }
            .frame(width: 28, height: 28).clipShape(r)
            .overlay(r.strokeBorder(.white.opacity(0.15), lineWidth: 0.5))
        case .color:
            r.fill(Self.color(item.text ?? "") ?? .gray)
                .frame(width: 28, height: 28)
                .overlay(r.strokeBorder(.white.opacity(0.25), lineWidth: 0.5))
        default:
            let (symbol, tint): (String, Color) = switch item.kind {
            case .link: ("link", .blue)
            case .code: ("chevron.left.forwardslash.chevron.right", .orange)
            default: ("text.alignleft", Color(white: 0.55))
            }
            r.fill(tint.opacity(0.22))
                .frame(width: 28, height: 28)
                .overlay(Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint))
        }
    }

    private func rowButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(.white.opacity(0.75))
                .frame(width: 24, height: 24)
                .background(Circle().fill(.white.opacity(0.1)))
        }
        .buttonStyle(PressScaleStyle(scale: 0.85))
        .help(help)
    }

    static func color(_ hex: String) -> Color? {
        var h = hex.trimmingCharacters(in: .whitespaces)
        guard h.hasPrefix("#") else { return nil }
        h.removeFirst()
        if h.count == 3 { h = h.map { "\($0)\($0)" }.joined() }
        guard h.count >= 6, let v = UInt64(h.prefix(6), radix: 16) else { return nil }
        return Color(red: Double((v >> 16) & 0xff) / 255, green: Double((v >> 8) & 0xff) / 255, blue: Double(v & 0xff) / 255)
    }
}

// MARK: - Bildirimler

struct NotificationsPanel: View {
    @ObservedObject var watcher: NotificationWatcher

    var body: some View {
        if !watcher.isTrusted {
            HStack(spacing: 14) {
                EmptyState(symbol: "lock.shield.fill", title: L10n.s("Notification access needed", tr: "Bildirim izni gerekli", de: "Mitteilungszugriff erforderlich", fr: "Accès aux notifications requis", es: "Se requiere acceso a notificaciones", ja: "通知へのアクセスが必要です", zh: "需要通知权限"),
                           subtitle: L10n.s("Grant Accessibility access to show notifications in the island.", tr: "Bildirimleri adada göstermek için Erişilebilirlik izni ver.", de: "Erlaube den Bedienungshilfen-Zugriff, um Mitteilungen in der Insel anzuzeigen.", fr: "Autorisez l’accès Accessibilité pour afficher les notifications dans l’île.", es: "Concede acceso de Accesibilidad para mostrar notificaciones en la isla.", ja: "通知をアイランドに表示するには、アクセシビリティの許可が必要です。", zh: "授予辅助功能权限以在灵动岛中显示通知。"))
                LaunchChip(title: L10n.t(.grantPermission), symbol: "hand.raised.fill", tint: .blue) { watcher.requestPermission() }
                    .frame(maxHeight: .infinity, alignment: .center)
            }
        } else if watcher.history.isEmpty {
            EmptyState(symbol: "bell.slash.fill", title: L10n.s("No notifications", tr: "Bildirim yok", de: "Keine Mitteilungen", fr: "Aucune notification", es: "Sin notificaciones", ja: "通知はありません", zh: "没有通知"),
                       subtitle: L10n.s("Incoming notifications are kept here for 30 days.", tr: "Gelen bildirimler burada 30 gün saklanır.", de: "Eingehende Mitteilungen werden hier 30 Tage aufbewahrt.", fr: "Les notifications reçues sont conservées ici 30 jours.", es: "Las notificaciones recibidas se guardan aquí durante 30 días.", ja: "受信した通知は30日間ここに保存されます。", zh: "收到的通知会在此保留 30 天。"))
        } else {
            VStack(spacing: 2) {
                PanelHeader(title: "Bildirimler", count: watcher.history.count) {
                    ClearButton { watcher.clearHistory() }
                }
                FadingScroll {
                    LazyVStack(alignment: .leading, spacing: 4, pinnedViews: []) {
                        ForEach(groups, id: \.title) { g in
                            Text(g.title)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white.opacity(0.35))
                                .textCase(.uppercase)
                                .padding(.leading, 4)
                                .padding(.top, g.title == groups.first?.title ? 0 : 4)
                            ForEach(g.items) { n in
                                NotificationRow(n: n) { withAnimation(.islandSnappy) { watcher.remove(n) } }
                                    .transition(.asymmetric(insertion: .move(edge: .top).combined(with: .opacity),
                                                            removal: .scale(scale: 0.9).combined(with: .opacity)))
                            }
                        }
                    }
                    .animation(.islandSnappy, value: watcher.history.map(\.id))
                }
            }
        }
    }

    /// Güne göre gruplar: Bugün, Dün, 12 Kasım Salı…
    private var groups: [(title: String, items: [IslandNotification])] {
        var out: [(title: String, items: [IslandNotification])] = []
        for n in watcher.history {
            let t = RelativeTime.dayTitle(n.date)
            if out.last?.title == t { out[out.count - 1].items.append(n) } else { out.append((t, [n])) }
        }
        return out
    }
}

struct NotificationRow: View {
    let n: IslandNotification
    var delete: () -> Void = {}
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            NotificationIcon(image: n.icon, size: 28)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(n.appName)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.45))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if hovering {
                        Button(action: delete) {
                            Image(systemName: "xmark")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(.white.opacity(0.75))
                                .frame(width: 16, height: 16)
                                .background(Circle().fill(.white.opacity(0.14)))
                        }
                        .buttonStyle(PressScaleStyle(scale: 0.85))
                        .help(L10n.s("Delete", tr: "Sil", de: "Löschen", fr: "Supprimer", es: "Eliminar", ja: "削除", zh: "删除"))
                        .transition(.opacity.combined(with: .scale(scale: 0.7)))
                    } else {
                        Text(RelativeTime.short(n.date))
                            .font(.system(size: 10).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.32))
                    }
                }
                .frame(height: 16)
                Text(n.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                if !n.body.isEmpty {
                    Text(n.body)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.62))
                        .lineLimit(2)
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(hovering ? 0.12 : 0.065)))
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture {
            // Bildirimi gönderen uygulamayı aç.
            if let p = n.appPath { NSWorkspace.shared.open(URL(fileURLWithPath: p)) }
        }
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
        .contextMenu {
            if n.appPath != nil {
                Button { NSWorkspace.shared.open(URL(fileURLWithPath: n.appPath!)) } label: {
                    Label(String(format: L10n.s("Open %@", tr: "%@ uygulamasını aç", de: "%@ öffnen", fr: "Ouvrir %@", es: "Abrir %@", ja: "%@を開く", zh: "打开 %@"), n.appName), systemImage: "arrow.up.forward.app")
                }
            }
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString([n.title, n.body].filter { !$0.isEmpty }.joined(separator: "\n"), forType: .string)
            } label: { Label(L10n.s("Copy Text", tr: "Metni kopyala", de: "Text kopieren", fr: "Copier le texte", es: "Copiar texto", ja: "テキストをコピー", zh: "拷贝文本"), systemImage: "doc.on.doc") }
            Divider()
            Button(role: .destructive, action: delete) { Label(L10n.s("Delete", tr: "Sil", de: "Löschen", fr: "Supprimer", es: "Eliminar", ja: "削除", zh: "删除"), systemImage: "trash") }
        }
    }
}
