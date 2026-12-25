// Menggambar lapisan ikon Nail ke Resources/Nail.icon/Assets.
// Bentuknya dari NailMark, jadi ikon selalu sama dengan logo di splash. Jalankan lagi
// hanya saat logonya berubah:
//
//   swiftc -parse-as-library scripts/make-icon.swift Sources/NailApp/Kit/NailMark.swift -o .build/make-icon && .build/make-icon
//
// Ikonnya selalu versi terang, juga saat Mac memakai mode gelap (pilihan pemilik).
import AppKit
import SwiftUI

func color(_ hex: UInt32) -> Color {
    Color(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
}

let base = color(0xEBE9E5), light = Color.white, shade = color(0xA79F95)

enum Part: String, CaseIterable { case bingkai, huruf, tetes }

struct Layer: View {
    let part: Part

    var body: some View {
        Group {
            if part == .bingkai { frame } else { mark }
        }
        .frame(width: 1024, height: 1024)
    }

    /// Bingkai kotaknya timbul dan disinari dari kiri atas; bidang di dalamnya cekung.
    /// Sudut luarnya dipotong macOS.
    private var frame: some View {
        let plate = RoundedRectangle(cornerRadius: 168, style: .continuous)
        return ZStack {
            LinearGradient(colors: [light, base, color(0xBDB6AC)], startPoint: .topLeading, endPoint: .bottomTrailing)
            plate
                .fill(base
                    .shadow(.inner(color: shade, radius: 22, x: 20, y: 20))
                    .shadow(.inner(color: light, radius: 18, x: -16, y: -16)))
                // Bibir bingkai yang menghadap ke dalam: teduh di kiri atas, terang di kanan bawah.
                .overlay {
                    plate.strokeBorder(LinearGradient(colors: [color(0xB3ABA0), light], startPoint: .topLeading, endPoint: .bottomTrailing),
                                       lineWidth: 5)
                }
                .padding(82)
        }
    }

    private var mark: some View {
        Canvas { context, _ in
            let scale = 7.0
            var ctx = context
            ctx.addFilter(.shadow(color: shade, radius: 22, x: 17, y: 17))
            ctx.addFilter(.shadow(color: light, radius: 17, x: -13, y: -13))
            // Tengah logo (huruf dan tetesnya) tepat di tengah ikon.
            let fit = CGAffineTransform(translationX: 512 - 51.5 * scale, y: 512 - 48.5 * scale).scaledBy(x: scale, y: scale)
            if part == .tetes {
                let d = NailMark.dropSize, c = NailMark.drop
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - d / 2, y: c.y - d / 2, width: d, height: d)).applying(fit), with: .color(color(0x2FB3A8)))
            } else {
                ctx.fill(NailMark.letter.applying(fit),
                         with: .linearGradient(Gradient(colors: [color(0x4A494E), color(0x232226)]),
                                               startPoint: CGPoint(x: 280, y: 280), endPoint: CGPoint(x: 744, y: 744)))
            }
        }
    }
}

@main
struct MakeIcon {
    @MainActor static func main() throws {
        let folder = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "Resources/Nail.icon/Assets")
        for part in Part.allCases {
            let renderer = ImageRenderer(content: Layer(part: part))
            guard let image = renderer.cgImage,
                  let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            else { fatalError("Lapisan \(part.rawValue) gagal digambar.") }
            try png.write(to: folder.appending(path: "\(part.rawValue).png"))
        }
    }
}
