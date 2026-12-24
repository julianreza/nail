import Foundation

/// Pekerjaan atau ticket yang dimulai pada waktu pilihan pemilik.
public struct ScheduledStart: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let jobID: UUID
    public let ticketID: String?
    public let at: Date

    public init(id: UUID = UUID(), jobID: UUID, ticketID: String? = nil, at: Date) {
        self.id = id
        self.jobID = jobID
        self.ticketID = ticketID
        self.at = at
    }
}

/// Memilah jadwal yang sudah waktunya (`at <= now`). Yang jatuh sebelum app dibuka terlewat,
/// jadi ditanyakan dulu; sisanya langsung dimulai. Urutan asal dipertahankan.
public func dueStarts(_ all: [ScheduledStart], now: Date, appOpenedAt: Date)
    -> (start: [ScheduledStart], ask: [ScheduledStart]) {
    // `Date`'s `<=` and `>=` crash on this toolchain (Swift 6.2 + macOS 26 SDK);
    // `<`, `>` and `==` are fine, so the inclusive bounds are written out.
    let due = all.filter { $0.at < now || $0.at == now }
    return (due.filter { $0.at > appOpenedAt || $0.at == appOpenedAt },
            due.filter { $0.at < appOpenedAt })
}
