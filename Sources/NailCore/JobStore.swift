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
    let sessions: [String: String]
    package internal(set) var records: [RunRecord]
    let files: DocumentFiles
    /// Tahap yang sedang dikerjakan atau antre saat disimpan.
    let active: Set<String>

    public var folder: String? { job.folder }
    public var designs: [DesignScreen] { job.designs[Stage.designID] ?? [] }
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
