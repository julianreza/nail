import Foundation

/// Masukan untuk mesin status. Hasilnya nol atau lebih pekerjaan yang harus dijalankan.
public enum JobEvent: Sendable {
    case start
    case documentReady(stageID: String, text: String)
    case designReady(stageID: String, text: String, screens: [DesignScreen])
    case revisionRequested(stageID: String)
    case themeChanged(DesignTheme)
    case conversationAccepted(stageID: String, draft: String)
    case ticketsProposed([Ticket], specPoints: [String])
    case approved(stageID: String)
    case skipped(stageID: String)
    case documentEdited(stageID: String, text: String)
    case reviewConfirmed(stageID: String)
    case stageRerun(stageID: String)
    case stageFailed(stageID: String, AgentFailure)
    case ticketStarted(ticketID: String, stageID: String)
    case workFinished(ticketID: String, stageID: String)
    case checkFinished(ticketID: String, stageID: String, passed: Bool, findings: [String])
    case ticketFailed(ticketID: String, AgentFailure)
    case permissionNeeded(ticketID: String, command: String)
    case permissionAnswered(ticketID: String)
    case ticketMerged(ticketID: String)
    case ticketConflicted(ticketID: String)
    case ticketRetried(ticketID: String)
    case ticketCancelled(ticketID: String)
    case combinedTestsFinished(CombinedTests)
    case tryOutFeedback(String)
    case mergeConfirmed
    case agentChanged(stageID: String, AgentID)
}

public enum JobEffect: Equatable, Sendable {
    case runStage(stageID: String)
    case runTicketStage(ticketID: String, stageID: String)
    case mergeTicket(ticketID: String)
    case runCombinedTests
    case mergeToMain
}

public enum WorkflowEditError: Error, Equatable {
    case invalid([WorkflowIssue])
    case changesStartedStage(String)
}

public enum AgentFailure: Error, Codable, Hashable, Sendable {
    case notInstalled
    case notLoggedIn
    case quotaExceeded
    case interrupted
    /// Sesi percakapan yang mau dilanjutkan sudah dihapus agent.
    case sessionLost
    case other(String)
}
