import Foundation

/// Satu pekerjaan yang dipecah menjadi baris untuk disimpan. Id pesan, komentar, dan riwayat
/// hanya unik di dalam satu pekerjaan.
public struct JobParts: Sendable {
    public struct Message: Sendable, Equatable {
        public let id: UUID
        public let stageID: String
        public let position: Int
        public let fromOwner: Bool
        public let text: String

        public init(id: UUID, stageID: String, position: Int, fromOwner: Bool, text: String) {
            self.id = id
            self.stageID = stageID
            self.position = position
            self.fromOwner = fromOwner
            self.text = text
        }
    }

    public enum CommentKind: String, Sendable { case document, ticket, design }

    /// `body` adalah JSON dari DocComment, TicketComment, atau DesignComment. `stageID` nil untuk ticket.
    public struct Comment: Sendable, Equatable {
        public let id: UUID
        public let kind: CommentKind
        public let stageID: String?
        public let position: Int
        public let body: Data

        public init(id: UUID, kind: CommentKind, stageID: String?, position: Int, body: Data) {
            self.id = id
            self.kind = kind
            self.stageID = stageID
            self.position = position
            self.body = body
        }
    }

    /// `body` adalah JSON dari RunRecord.
    public struct Run: Sendable, Equatable {
        public let id: UUID
        public let position: Int
        public let start: Date
        public let end: Date?
        public let body: Data

        public init(id: UUID, position: Int, start: Date, end: Date?, body: Data) {
            self.id = id
            self.position = position
            self.start = start
            self.end = end
            self.body = body
        }
    }

    public let id: UUID
    public let title: String
    public let folder: String?
    public let createdAt: Date
    public let savedAt: Date
    /// JSON SavedJob tanpa pesan, dokumen, komentar, dan riwayat; `savedAt` di dalamnya disamakan dengan `createdAt`.
    /// Kecuali `files`: isi file yang terakhir disinkronkan tetap ada, untuk mengenali file yang diubah di luar Nail.
    public let body: Data
    public let messages: [Message]
    public let documents: [String: String]
    public let comments: [Comment]
    public let runs: [Run]

    public init(id: UUID, title: String, folder: String?, createdAt: Date, savedAt: Date, body: Data,
                messages: [Message], documents: [String: String], comments: [Comment], runs: [Run]) {
        self.id = id
        self.title = title
        self.folder = folder
        self.createdAt = createdAt
        self.savedAt = savedAt
        self.body = body
        self.messages = messages
        self.documents = documents
        self.comments = comments
        self.runs = runs
    }
}

extension SavedJob {
    public func parts() throws -> JobParts {
        // Kunci diurutkan supaya isi yang sama tidak ditulis ulang.
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys

        func rows<T: Encodable & Identifiable>(_ items: [T], _ kind: JobParts.CommentKind,
                                              _ stageID: String?) throws -> [JobParts.Comment] where T.ID == UUID {
            try items.enumerated().map { position, item in
                JobParts.Comment(id: item.id, kind: kind, stageID: stageID, position: position,
                                 body: try encoder.encode(item))
            }
        }

        let messages = chats.sorted { $0.key < $1.key }.flatMap { stageID, list in
            list.enumerated().map { position, message in
                JobParts.Message(id: message.id, stageID: stageID, position: position,
                                 fromOwner: message.fromOwner, text: message.text)
            }
        }
        var comments = try rows(ticketComments, .ticket, nil)
        for (stageID, list) in documentComments.sorted(by: { $0.key < $1.key }) {
            comments += try rows(list, .document, stageID)
        }
        for (stageID, list) in designComments.sorted(by: { $0.key < $1.key }) {
            comments += try rows(list, .design, stageID)
        }
        let runs = try records.enumerated().map { position, record in
            JobParts.Run(id: record.id, position: position, start: record.start, end: record.end,
                         body: try encoder.encode(record))
        }

        // Kunci tahapnya tetap ada di body, supaya daftar yang kosong tidak hilang.
        var rest = self
        rest.job.documents = [:]
        rest.savedAt = createdAt
        rest.chats = chats.mapValues { _ in [] }
        rest.designComments = designComments.mapValues { _ in [] }
        rest.ticketComments = []
        rest.documentComments = documentComments.mapValues { _ in [] }
        rest.records = []

        return JobParts(id: job.id, title: job.title, folder: job.folder, createdAt: createdAt, savedAt: savedAt,
                        body: try encoder.encode(rest), messages: messages, documents: job.documents,
                        comments: comments, runs: runs)
    }

    public init(_ parts: JobParts) throws {
        let decoder = JSONDecoder()
        self = try decoder.decode(SavedJob.self, from: parts.body)
        savedAt = parts.savedAt
        job.documents = parts.documents
        for message in parts.messages.sorted(by: { $0.position < $1.position }) {
            chats[message.stageID, default: []].append(
                ChatMessage(id: message.id, fromOwner: message.fromOwner, text: message.text))
        }
        for comment in parts.comments.sorted(by: { $0.position < $1.position }) {
            let stageID = comment.stageID ?? ""
            switch comment.kind {
            case .ticket:
                ticketComments.append(try decoder.decode(TicketComment.self, from: comment.body))
            case .document:
                documentComments[stageID, default: []].append(try decoder.decode(DocComment.self, from: comment.body))
            case .design:
                designComments[stageID, default: []].append(try decoder.decode(DesignComment.self, from: comment.body))
            }
        }
        records = try parts.runs.sorted { $0.position < $1.position }
            .map { try decoder.decode(RunRecord.self, from: $0.body) }
    }
}
