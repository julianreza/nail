import Foundation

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

    public init(runID: UUID = UUID(), jobID: UUID, stage: Stage, ticket: Ticket? = nil,
                request: String, documents: [String: String] = [:],
                designs: [String: [DesignScreen]] = [:],
                sessionID: String? = nil, message: String? = nil,
                comments: [DesignComment] = [], plan: [Ticket] = [],
                ticketComments: [TicketComment] = [], documentComments: [DocComment] = []) {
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
    }
}

public enum AgentResult: Sendable {
    case conversation(reply: String, draft: String, questions: [AgentQuestion] = [])
    case document(String)
    /// Dokumen tahap beserta layar yang bisa dilihat dan dikomentari.
    case design(String, screens: [DesignScreen])
    case tickets([Ticket], specPoints: [String])
    case work(changedFiles: [String])
    case verdict(passed: Bool, report: String, findings: [String])
}

public enum AgentEvent: Sendable {
    case session(String)
    case text(String)
    case activity(String)
    case permission(id: UUID, command: String)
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
}
