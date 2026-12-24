import Foundation
import Testing
@testable import NailCore

private func at(_ seconds: TimeInterval) -> ScheduledStart {
    ScheduledStart(jobID: UUID(), at: Date(timeIntervalSince1970: seconds))
}

private let opened = Date(timeIntervalSince1970: 100)
private let now = Date(timeIntervalSince1970: 200)

@Test func missedSchedulesAreAskedAndDueOnesStart() {
    let missed = at(50), due = at(150), later = at(300)
    let result = dueStarts([later, due, missed], now: now, appOpenedAt: opened)
    #expect(result.start == [due])
    #expect(result.ask == [missed])
}

@Test func scheduleExactlyNowOrAtOpeningStarts() {
    let atOpen = at(100), atNow = at(200)
    let result = dueStarts([atOpen, atNow], now: now, appOpenedAt: opened)
    #expect(result.start == [atOpen, atNow])
    #expect(result.ask.isEmpty)
}

@Test func noSchedulesGiveNothing() {
    let result = dueStarts([], now: now, appOpenedAt: opened)
    #expect(result.start.isEmpty && result.ask.isEmpty)
}
