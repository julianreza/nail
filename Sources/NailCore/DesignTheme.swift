import Foundation

/// Tema pilihan pemilik untuk semua layar desain. Bagian yang nil memakai nilai asli dari agent.
///
/// HTML dari agent tidak diubah: tema ditambahkan sebagai nilai pengganti untuk variabel CSS
/// yang sudah ditentukan, jadi susunan layarnya tetap dan nilai aslinya selalu bisa dipakai lagi.
public struct DesignTheme: Codable, Hashable, Sendable {
    public enum Backdrop: String, Codable, CaseIterable, Sendable { case light, cream, dark }
    public enum Typeface: String, Codable, CaseIterable, Sendable { case clean, classic, round }
    public enum Corners: String, Codable, CaseIterable, Sendable { case sharp, medium, round }

    /// Warna utama sebagai 0xRRGGBB.
    public var primary: UInt32?
    public var backdrop: Backdrop?
    public var typeface: Typeface?
    public var corners: Corners?

    public init(primary: UInt32? = nil, backdrop: Backdrop? = nil, typeface: Typeface? = nil, corners: Corners? = nil) {
        self.primary = primary
        self.backdrop = backdrop
        self.typeface = typeface
        self.corners = corners
    }

    public static let original = DesignTheme()
    public static let presets: [(name: String, theme: DesignTheme)] = [
        ("Asli", original),
        ("Kedai kopi", DesignTheme(primary: 0xB4472A, backdrop: .cream, typeface: .classic, corners: .medium)),
        ("Modern", DesignTheme(primary: 0x2563EB, backdrop: .light, typeface: .clean, corners: .round)),
        ("Malam", DesignTheme(primary: 0xF2B81F, backdrop: .dark, typeface: .round, corners: .round)),
    ]

    /// Variabel yang wajib ditentukan setiap layar di `:root`, beserta gunanya.
    public static let variables: [(name: String, use: String)] = [
        ("--utama", "warna utama, untuk latar tombol utama dan pilihan aktif"),
        ("--di-atas-utama", "teks dan ikon di atas --utama"),
        ("--utama-teks", "teks atau ikon berwarna utama di atas latar biasa"),
        ("--latar", "latar halaman"),
        ("--permukaan", "latar kartu, isian, dan jendela"),
        ("--teks", "teks utama"),
        ("--teks-pelengkap", "teks kedua"),
        ("--garis", "garis dan bingkai"),
        ("--huruf", "font-family"),
        ("--sudut", "sudut tombol, isian, dan kartu"),
    ]

    /// Layar yang memakai semua variabelnya, jadi temanya bisa diganti tanpa agent.
    public static func fits(_ screen: DesignScreen) -> Bool {
        let values = values(in: screen.html)
        return variables.allSatisfy { values[$0.name] != nil } && screen.html.contains("var(--latar)")
            && screen.html.contains("var(--teks)")
    }

    /// Isi `<style>` untuk satu layar; kosong kalau tidak ada yang diganti.
    public func css(for screen: DesignScreen) -> String {
        let new = overrides(for: screen.html)
        guard !new.isEmpty, Self.fits(screen) else { return "" }
        let status = backdrop.map { Self.status(in: screen.html, on: Self.colors($0)) } ?? ""
        let scheme = backdrop.map { "color-scheme:\($0 == .dark ? "dark" : "light");" } ?? ""
        return ":root{\(scheme)\(new.map { "\($0.name):\($0.value)!important" }.joined(separator: ";"))\(status)}"
    }

    /// Awalan variabel untuk teks berwarna status yang ada langsung di latar biasa.
    static let statusPrefix = "--status-"

    private static func status(in html: String, on colors: (page: UInt32, surface: UInt32, text: UInt32, secondary: UInt32, line: UInt32)) -> String {
        var result = ""
        for number in 1...20 {
            guard let start = html.range(of: "\(statusPrefix)\(number):"),
                  let color = color(String(html[start.upperBound...].prefix(7))) else { break }
            result += ";\(statusPrefix)\(number):\(hex(readable(color, on: [colors.page, colors.surface])))!important"
        }
        return result
    }

    /// Layar yang siap diberi tema. Desain yang belum memakai variabel diubah kalau warnanya bisa dibaca.
    static func prepared(_ screens: [DesignScreen]) -> [DesignScreen] {
        screens.allSatisfy(fits) ? screens : DesignConversion.convert(screens) ?? screens
    }

    /// Dokumen desain dengan bagian Tema yang sesuai, supaya tahap berikutnya memakai nilai yang sama.
    func document(_ text: String, screens: [DesignScreen]) -> String {
        let plain = Self.withoutSection(text)
        guard let screen = screens.first(where: Self.fits) else { return plain }
        let new = overrides(for: screen.html)
        guard !new.isEmpty else { return plain }
        let lines = new.map { item in
            "- `\(item.name)`: \(item.value) (\(Self.variables.first { $0.name == item.name }?.use ?? ""))"
        }
        return ([plain, "", Self.heading, "",
                 "Dipilih pemilik. Nilai ini menggantikan warna, huruf, dan sudut yang disebut di bagian lain.", ""] + lines)
            .joined(separator: "\n")
    }

    private static let heading = "## Tema"

    static func withoutSection(_ text: String) -> String {
        var kept: [String] = []
        var inside = false
        for line in text.components(separatedBy: "\n") {
            if line.trimmingCharacters(in: .whitespaces) == heading { inside = true; continue }
            if inside, line.hasPrefix("# ") || line.hasPrefix("## ") { inside = false }
            if !inside { kept.append(line) }
        }
        return kept.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Pilihan pemilik dalam kata-kata, untuk agent yang belum punya layarnya.
    var summary: String {
        var lines: [String] = []
        if let primary { lines.append("- Warna utama: \(Self.hex(primary))") }
        if let backdrop {
            let name = switch backdrop { case .light: "terang"; case .cream: "krem hangat"; case .dark: "gelap" }
            lines.append("- Latar: \(name), halaman \(Self.hex(Self.colors(backdrop).page)) dan kartu \(Self.hex(Self.colors(backdrop).surface))")
        }
        if let typeface {
            let name = switch typeface { case .clean: "bersih tanpa kait"; case .classic: "klasik berkait"; case .round: "bulat dan ramah" }
            lines.append("- Huruf: \(name) (\(Self.family(typeface)))")
        }
        if let corners { lines.append("- Sudut tombol dan kartu: \(Self.radius(corners))") }
        return lines.joined(separator: "\n")
    }

    // MARK: - Nilai

    private func overrides(for html: String) -> [(name: String, value: String)] {
        var result: [(name: String, value: String)] = []
        let old = Self.values(in: html)
        if let backdrop {
            let c = Self.colors(backdrop)
            result += [("--latar", Self.hex(c.page)), ("--permukaan", Self.hex(c.surface)), ("--teks", Self.hex(c.text)),
                       ("--teks-pelengkap", Self.hex(c.secondary)), ("--garis", Self.hex(c.line))]
        }
        if let primary {
            result += [("--utama", Self.hex(primary)), ("--di-atas-utama", Self.hex(Self.ink(on: primary)))]
        }
        // Warna utama sebagai teks harus tetap terbaca di latar yang akhirnya dipakai.
        if primary != nil || backdrop != nil, let color = primary ?? old["--utama"].flatMap(Self.color) {
            var grounds = backdrop.map { [Self.colors($0).page, Self.colors($0).surface] }
                ?? ["--latar", "--permukaan"].compactMap { old[$0].flatMap(Self.color) }
            // Juga di atas warna mudanya, mis. baris terpilih.
            if let last = grounds.last { grounds.append(Self.mix(last, color, 0.12)) }
            result.append(("--utama-teks", Self.hex(Self.readable(color, on: grounds))))
        }
        if let typeface { result.append(("--huruf", Self.family(typeface))) }
        if let corners { result.append(("--sudut", Self.radius(corners))) }
        return result
    }

    static func colors(_ backdrop: Backdrop) -> (page: UInt32, surface: UInt32, text: UInt32, secondary: UInt32, line: UInt32) {
        switch backdrop {
        case .light: (0xF8FAFC, 0xFFFFFF, 0x0F172A, 0x526075, 0xDDE3EA)
        case .cream: (0xF6F1E7, 0xFFFDF8, 0x2A2119, 0x6B5D4E, 0xE2D8C6)
        case .dark: (0x17191C, 0x22252A, 0xF1F2F4, 0xA9B0BA, 0x383D45)
        }
    }

    private static func family(_ typeface: Typeface) -> String {
        switch typeface {
        case .clean: "-apple-system,system-ui,'Segoe UI',Roboto,sans-serif"
        case .classic: "Georgia,'Times New Roman',serif"
        case .round: "ui-rounded,'SF Pro Rounded',Nunito,system-ui,sans-serif"
        }
    }

    private static func radius(_ corners: Corners) -> String {
        switch corners {
        case .sharp: "2px"
        case .medium: "10px"
        case .round: "20px"
        }
    }

    /// Putih atau hitam, mana yang terbaca di atas `color`.
    static func ink(on color: UInt32) -> UInt32 { contrast(0xFFFFFF, color) >= 4.5 ? 0xFFFFFF : 0x000000 }

    /// Warna yang sama, digelapkan atau diterangkan secukupnya sampai terbaca.
    static func readable(_ color: UInt32, on grounds: [UInt32]) -> UInt32 {
        guard let first = grounds.first else { return color }
        let target = ink(on: first)
        for step in 0...20 {
            let mixed = mix(color, target, Double(step) / 20)
            if grounds.allSatisfy({ contrast(mixed, $0) >= 4.5 }) { return mixed }
        }
        return target
    }

    static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    static func channels(_ color: UInt32) -> [Double] {
        [16, 8, 0].map { Double((color >> UInt32($0)) & 0xFF) }
    }

    private static func luminance(_ color: UInt32) -> Double {
        let linear = channels(color).map { value -> Double in
            let part = value / 255
            return part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4)
        }
        return linear[0] * 0.2126 + linear[1] * 0.7152 + linear[2] * 0.0722
    }

    /// Selisih kanal terbesar, 0 sampai 255.
    static func distance(_ a: UInt32, _ b: UInt32) -> Double {
        zip(channels(a), channels(b)).map { abs($0 - $1) }.max() ?? 0
    }

    static func mix(_ a: UInt32, _ b: UInt32, _ amount: Double) -> UInt32 {
        zip(channels(a), channels(b)).reduce(0) { $0 << 8 | UInt32(($1.0 + ($1.1 - $1.0) * amount).rounded()) }
    }

    static func hex(_ color: UInt32) -> String { String(format: "#%06X", color & 0xFFFFFF) }

    static func color(_ text: String) -> UInt32? {
        guard text.hasPrefix("#") else { return nil }
        var digits = String(text.dropFirst())
        if digits.count == 3 { digits = digits.map { "\($0)\($0)" }.joined() }
        return digits.count == 6 ? UInt32(digits, radix: 16) : nil
    }

    /// Nilai pertama setiap variabel yang ditentukan di HTML.
    private static func values(in html: String) -> [String: String] {
        var result: [String: String] = [:]
        for name in variables.map(\.name) {
            var start = html.startIndex
            while let found = html.range(of: name, range: start..<html.endIndex) {
                start = found.upperBound
                let rest = html[found.upperBound...].drop(while: \.isWhitespace)
                guard rest.first == ":" else { continue }
                let value = rest.dropFirst().prefix { $0 != ";" && $0 != "}" && $0 != "<" }
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty { result[name] = value; break }
            }
        }
        return result
    }
}
