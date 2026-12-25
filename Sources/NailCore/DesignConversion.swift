import Foundation

/// Memindahkan warna, huruf, dan sudut desain lama ke variabel tema, tanpa agent.
///
/// Hanya CSS yang diubah; elemen dan teksnya tetap. Guna setiap warna dibaca dari tempatnya dipakai:
/// putih sebagai latar berarti permukaan, putih sebagai teks di tombol utama berarti teks di atasnya.
/// Warna yang gunanya tidak jelas, seperti warna status, dibiarkan bersama pasangannya.
struct DesignConversion {
    private typealias Declaration = (name: String, value: String)
    private var page: UInt32 = 0, surface: UInt32 = 0, text: UInt32 = 0, secondary: UInt32 = 0, line: UInt32 = 0, primary: UInt32 = 0
    private var family = "", radius = 0.0
    private var root = ""

    /// Nil kalau warna dasarnya tidak bisa ditentukan.
    static func convert(_ screens: [DesignScreen]) -> [DesignScreen]? {
        guard let conversion = DesignConversion(screens) else { return nil }
        let new = screens.map { DesignScreen(id: $0.id, name: $0.name, html: conversion.rewrite($0.html), isWide: $0.isWide) }
        return new.allSatisfy(DesignTheme.fits) ? new : nil
    }

    private init?(_ screens: [DesignScreen]) {
        let rules = screens.flatMap { screen in Self.styles(in: screen.html).flatMap(Self.rules) }
        let body = rules.filter { $0.selector.split(separator: ",").contains { $0.trimmingCharacters(in: .whitespaces) == "body" } }.flatMap(\.declarations)
        func colors(_ names: Set<String>) -> [UInt32] {
            rules.flatMap(\.declarations).filter { names.contains($0.name) }.flatMap { Self.colors(in: $0.value) }
        }
        let grounds = colors(["background", "background-color"])
        let inks = colors(["color"])
        guard let page = body.last(where: { $0.name.hasPrefix("background") }).flatMap({ Self.colors(in: $0.value).first }),
              let text = body.last(where: { $0.name == "color" }).flatMap({ Self.colors(in: $0.value).first }),
              let family = body.last(where: { $0.name == "font-family" })?.value,
              DesignTheme.contrast(page, text) >= 4.5,
              let primary = Self.common(grounds.filter { Self.isVivid($0) && DesignTheme.contrast($0, page) >= 1.5 }) else { return nil }
        self.page = page
        self.text = text
        self.primary = primary
        self.family = family
        surface = Self.common(grounds.filter { $0 != page && Self.spread($0) <= Self.spread(page) + 9 && DesignTheme.contrast($0, page) < 1.5 }) ?? page
        let ground = surface
        secondary = Self.common(inks.filter { $0 != text && !Self.isVivid($0) && DesignTheme.contrast($0, ground) >= 3 }) ?? text
        let borders = rules.flatMap(\.declarations).filter { Self.isBorder($0.name) }.flatMap { Self.colors(in: $0.value) }
        line = Self.common(borders.filter { $0 != text && !Self.isVivid($0) }) ?? DesignTheme.mix(surface, text, 0.15)
        radius = Self.common(rules.flatMap(\.declarations).filter { $0.name == "border-radius" }.compactMap { Self.radius($0.value) }) ?? 12
        root = [("--utama", DesignTheme.hex(primary)), ("--di-atas-utama", DesignTheme.hex(DesignTheme.ink(on: primary))),
                ("--utama-teks", DesignTheme.hex(primary)), ("--latar", DesignTheme.hex(page)), ("--permukaan", DesignTheme.hex(surface)),
                ("--teks", DesignTheme.hex(text)), ("--teks-pelengkap", DesignTheme.hex(secondary)), ("--garis", DesignTheme.hex(line)),
                ("--huruf", family), ("--sudut", "\(Self.number(radius))px")].map { "\($0.0):\($0.1)" }.joined(separator: ";")
    }

    // MARK: - Menulis ulang

    /// Kode QR butuh pinggiran putih supaya bisa dipindai, juga di latar gelap.
    private static let codeMargin = "svg[shape-rendering=crispEdges]{background:#fff;outline:12px solid #fff}"

    private func rewrite(_ html: String) -> String {
        var status: [UInt32] = []
        var result = Self.replace(html, #"(?is)(<style[^>]*>)(.*?)(</style>)"#) { parts in
            parts[1] + Self.replace(parts[2], #"\{([^{}]*)\}"#) { "{" + block($0[1], &status) + "}" } + parts[3]
        }
        result = Self.replace(result, #"(?is)(<[a-z][^<>]*?\sstyle=")([^"]*)(")"#) { $0[1] + block($0[2], &status) + $0[3] }
        let extra = status.enumerated().map { ";\(DesignTheme.statusPrefix)\($0.offset + 1):\(DesignTheme.hex($0.element))" }.joined()
        guard let style = result.range(of: #"(?i)<style[^>]*>"#, options: .regularExpression) else { return html }
        result.insert(contentsOf: ":root{\(root)\(extra)}\(Self.codeMargin)", at: style.upperBound)
        return result
    }

    private func block(_ css: String, _ status: inout [UInt32]) -> String {
        guard !css.contains("url("), !css.contains("var(") else { return css }
        let declarations = Self.declarations(css)
        let ground = declarations.last { $0.name == "background" || $0.name == "background-color" }.flatMap { Self.colors(in: $0.value).first }
        let ink = declarations.last { $0.name == "color" }.flatMap { Self.colors(in: $0.value).first }
        // Label status: teks dan latarnya saling bergantung, jadi keduanya dibiarkan.
        if let ground, let new = self.ground(ground) {
            if let ink, new != "var(--utama)", self.ink(ink, on: ground) == nil || shade(ink) != nil { return css }
        } else if ground != nil {
            return css
        }
        return declarations.map { item -> String in
            var value = item.value
            switch item.name {
            case "background", "background-color":
                value = swap(value) { self.ground($0) }
            case "color":
                value = swap(value) { color in
                    if let known = self.ink(color, on: ground) { return known }
                    // Teks berwarna status di latar biasa: Nail menyesuaikannya kalau latarnya diganti.
                    if !status.contains(color) { status.append(color) }
                    return "var(\(DesignTheme.statusPrefix)\(status.firstIndex(of: color)! + 1))"
                }
            case "fill", "stroke":
                value = swap(value) { self.ink($0, on: nil) }
            case "border-radius":
                if let size = Self.radius(value) {
                    value = size == radius ? "var(--sudut)" : "calc(var(--sudut)*\(Self.number(size / radius)))"
                }
            case "font-family", "font":
                value = value.replacingOccurrences(of: family, with: "var(--huruf)")
            case let name where Self.isBorder(name):
                value = swap(value) { self.border($0) }
            default: break
            }
            return "\(item.name):\(value)"
        }.joined(separator: ";")
    }

    private func ground(_ color: UInt32) -> String? {
        if color == primary { return "var(--utama)" }
        if color == surface { return "var(--permukaan)" }
        if color == page { return "var(--latar)" }
        if color == text { return "var(--teks)" }
        return mixed(color, [("--permukaan", surface), ("--latar", page)], [("--utama", primary), ("--teks", text)])
    }

    private func ink(_ color: UInt32, on ground: UInt32?) -> String? {
        if ground == text, color == surface || color == page { return color == surface ? "var(--permukaan)" : "var(--latar)" }
        if ground == primary { return color == DesignTheme.ink(on: primary) ? "var(--di-atas-utama)" : nil }
        if color == text { return "var(--teks)" }
        if color == secondary { return "var(--teks-pelengkap)" }
        if color == primary { return "var(--utama-teks)" }
        // Tanpa latar di aturan yang sama, teks putih hampir selalu ada di tombol utama.
        if ground == nil, color == DesignTheme.ink(on: primary), color == surface || color == page { return "var(--di-atas-utama)" }
        return Self.isVivid(color) ? shade(color) : mixed(color, [("--teks-pelengkap", secondary)], [("--teks", text), ("--permukaan", surface)])
    }

    private func border(_ color: UInt32) -> String? {
        if color == line { return "var(--garis)" }
        return ground(color) ?? mixed(color, [("--garis", line)], [("--teks", text), ("--utama", primary)])
    }

    /// Warna di antara dua warna tema, mis. hijau muda untuk baris terpilih. Yang paling dekat dipilih,
    /// supaya abu-abu tidak terbaca sebagai warna utama yang sangat muda. Nil kalau tidak cukup dekat.
    private func mixed(_ color: UInt32, _ bases: [(String, UInt32)], _ tints: [(String, UInt32)], within limit: Double = 7) -> String? {
        var best: (distance: Double, css: String)?
        for (baseName, base) in bases {
            // Abu-abu tidak pernah dianggap warna utama yang sangat muda.
            for (tintName, tint) in tints where tint != base && (tintName != "--utama" || Self.spread(color) > Self.spread(base) + 5) {
                for percent in 1...60 {
                    let distance = DesignTheme.distance(DesignTheme.mix(base, tint, Double(percent) / 100), color)
                    guard distance <= limit, distance < best?.distance ?? .infinity else { continue }
                    best = (distance, "color-mix(in srgb,var(\(tintName)) \(percent)%,var(\(baseName)))")
                }
            }
        }
        return best?.css
    }

    /// Teks dengan warna utama yang digelapkan.
    private func shade(_ color: UInt32) -> String? {
        Self.isVivid(color) ? mixed(color, [("--utama-teks", primary)], [("--teks", text)], within: 12) : nil
    }

    // MARK: - Membaca CSS

    private static func styles(in html: String) -> [String] {
        var found: [String] = []
        _ = replace(html, #"(?is)<style[^>]*>(.*?)</style>"#) { found.append($0[1]); return $0[0] }
        return found
    }

    private static func rules(_ css: String) -> [(selector: String, declarations: [Declaration])] {
        var found: [(selector: String, declarations: [Declaration])] = []
        _ = replace(css, #"([^{}]*)\{([^{}]*)\}"#) { found.append(($0[1], declarations($0[2]))); return $0[0] }
        return found
    }

    private static func declarations(_ css: String) -> [Declaration] {
        css.split(separator: ";").compactMap { part in
            guard let colon = part.firstIndex(of: ":") else { return nil }
            let name = part[..<colon].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let value = part[part.index(after: colon)...].trimmingCharacters(in: .whitespacesAndNewlines)
            return name.isEmpty || value.isEmpty ? nil : (name, value)
        }
    }

    private static let literal = #"#[0-9a-fA-F]{3,8}\b|\b(?:white|black)\b"#

    private static func color(_ text: String) -> UInt32? {
        switch text.lowercased() {
        case "white": 0xFFFFFF
        case "black": 0
        default: DesignTheme.color(text)
        }
    }

    private static func colors(in value: String) -> [UInt32] {
        var found: [UInt32] = []
        _ = replace(value, literal) { if let color = color($0[0]) { found.append(color) }; return $0[0] }
        return found
    }

    private func swap(_ value: String, _ change: (UInt32) -> String?) -> String {
        Self.replace(value, Self.literal) { Self.color($0[0]).flatMap(change) ?? $0[0] }
    }

    private static func isBorder(_ name: String) -> Bool {
        (name.hasPrefix("border") && !name.contains("radius") && name != "border-collapse") || name.hasPrefix("outline")
    }

    /// Bentuk bulat penuh bukan sudut tema.
    private static func radius(_ value: String) -> Double? {
        guard value.hasSuffix("px"), let size = Double(value.dropLast(2)), size > 0, size < 40 else { return nil }
        return size
    }

    private static func isVivid(_ color: UInt32) -> Bool { spread(color) >= 60 }

    /// Seberapa berwarna: 0 untuk abu-abu murni.
    private static func spread(_ color: UInt32) -> Double {
        let parts = DesignTheme.channels(color)
        return parts.max()! - parts.min()!
    }

    private static func number(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(format: "%.3f", value)
    }

    /// Nilai yang paling sering muncul; kalau seri, yang lebih dulu ditulis.
    private static func common<T: Hashable>(_ values: [T]) -> T? {
        var counts: [T: Int] = [:]
        for value in values { counts[value, default: 0] += 1 }
        let most = counts.values.max()
        return values.first { counts[$0] == most }
    }

    private static func replace(_ text: String, _ pattern: String, _ change: ([String]) -> String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let source = text as NSString
        var result = ""
        var end = 0
        for match in regex.matches(in: text, range: NSRange(location: 0, length: source.length)) {
            result += source.substring(with: NSRange(location: end, length: match.range.location - end))
            result += change((0..<match.numberOfRanges).map { index in
                let range = match.range(at: index)
                return range.location == NSNotFound ? "" : source.substring(with: range)
            })
            end = match.range.location + match.range.length
        }
        return result + source.substring(from: end)
    }
}
