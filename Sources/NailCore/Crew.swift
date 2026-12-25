import Foundation

/// Satu ticket di kru, dengan ticket yang menunggunya di bawahnya.
public struct CrewNode: Identifiable, Equatable, Sendable {
    public let ticket: Ticket
    public let children: [CrewNode]
    public var id: String { ticket.id }

    var isFinished: Bool { ticket.status.isFinished && children.allSatisfy(\.isFinished) }
    var tickets: [Ticket] { [ticket] + children.flatMap(\.tickets) }
}

public struct Crew: Equatable, Sendable {
    /// Rantai yang masih berjalan, menurut urutan ticket.
    public let chains: [CrewNode]
    /// Ticket dari rantai yang seluruhnya digabung atau dibatalkan, menurut urutan ticket.
    public let finished: [Ticket]
}

/// Menyusun ticket di bawah ticket yang ditunggunya; kalau beberapa, di bawah yang urutannya
/// paling akhir. Ketergantungan yang tidak ada atau melingkar diabaikan, jadi setiap ticket
/// tampil tepat sekali.
public func crew(of tickets: [Ticket]) -> Crew {
    let places = Dictionary(tickets.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
    var parents = [Int?](repeating: nil, count: tickets.count)
    for (index, ticket) in tickets.enumerated() {
        guard let parent = ticket.dependsOn.compactMap({ places[$0] }).max() else { continue }
        var above: Int? = parent
        while let step = above, step != index { above = parents[step] }
        if above == nil { parents[index] = parent }
    }
    let children = Dictionary(grouping: tickets.indices, by: { parents[$0] })
    func node(_ index: Int) -> CrewNode {
        CrewNode(ticket: tickets[index], children: (children[index] ?? []).map(node))
    }
    let chains = (children[nil] ?? []).map(node)
    let open = chains.filter { !$0.isFinished }, shown = Set(open.flatMap(\.tickets).map(\.id))
    return Crew(chains: open, finished: tickets.filter { !shown.contains($0.id) })
}

public let crewGap = 24.0

/// Satu sampai tiga kolom, masing-masing paling sempit 260 poin.
public func crewColumns(width: Double) -> Int {
    let fits = (width + crewGap) / (260 + crewGap)
    return fits >= 3 ? 3 : fits >= 2 ? 2 : 1
}

/// Mis. "2 bekerja, 1 butuh Anda, 1 antre".
public func crewSummary(_ tickets: [Ticket]) -> String {
    let labels = ["bekerja", "butuh Anda", "menunggu kuota", "antre", "digabung", "dibatalkan"]
    let counts = tickets.reduce(into: [String: Int]()) { counts, ticket in
        let label = switch ticket.status {
        case .running: "bekerja"
        case .needsOwner: "butuh Anda"
        case .waitingQuota: "menunggu kuota"
        case .queued: "antre"
        case .merged: "digabung"
        case .cancelled: "dibatalkan"
        }
        counts[label, default: 0] += 1
    }
    return labels.compactMap { label in counts[label].map { "\($0) \(label)" } }.joined(separator: ", ")
}

/// Ticket yang baru dijadwalkan karena ticket yang ditunggunya baru digabung.
public func crewHandoffs(from old: [Ticket], to new: [Ticket]) -> [String] {
    let before = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    let merged = Set(new.filter { $0.status == .merged && before[$0.id].map { $0.status != .merged } ?? false }.map(\.id))
    return new.filter { ticket in
        guard let was = before[ticket.id], was.reachedStages.isEmpty, !ticket.reachedStages.isEmpty else { return false }
        return ticket.dependsOn.contains(where: merged.contains)
    }.map(\.id)
}

public extension Ticket {
    /// `true` sejak agent mulai mengerjakannya, juga saat antre di antara dua tahap.
    var hasBegun: Bool {
        status != .queued || reachedStages.count > 1 || !attempts.isEmpty || hasRetriedConflict
            || (currentStageID == nil && !reachedStages.isEmpty)
    }

    /// Yang ditunggu ticket antre ini.
    func queueNote(in tickets: [Ticket]) -> String {
        if currentStageID != nil { return "Menunggu giliran agent" }
        if !reachedStages.isEmpty { return "Menunggu digabung" }
        let waiting = tickets.filter { dependsOn.contains($0.id) && $0.status != .merged }.map(\.id)
        switch waiting.count {
        case 0: return "Menunggu giliran agent"
        case 1: return "Menunggu \(waiting[0]) selesai"
        case 2: return "Menunggu \(waiting[0]) dan \(waiting[1]) selesai"
        default: return "Menunggu \(waiting.dropLast().joined(separator: ", ")), dan \(waiting[waiting.count - 1]) selesai"
        }
    }

    /// Jumlah tahap per ticket yang sudah dilewati.
    func stagesPassed(in workflow: Workflow) -> Int {
        let stages = workflow.stages.filter(\.kind.isPerTicket)
        if status == .merged { return stages.count }
        guard let currentStageID else { return reachedStages.isEmpty ? 0 : stages.count }
        return stages.firstIndex { $0.id == currentStageID } ?? 0
    }
}
