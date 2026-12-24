import Foundation
import Testing
@testable import NailCore

private let qris = UUID(), login = UUID()
private func date(_ seconds: TimeInterval) -> Date { Date(timeIntervalSince1970: seconds) }
private func record(_ start: TimeInterval, _ end: TimeInterval?, job: UUID = qris, ticket: String? = "T01",
                    stage: String = "develop", waits: [DateInterval] = [],
                    outcome: RunRecord.Outcome? = .succeeded) -> RunRecord {
    RunRecord(jobID: job, ticketID: ticket, stageID: stage, stageName: stage, agent: .claude,
              start: date(start), end: end.map(date), waits: waits, outcome: outcome)
}
private let range = DateInterval(start: date(0), end: date(1000))
private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar
}

@Test func waitingIsNotCountedAsWork() {
    let open = record(500, nil, job: login, outcome: nil)
    let summary = workSummary([record(0, 300, waits: [DateInterval(start: date(100), end: date(150))]), open],
                              openWaits: [open.id: date(600)], in: range, now: date(900))
    #expect(summary.worked == 250 + 100)
    #expect(summary.waited == 50 + 300)
    // Yang terlama lebih dulu.
    #expect(summary.jobs == [JobTime(jobID: qris, worked: 250), JobTime(jobID: login, worked: 100)])
}

@Test func runsAreClippedToTheRange() {
    let summary = workSummary([record(-200, 100, waits: [DateInterval(start: date(-50), end: date(40))]),
                               record(-300, -100), record(2000, 2100)], in: range, now: date(1000))
    #expect(summary.worked == 60 && summary.waited == 40)
    #expect(summary.finished == 1)
}

@Test func resultsCountStagesOnceAndSkipCancelledRuns() {
    let summary = workSummary([
        record(0, 10, stage: "review", outcome: .checkFailed), record(20, 30, stage: "review"),
        record(40, 50, stage: "review"), record(60, 70, ticket: "T02"), record(80, 90, ticket: "T03", outcome: .cancelled),
        record(100, 110, ticket: "T03", outcome: .failed),
    ], in: range, now: date(1000))
    #expect(summary.finished == 2)
    #expect(summary.failed == 2)
}

@Test func daysAreOldestFirstAndSplitAtMidnight() {
    let day: TimeInterval = 86400
    let days = workDays([record(2 * day - 100, 2 * day + 300)], days: 3, now: date(2 * day + 5000), calendar: utc)
    #expect(days.map(\.day) == [date(0), date(day), date(2 * day)])
    #expect(days.map(\.worked) == [0, 100, 300])
}

@Test func dropAreasFollowTheirSizesAndStayInside() {
    let sizes: [Double] = [91, 72, 34, 6, 2]
    let drops = dropLayout(sizes, width: 700, height: 240, largest: 118)
    #expect(drops.count == sizes.count)
    #expect(abs(pow(drops[0].radius / drops[2].radius, 2) - 91.0 / 34.0) < 0.001)
    for (i, drop) in drops.enumerated() {
        #expect(drop.x - drop.radius > -0.001 && drop.x + drop.radius < 700.001)
        #expect(drop.y - drop.radius > -0.001 && drop.y + drop.radius < 240.001)
        // Bersentuhan boleh, bertumpuk tidak.
        for other in drops.prefix(i) {
            #expect(hypot(drop.x - other.x, drop.y - other.y) > drop.radius + other.radius - 0.001)
        }
    }
    #expect(dropLayout([], width: 700, height: 240, largest: 118).isEmpty)
    let alone = dropLayout([50], width: 700, height: 240, largest: 118)[0]
    #expect(abs(alone.x - 350) < 0.001 && abs(alone.y - 120) < 0.001 && abs(alone.radius - 118) < 0.001)
}

@Test func smallDropLabelsNeverCoverAnything() {
    let cases: [[Double]] = [[391, 91, 63, 34], [100, 1, 1, 1, 1], [10, 9, 8, 7, 6], [500, 80, 3, 2, 1], [5]]
    for sizes in cases {
        let drops = labeledDrops(sizes, width: 534, height: 248, largest: 118, roomy: 58)
        let labels = drops.enumerated().map { DropLabel($1, index: $0, roomy: 58) }
        #expect(drops.count == sizes.count)
        for (i, label) in labels.enumerated() where !label.isInside {
            #expect(label.x - DropLabel.width / 2 > -0.001 && label.x + DropLabel.width / 2 < 534.001)
            for j in drops.indices where j != i {
                #expect(!label.overlaps(drops[j]))
                #expect(labels[j].isInside || !label.overlaps(labels[j]))
            }
        }
    }
}
