// Menggambar lapisan ikon Nail (terang dan gelap) ke Resources/Nail.icon/Assets.
// Bentuknya dari NailMark, jadi ikon selalu sama dengan logo di splash. Jalankan lagi
// hanya saat logonya berubah:
//
//   swiftc -parse-as-library scripts/make-icon.swift Sources/NailApp/Kit/NailMark.swift -o .build/make-icon && .build/make-icon
import AppKit
import SwiftUI

/// Muka hurufnya sedikit lebih terang dan bayangannya lebih kuat dari kartu di app, supaya
/// N tetap terbaca sekecil di Dock. Latarnya, warna dasar app, ada di icon.json.
struct Look { let name: String, face: UInt32, light: UInt32, shade: UInt32 }
let looks = [
    Look(name: "terang", face: 0xF3F1EE, light: 0xFFFFFF, shade: 0xA79F95),
    Look(name: "gelap", face: 0x36363B, light: 0x5A5A63, shade: 0x050506),
]

func color(_ hex: UInt32) -> Color {
    Color(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
}

struct Layer: View {
    let look: Look
    let drop: Bool
    var body: some View {
        Canvas { context, _ in
            let scale = 8.3
            var ctx = context
            ctx.addFilter(.shadow(color: color(look.shade), radius: 26, x: 20, y: 20))
            ctx.addFilter(.shadow(color: color(look.light), radius: 20, x: -15, y: -15))
            ctx.addFilter(.shadow(color: color(look.shade).opacity(0.8), radius: 7, x: 2, y: 2))
            // Tengah logo (huruf dan tetesnya) tepat di tengah ikon.
            let fit = CGAffineTransform(translationX: 512 - 51.5 * scale, y: 512 - 48.5 * scale).scaledBy(x: scale, y: scale)
            if drop {
                let d = NailMark.dropSize, c = NailMark.drop
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - d / 2, y: c.y - d / 2, width: d, height: d)).applying(fit), with: .color(color(0x2FB3A8)))
            } else {
                ctx.fill(NailMark.letter.applying(fit), with: .color(color(look.face)))
            }
        }
        .frame(width: 1024, height: 1024)
    }
}

@main
struct MakeIcon {
    @MainActor static func main() throws {
        let folder = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "Resources/Nail.icon/Assets")
        for look in looks {
            for drop in [false, true] {
                let renderer = ImageRenderer(content: Layer(look: look, drop: drop))
                guard let image = renderer.cgImage,
                      let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
                else { fatalError("Lapisan \(look.name) gagal digambar.") }
                try png.write(to: folder.appending(path: "\(drop ? "tetes" : "huruf")-\(look.name).png"))
            }
        }
    }
}
