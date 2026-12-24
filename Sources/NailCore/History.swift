import Foundation

/// Satu kali jalan sebuah tahap oleh agent.
public struct RunRecord: Identifiable, Codable, Hashable, Sendable {
    public enum Outcome: String, Codable, Sendable { case succeeded, checkFailed, failed, cancelled }

    public let id: UUID
    public let jobID: UUID
    public let ticketID: String?
    public let stageID: String, stageName: String
    public let agent: AgentID
    public let start: Date
    public var end: Date?
    /// Rentang saat agent menunggu pemilik atau kuota.
    public var waits: [DateInterval]
    public var outcome: Outcome?
    public var rating: Int?

    public init(id: UUID = UUID(), jobID: UUID, ticketID: String? = nil, stageID: String, stageName: String,
                agent: AgentID, start: Date, end: Date? = nil, waits: [DateInterval] = [],
                outcome: Outcome? = nil, rating: Int? = nil) {
        self.id = id
        self.jobID = jobID
        self.ticketID = ticketID
        self.stageID = stageID
        self.stageName = stageName
        self.agent = agent
        self.start = start
        self.end = end
        self.waits = waits
        self.outcome = outcome
        self.rating = rating
    }

    /// Memberi 1 sampai 5 bintang. Nilai lain ditolak dan nilai lama tetap.
    public mutating func rate(_ value: Int) -> Bool {
        guard ratingRange.contains(value) else { return false }
        rating = value
        return true
    }
}

private let ratingRange = 1...5

/// Yang terjadi selama pemilik tidak melihat app.
public struct AwaySummary: Equatable, Sendable {
    public let finished: Int, failed: Int, waiting: Int

    public init(finished: Int, failed: Int, waiting: Int) {
        self.finished = finished
        self.failed = failed
        self.waiting = waiting
    }
}

/// Menghitung catatan yang berakhir setelah `since`; yang dibatalkan tidak dihitung.
/// `attention` adalah jumlah yang sedang menunggu pemilik. Nil kalau semuanya nol.
public func awaySummary(records: [RunRecord], attention: Int, since: Date) -> AwaySummary? {
    let recent = records.filter { record in record.end.map { $0 > since } ?? false }
    let finished = recent.count { $0.outcome == .succeeded }
    let failed = recent.count { $0.outcome == .failed || $0.outcome == .checkFailed }
    guard finished > 0 || failed > 0 || attention > 0 else { return nil }
    return AwaySummary(finished: finished, failed: failed, waiting: attention)
}

public struct AgentScore: Equatable, Sendable {
    public let agent: AgentID
    public let stageName: String
    public let average: Double
    public let count: Int

    public init(agent: AgentID, stageName: String, average: Double, count: Int) {
        self.agent = agent
        self.stageName = stageName
        self.average = average
        self.count = count
    }
}

/// Rata-rata nilai tiap agent per tahap. Tahap diurutkan menurut nama, lalu nilai tertinggi,
/// jumlah penilaian terbanyak, dan nama agent.
public func agentScores(_ records: [RunRecord]) -> [AgentScore] {
    struct Key: Hashable {
        let stageName: String
        let agent: AgentID
    }
    var ratings: [Key: [Int]] = [:]
    for record in records {
        // `rating` bisa diisi langsung atau dari data tersimpan, jadi rentangnya diperiksa lagi.
        guard let rating = record.rating, ratingRange.contains(rating) else { continue }
        ratings[Key(stageName: record.stageName, agent: record.agent), default: []].append(rating)
    }
    return ratings
        .map { key, values in
            AgentScore(agent: key.agent, stageName: key.stageName,
                       average: Double(values.reduce(0, +)) / Double(values.count), count: values.count)
        }
        .sorted {
            if $0.stageName != $1.stageName { return $0.stageName < $1.stageName }
            if $0.average != $1.average { return $0.average > $1.average }
            if $0.count != $1.count { return $0.count > $1.count }
            return $0.agent.rawValue < $1.agent.rawValue
        }
}
