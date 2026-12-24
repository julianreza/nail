import Foundation

/// Satu permintaan ke agent. Sesi dan pesan hanya dipakai tahap Percakapan;
/// tahap lain selalu mulai tanpa riwayat.
public struct AgentRequest: Sendable {
    public let runID: UUID
    public let jobID: UUID
    public let stage: Stage
    public let ticket: Ticket?
    public let request: String
    public let documents: [String: String]
    public let sessionID: String?
    public let message: String?

    public init(runID: UUID = UUID(), jobID: UUID, stage: Stage, ticket: Ticket? = nil,
                request: String, documents: [String: String] = [:],
                sessionID: String? = nil, message: String? = nil) {
        self.runID = runID
        self.jobID = jobID
        self.stage = stage
        self.ticket = ticket
        self.request = request
        self.documents = documents
        self.sessionID = sessionID
        self.message = message
    }
}

public enum AgentResult: Sendable {
    case conversation(reply: String, draft: String)
    case document(String)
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
