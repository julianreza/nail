import AppKit
import NailCore
import SwiftUI

/// Warna, ukuran, gerakan, dan bayangan dari desain di docs/design dan token spec bagian 10.
/// Satu material untuk semua permukaan; kedalaman hanya datang dari bayangan, dengan
/// cahaya dari kiri atas.
enum Theme {
    // MARK: Warna

    static let base = dynamic(0xEBE9E5, 0x2A2A2D)
    static let light = dynamic(0xFFFFFF, 0x414147)
    static let shade = dynamic(0xCDC8C1, 0x141416)
    static let knob = dynamic(0xF1EFEC, 0x303034)
    /// Kartu yang dioper Tetes; lebih terang dari alasnya supaya ubinnya terbaca.
    static let jobCard = dynamic(0xF8F7F5, 0x4A4A51)
    /// Cairan waktu kerja di tabung per hari: netral, tetapi terbaca di atas `base`.
    static let workLiquid = dynamic(0x9A958F, 0x7A7A83)
    static let text = dynamic(0x2B2A2D, 0xECEAE6)
    static let secondary = dynamic(0x635F5B, 0xABA8A3)
    /// Warna aksen: hijau laut. Namanya tetap `coral` dari warna pertamanya, yang diganti
    /// pemilik pada 25 Desember 2026.
    static let coral = Color(hex: 0x2FB3A8)
    /// Sisi teduh dan sisi terang permukaan aksen yang cembung.
    static let coralShade = Color(hex: 0x0B625B).opacity(0.8)
    static let coralLight = Color(hex: 0xB9F3EB).opacity(0.75)
    static let coralText = dynamic(0x0B625B, 0x6AD3C9)
    static let onCoral = Color(hex: 0x2B2A2D)
    /// Hijau zaitun, supaya "selesai" tidak tertukar dengan aksen hijau laut.
    static let success = dynamic(0x4F6814, 0xBFD36B)
    static let reading = dynamic(0xF8F7F5, 0x1F1F22)
    static let highlight = dynamic(0xD5EBE7, 0x23433F)
    static let skeleton = dynamic(0xDEDAD5, 0x3A3A3F)
    static let skeletonGlint = dynamic(0xF4F2EF, 0x4C4C53)
    static let skeletonText = dynamic(0xC9BDB3, 0x6E6A66)
    static let gutter = dynamic(0x77726D, 0x8A857F)
    static let grid = dynamic(0xD3CEC8, 0x333338)
    static let scrim = Color.black.opacity(0.32)
    static let dimmed = Color(hex: 0x2B2A2D).opacity(0.5)

    /// Merah bata, hanya untuk yang gagal, salah, perlu perbaikan, atau menghapus. Yang aktif atau
    /// menunggu pemilik memakai `coral` dan `coralText`.
    static let danger = dynamic(0xA3352A, 0xF08A7C)

    // MARK: Pohon keputusan

    /// Sembilan titik latar cair, baris demi baris. Birunya hanya dipakai di sini.
    static let lagoon = [
        dynamic(0xCDEBE6, 0x12211F), dynamic(0x8CE2D7, 0x1D544E), dynamic(0xC2E9E3, 0x122523),
        dynamic(0x55C4B9, 0x1F6F68), dynamic(0xBDEBE4, 0x183F3B), dynamic(0x2FB3A8, 0x1F5F59),
        dynamic(0x2FB3A8, 0x2A9389), dynamic(0x7FDDD2, 0x1B5650), dynamic(0x5F8BE6, 0x2B4A9A),
    ]
    /// Cabang yang tidak dipilih. Teksnya tetap `secondary`, jadi tetap terbaca.
    static let branchDim = dynamic(0xDCE9E6, 0x1E2D2C)
    static let pill = Color(hex: 0x17181A)
    static let onPill = Color(hex: 0xF4F2EF)

    // MARK: Ukuran

    static let cardRadius: CGFloat = 26
    static let sectionRadius: CGFloat = 28
    static let rowRadius: CGFloat = 18
    static let controlHeight: CGFloat = 44
    static let smallControlHeight: CGFloat = 36
    static let fieldHeight: CGFloat = 48
    /// Jarak yang dijangkau bayangan luar kartu; dipakai `ShadowScrollView`.
    static let shadowRoom: CGFloat = 20

    // MARK: Gerakan

    /// Gerakan utama app: 420 ms dengan kurva yang cepat di awal.
    static let ease = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.42)
    static let hover = Animation.easeOut(duration: 0.14)

    /// Dengan Reduce Motion semua gerakan langsung terjadi, jadi animasinya `nil`.
    static func ease(_ reduceMotion: Bool) -> Animation? { reduceMotion ? nil : ease }
    static func hover(_ reduceMotion: Bool) -> Animation? { reduceMotion ? nil : hover }
    /// Gerakan masuk yang lebih lambat, untuk satu-satunya animasi besar (rel alur).
    static func travel(_ reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .timingCurve(0.22, 1, 0.36, 1, duration: 0.45)
    }
    /// Satu langkah estafet di dalam `travel`: dimulai setelah `delay` dan tetap selesai
    /// bersama gerakan 450 ms-nya.
    static func relay(_ reduceMotion: Bool, after delay: Double = 0) -> Animation? {
        reduceMotion ? nil : .timingCurve(0.22, 1, 0.36, 1, duration: 0.45 - delay).delay(delay)
    }

    // MARK: Agent

    /// Agent dibedakan dengan simbol dan nama, bukan warna (spec bagian 10), jadi
    /// semua agent memakai satu warna; titik ticket tetap satu jalur kode.
    static func color(for agent: AgentID) -> Color { text }

    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            NSColor(hex: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        })
    }
}

/// Pembalikan bayangan saat menangkap foto layar.
///
/// `cacheDisplay` di jendela luar layar menggambar bayangan luar dengan sumbu y
/// terbalik (bayangan dalam tidak ikut terbalik), jadi tanpa ini foto layar
/// menunjukkan cahaya dari kiri bawah. Snapshots menyalakannya supaya foto sama
/// dengan yang terlihat di Mac; app yang berjalan tidak pernah menyalakannya.
@MainActor
enum Capture {
    static var isOffscreen = false
    static func flip(_ y: CGFloat) -> CGFloat { isOffscreen ? -y : y }
}

extension NSColor {
    nonisolated convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Color {
    init(hex: UInt32) { self.init(nsColor: NSColor(hex: hex)) }
}

extension Font {
    static func nail(_ size: CGFloat = 14, _ weight: Font.Weight = .medium) -> Font { .system(size: size, weight: weight) }
    static func nailMono(_ size: CGFloat = 13) -> Font { .system(size: size, weight: .medium, design: .monospaced) }
}

extension AgentID {
    var name: String {
        switch self {
        case .claude: "Claude"
        case .codex: "Codex"
        case .hermes: "Hermes"
        case .stitch: "Stitch"
        }
    }

    /// Simbol pembeda agent, karena warna tidak dipakai untuk membedakannya.
    var symbol: String {
        switch self {
        case .claude: "asterisk"
        case .codex: "hexagon"
        case .hermes: "bird"
        case .stitch: "paintbrush.pointed"
        }
    }
}

extension Stage {
    /// Simbol perannya, atau agent-nya kalau tanpa peran.
    var workerSymbol: String { role?.symbol ?? agent.symbol }
}

extension Role {
    /// Model yang ditawarkan; nama lain bisa diketik.
    static let models = [("opus", "Opus"), ("sonnet", "Sonnet"), ("haiku", "Haiku")]

    static func modelName(_ model: String) -> String { models.first { $0.0 == model }?.1 ?? model }
}

// MARK: - Pergantian isi

extension View {
    /// Isi baru memudar masuk sambil naik sedikit setiap kali `key` berubah.
    ///
    /// Identitas isinya tidak diganti, jadi teks yang sedang diketik dan panel yang
    /// dibuka pemilik tidak hilang.
    func fadesIn(on key: some Equatable) -> some View { modifier(FadeIn(key: key)) }
}

private struct FadeIn<Key: Equatable>: ViewModifier {
    let key: Key
    @State private var shown = 1.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown)
            .offset(y: (1 - shown) * 20)
            .onChange(of: key) {
                guard !reduceMotion else { return }
                // Dua langkah: hilang seketika, lalu muncul di giliran berikutnya. Kalau
                // disatukan, SwiftUI bergerak dari keadaan lama yang sudah penuh, jadi
                // di layar isinya langsung melompat.
                var instant = Transaction()
                instant.disablesAnimations = true
                withTransaction(instant) { shown = 0 }
                Task { @MainActor in
                    withAnimation(Theme.ease) { shown = 1 }
                }
            }
    }
}

// MARK: - Permukaan

enum Depth: Equatable {
    case raised
    case sunken
    case flat

    /// Makin kecil untuk kontrol yang lebih kecil; 1 untuk kartu.
    case small(CGFloat)
}

/// Permukaan timbul atau cekung. Semua bayangan di app lewat sini, jadi arah cahaya
/// dan pembalikan untuk foto layar hanya diatur di satu tempat.
///
/// Jangan memakai `Shape` telanjang sebagai isi (mis. `Capsule().frame(...).surface(...)`):
/// bentuk telanjang digambar dengan warna teks dan menutupi permukaannya. Pakai `Well`.
struct Surface<S: Shape>: View {
    let shape: S
    var depth: Depth = .raised
    var amount: CGFloat = 1
    var fill: Color = Theme.base

    var body: some View {
        switch depth {
        case .raised:
            shape.fill(fill)
                .shadow(color: Theme.light, radius: 6 * amount, x: -5 * amount, y: Capture.flip(-5 * amount))
                .shadow(color: Theme.shade, radius: 7 * amount, x: 6 * amount, y: Capture.flip(6 * amount))
        case .small(let scale):
            shape.fill(fill)
                .shadow(color: Theme.light, radius: 2.5 * scale, x: -2 * scale, y: Capture.flip(-2 * scale))
                .shadow(color: Theme.shade, radius: 3 * scale, x: 3 * scale, y: Capture.flip(3 * scale))
        case .sunken:
            shape.fill(fill
                .shadow(.inner(color: Theme.shade, radius: 3.5 * amount, x: 3 * amount, y: 3 * amount))
                .shadow(.inner(color: Theme.light, radius: 3.5 * amount, x: -3 * amount, y: -3 * amount)))
        case .flat:
            shape.fill(fill)
        }
    }
}

/// Permukaan tanpa isi: jalur sakelar, garis pemisah, kotak centang.
///
/// Bentuk telanjang sebagai isi akan digambar dengan warna teks, jadi permukaan yang
/// tidak punya isi dibuat lewat `Color.clear` berukuran tetap.
struct Well<S: Shape>: View {
    var shape: S
    var width: CGFloat
    var height: CGFloat?
    var depth: Depth = .sunken
    var amount: CGFloat = 1
    var fill: Color = Theme.base

    var body: some View {
        Color.clear
            .frame(width: width, height: height ?? width)
            .surface(shape, depth, amount: amount, fill: fill)
    }
}

extension View {
    func surface(_ shape: some Shape, _ depth: Depth = .raised, amount: CGFloat = 1, fill: Color = Theme.base) -> some View {
        background { Surface(shape: shape, depth: depth, amount: amount, fill: fill) }
    }

    /// Panel kartu tempat isi diletakkan; dipakai panel, dokumen, dan dialog.
    func kitCard(padding: CGFloat = 20, radius: CGFloat = Theme.cardRadius) -> some View {
        self.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
            .surface(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .meltCard(radius)
    }

    /// Garis fokus keyboard: coral 2 pt, 3 pt di luar bentuknya (spec bagian 10).
    ///
    /// Jendela luar layar memberi fokus ke kontrol pertama, jadi foto layar tidak
    /// menampilkan cincin fokus otomatis; galeri menampilkan status itu dengan `force`.
    func kitFocusRing(_ on: Bool, _ shape: some InsettableShape, force: Bool = false) -> some View {
        // Cincin fokus bawaan macOS dimatikan supaya tidak bertumpuk dengan yang coral.
        focusEffectDisabled().overlay {
            shape
                .strokeBorder(Theme.coral, lineWidth: 2)
                .padding(-3)
                .opacity(force || (on && !Capture.isOffscreen) ? 1 : 0)
        }
    }
}

/// Gulir tegak yang tidak memotong bayangan luar.
///
/// `ScrollView` memotong isinya tepat di tepinya, jadi bayangan kartu berubah menjadi
/// garis kotak. Isinya diberi ruang, lalu gulirnya ditarik keluar sebesar ruang itu,
/// sehingga tata letaknya tetap sama.
struct ShadowScrollView<Content: View>: View {
    var room = Theme.shadowRoom
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            content.padding(room)
        }
        .padding(-room)
    }
}
