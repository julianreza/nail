import Foundation

/// File yang isinya berubah di disk sejak Nail terakhir menulisnya.
public struct FileConflict: Identifiable, Hashable, Sendable {
    public var id: String { path }
    /// Relatif terhadap folder project.
    public let path: String
    /// Tahap pemilik dokumennya; nil untuk file ticket.
    public let stageID: String?
    let disk: String
    let ours: String
}

/// Dokumen satu pekerjaan di `docs/ai/`. Nama dan nomor file tidak berubah setelah dibuat.
public struct DocumentFiles: Codable, Equatable, Sendable {
    /// Isi terakhir yang sudah beres: versi Nail dan yang ada di disk. Keduanya berbeda
    /// kalau pemilik memilih mempertahankan filenya.
    private struct Entry: Codable, Equatable {
        var ours: String
        var disk: String
    }

    /// Folder pekerjaan, relatif terhadap project. Nil sampai dokumen pertama ditulis.
    public private(set) var folder: String?
    private var paths: [String: String] = [:]
    private var entries: [String: Entry] = [:]

    public init() {}

    /// Menulis yang berubah di Nail, dan mengembalikan yang berubah di disk tanpa menyentuhnya.
    public mutating func sync(_ job: Job, in root: URL) throws -> [FileConflict] {
        var wanted: [(key: String, stageID: String?, name: String, text: String)] = []
        for (index, stage) in job.workflow.stages.enumerated() {
            guard let text = job.documents[stage.id] else { continue }
            wanted.append((stage.id, stage.id, String(format: "%02d-", index + 1) + slug(stage.id, or: "tahap") + ".md", clean(text)))
        }
        for ticket in job.tickets where !wanted.contains(where: { $0.key == "ticket/\(ticket.id)" }) {
            let name = "tickets/\(slug(ticket.id, or: "t").uppercased())-\(slug(ticket.title, or: "ticket")).md"
            wanted.append(("ticket/\(ticket.id)", nil, name, ticketText(ticket)))
        }
        guard !wanted.isEmpty else { return [] }
        guard FileManager.default.fileExists(atPath: root.path) else {
            throw AgentFailure.other("Folder \(root.lastPathComponent) tidak ditemukan.")
        }
        let folder = self.folder ?? freeFolder(for: job.title, in: root)
        self.folder = folder

        // Ticket yang dibuang dari rencana ditandai, bukan dihapus.
        for key in paths.keys.sorted() where key.hasPrefix("ticket/") && !wanted.contains(where: { $0.key == key }) {
            guard let old = entries[paths[key]!]?.ours else { continue }
            wanted.append((key, nil, "", old.replacingOccurrences(of: "\nstatus: rencana\n", with: "\nstatus: tidak dipakai\n")))
        }

        var conflicts: [FileConflict] = []
        for file in wanted {
            let path = paths[file.key] ?? "\(folder)/\(file.name)"
            paths[file.key] = path
            let url = root.appendingPathComponent(path)
            let entry = entries[path]
            guard let data = FileManager.default.contents(atPath: url.path) else {
                // File yang dihapus pemilik tidak dibuat lagi selama isinya tidak berubah.
                if entry?.ours != file.text { try write(file.text, to: url, path: path) }
                continue
            }
            let disk = clean(String(decoding: data, as: UTF8.self))
            if disk == file.text {
                entries[path] = Entry(ours: disk, disk: disk)
            } else if let entry, entry.disk == disk, entry.ours == file.text {
                continue // Sudah dipilih pemilik untuk dibiarkan.
            } else if let entry, entry.disk == disk, entry.ours == disk {
                try write(file.text, to: url, path: path)
            } else {
                conflicts.append(FileConflict(path: path, stageID: file.stageID, disk: disk, ours: file.text))
            }
        }
        return conflicts
    }

    /// Menulis versi Nail pada `sync` berikutnya, kecuali filenya berubah lagi.
    mutating func overwrite(_ conflict: FileConflict) {
        entries[conflict.path] = Entry(ours: conflict.disk, disk: conflict.disk)
    }

    /// Membiarkan file di disk apa adanya sampai salah satunya berubah.
    mutating func keep(_ conflict: FileConflict) {
        entries[conflict.path] = Entry(ours: conflict.ours, disk: conflict.disk)
    }

    private mutating func write(_ text: String, to url: URL, path: String) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data((text + "\n").utf8).write(to: url, options: .atomic)
        entries[path] = Entry(ours: text, disk: text)
    }

    private func freeFolder(for title: String, in root: URL) -> String {
        let base = "docs/ai/" + slug(title, or: "pekerjaan")
        var folder = base
        var number = 2
        while FileManager.default.fileExists(atPath: root.appendingPathComponent(folder).path) {
            folder = "\(base)-\(number)"
            number += 1
        }
        return folder
    }
}

/// Editor sering menambah atau membuang baris kosong di akhir file; itu bukan perubahan.
private func clean(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

/// Hanya huruf dan angka ASCII, jadi nama dari agent tidak bisa keluar dari foldernya.
private func slug(_ text: String, or fallback: String) -> String {
    let plain = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX")).lowercased()
    let words = plain.split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
    var result = ""
    for word in words where result.isEmpty || result.count + word.count < 48 {
        result += (result.isEmpty ? "" : "-") + word.prefix(48)
    }
    return result.isEmpty ? fallback : result
}

private func ticketText(_ ticket: Ticket) -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .withoutEscapingSlashes
    // Teks JSON juga sah sebagai teks YAML.
    let title = (try? encoder.encode(ticket.title)).map { String(decoding: $0, as: UTF8.self) } ?? "\"\""
    var lines = ["---", "id: \(ticket.id)", "title: \(title)", "status: rencana",
                 "depends_on: [\(ticket.dependsOn.joined(separator: ", "))]",
                 "covers: [\(ticket.covers.joined(separator: ", "))]"]
    if ticket.isScreen { lines.append("layar: true") }
    lines += ["---", "", "# \(ticket.id) \(ticket.title)"]
    if !ticket.body.isEmpty { lines += ["", ticket.body] }
    if !ticket.doneWhen.isEmpty { lines += ["", "## Selesai kalau", ""] + ticket.doneWhen.map { "- \($0)" } }
    return clean(lines.joined(separator: "\n"))
}
