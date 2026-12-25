import Foundation

/// Suasana Tetes, maskot Nail.
public enum Mood: Equatable, Sendable {
    case idle, working, waiting, done, failed

    /// Yang paling perlu dilihat pemilik kalau beberapa keadaan terjadi bersamaan.
    static func mostUrgent(_ moods: [Mood]) -> Mood {
        [.failed, .waiting, .working, .done].first(where: moods.contains) ?? .idle
    }
}

/// Suasana satu pekerjaan. "Menunggu pemilik" dibaca dari `attention(in:)`, jadi Tetes tidak
/// pernah berbeda dengan layar Butuh Anda.
@MainActor
public func mood(of runner: JobRunner) -> Mood {
    let job = runner.job
    var moods: [Mood] = attention(in: [runner]).compactMap { item in
        if let id = item.stageID {
            switch job.stageStatus[id] {
            case .failed: return .failed
            case .waitingOwner: return .waiting
            default: return nil
            }
        }
        // Ticket yang menunggu kuota ada di daftar itu, tetapi tidak menunggu keputusan.
        if let ticket = job.tickets.first(where: { $0.id == item.ticketID }), case .waitingQuota = ticket.status { return nil }
        return .waiting
    }
    let runs = job.tickets.contains { if case .running = $0.status { true } else { false } }
    if runs || !runner.thinking.isEmpty || job.stageStatus.values.contains(.running) { moods.append(.working) }
    if job.phase == .merged || job.phase == .completed { moods.append(.done) }
    return .mostUrgent(moods)
}
