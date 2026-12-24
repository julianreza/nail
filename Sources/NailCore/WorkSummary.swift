import Foundation

/// Lama agent mengerjakan satu pekerjaan.
public struct JobTime: Equatable, Sendable {
    public let jobID: UUID
    public let worked: TimeInterval

    public init(jobID: UUID, worked: TimeInterval) {
        self.jobID = jobID
        self.worked = worked
    }
}

/// Isi dashboard untuk satu rentang. Agent yang jalan bersamaan dihitung masing-masing.
public struct WorkSummary: Equatable, Sendable {
    /// Waktu agent benar-benar bekerja, tanpa waktu menunggu pemilik.
    public let worked: TimeInterval
    public let waited: TimeInterval
    /// Yang terlama lebih dulu.
    public let jobs: [JobTime]
    /// Tahap yang selesai; tahap yang diulang tetap satu.
    public let finished: Int
    /// Jalan yang gagal, termasuk Test dan Review yang tidak lulus.
    public let failed: Int
}

public struct WorkDay: Equatable, Sendable {
    public let day: Date
    public let worked: TimeInterval
    public let waited: TimeInterval
}

public func workSummary(_ records: [RunRecord], openWaits: [UUID: Date] = [:],
                        in range: DateInterval, now: Date) -> WorkSummary {
    struct Step: Hashable { let job: UUID, ticket: String?, stage: String }
    var worked: TimeInterval = 0, waited: TimeInterval = 0
    var perJob: [UUID: TimeInterval] = [:]
    var finished: Set<Step> = [], failed = 0
    for record in records {
        // Tanpa `<=` pada `Date`; lihat catatan di `dueStarts`.
        if let end = record.end, !(end < range.start), end < range.end {
            switch record.outcome {
            case .succeeded: finished.insert(Step(job: record.jobID, ticket: record.ticketID, stage: record.stageID))
            case .failed, .checkFailed: failed += 1
            case .cancelled, nil: break
            }
        }
        guard let ran = span(record.start, record.end ?? now).intersection(with: range), ran.duration > 0 else { continue }
        var waits = record.waits
        if let since = openWaits[record.id] { waits.append(span(since, now)) }
        let paused = min(ran.duration, waits.compactMap { $0.intersection(with: ran)?.duration }.reduce(0, +))
        waited += paused
        worked += ran.duration - paused
        perJob[record.jobID, default: 0] += ran.duration - paused
    }
    let jobs = perJob.filter { $0.value > 0 }.map { JobTime(jobID: $0.key, worked: $0.value) }
        .sorted { $0.worked != $1.worked ? $0.worked > $1.worked : $0.jobID.uuidString < $1.jobID.uuidString }
    return WorkSummary(worked: worked, waited: waited, jobs: jobs, finished: finished.count, failed: failed)
}

/// Rentang `days` hari kalender yang berakhir di hari ini.
public func recentDays(_ days: Int, now: Date, calendar: Calendar = .current) -> DateInterval {
    let today = calendar.startOfDay(for: now)
    let start = calendar.date(byAdding: .day, value: 1 - days, to: today) ?? today
    return span(start, calendar.date(byAdding: .day, value: 1, to: today) ?? now)
}

/// Waktu kerja per hari, urut tanggal dengan hari ini terakhir.
public func workDays(_ records: [RunRecord], openWaits: [UUID: Date] = [:], days: Int, now: Date,
                     calendar: Calendar = .current) -> [WorkDay] {
    (0..<days).reversed().compactMap { ago in
        guard let moment = calendar.date(byAdding: .day, value: -ago, to: now) else { return nil }
        let day = recentDays(1, now: moment, calendar: calendar)
        let summary = workSummary(records, openWaits: openWaits, in: day, now: now)
        return WorkDay(day: day.start, worked: summary.worked, waited: summary.waited)
    }
}

public struct Drop: Equatable, Sendable {
    public var x: Double, y: Double, radius: Double

    public init(x: Double, y: Double, radius: Double) {
        self.x = x
        self.y = y
        self.radius = radius
    }
}

/// Menata tetes yang luasnya sebanding dengan `sizes`: berurutan, bersentuhan, naik turun
/// bergantian, lalu dibesarkan sampai mengisi bidang. Jari-jarinya paling besar `largest`.
public func dropLayout(_ sizes: [Double], width: Double, height: Double, largest: Double) -> [Drop] {
    var drops: [Drop] = []
    for (i, size) in sizes.enumerated() {
        let radius = max(0, size).squareRoot()
        let y = (i.isMultiple(of: 2) ? -0.3 : 0.3) * radius
        let x = drops.map { $0.x + max(0, pow($0.radius + radius, 2) - pow($0.y - y, 2)).squareRoot() }.max() ?? 0
        drops.append(Drop(x: x, y: y, radius: radius))
    }
    guard let widest = drops.map(\.radius).max(), widest > 0, width > 0, height > 0,
          let left = drops.map({ $0.x - $0.radius }).min(), let right = drops.map({ $0.x + $0.radius }).max(),
          let top = drops.map({ $0.y - $0.radius }).min(), let bottom = drops.map({ $0.y + $0.radius }).max()
    else { return [] }
    let scale = min(largest / widest, width / (right - left), height / (bottom - top))
    return drops.map {
        Drop(x: width / 2 + ($0.x - (left + right) / 2) * scale, y: height / 2 + ($0.y - (top + bottom) / 2) * scale,
             radius: $0.radius * scale)
    }
}

/// Tulisan sebuah tetes: di dalamnya, atau di atas maupun bawahnya kalau tetesnya kecil.
public struct DropLabel: Equatable, Sendable {
    public static let width = 128.0, height = 38.0
    /// Cukup untuk riak tepi tetesnya.
    public static let gap = 13.0
    public let x: Double, y: Double
    public let isInside: Bool

    /// Tetes berselang-seling naik turun, jadi tulisan luarnya juga.
    public init(_ drop: Drop, index: Int, roomy: Double) {
        isInside = drop.radius > roomy
        x = drop.x
        y = isInside ? drop.y : drop.y + (index.isMultiple(of: 2) ? -1 : 1) * (drop.radius + Self.height / 2 + Self.gap)
    }

    func overlaps(_ other: DropLabel) -> Bool {
        abs(x - other.x) < Self.width && abs(y - other.y) < Self.height
    }

    func overlaps(_ drop: Drop) -> Bool {
        let dx = max(0, abs(drop.x - x) - Self.width / 2), dy = max(0, abs(drop.y - y) - Self.height / 2)
        return hypot(dx, dy) < drop.radius
    }
}

/// `dropLayout` dengan tetes kecil digeser ke kanan sampai tulisan luarnya tidak menimpa apa pun.
/// `height` belum termasuk tempat tulisan luar.
public func labeledDrops(_ sizes: [Double], width: Double, height: Double, largest: Double, roomy: Double) -> [Drop] {
    var drops: [Drop] = []
    // Yang digeser bisa melewati tepi; semuanya dikecilkan sampai muat.
    for shrink in stride(from: 1.0, to: 0.3, by: -0.1) {
        drops = dropLayout(sizes, width: width, height: height, largest: largest * shrink)
        for i in drops.indices.dropFirst() {
            func collides() -> Bool {
                let label = DropLabel(drops[i], index: i, roomy: roomy)
                return drops[..<i].enumerated().contains { j, other in
                    let taken = DropLabel(other, index: j, roomy: roomy)
                    return !label.isInside && (label.overlaps(other) || (!taken.isInside && label.overlaps(taken)))
                        || !taken.isInside && taken.overlaps(drops[i])
                }
            }
            while collides(), drops[i].x < width * 3 {
                for k in i..<drops.count { drops[k].x += 4 }
            }
        }
        let edges = drops.enumerated().map { i, drop in
            DropLabel(drop, index: i, roomy: roomy).isInside ? drop.radius : max(drop.radius, DropLabel.width / 2)
        }
        let left = zip(drops, edges).map { $0.x - $1 }.min() ?? 0, right = zip(drops, edges).map { $0.x + $1 }.max() ?? 0
        for i in drops.indices { drops[i].x += width / 2 - (left + right) / 2 }
        if right - left < width { break }
    }
    return drops
}
