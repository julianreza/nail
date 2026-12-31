import Foundation

/// Peran yang memegang tahap: nama, cara kerja yang ditulis pemilik, dan model Claude-nya.
public struct Role: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public var name: String
    /// Nama SF Symbol. Peran dibedakan dengan simbol dan nama, bukan warna.
    public var symbol: String
    public var way: String
    /// Nil berarti model bawaan Claude.
    public var model: String?

    public init(id: String, name: String, symbol: String, way: String, model: String? = nil) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.way = way
        self.model = model
    }

    /// Cara kerja yang dikirim ke agent; nil kalau kosong.
    var usedWay: String? {
        let text = way.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    public static let builtIns: [Role] = [
        Role(id: "pm", name: "PM", symbol: "safari",
             way: "Utamakan masalah pemakai, bukan fiturnya. Pilih versi paling kecil yang sudah berguna. Kalau ada yang belum jelas, tanyakan akibatnya bagi pemakai, bukan teknologinya."),
        Role(id: "desainer", name: "Desainer", symbol: "paintbrush",
             way: "Ikuti gaya yang sudah ada di project. Di setiap layar, satu hal paling penting harus terlihat lebih dulu. Tulis teks tombol dengan kata kerja yang jelas."),
        Role(id: "tech-lead", name: "Tech Lead", symbol: "point.3.connected.trianglepath.dotted",
             way: "Jaga susunannya tetap sederhana. Pecah pekerjaan supaya setiap ticket bisa dicoba sendiri. Tolak perubahan yang tidak diminta."),
        Role(id: "developer", name: "Developer", symbol: "chevron.left.forwardslash.chevron.right",
             way: "Ubah sesedikit mungkin dan ikuti cara yang sudah dipakai project. Tulis tes untuk setiap perilaku yang berubah."),
        Role(id: "qa", name: "QA", symbol: "checkmark.shield",
             way: "Anggap hasilnya belum benar sampai terbukti. Coba input kosong, salah, dan ganda. Laporkan cara mengulang setiap kesalahan. Yang dihitung kesalahan hanya yang melanggar permintaan atau bisa terjadi saat dipakai wajar."),
    ]

    /// Peran bawaan untuk tahap yang memakai skill ini.
    public static func defaultID(forSkill skill: String) -> String? {
        switch skill {
        case "brainstorm", "grill", "spec", "catat", "riset": "pm"
        case "desain-ui": "desainer"
        case "ticket", "review", "keamanan", "performa": "tech-lead"
        case "develop", "cari-penyebab": "developer"
        case "test": "qa"
        default: nil
        }
    }

    /// Alasan nama ini tidak bisa dipakai peran `id`, atau nil kalau boleh.
    public static func nameIssue(_ name: String, for id: String, in team: [Role]) -> String? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        func isSame(_ other: String) -> Bool { name.lowercased() == other.lowercased() }
        if name.isEmpty { return "Nama peran harus diisi." }
        if isSame(Stage.owner) { return "Nama Anda dipakai untuk pemilik." }
        return team.first { $0.id != id && isSame($0.name) }.map { "Sudah ada peran bernama \($0.name)." }
    }

    /// Id-nya selalu baru, supaya tahap milik peran yang sudah dihapus tidak ikut terbawa.
    public static func new(in team: [Role]) -> Role {
        let id = UUID().uuidString.lowercased(), base = "Peran baru"
        var name = base, number = 2
        while nameIssue(name, for: id, in: team) != nil {
            name = "\(base) \(number)"
            number += 1
        }
        return Role(id: id, name: name, symbol: "person", way: "")
    }
}

extension Stage {
    static let owner = "Anda"

    /// Yang mengerjakan tahap ini: pemilik, perannya, atau agent-nya kalau tanpa peran.
    public var worker: String { kind == .tryOut ? Self.owner : role?.name ?? agent.displayName }

    /// Model tahap mengalahkan model peran, yang hanya berlaku untuk Claude.
    public var usedModel: String? {
        if let model, !model.isEmpty { return model }
        guard agent == .claude, let model = role?.model, !model.isEmpty else { return nil }
        return model
    }
}

extension Workflow {
    /// Memberi peran bawaan ke tahap yang belum memilikinya.
    public func withDefaultRoles() -> Workflow {
        var copy = self
        for index in stages.indices where stages[index].roleID == nil && stages[index].kind != .tryOut {
            copy.stages[index].roleID = Role.defaultID(forSkill: stages[index].skill)
        }
        return copy
    }

    /// Salinan untuk pekerjaan: isi perannya ikut disimpan, jadi tidak berubah saat tim diubah.
    /// Tahap yang perannya sama dengan di `old` tetap memakai salinan lamanya.
    public func staffed(by team: [Role], keeping old: Workflow? = nil) -> Workflow {
        var copy = self
        for index in stages.indices {
            let stage = stages[index]
            if let before = old?.stage(stage.id), before.roleID == stage.roleID {
                copy.stages[index].role = before.role
            } else {
                copy.stages[index].role = stage.kind == .tryOut ? nil : team.first { $0.id == stage.roleID }
            }
        }
        return copy
    }
}
