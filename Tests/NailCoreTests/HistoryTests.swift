import Foundation
import Testing
@testable import NailCore

private let since = Date(timeIntervalSince1970: 1_000)

private func record(_ outcome: RunRecord.Outcome? = .succeeded, end: TimeInterval? = 2_000,
                    agent: AgentID = .claude, stage: String = "Develop", rating: Int? = nil) -> RunRecord {
    RunRecord(jobID: UUID(), stageID: stage.lowercased(), stageName: stage, agent: agent,
              start: Date(timeIntervalSince1970: 0), end: end.map(Date.init(timeIntervalSince1970:)),
              outcome: outcome, rating: rating)
}

@Test func awaySummaryCountsOnlyWhatEndedAfterSince() {
    let records = [
        record(), record(), record(.failed), record(.checkFailed), record(.cancelled),
        record(end: 500), record(end: 1_000), record(nil, end: nil), record(nil),
    ]
    #expect(awaySummary(records: records, attention: 3, since: since)
            == AwaySummary(finished: 2, failed: 2, waiting: 3))
}

@Test func awaySummaryIsNilWhenNothingChanged() {
    #expect(awaySummary(records: [], attention: 0, since: since) == nil)
    #expect(awaySummary(records: [record(end: 500), record(.cancelled)], attention: 0, since: since) == nil)
}

@Test func awaySummaryShowsWaitingWithoutRecords() {
    #expect(awaySummary(records: [], attention: 1, since: since)
            == AwaySummary(finished: 0, failed: 0, waiting: 1))
}

@Test func rateAcceptsOneToFive() {
    var run = record()
    let low = run.rate(1)
    #expect(low && run.rating == 1)
    let high = run.rate(5)
    #expect(high && run.rating == 5)
}

@Test(arguments: [0, 6, -1]) func rateRejectsValuesOutsideTheRange(value: Int) {
    var run = record(rating: 4)
    let accepted = run.rate(value)
    #expect(!accepted && run.rating == 4)
    var unrated = record()
    let acceptedUnrated = unrated.rate(value)
    #expect(!acceptedUnrated && unrated.rating == nil)
}

@Test func scoresAverageRatedRunsPerStageHighestFirst() {
    let records = [
        record(agent: .codex, rating: 3),
        record(rating: 5), record(rating: 4), record(),
        record(agent: .hermes, stage: "Review", rating: 2),
        record(agent: .codex, stage: "Test"),
        record(stage: "Test", rating: 9),
    ]
    #expect(agentScores(records) == [
        AgentScore(agent: .claude, stageName: "Develop", average: 4.5, count: 2),
        AgentScore(agent: .codex, stageName: "Develop", average: 3, count: 1),
        AgentScore(agent: .hermes, stageName: "Review", average: 2, count: 1),
    ])
}

@Test func equalScoresPutTheLargerSampleFirst() {
    let records = [record(rating: 4), record(agent: .codex, rating: 4), record(agent: .codex, rating: 4),
                   record(agent: .hermes, rating: 4)]
    #expect(agentScores(records).map(\.agent) == [.codex, .claude, .hermes])
}

@Test func noRecordsGiveNoScores() {
    #expect(agentScores([]).isEmpty)
    #expect(agentScores([record()]).isEmpty)
}

@Test func runRecordSurvivesEncoding() throws {
    var run = record(.checkFailed, rating: 2)
    run.waits = [DateInterval(start: since, duration: 60)]
    let decoded = try JSONDecoder().decode(RunRecord.self, from: JSONEncoder().encode(run))
    #expect(decoded == run)
}
