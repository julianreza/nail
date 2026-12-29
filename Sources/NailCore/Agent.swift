import Foundation

/// Tempat dan batas satu giliran ticket.
public struct Workplace: Sendable {
    public let limits: SandboxLimits
    /// Ditambahkan ke lingkungan agent, misalnya PATH, PORT, dan letak cache.
    public let environment: [String: String]
    /// Diff ticket ini sejauh ini, untuk Test dan Review.
    public let changes: String
    /// File tes yang diubah atau dihapus, untuk Review.
    public let changedTests: [String]
    /// Catatan dari Nail, misalnya file yang sedang bentrok.
    public let notes: [String]

    public init(limits: SandboxLimits, environment: [String: String] = [:], changes: String = "",
                changedTests: [String] = [], notes: [String] = []) {
        self.limits = limits
        self.environment = environment
        self.changes = changes
        self.changedTests = changedTests
        self.notes = notes
    }
}

/// Yang diminta agent dari pemilik.
public enum PermissionAsk: Codable, Hashable, Sendable {
    case command(String), site(String)

    public var text: String {
        switch self {
        case .command(let text), .site(let text): text
        }
    }

    /// Lanjutan "Claude ingin ...".
    public var purpose: String {
        switch self {
        case .command: "menjalankan perintah ini"
        case .site: "membuka situs ini"
        }
    }
}

/// Satu permintaan ke agent. Sesi hanya dipakai tahap Percakapan; pesan juga membawa
/// komentar revisi tahap Dokumen. Tahap lain selalu mulai tanpa riwayat.
public struct AgentRequest: Sendable {
    public let runID: UUID
    public let jobID: UUID
    public let stage: Stage
    public let ticket: Ticket?
    public let request: String
    public let documents: [String: String]
    public let designs: [String: [DesignScreen]]
    public let sessionID: String?
    public let message: String?
    /// Komentar desain yang harus dikerjakan run ini.
    public let comments: [DesignComment]
    /// Rencana ticket sekarang dan komentar yang harus dikerjakan, untuk revisi tahap Ticket.
    public let plan: [Ticket]
    public let ticketComments: [TicketComment]
    /// Komentar per bagian dokumen yang harus dikerjakan run ini.
    public let documentComments: [DocComment]
    /// Nil untuk tahap depan, yang hanya membaca folder project.
    public let workplace: Workplace?

    public init(runID: UUID = UUID(), jobID: UUID, stage: Stage, ticket: Ticket? = nil,
                request: String, documents: [String: String] = [:],
                designs: [String: [DesignScreen]] = [:],
                sessionID: String? = nil, message: String? = nil,
                comments: [DesignComment] = [], plan: [Ticket] = [],
                ticketComments: [TicketComment] = [], documentComments: [DocComment] = [],
                workplace: Workplace? = nil) {
        self.runID = runID
        self.jobID = jobID
        self.stage = stage
        self.ticket = ticket
        self.request = request
        self.documents = documents
        self.designs = designs
        self.sessionID = sessionID
        self.message = message
        self.comments = comments
        self.plan = plan
        self.ticketComments = ticketComments
        self.documentComments = documentComments
        self.workplace = workplace
    }
}

public enum AgentResult: Sendable {
    case conversation(reply: String, draft: String, questions: [AgentQuestion] = [])
    case document(String)
    /// Dokumen tahap beserta layar yang bisa dilihat dan dikomentari.
    case design(String, screens: [DesignScreen])
    case tickets([Ticket], specPoints: [String])
    case work(changedFiles: [String])
    case verdict(passed: Bool, report: String, findings: [String], suggestions: [String] = [])
}

public enum AgentEvent: Sendable {
    case session(String)
    case text(String)
    case activity(String)
    case permission(id: UUID, PermissionAsk)
    /// Proses yang menjalankan giliran ini, supaya bisa dihentikan kalau Nail mati lebih dulu.
    case process(ProcessMark)
    case finished(AgentResult)
    case failed(AgentFailure)
}

public enum PermissionDecision: Sendable, Equatable {
    case once, always, deny
}

public struct AgentHealth: Sendable, Equatable {
    public var installed: Bool
    public var version: String?
    public var loggedIn: Bool

    public init(installed: Bool, version: String? = nil, loggedIn: Bool) {
        self.installed = installed
        self.version = version
        self.loggedIn = loggedIn
    }
}

public protocol AgentAdapter: Sendable {
    var id: AgentID { get }
    func health() async -> AgentHealth
    /// Membatalkan Task pembaca menghentikan proses agent.
    func run(_ request: AgentRequest) -> AsyncStream<AgentEvent>
    func answer(permission id: UUID, _ decision: PermissionDecision) async
    /// Menghentikan proses satu giliran seketika. Membatalkan pembacanya saja tidak cukup saat app ditutup: kalau ada kejadian
    /// yang belum sempat dibaca, pembatalannya baru terasa di giliran main actor berikutnya, yang tidak pernah datang.
    func stop(run id: UUID)
}

extension AgentAdapter {
    public func stop(run id: UUID) {}
}
