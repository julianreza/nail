import Foundation

/// Folder milik pemilik yang dikerjakan Claude asli. Project tanpa folder adalah project contoh.
public struct ProjectFolder: Identifiable, Codable, Hashable, Sendable {
    public var id: String { path }
    public let name: String
    public let path: String

    public var url: URL { URL(fileURLWithPath: path, isDirectory: true) }

    public init(name: String, path: String) {
        self.name = name
        self.path = path
    }

    /// Nama foldernya, dibedakan kalau sudah dipakai project lain, termasuk project contoh.
    public init(_ url: URL, taken: [String]) {
        let folder = url.lastPathComponent
        var name = folder
        if taken.contains(name) { name = "\(folder) (\(url.deletingLastPathComponent().lastPathComponent))" }
        let base = name
        var number = 2
        while taken.contains(name) {
            name = "\(base) \(number)"
            number += 1
        }
        self.init(name: name, path: url.path)
    }

    /// Alasan sebuah folder tidak bisa dipakai. Claude boleh membaca seluruh isi folder project,
    /// jadi folder rumah dan yang di atasnya ditolak.
    public static func issue(with url: URL) -> String? {
        let path = url.resolvingSymlinksInPath().path
        let home = FileManager.default.homeDirectoryForCurrentUser.resolvingSymlinksInPath().path
        guard path == "/" || home == path || home.hasPrefix(path + "/") else { return nil }
        return "Folder ini berisi seluruh file Anda. Pilih folder satu project saja."
    }
}

extension AgentID {
    /// Agent yang boleh dipilih; di project berfolder hanya yang sudah benar-benar tersambung.
    public static func choices(forStage id: String, inFolder: Bool) -> [AgentID] {
        let all = choices(forStage: id)
        return inFolder ? all.filter { $0 == .claude || $0 == .stitch } : all
    }
}

extension Workflow {
    /// Alasan alur ini belum bisa dimulai di project berfolder, atau nil kalau bisa.
    /// Yang dijalankan hanya tahap sampai rencana ticket.
    public var folderIssue: String? {
        let end = stages.firstIndex { $0.kind.isPerTicket || $0.kind == .tryOut } ?? stages.count
        guard end == stages.count || (end > 0 && stages[end - 1].kind == .ticketSplit) else {
            return "Alur ini langsung mengubah kode, yang belum bisa dikerjakan Claude di Nail."
        }
        for stage in stages[..<end] {
            if stage.kind == .document, stage.canRunCommands {
                return "\(stage.name) perlu menjalankan perintah, yang belum bisa dikerjakan Claude di Nail."
            }
            if !AgentID.choices(forStage: stage.id, inFolder: true).contains(stage.agent) {
                return "\(stage.name) memakai \(stage.agent.displayName), yang belum tersambung."
            }
        }
        return nil
    }
}
