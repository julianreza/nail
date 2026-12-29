import Foundation

public struct TurnResult: Sendable {
    public let git: TicketGit
    /// Semua perubahan ticket sejauh ini.
    public let changes: [FileChange]
    /// Untuk log di Mac ini, misalnya dokumen yang dipindahkan.
    public let notes: [String]
    /// Salah kalau giliran ini tidak mengubah apa pun.
    public let didChange: Bool

    public init(git: TicketGit, changes: [FileChange], notes: [String] = [], didChange: Bool) {
        self.git = git
        self.changes = changes
        self.notes = notes
        self.didChange = didChange
    }
}

public enum TicketMerge: Equatable, Sendable { case merged, conflicted, failed(String) }

public enum FinalMerge: Equatable, Sendable {
    /// `stopped` berarti tidak ada yang berubah di folder project.
    case merged, stopped(String), conflicted, testsFailed(CombinedTests)
}

/// Penggabungan yang ternyata sudah selesai sebelum Nail berhenti.
public enum Recovery: Equatable, Sendable { case ticketMerged(String), mergedToMain }

/// Pekerjaan yang bukan agent: git, tes, dan menjalankan app. Pesan di dalam `AgentFailure` bisa sampai ke luar Mac,
/// jadi tidak boleh memuat letak file, kode, atau keluaran perintah.
public protocol JobOperations: Sendable {
    /// Nil untuk pekerjaan contoh, yang tidak memakai git.
    func prepare(_ job: Job) async -> Result<JobGit?, AgentFailure>
    func openTurn(_ ticket: Ticket, stage: Stage, job: Job, mode: TurnMode) async -> Result<(TicketGit, Workplace)?, AgentFailure>
    func closeTurn(_ ticket: Ticket, stage: Stage, job: Job) async -> Result<TurnResult?, AgentFailure>
    func runTests(_ ticket: Ticket, job: Job) async -> TestRun?
    func mergeTicket(_ ticketID: String, job: Job) async -> TicketMerge
    func runCombinedTests(job: Job) async -> CombinedTests
    func mergeToMain(job: Job) async -> FinalMerge
    func recover(_ job: Job) async -> [Recovery]
    func launch(_ job: Job) async -> Result<LaunchedApp, AgentFailure>
    func allow(site: String) async
    /// Proses agent yang mulai (`true`) atau selesai (`false`), supaya yang tertinggal bisa dihentikan setelah Nail mati.
    func remember(_ mark: ProcessMark, isRunning: Bool) async
}

extension JobOperations {
    public func prepare(_ job: Job) async -> Result<JobGit?, AgentFailure> { .success(nil) }
    public func openTurn(_ ticket: Ticket, stage: Stage, job: Job, mode: TurnMode) async -> Result<(TicketGit, Workplace)?, AgentFailure> { .success(nil) }
    public func closeTurn(_ ticket: Ticket, stage: Stage, job: Job) async -> Result<TurnResult?, AgentFailure> { .success(nil) }
    public func runTests(_ ticket: Ticket, job: Job) async -> TestRun? { nil }
    public func mergeTicket(_ ticketID: String, job: Job) async -> TicketMerge { .merged }
    public func runCombinedTests(job: Job) async -> CombinedTests { CombinedTests(passed: true, summary: "Semua tes lulus") }
    public func mergeToMain(job: Job) async -> FinalMerge { .merged }
    public func recover(_ job: Job) async -> [Recovery] { [] }
    public func launch(_ job: Job) async -> Result<LaunchedApp, AgentFailure> { .failure(.other("Pekerjaan contoh tidak memiliki app untuk dijalankan.")) }
    public func allow(site: String) async {}
    public func remember(_ mark: ProcessMark, isRunning: Bool) async {}
}

public struct FakeOperations: JobOperations {
    public init() {}
}

/// App project yang sedang dijalankan untuk dicoba pemilik.
public final class LaunchedApp: Sendable {
    public let lines: AsyncStream<String>
    /// Alamat pertama yang bisa dibuka.
    public let address: AsyncStream<URL>
    private let end: @Sendable () -> Void

    public init(lines: AsyncStream<String>, address: AsyncStream<URL>, stop: @escaping @Sendable () -> Void) {
        self.lines = lines
        self.address = address
        end = stop
    }

    /// Ikut menghentikan semua proses yang dinyalakannya.
    public func stop() { end() }
}
