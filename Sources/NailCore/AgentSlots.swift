import Foundation

/// Batas jumlah agen yang bekerja bersamaan. Antre FIFO, dijepit 1 sampai 8.
public actor AgentSlots {
    /// Rentang batas yang sah, dipakai juga oleh `AppSettings`.
    public static let range: ClosedRange<Int> = 1...8

    public private(set) var limit: Int
    private var active = 0
    private var waiters: [(id: UUID, continuation: CheckedContinuation<Void, Error>)] = []

    public init(limit: Int = 3) {
        self.limit = Self.clamp(limit)
    }

    public func setLimit(_ n: Int) {
        limit = Self.clamp(n)
        drain()
    }

    public func acquire() async throws {
        if active < limit {
            active += 1
            return
        }
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                waiters.append((id, continuation))
            }
        } onCancel: {
            Task { await self.cancelWaiter(id) }
        }
    }

    public func release() {
        if active > 0 { active -= 1 }
        drain()
    }

    private func cancelWaiter(_ id: UUID) {
        guard let index = waiters.firstIndex(where: { $0.id == id }) else { return }
        waiters.remove(at: index).continuation.resume(throwing: CancellationError())
    }

    private func drain() {
        while active < limit, !waiters.isEmpty {
            let next = waiters.removeFirst()
            active += 1
            next.continuation.resume()
        }
    }

    private static func clamp(_ n: Int) -> Int { Swift.min(Swift.max(n, range.lowerBound), range.upperBound) }
}
