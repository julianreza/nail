import CryptoKit
import Foundation

public enum CloudTable: String, CaseIterable, Sendable {
    // Urutan ini juga urutan kirimnya, karena tabel sesudahnya merujuk ke yang sebelumnya.
    case projects, workflows, jobs, messages, questions, documents, comments, runs, attention

    /// Kunci utamanya tanpa `user_id`, yang diisi server.
    var keyColumns: [String] {
        switch self {
        case .projects, .workflows, .jobs, .attention: ["id"]
        case .messages, .comments, .runs: ["job_id", "id"]
        case .questions: ["job_id", "stage_id"]
        case .documents: ["job_id", "stage_id", "kind"]
        }
    }
}

/// Isi satu kolom. NUL dibuang saat ditulis ke JSON, karena Postgres menolaknya.
public enum CloudValue: Encodable, Equatable, Sendable {
    case text(String), int(Int), bool(Bool), json(Data), null

    static func json(_ value: some Encodable) -> CloudValue { .json(encoded(value)) }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .text(let text): try container.encode(withoutNUL(text))
        case .int(let number): try container.encode(number)
        case .bool(let flag): try container.encode(flag)
        case .json(let data): try container.encode(JSONDecoder().decode(JSONTree.self, from: data))
        case .null: try container.encodeNil()
        }
    }
}

public struct CloudRow: Equatable, Sendable {
    public let table: CloudTable
    public let jobID: UUID?
    /// Semua kolom tabelnya selalu ada, karena satu kiriman harus berisi kolom yang sama.
    public let values: [String: CloudValue]

    /// JSON array nilai kunci utamanya.
    public var key: String {
        String(decoding: encoded(table.keyColumns.map { values[$0] ?? .null }), as: UTF8.self)
    }

    public var hash: String { sha256(encoded(values)) }
}

func sha256(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

func withoutNUL(_ text: String) -> String {
    guard text.utf8.contains(0) else { return text }
    return String(String.UnicodeScalarView(text.unicodeScalars.filter { $0 != "\0" }))
}

/// Kuncinya diurutkan supaya isi yang sama selalu menghasilkan byte yang sama.
func encoded(_ value: some Encodable) -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    // Hanya bisa gagal kalau `.json` tidak berisi JSON yang sah; buat selalu lewat `json(_:)`.
    return try! encoder.encode(value)
}

/// JSON yang sudah jadi, dibaca lagi supaya bisa disisipkan ke JSON lain.
private enum JSONTree: Codable {
    case null, bool(Bool), number(Double), text(String), list([JSONTree]), object([String: JSONTree])

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let text = try? container.decode(String.self) {
            self = .text(text)
        } else if let flag = try? container.decode(Bool.self) {
            self = .bool(flag)
        } else if let number = try? container.decode(Double.self) {
            self = .number(number)
        } else if let list = try? container.decode([JSONTree].self) {
            self = .list(list)
        } else {
            self = .object(try container.decode([String: JSONTree].self))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let flag): try container.encode(flag)
        case .number(let number): try container.encode(number)
        case .text(let text): try container.encode(withoutNUL(text))
        case .list(let list): try container.encode(list)
        case .object(let object): try container.encode(object)
        }
    }
}
