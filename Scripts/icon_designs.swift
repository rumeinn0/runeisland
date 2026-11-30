// Simge seçenekleri: swift Scripts/icon_designs.swift <çıktı-klasörü> [seçenek]
// Her seçenek 1024×1024 PNG olarak çizilir (macOS ızgarası: 824 pt gövde, 100 pt kenar boşluğu).
import AppKit
import SwiftUI

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icons"
let only = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : nil
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

let R: CGFloat = 185   // gövde köşe yarıçapı
let B: CGFloat = 824   // gövde boyu

// MARK: - Ortak parçalar

/// Gövde: kıvrımlı kare + üstte ince ışık kenarı + hafif dış gölge.
struct IconBody<Content: View>: View {
    @ViewBuilder var content: Content
    var rim: Double = 0.35
    var body: some View {
        ZStack {
            content
        }
        .frame(width: B, height: B)
        .clipShape(RoundedRectangle(cornerRadius: R, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: R, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white.opacity(rim), .white.opacity(0.02), .white.opacity(rim * 0.3)],
                                             startPoint: .top, endPoint: .bottom), lineWidth: 3)
        )
        .shadow(color: .black.opacity(0.35), radius: 22, y: 12)
        .frame(width: 1024, height: 1024)
    }
}

/// Parlak siyah ada: hafif iç parlama ve üst yansıma.
struct IslandPill: View {
    var width: CGFloat
    var height: CGFloat
    var body: some View {
        Capsule(style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.13), Color(white: 0.02)], startPoint: .top, endPoint: .bottom))
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.0), .white.opacity(0.08)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 2.5)
            )
            .frame(width: width, height: height)
    }
}

struct Equalizer: View {
    var heights: [CGFloat]
    var barWidth: CGFloat
    var spacing: CGFloat
    var colors: [Color]
    var body: some View {
        HStack(alignment: .center, spacing: spacing) {
            ForEach(Array(heights.enumerated()), id: \.offset) { _, h in
                Capsule().fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                    .frame(width: barWidth, height: h)
            }
        }
    }
}

// MARK: - 1. Gece Işığı — koyu lacivert, adanın altından süzülen renkli ışık

struct OptionAurora: View {
    var body: some View {
        IconBody {
            LinearGradient(colors: [Color(red: 0.05, green: 0.06, blue: 0.16), Color(red: 0.02, green: 0.02, blue: 0.06)],
                           startPoint: .top, endPoint: .bottom)
            // Renkli ışık halkası
            ZStack {
                Ellipse().fill(Color(red: 0.45, green: 0.3, blue: 1.0)).frame(width: 520, height: 260).offset(x: -150, y: 40)
                Ellipse().fill(Color(red: 1.0, green: 0.3, blue: 0.55)).frame(width: 480, height: 240).offset(x: 140, y: 60)
                Ellipse().fill(Color(red: 1.0, green: 0.62, blue: 0.25)).frame(width: 360, height: 200).offset(x: 40, y: 150)
                Ellipse().fill(Color(red: 0.2, green: 0.75, blue: 1.0)).frame(width: 340, height: 180).offset(x: -40, y: -60)
            }
            .blur(radius: 90)
            .opacity(0.9)
            .offset(y: 60)
            // Ada
            ZStack {
                IslandPill(width: 560, height: 150)
                HStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(LinearGradient(colors: [Color(red: 1, green: 0.55, blue: 0.3), Color(red: 0.9, green: 0.2, blue: 0.55)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 88, height: 88)
                    Spacer()
                    Equalizer(heights: [40, 78, 56, 92, 48], barWidth: 16, spacing: 12,
                              colors: [Color(red: 1, green: 0.5, blue: 0.7), Color(red: 0.7, green: 0.45, blue: 1)])
                }
                .padding(.horizontal, 34)
                .frame(width: 560)
            }
            .shadow(color: Color(red: 0.6, green: 0.35, blue: 1).opacity(0.6), radius: 40, y: 20)
            .offset(y: -40)
        }
    }
}

// MARK: - 2. Cam Ada — canlı degrade üzerinde Liquid Glass bir kart, içinde siyah ada

struct OptionGlass: View {
    var body: some View {
        IconBody(content: {
            LinearGradient(colors: [Color(red: 0.38, green: 0.25, blue: 0.95), Color(red: 0.88, green: 0.3, blue: 0.65),
                                    Color(red: 1.0, green: 0.62, blue: 0.38)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            // Arkada yumuşak renk lekeleri (cam bunları kırıyormuş gibi)
            Circle().fill(Color(red: 1, green: 0.85, blue: 0.4)).frame(width: 360).blur(radius: 70).offset(x: 220, y: 230).opacity(0.7)
            Circle().fill(Color(red: 0.3, green: 0.7, blue: 1)).frame(width: 320).blur(radius: 80).offset(x: -250, y: -240).opacity(0.6)
            // Cam kart
            ZStack {
                RoundedRectangle(cornerRadius: 120, style: .continuous)
                    .fill(.white.opacity(0.16))
                    .background(RoundedRectangle(cornerRadius: 120, style: .continuous).fill(.white.opacity(0.06)).blur(radius: 10))
                RoundedRectangle(cornerRadius: 120, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.85), .white.opacity(0.15), .white.opacity(0.4)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 4)
                // Üst parlama
                RoundedRectangle(cornerRadius: 120, style: .continuous)
                    .fill(LinearGradient(stops: [.init(color: .white.opacity(0.35), location: 0),
                                                 .init(color: .white.opacity(0), location: 0.45)],
                                         startPoint: .top, endPoint: .bottom))
                    .padding(6)
                VStack(spacing: 46) {
                    IslandPill(width: 330, height: 96)
                    // "Şimdi çalıyor" satırları
                    VStack(alignment: .leading, spacing: 22) {
                        Capsule().fill(.white.opacity(0.95)).frame(width: 300, height: 30)
                        Capsule().fill(.white.opacity(0.55)).frame(width: 200, height: 26)
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.3)).frame(width: 420, height: 14)
                            Capsule().fill(.white).frame(width: 250, height: 14)
                        }
                        .padding(.top, 14)
                    }
                    .frame(width: 420, alignment: .leading)
                }
            }
            .frame(width: 560, height: 560)
            .shadow(color: .black.opacity(0.25), radius: 40, y: 24)
        }, rim: 0.45)
    }
}

// MARK: - 3. Genişleyen Ada — siyah zemin, adadan açılan renkli dalga

struct OptionMorph: View {
    var body: some View {
        IconBody {
            LinearGradient(colors: [Color(white: 0.16), Color(white: 0.04)], startPoint: .top, endPoint: .bottom)
            // Dalga ışığı
            ZStack {
                ForEach(0..<3) { i in
                    RoundedRectangle(cornerRadius: 170, style: .continuous)
                        .strokeBorder(AngularGradient(colors: [Color(red: 0.4, green: 0.5, blue: 1), Color(red: 0.95, green: 0.35, blue: 0.75),
                                                               Color(red: 1, green: 0.65, blue: 0.3), Color(red: 0.35, green: 0.85, blue: 0.9),
                                                               Color(red: 0.4, green: 0.5, blue: 1)],
                                                       center: .center), lineWidth: 10)
                        .frame(width: 400 + CGFloat(i) * 130, height: 150 + CGFloat(i) * 130)
                        .opacity(0.85 - Double(i) * 0.28)
                        .blur(radius: CGFloat(i) * 5)
                }
            }
            .shadow(color: Color(red: 0.9, green: 0.4, blue: 0.8).opacity(0.7), radius: 30)
            IslandPill(width: 400, height: 150)
            Equalizer(heights: [34, 70, 50, 84, 44, 62], barWidth: 15, spacing: 13,
                      colors: [.white, .white.opacity(0.7)])
        }
    }
}

// MARK: - 4. Gümüş — açık, Apple uygulamaları gibi beyaz zemin, ada ve altında renk ışıması

struct OptionSilver: View {
    var body: some View {
        IconBody(content: {
            LinearGradient(colors: [Color(white: 0.99), Color(white: 0.86)], startPoint: .top, endPoint: .bottom)
            // Adanın etrafındaki Siri benzeri yumuşak ışıma (özgün renk karışımı)
            Capsule()
                .fill(AngularGradient(colors: [Color(red: 0.35, green: 0.45, blue: 1), Color(red: 0.85, green: 0.3, blue: 0.95),
                                               Color(red: 1, green: 0.4, blue: 0.5), Color(red: 1, green: 0.7, blue: 0.3),
                                               Color(red: 0.3, green: 0.8, blue: 0.95), Color(red: 0.35, green: 0.45, blue: 1)],
                                      center: .center))
                .frame(width: 600, height: 230)
                .blur(radius: 55)
                .opacity(0.9)
            ZStack {
                IslandPill(width: 580, height: 190)
                HStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(LinearGradient(colors: [Color(red: 0.35, green: 0.45, blue: 1), Color(red: 0.85, green: 0.3, blue: 0.95)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 112, height: 112)
                    Spacer()
                    Equalizer(heights: [46, 92, 64, 112, 56], barWidth: 19, spacing: 14,
                              colors: [Color(red: 1, green: 0.55, blue: 0.5), Color(red: 1, green: 0.4, blue: 0.7)])
                }
                .padding(.horizontal, 40)
                .frame(width: 580)
            }
            .shadow(color: .black.opacity(0.3), radius: 30, y: 16)
        }, rim: 0.9)
    }
}

// MARK: - Çizim

@MainActor func render<V: View>(_ v: V, name: String) {
    let r = ImageRenderer(content: v.frame(width: 1024, height: 1024))
    r.scale = 1
    guard let cg = r.cgImage else { print("çizilemedi: \(name)"); return }
    let rep = NSBitmapImageRep(cgImage: cg)
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(outDir)/\(name).png"))
    print("✓ \(name)")
}

MainActor.assumeIsolated {
    let all: [(String, AnyView)] = [("1-gece-isigi", AnyView(OptionAurora())), ("2-cam-ada", AnyView(OptionGlass())),
                                    ("3-genisleyen-ada", AnyView(OptionMorph())), ("4-gumus", AnyView(OptionSilver()))]
    for (n, v) in all where only == nil || n.hasPrefix(only!) { render(v, name: n) }
    // Yan yana önizleme
    if only == nil {
        let sheet = HStack(spacing: 0) { ForEach(0..<all.count, id: \.self) { i in all[i].1.frame(width: 1024, height: 1024) } }
            .background(LinearGradient(colors: [Color(white: 0.93), Color(white: 0.8)], startPoint: .top, endPoint: .bottom))
        let r = ImageRenderer(content: sheet.frame(width: 4096, height: 1024))
        r.scale = 0.5
        if let cg = r.cgImage {
            try? NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])?
                .write(to: URL(fileURLWithPath: "\(outDir)/hepsi.png"))
            print("✓ hepsi")
        }
    }
}
