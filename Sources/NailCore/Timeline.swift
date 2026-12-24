import Foundation

/// Satu balok di linimasa: jalan yang berurutan untuk ticket atau tahap yang sama.
public struct TimelineBlock: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let jobID: UUID
    public let ticketID: String?
    public let stageID: String
    public internal(set) var stageNames: [String]
    public let start: Date
    public internal(set) var end: Date
    /// Rentang saat agent berhenti menunggu pemilik.
    public internal(set) var waits: [DateInterval]
    public internal(set) var isRunning: Bool
    public internal(set) var isWaiting: Bool
    public internal(set) var outcome: RunRecord.Outcome?
    /// Baris di dalam lajur agent; balok yang bertumpuk memakai baris berbeda.
    public internal(set) var row = 0
    /// Rentang yang digambar: tidak lebih pendek dari batas dan selalu di dalam rentang.
    public internal(set) var drawn: DateInterval
}

public struct TimelineLane: Identifiable, Equatable, Sendable {
    public var id: AgentID { agent }
    public let agent: AgentID
    public let rows: Int
    public let blocks: [TimelineBlock]
}

/// Menyusun catatan jalan menjadi satu lajur per agent. `openWaits` adalah awal tunggu
/// yang belum dijawab, menurut id catatan. `byJob` menggabungkan semua ticket dan tahap
/// satu pekerjaan, untuk rentang panjang seperti seminggu.
public func timelineLanes(_ records: [RunRecord], openWaits: [UUID: Date] = [:], in range: DateInterval,
                          now: Date, byJob: Bool = false, mergeGap: TimeInterval = 0, minimumLength: TimeInterval = 0) -> [TimelineLane] {
    var blocks: [AgentID: [TimelineBlock]] = [:]
    for record in records.sorted(by: { $0.start < $1.start }) {
        let recordEnd = record.end ?? now
        // Tanpa `<=` pada `Date`; lihat catatan di `dueStarts`.
        guard record.start < range.end, recordEnd > range.start else { continue }
        let start = record.start < range.start ? range.start : record.start
        let end = recordEnd > range.end ? range.end : recordEnd
        var waits = record.waits
        if let since = openWaits[record.id] { waits.append(span(since, now)) }
        waits = waits.compactMap { $0.intersection(with: range) }

        let name = record.stageName
        if let last = blocks[record.agent]?.lastIndex(where: {
            $0.jobID == record.jobID && (byJob || $0.ticketID == record.ticketID
                && (record.ticketID != nil || $0.stageID == record.stageID))
        }), let previous = blocks[record.agent]?[last], start.timeIntervalSince(previous.end) <= mergeGap {
            var block = previous
            if byJob ? !block.stageNames.contains(name) : block.stageNames.last != name { block.stageNames.append(name) }
            if end > block.end { block.end = end }
            block.waits += waits
            block.isRunning = block.isRunning || record.end == nil
            block.isWaiting = block.isWaiting || openWaits[record.id] != nil
            block.outcome = record.outcome
            blocks[record.agent]?[last] = block
        } else {
            blocks[record.agent, default: []].append(TimelineBlock(
                id: record.id, jobID: record.jobID, ticketID: byJob ? nil : record.ticketID, stageID: record.stageID,
                stageNames: [name], start: start, end: end, waits: waits, isRunning: record.end == nil,
                isWaiting: openWaits[record.id] != nil, outcome: record.outcome, drawn: span(start, end)))
        }
    }
    // Balok yang dipanjangkan supaya terbaca tidak boleh menjulur ke masa depan.
    let latest = min(range.duration, max(now.timeIntervalSince(range.start), minimumLength))
    return AgentID.allCases.compactMap { agent in
        guard var items = blocks[agent] else { return nil }
        for i in items.indices {
            let length = min(max(items[i].end.timeIntervalSince(items[i].start), minimumLength), latest)
            let offset = min(items[i].start.timeIntervalSince(range.start), latest - length)
            items[i].drawn = DateInterval(start: range.start.addingTimeInterval(offset), duration: length)
        }
        items.sort { $0.drawn.start < $1.drawn.start }
        var rowEnds: [Date] = []
        for i in items.indices {
            if let free = rowEnds.firstIndex(where: { !($0 > items[i].drawn.start) }) {
                items[i].row = free
                rowEnds[free] = items[i].drawn.end
            } else {
                items[i].row = rowEnds.count
                rowEnds.append(items[i].drawn.end)
            }
        }
        return TimelineLane(agent: agent, rows: rowEnds.count, blocks: items)
    }
}

/// Rentang yang aman walaupun jam Mac dimundurkan di tengah jalan.
func span(_ start: Date, _ end: Date) -> DateInterval {
    DateInterval(start: start, duration: max(0, end.timeIntervalSince(start)))
}
