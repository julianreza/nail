import Foundation

/// Komentar pemilik pada satu ticket di rencana yang menunggu persetujuan.
public struct TicketComment: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let ticketID: String
    /// Judul saat dikomentari, karena ticketnya bisa berganti setelah direvisi.
    public let title: String
    public let text: String
    /// Sudah dikirim dan rencananya sudah direvisi.
    public var resolved: Bool

    public init(id: UUID = UUID(), ticketID: String, title: String, text: String, resolved: Bool = false) {
        self.id = id
        self.ticketID = ticketID
        self.title = title
        self.text = text
        self.resolved = resolved
    }
}

/// Satu langkah di Peta ticket: ticket yang tidak saling menunggu.
public struct TicketStep: Equatable, Sendable {
    /// Baris berisi indeks ticket per kolom; nil berarti kolomnya kosong.
    public let rows: [[Int?]]
    /// Ticketnya saling menunggu, jadi tidak ada yang bisa mulai.
    public let isStuck: Bool
}

/// Menyusun ticket menurut urutan kerja. Ticket ditempatkan di kolom yang ditunggunya kalau
/// kolom itu masih kosong, supaya garis penghubungnya lurus. Memakai indeks, karena rencana
/// yang salah bisa memiliki dua ticket dengan id yang sama.
public func ticketMap(_ tickets: [Ticket], columns: Int) -> [TicketStep] {
    let columns = max(1, columns), known = Set(tickets.map(\.id))
    var left = Array(tickets.indices), placed = Set<String>(), column: [String: Int] = [:]
    var steps: [TicketStep] = []
    while !left.isEmpty {
        var ready = left.filter { index in
            tickets[index].dependsOn.allSatisfy { placed.contains($0) || !known.contains($0) }
        }
        let isStuck = ready.isEmpty
        if isStuck { ready = left }
        left.removeAll(where: ready.contains)

        var rows: [[Int?]] = []
        var waiting = ready
        while !waiting.isEmpty {
            var row = [Int?](repeating: nil, count: columns)
            var rest: [Int] = []
            for index in waiting {
                if let wish = tickets[index].dependsOn.lazy.compactMap({ column[$0] }).first, row[wish] == nil {
                    row[wish] = index
                } else {
                    rest.append(index)
                }
            }
            for spot in row.indices where row[spot] == nil && !rest.isEmpty { row[spot] = rest.removeFirst() }
            for (spot, index) in row.enumerated() { if let index { column[tickets[index].id] = spot } }
            rows.append(row)
            waiting = rest
        }
        placed.formUnion(ready.map { tickets[$0].id })
        steps.append(TicketStep(rows: rows, isStuck: isStuck))
    }
    return steps
}

/// Bunyi poin spec menurut nomornya, dibaca dari baris seperti "S2 Bayar dengan QRIS".
public func specPointTitles(in documents: [String: String]) -> [String: String] {
    var titles: [String: String] = [:]
    // Dokumen diurutkan supaya hasilnya tetap; dokumen Spec menang kalau nomornya sama.
    for (_, text) in documents.sorted(by: { ($0.key == "spec" ? 0 : 1, $0.key) < ($1.key == "spec" ? 0 : 1, $1.key) }) {
        for line in text.split(separator: "\n") {
            guard let point = specPoint(in: line) else { continue }
            if titles[point.id] == nil { titles[point.id] = point.title }
        }
    }
    return titles
}
