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
    case workFinished(ticketID: String, stageID: String, changed: Bool = true)
    case checkFinished(ticketID: String, stageID: String, passed: Bool, findings: [String])
    case ticketFailed(ticketID: String, AgentFailure)
    case permissionNeeded(ticketID: String, PermissionAsk)
    case permissionAnswered(ticketID: String)
    case ticketMerged(ticketID: String)
    case ticketConflicted(ticketID: String)
    case ticketMergeFailed(ticketID: String, String)
    /// Mengulang tahapnya dari awal.
    case ticketRetried(ticketID: String)
    /// Meneruskan dari file yang sudah ada.
    case ticketContinued(ticketID: String)
    /// Semua ticket yang menunggu kuota dilanjutkan.
    case quotaResumed
    case gitPrepared(JobGit)
    /// Catatan dari git dan tes; yang nil dibiarkan seperti sebelumnya.
    case ticketRecorded(ticketID: String, git: TicketGit? = nil, changes: [FileChange]? = nil, tests: TestRun? = nil,
                        suggestions: [String]? = nil)
    case ticketCancelled(ticketID: String)
    case combinedTestsFinished(CombinedTests)
    case tryOutFeedback(String)
    /// Pekerjaan dibuka lagi: penggabungan dan tes gabungan yang belum sempat jalan dijadwalkan ulang.
    case reopened
    case mergeConfirmed
    case mergeFinished
    /// Tidak ada yang berubah di folder pemilik; alasannya disimpan di `Job.mergeProblem`.
    case mergeStopped(String)
    /// Branch tujuan sudah berubah, dan tesnya gagal setelah perubahan itu dibawa masuk.
    case mergeTestsFailed(CombinedTests)
    /// Branch tujuan bentrok dengan hasil pekerjaan ini.
    case mergeConflicted
    case agentChanged(stageID: String, AgentID)
}

public enum TurnMode: Equatable, Sendable {
    case start
    /// Meneruskan file yang ditinggalkan giliran sebelumnya.
    case resume
    /// Kembali ke titik git di awal tahapnya.
    case restart
}

public enum JobEffect: Equatable, Sendable {
    case runStage(stageID: String)
    case runTicketStage(ticketID: String, stageID: String, mode: TurnMode = .start)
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
