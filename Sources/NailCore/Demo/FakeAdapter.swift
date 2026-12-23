import Foundation

/// Satu langkah keluaran agent palsu. Adapter menunggu jawaban setelah langkah `.permission`.
public struct FakeStep: Sendable {
    public var delay: Duration
    public var event: AgentEvent

    public init(delay: Duration = .zero, event: AgentEvent) {
        self.delay = delay
        self.event = event
    }
}

public final class FakeAdapter: AgentAdapter {
    public let id: AgentID
    private let script: @Sendable (AgentRequest) -> [FakeStep]
    private let answers = AnswerStore()

    public init(id: AgentID = .claude, script: @escaping @Sendable (AgentRequest) -> [FakeStep]) {
        self.id = id
        self.script = script
    }

    public func health() async -> AgentHealth {
        AgentHealth(installed: true, version: "demo", loggedIn: true)
    }

    public func run(_ request: AgentRequest) -> AsyncStream<AgentEvent> {
        let steps = script(request)
        return AsyncStream { continuation in
            let task = Task {
                for step in steps {
                    if step.delay > .zero { try? await Task.sleep(for: step.delay) }
                    if Task.isCancelled { break }
                    continuation.yield(step.event)
                    if case .permission(let id, _) = step.event {
                        _ = await answers.wait(id)
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func answer(permission id: UUID, _ decision: PermissionDecision) async {
        await answers.resolve(id, decision)
    }

    public func decision(for id: UUID) async -> PermissionDecision? {
        await answers.decision(id)
    }
}

private actor AnswerStore {
    private var decisions: [UUID: PermissionDecision] = [:]
    private var waiters: [UUID: CheckedContinuation<PermissionDecision, Never>] = [:]

    // shortcut: run yang dibatalkan saat menunggu izin meninggalkan continuation, cukup untuk demo;
    // ganti saat adapter asli dibuat di rencana 2.
    func wait(_ id: UUID) async -> PermissionDecision {
        if let decision = decisions[id] { return decision }
        return await withCheckedContinuation { waiters[id] = $0 }
    }

    func resolve(_ id: UUID, _ decision: PermissionDecision) {
        decisions[id] = decision
        waiters.removeValue(forKey: id)?.resume(returning: decision)
    }

    func decision(_ id: UUID) -> PermissionDecision? { decisions[id] }
}
