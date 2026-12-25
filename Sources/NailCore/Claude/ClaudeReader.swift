import Foundation

/// Menerjemahkan baris `stream-json` dari Claude Code. Baris yang tidak dikenal diabaikan,
/// karena jenis kejadiannya bertambah antarversi.
struct ClaudeReader {
    let stage: Stage
    /// Id sesi percakapan, dilaporkan setelah gilirannya berhasil.
    let session: String?
    private(set) var isFinished = false
    private var errorCode: String?
    private var isLimited = false

    init(stage: Stage, session: String?) {
        self.stage = stage
        self.session = session
    }

    mutating func read(_ line: Data) -> [AgentEvent] {
        guard !isFinished, let event = try? JSONDecoder().decode(Line.self, from: line) else { return [] }
        switch event.type {
        case "assistant":
            if let error = event.error { errorCode = error }
            // Teks biasa diabaikan: Claude mengulang isinya di hasil terstruktur.
            return (event.message?.content ?? []).compactMap(activity).map(AgentEvent.activity)
        case "rate_limit_event":
            isLimited = event.rate_limit_info?.status == "rejected"
            return []
        case "result":
            isFinished = true
            if event.startup_failure_reason == "resume_target_not_found" { return [.failed(.sessionLost)] }
            guard event.is_error != true else { return [.failed(failure(event.result ?? event.errors?.first))] }
            guard let result = result(line) else {
                return [.failed(.other("Claude tidak mengembalikan hasil yang lengkap."))]
            }
            return (session.map { [.session($0)] } ?? []) + [.finished(result)]
        default:
            return []
        }
    }

    /// Dipanggil saat proses berakhir. Nil kalau hasilnya sudah dilaporkan.
    func finish(errorOutput: String) -> AgentEvent? {
        guard !isFinished else { return nil }
        let last = errorOutput.split(whereSeparator: \.isNewline).last.map(String.init)
        return .failed(last.map(AgentFailure.other) ?? .interrupted)
    }

    private func failure(_ text: String?) -> AgentFailure {
        if errorCode == "authentication_failed" { return .notLoggedIn }
        if errorCode == "rate_limit" || isLimited { return .quotaExceeded }
        return text.flatMap { $0.isEmpty ? nil : .other($0) } ?? .interrupted
    }

    private func result(_ line: Data) -> AgentResult? {
        func output<T: Decodable>(_: T.Type) -> T? {
            (try? JSONDecoder().decode(Output<T>.self, from: line))?.structured_output
        }
        func filled(_ text: String) -> Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        switch stage.kind {
        case .conversation:
            guard let talk = output(Talk.self), filled(talk.reply) else { return nil }
            return .conversation(reply: talk.reply, draft: talk.draft,
                                 questions: talk.questions.map { AgentQuestion($0.text, options: $0.options) })
        case .document where stage.id == Stage.designID:
            guard let design = output(Design.self), !design.screens.isEmpty else { return nil }
            return .design(design.text, screens: design.screens)
        case .document:
            guard let document = output(Document.self), filled(document.text) else { return nil }
            return .document(document.text)
        case .ticketSplit:
            guard let plan = output(Plan.self) else { return nil }
            return .tickets(plan.tickets.map(\.ticket), specPoints: plan.specPoints)
        case .work, .check, .tryOut:
            return nil
        }
    }

    private func activity(_ block: Line.Block) -> String? {
        guard block.type == "tool_use" else { return nil }
        switch block.name {
        case "Read": return "Membaca \(block.input?.file_path.map { ($0 as NSString).lastPathComponent } ?? "file")"
        case "Grep", "Glob": return "Mencari \(block.input?.pattern ?? "di project")"
        case "WebSearch": return "Mencari di web: \(block.input?.query ?? "")"
        case "StructuredOutput": return "Menyusun hasil"
        default: return nil
        }
    }
}

// Nama properti mengikuti JSON Claude Code.
private struct Line: Decodable {
    struct Message: Decodable { let content: [Block]? }
    struct Block: Decodable {
        let type: String
        let name: String?
        let input: Input?
    }
    struct Input: Decodable {
        let file_path, pattern, query: String?

        private enum Key: String, CodingKey { case file_path, pattern, query }

        /// Masukan alat lain bisa berbentuk apa saja, jadi yang tidak cocok dianggap kosong.
        init(from decoder: any Decoder) throws {
            let values = try? decoder.container(keyedBy: Key.self)
            file_path = try? values?.decode(String.self, forKey: .file_path)
            pattern = try? values?.decode(String.self, forKey: .pattern)
            query = try? values?.decode(String.self, forKey: .query)
        }
    }
    struct Limit: Decodable { let status: String? }

    let type: String
    let error: String?
    let message: Message?
    let rate_limit_info: Limit?
    let is_error: Bool?
    let result: String?
    let errors: [String]?
    let startup_failure_reason: String?
}

private struct Output<T: Decodable>: Decodable { let structured_output: T }
private struct Document: Decodable { let text: String }
private struct Design: Decodable { let text: String; let screens: [DesignScreen] }
private struct Plan: Decodable { let tickets: [ClaudeTicket]; let specPoints: [String] }
private struct Talk: Decodable {
    struct Question: Decodable { let text: String; let options: [String] }
    let reply, draft: String
    let questions: [Question]
}
