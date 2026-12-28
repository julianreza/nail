import Foundation

public struct TicketDot: Identifiable, Equatable, Sendable {
    public let id: String
    public let agent: AgentID
    public let needsOwner: Bool

    public init(id: String, agent: AgentID, needsOwner: Bool) {
        self.id = id
        self.agent = agent
        self.needsOwner = needsOwner
    }
}

public struct PipelineItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let agent: AgentID
    /// Tahap per ticket: diturunkan dari status ticket.
    public let status: StageStatus
    /// Paling banyak 6, yang butuh pemilik didahulukan.
    public let dots: [TicketDot]
    public let overflow: Int

    public init(id: String, name: String, agent: AgentID, status: StageStatus,
                dots: [TicketDot] = [], overflow: Int = 0) {
        self.id = id
        self.name = name
        self.agent = agent
        self.status = status
        self.dots = dots
        self.overflow = overflow
    }

    /// Tahap yang hasilnya sudah ada, jadi layarnya bisa dibuka lagi untuk dibaca.
    public var canReopen: Bool { status == .done || status == .needsReview }
}

public struct Attention: Identifiable, Equatable, Sendable {
    public let id: String
    public let jobID: UUID
    public let ticketID: String?
    public let stageID: String?
    public let title: String
    public let detail: String

    public init(id: String, jobID: UUID, ticketID: String?, stageID: String?, title: String, detail: String) {
        self.id = id
        self.jobID = jobID
        self.ticketID = ticketID
        self.stageID = stageID
        self.title = title
        self.detail = detail
    }
}

public func pipeline(for job: Job) -> [PipelineItem] {
    job.workflow.stages.map { stage in
        guard stage.kind.isPerTicket else {
            return PipelineItem(id: stage.id, name: stage.name, agent: stage.agent,
                                status: job.stageStatus[stage.id] ?? .notStarted)
        }
        let dots = job.tickets.filter { isAtStage($0) && $0.currentStageID == stage.id }
            .map { TicketItem(id: $0.id, needsOwner: needsOwner($0)) }
        let ordered = dots.filter(\.needsOwner) + dots.filter { !$0.needsOwner }
        return PipelineItem(
            id: stage.id, name: stage.name, agent: stage.agent,
            status: derivedStatus(of: stage, in: job),
            dots: ordered.prefix(6).map { TicketDot(id: $0.id, agent: stage.agent, needsOwner: $0.needsOwner) },
            overflow: max(0, ordered.count - 6))
    }
}

@MainActor
public func attention(in runners: [JobRunner]) -> [Attention] {
    runners.flatMap { attention($0.job, chats: $0.chats) }
}

public func attention(for saved: SavedJob) -> [Attention] {
    attention(saved.job, chats: saved.chats)
}

private func attention(_ job: Job, chats: [String: [ChatMessage]]) -> [Attention] {
    var items: [Attention] = []
    for stage in job.workflow.stages where !stage.kind.isPerTicket {
        guard let status = job.stageStatus[stage.id] else { continue }
        let id = "\(job.id.uuidString)-\(stage.id)"
        switch status {
        case .waitingOwner:
            let detail: String
            switch stage.kind {
            case .conversation:
                // Percakapan baru layak ditanyakan setelah agent menjawab.
                guard let chats = chats[stage.id],
                      chats.contains(where: { !$0.fromOwner }) else { continue }
                detail = "Menunggu balasan Anda."
            case .tryOut:
                detail = job.combinedTests?.passed == false
                    ? "Tes gabungan gagal. Periksa hasilnya." : "Tes gabungan sudah selesai. Coba hasilnya."
            default:
                detail = "Menunggu persetujuan Anda."
            }
            items.append(Attention(id: id, jobID: job.id, ticketID: nil,
                                   stageID: stage.id, title: stage.name, detail: detail))
        case .waitingQuota:
            items.append(Attention(id: id, jobID: job.id, ticketID: nil,
                                   stageID: stage.id, title: stage.name, detail: "Menunggu kuota"))
        case .failed(let message):
            items.append(Attention(id: id, jobID: job.id, ticketID: nil,
                                   stageID: stage.id, title: stage.name, detail: message))
        default:
            break
        }
    }
    for ticket in job.tickets {
        switch ticket.status {
        case .needsOwner(let reason):
            items.append(Attention(id: "\(job.id.uuidString)-\(ticket.id)", jobID: job.id,
                                   ticketID: ticket.id, stageID: nil,
                                   title: "\(ticket.id) \(ticket.title)", detail: reason.message))
        case .waitingQuota:
            items.append(Attention(id: "\(job.id.uuidString)-\(ticket.id)", jobID: job.id,
                                   ticketID: ticket.id, stageID: nil,
                                   title: "\(ticket.id) \(ticket.title)", detail: "Menunggu kuota"))
        default:
            break
        }
    }
    if job.phase == .readyToMerge {
        items.append(Attention(id: "\(job.id.uuidString)-merge", jobID: job.id, ticketID: nil,
                               stageID: nil, title: "Siap digabung",
                               detail: job.mergeProblem != nil ? "Belum bisa digabung. Buka pekerjaannya untuk melihat sebabnya." : (job.combinedTests?.passed == false
                                   ? "Tes gabungan gagal. Periksa dulu sebelum digabung."
                                   : "Semua ticket lulus. Gabung ke \(job.git?.target ?? "branch utama")?")))
    }
    return items
}

public extension StageKind {
    var label: String {
        switch self {
        case .conversation: "Percakapan"
        case .document: "Dokumen"
        case .ticketSplit: "Pecah ticket"
        case .work: "Kerja"
        case .check: "Cek"
        case .tryOut: "Coba"
        }
    }
}

public extension Ticket {
    func statusLabel(in workflow: Workflow) -> String {
        switch status {
        case .queued: "Antre"
        case .running(let stageID): workflow.stage(stageID)?.name ?? stageID
        case .waitingQuota: "Menunggu kuota"
        case .needsOwner: "Butuh Anda"
        case .merged: "Digabung"
        case .cancelled: "Dibatalkan"
        }
    }
}

private struct TicketItem {
    let id: String
    let needsOwner: Bool
}

private func needsOwner(_ ticket: Ticket) -> Bool {
    if case .needsOwner = ticket.status { return true }
    return false
}

private func isAtStage(_ ticket: Ticket) -> Bool {
    switch ticket.status {
    case .running, .needsOwner, .waitingQuota: true
    default: false
    }
}

/// Ticket yang dibatalkan tidak perlu dihitung; alurnya sudah tidak menunggunya.
private func derivedStatus(of stage: Stage, in job: Job) -> StageStatus {
    let tickets = job.tickets.filter { $0.status != .cancelled }
    guard !tickets.isEmpty else { return .notStarted }
    if tickets.contains(where: { $0.currentStageID == stage.id && needsOwner($0) }) {
        return .waitingOwner
    }
    if tickets.contains(where: { $0.currentStageID == stage.id && isAtStage($0) }) {
        return .running
    }
    let positions = tickets.map { position(of: $0, stageID: stage.id, in: job) }
    if positions.allSatisfy({ $0 > 0 }) { return .done }
    if positions.contains(where: { $0 > 0 }) { return .running }
    return .notStarted
}

/// -1 sebelum tahap, 0 di tahap itu, 1 sesudahnya.
private func position(of ticket: Ticket, stageID: String, in job: Job) -> Int {
    if ticket.status == .merged { return 1 }
    guard let index = stageIndex(stageID, in: job) else { return -1 }
    // Ticket yang menunggu digabung tidak punya tahap berjalan: semua tahap per ticket sudah dilewatinya.
    guard let current = ticket.currentStageID else {
        return ticket.reachedStages.isEmpty ? -1 : 1
    }
    guard let at = stageIndex(current, in: job) else { return -1 }
    return at == index ? 0 : (at > index ? 1 : -1)
}

private func stageIndex(_ id: String, in job: Job) -> Int? {
    job.workflow.stages.firstIndex { $0.id == id }
}
