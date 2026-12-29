import Foundation

/// Semua yang perlu diingat dari satu pekerjaan setelah app ditutup.
/// `package` hanya untuk bagian yang dibaca NailCloud; sisanya tidak boleh keluar dari Mac.
public struct SavedJob: Codable, Sendable {
    package internal(set) var job: Job
    package let createdAt: Date
    public var savedAt: Date
    package internal(set) var chats: [String: [ChatMessage]]
    package let drafts: [String: String]
    package let questions: [String: [AgentQuestion]]
    var designComments: [String: [DesignComment]]
    package internal(set) var ticketComments: [TicketComment]
    package internal(set) var documentComments: [String: [DocComment]]
    private(set) var sessions: [String: String]
    package internal(set) var records: [RunRecord]
    private(set) var files: DocumentFiles
    /// Tahap yang sedang dikerjakan atau antre saat disimpan.
    let active: Set<String>

    /// True kalau ada tahap atau jalan agent yang belum selesai saat disimpan. `JobRunner(saved:)`
    /// menutupnya, jadi hasilnya berbeda dengan yang tersimpan.
    public var wasRunning: Bool {
        !active.isEmpty || job.stageStatus.values.contains(.running) || records.contains { $0.end == nil }
            || !job.interruptedTickets.isEmpty || job.phase == .merging
    }

    /// Pekerjaan yang sama di folder lain. Dokumennya ditulis lagi di sana, dan yang lama tidak disentuh.
    public func moved(to folder: ProjectFolder) -> SavedJob {
        var copy = self
        copy.job.folder = folder.path
        copy.job.project = folder.name
        copy.files = DocumentFiles()
        // Claude menyimpan sesinya per folder.
        copy.sessions = [:]
        return copy
    }

    public var folder: String? { job.folder }
    public var designs: [DesignScreen] { job.designs[Stage.designID] ?? [] }
}

extension SavedJob {
    /// Pesan gagal tanpa letak folder dan id sesi. Isinya bisa berasal dari baris error CLI, yang
    /// berjalan di folder project dengan id sesinya.
    package func withoutPrivateDetails(_ message: String) -> String {
        let homes = pathForms(FileManager.default.homeDirectoryForCurrentUser.path)
        let folders = folder.map(pathForms) ?? []
        // Folder di dalam folder rumah juga bisa ditulis dengan "~".
        let short = folders.flatMap { path in
            homes.filter { path.hasPrefix($0 + "/") }.map { "~" + path.dropFirst($0.count) }
        }
        var names = (folders + short + folders.map(dashed)).map { ($0, "(folder project)") }
        names += homes.map { ($0, "~") } + homes.map { (dashed($0), "~") }
        // Yang terpanjang dulu, supaya folder rumah tidak memotong path project di dalamnya.
        names.sort { $0.0.count > $1.0.count }
        names += sessions.values.filter { !$0.isEmpty }.map { ($0, "(id)") }
        return names.reduce(message) { text, name in
            text.replacingOccurrences(of: name.0, with: name.1, options: .caseInsensitive)
        }
        .replacingOccurrences(of: "[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}", with: "(id)",
                              options: [.regularExpression, .caseInsensitive])
    }
}

/// Cara lain menulis folder yang sama: tanpa garis miring di akhir, tanpa symlink, dan dengan atau
/// tanpa `/private`, yang di macOS menunjuk ke tempat yang sama untuk `/var` dan `/tmp`.
private func pathForms(_ path: String) -> [String] {
    let url = URL(fileURLWithPath: path)
    let forms = Set([path, url.standardizedFileURL.path, url.resolvingSymlinksInPath().path].map { path in
        let plain = path.hasPrefix("/private/") ? String(path.dropFirst("/private".count)) : path
        return plain.hasSuffix("/") ? String(plain.dropLast()) : plain
    })
    return forms.filter { !$0.isEmpty }.flatMap { [$0, "/private" + $0] }
}

/// Claude menamai folder riwayatnya dengan path project yang tanda bacanya diganti "-".
private func dashed(_ path: String) -> String {
    String(path.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" })
}

/// Pembaca data lama: `projects.json` dan satu file JSON per pekerjaan.
public struct JobStore: Sendable {
    private let directory: URL
    private var projects: URL { directory.appendingPathComponent("projects.json") }
    private var jobs: URL { directory.appendingPathComponent("jobs") }

    public init(directory: URL) { self.directory = directory }

    public struct Contents: Sendable {
        public var folders: [ProjectFolder]
        /// Urut dari yang dibuat lebih dulu.
        public var jobs: [SavedJob]
        /// File rusak, dan folder `jobs` yang tidak bisa dibuka. Semuanya dibiarkan di tempatnya.
        public var unreadable: Int
        /// File yang berhasil dibaca.
        public var readFiles: [URL]
    }

    public func load() -> Contents {
        var unreadable = 0
        var readFiles: [URL] = []
        func read<T: Decodable>(_ url: URL) -> T? {
            guard FileManager.default.fileExists(atPath: url.path) else { return nil }
            if let data = FileManager.default.contents(atPath: url.path),
               let value = try? JSONDecoder().decode(T.self, from: data) {
                readFiles.append(url)
                return value
            }
            unreadable += 1
            return nil
        }
        let folders: [ProjectFolder] = read(projects) ?? []
        var names: [String] = []
        if FileManager.default.fileExists(atPath: jobs.path) {
            do { names = try FileManager.default.contentsOfDirectory(atPath: jobs.path) } catch { unreadable += 1 }
        }
        let saved: [SavedJob] = names.filter { $0.hasSuffix(".json") }.sorted()
            .compactMap { read(jobs.appendingPathComponent($0)) }
        return Contents(folders: folders, jobs: saved.sorted { $0.createdAt < $1.createdAt },
                        unreadable: unreadable, readFiles: readFiles)
    }
}
