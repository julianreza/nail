import Foundation

public enum OwnerReason: Codable, Hashable, Sendable {
    case tooManyAttempts
    case mergeConflict
    case interrupted
    case permission(String)
    case site(String)
    case dependencyCancelled(String)
    case agentError(String)
    /// Penggabungan gagal karena hal lain, misalnya disk penuh.
    case mergeFailed(String)
    case noChanges

    /// Agentnya masih berjalan dan menunggu jawaban.
    public var isPermission: Bool {
        switch self {
        case .permission, .site: true
        default: false
        }
    }

    public var message: String {
        switch self {
        case .tooManyAttempts: "Sudah tiga kali diperbaiki tetapi belum lulus."
        case .mergeConflict: "Perubahannya bentrok dengan ticket lain."
        case .interrupted: "Agent berhenti sebelum selesai."
        case .permission(let command): "Agent minta izin menjalankan \(command)."
        case .site(let site): "Agent minta izin membuka \(site)."
        case .dependencyCancelled(let id): "\(id) yang ditunggu ticket ini sudah dibatalkan."
        case .agentError(let detail), .mergeFailed(let detail): detail
        case .noChanges: "Agent selesai tanpa mengubah apa pun."
        }
    }
}

public enum TicketStatus: Codable, Hashable, Sendable {
    case queued
    case running(stageID: String)
    case waitingQuota(stageID: String)
    case needsOwner(OwnerReason)
    case merged
    case cancelled

    public var isFinished: Bool { self == .merged || self == .cancelled }
}

/// Hasil perintah tes yang dijalankan Nail. `command` nil berarti project tidak memiliki tes otomatis.
/// Keluarannya hanya untuk layar di Mac ini.
public struct TestRun: Codable, Hashable, Sendable {
    public let command: String?
    public let passed: Bool
    public let output: String
    /// Dihentikan karena terlalu lama.
    public var timedOut: Bool?

    public init(command: String?, passed: Bool, output: String, timedOut: Bool? = nil) {
        self.command = command
        self.passed = passed
        self.output = output
        self.timedOut = timedOut
    }
}

/// Letak hasil satu ticket di git.
public struct TicketGit: Codable, Hashable, Sendable {
    public var branch: String
    /// Commit branch pekerjaan saat ticket ini dimulai.
    public var base: String
    /// Id tahap ke commit di awal giliran terakhirnya, untuk Ulangi.
    public var stageStarts: [String: String]
    public var head: String?

    public init(branch: String, base: String, stageStarts: [String: String] = [:], head: String? = nil) {
        self.branch = branch
        self.base = base
        self.stageStarts = stageStarts
        self.head = head
    }
}

public struct Ticket: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var title: String
    /// Tujuan ticket.
    public var body: String
    /// Kriteria selesai.
    public var doneWhen: [String]
    /// Poin spec yang dicakup, misalnya S1.
    public var covers: [String]
    public var dependsOn: [String]
    /// Membuat tampilan yang bisa dibuka dengan data tiruan, jadi sebaiknya dikerjakan lebih dulu.
    public var isScreen: Bool
    public var status: TicketStatus = .queued
    /// Tahap yang sudah dijadwalkan atau sedang berjalan.
    public var currentStageID: String?
    /// Id tahap Kerja ke jumlah percobaannya.
    public var attempts: [String: Int] = [:]
    /// Tahap per ticket yang pernah dijadwalkan untuk ticket ini.
    public var reachedStages: [String] = []
    /// Temuan terakhir yang harus diperbaiki tahap Kerja.
    public var findings: [String] = []
    public var hasRetriedConflict = false
    // Opsional, karena pekerjaan yang disimpan versi lama tidak memilikinya.
    public var git: TicketGit?
    public var tests: TestRun?
    /// Saran Review yang tidak wajib dikerjakan.
    public var suggestions: [String]?
    public var changes: [FileChange]?
    /// Ticket ini membawa isi branch tujuan ke branch pekerjaan, karena keduanya bentrok.
    public var resolvesTarget: Bool?

    /// Semua tahapnya lulus, tetapi belum digabung.
    public var isPassed: Bool { currentStageID == nil && !reachedStages.isEmpty && status != .merged }

    public init(id: String, title: String, body: String = "", doneWhen: [String] = [], covers: [String] = [], dependsOn: [String] = [],
                isScreen: Bool = false) {
        self.id = id
        self.title = title
        self.body = body
        self.doneWhen = doneWhen
        self.covers = covers
        self.dependsOn = dependsOn
        self.isScreen = isScreen
    }
}

public enum TicketPlanIssue: Hashable, Sendable {
    case empty
    case duplicateID(String)
    case unknownDependency(ticket: String, dependency: String)
    case cycle([String])
    case uncovered(String)
    /// Ticket Layar menunggu ticket yang bukan Layar.
    case screenWaits(ticket: String, dependency: String)

    public var blocksApproval: Bool {
        switch self {
        case .uncovered, .screenWaits: false
        default: true
        }
    }

    public var message: String {
        switch self {
        case .empty: "Agent tidak mengusulkan ticket apa pun."
        case .duplicateID(let id): "Ada lebih dari satu ticket \(id)."
        case .unknownDependency(let ticket, let dependency): "\(ticket) menunggu \(dependency), tetapi \(dependency) tidak ada."
        case .cycle(let ids) where ids.count == 1: "\(ids[0]) menunggu dirinya sendiri."
        case .cycle(let ids): "\(ids.joined(separator: ", ")) saling menunggu, jadi tidak ada yang bisa mulai."
        case .uncovered(let point): "Poin \(point) di spec belum memiliki ticket."
        case .screenWaits(let ticket, let dependency):
            "Layar \(ticket) menunggu \(dependency) yang bukan layar, jadi tampilannya baru jadi belakangan."
        }
    }
}

public func checkTicketPlan(_ tickets: [Ticket], specPoints: [String]) -> [TicketPlanIssue] {
    guard !tickets.isEmpty else { return [.empty] }
    var issues: [TicketPlanIssue] = []

    var ids = Set<String>()
    for ticket in tickets where !ids.insert(ticket.id).inserted {
        let issue = TicketPlanIssue.duplicateID(ticket.id)
        if !issues.contains(issue) { issues.append(issue) }
    }
    for ticket in tickets {
        for dependency in ticket.dependsOn where !ids.contains(dependency) {
            issues.append(.unknownDependency(ticket: ticket.id, dependency: dependency))
        }
    }

    // Dua ticket ada di lingkaran yang sama kalau masing-masing bisa mencapai yang lain.
    let edges = Dictionary(tickets.map { ($0.id, $0.dependsOn) }, uniquingKeysWith: +)
    func reachable(from id: String) -> Set<String> {
        var found = Set<String>()
        var stack = edges[id] ?? []
        while let next = stack.popLast() {
            if found.insert(next).inserted { stack += edges[next] ?? [] }
        }
        return found
    }
    let reach = Dictionary(uniqueKeysWithValues: ids.map { ($0, reachable(from: $0)) })
    var reported = Set<String>()
    for id in ids.sorted() where reach[id]!.contains(id) && !reported.contains(id) {
        let loop = ids.filter { reach[id]!.contains($0) && reach[$0]?.contains(id) == true }.sorted()
        reported.formUnion(loop)
        issues.append(.cycle(loop))
    }

    let covered = Set(tickets.flatMap(\.covers))
    issues += specPoints.filter { !covered.contains($0) }.map(TicketPlanIssue.uncovered)
    let others = Set(tickets.filter { !$0.isScreen }.map(\.id))
    issues += tickets.filter(\.isScreen).compactMap { ticket in
        ticket.dependsOn.first(where: others.contains).map { .screenWaits(ticket: ticket.id, dependency: $0) }
    }
    return issues
}
