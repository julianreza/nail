import Foundation

/// Cairan di dashboard: tiap tetes ditarik pegas ke tempatnya, jadi ia mengejar, lewat
/// sedikit, lalu membal. Gambarnya disatukan app; di sini hanya geraknya.
public struct DropPool: Sendable {
    public struct Blob: Sendable {
        public internal(set) var x: Double, y: Double, radius: Double
        /// Tarikan ke arah kursor.
        public internal(set) var leanX = 0.0, leanY = 0.0
        var speedX = 0.0, speedY = 0.0, speedRadius = 0.0, speedLeanX = 0.0, speedLeanY = 0.0
        /// Membuat riak tiap tetes tidak serempak.
        let phase: Double
    }

    public private(set) var blobs: [UUID: Blob] = [:]
    private var made = 0

    public init() {}

    /// Memajukan cairan `seconds` detik. Tetes baru keluar dari tetes terbesar; yang tidak
    /// lagi punya tujuan mengalir ke sana lalu habis.
    public mutating func step(_ seconds: Double, toward targets: [UUID: Drop], pointer: Drop? = nil) {
        let largest = targets.max { $0.value.radius < $1.value.radius }
        for (id, target) in targets.sorted(by: { $0.value.radius > $1.value.radius }) where blobs[id] == nil {
            let source = largest.flatMap { blobs[$0.key] }
            blobs[id] = Blob(x: source?.x ?? target.x, y: source?.y ?? target.y, radius: target.radius * 0.3,
                             phase: Double(made) * 2.4)
            made += 1
        }
        // Sesudah jendela tersembunyi, jedanya bisa berjam-jam; cukup dilanjutkan.
        let time = min(max(seconds, 0), 0.1), count = max(1, Int((time * 120).rounded(.up))), dt = time / Double(count)
        for (id, var blob) in blobs {
            let sink = largest?.value ?? Drop(x: blob.x, y: blob.y, radius: 0)
            let goal = targets[id] ?? Drop(x: sink.x, y: sink.y, radius: 0)
            var pull = (x: 0.0, y: 0.0)
            if let pointer, targets[id] != nil {
                let dx = pointer.x - blob.x, dy = pointer.y - blob.y, far = hypot(dx, dy)
                if far > 1, far < goal.radius * 1.3 {
                    let reach = min(far, goal.radius * 0.66)
                    pull = (dx / far * reach, dy / far * reach)
                }
            }
            for _ in 0..<count {
                Self.spring(&blob.x, &blob.speedX, to: goal.x, response: 0.85, damping: 0.45, dt)
                Self.spring(&blob.y, &blob.speedY, to: goal.y, response: 0.70, damping: 0.40, dt)
                Self.spring(&blob.radius, &blob.speedRadius, to: goal.radius, response: 0.65, damping: 0.50, dt)
                Self.spring(&blob.leanX, &blob.speedLeanX, to: pull.x, response: 0.50, damping: 0.45, dt)
                Self.spring(&blob.leanY, &blob.speedLeanY, to: pull.y, response: 0.50, damping: 0.45, dt)
            }
            blobs[id] = targets[id] == nil && blob.radius < 2 ? nil : blob
        }
    }

    private static func spring(_ value: inout Double, _ speed: inout Double, to goal: Double,
                               response: Double, damping: Double, _ dt: Double) {
        let w = 2 * Double.pi / response
        speed += ((goal - value) * w * w - 2 * damping * w * speed) * dt
        value += speed * dt
    }

    /// Lingkaran-lingkaran yang membentuk satu tetes pada detik `time`: badannya, tiga
    /// tonjolan yang berputar pelan supaya tepinya beriak, ekornya saat bergerak, dan
    /// tarikan ke kursor.
    public func parts(of id: UUID, at time: Double) -> [Drop] {
        guard let blob = blobs[id], blob.radius > 0 else { return [] }
        let r = blob.radius
        var parts = [Drop(x: blob.x, y: blob.y, radius: r * 0.95)]
        for i in 0..<3 {
            let side = Double(i), turn = i == 1 ? -1.0 : 1.0
            let angle = blob.phase + side * 2.1 + turn * time * (0.55 + 0.13 * side)
            let out = r * (0.26 + 0.05 * sin(time * (0.9 + 0.2 * side) + blob.phase))
            parts.append(Drop(x: blob.x + cos(angle) * out, y: blob.y + sin(angle) * out, radius: r * 0.79))
        }
        let speed = hypot(blob.speedX, blob.speedY)
        if speed > 20 {
            let back = min(speed * 0.10, r * 0.9) / speed
            parts.append(Drop(x: blob.x - blob.speedX * back, y: blob.y - blob.speedY * back, radius: r * 0.62))
        }
        if hypot(blob.leanX, blob.leanY) > 1 {
            parts.append(Drop(x: blob.x + blob.leanX, y: blob.y + blob.leanY, radius: r * 0.50))
        }
        return parts
    }
}

/// Butiran yang lepas dari sebuah tetes, melayang sebentar, lalu tertelan lagi.
public enum Bead {
    /// Tempatnya pada `progress` 0 sampai 1; di kedua ujungnya ia di dalam tetes.
    public static func at(_ progress: Double, of drop: Drop, angle: Double) -> Drop {
        let size = min(15, max(9, drop.radius * 0.15))
        let far = drop.radius - size * 1.6 + size * 5 * sin(.pi * progress)
        let turned = angle + 0.4 * (progress - 0.5)
        return Drop(x: drop.x + cos(turned) * far, y: drop.y + sin(turned) * far, radius: size)
    }
}

/// Arah butiran tiap tetes yang tidak mengenai tetes lain, tulisan, atau tepi; `nil` kalau tidak ada.
public func beadAngles(_ drops: [Drop], width: Double, height: Double, roomy: Double) -> [Double?] {
    let labels = drops.enumerated().map { DropLabel($1, index: $0, roomy: roomy) }.filter { !$0.isInside }
    return drops.enumerated().map { i, drop in
        (0..<24).lazy.map { -0.9 + Double(i) * 1.7 + Double($0) * .pi / 12 }.first { angle in
            stride(from: 0.2, through: 0.8, by: 0.05).allSatisfy { p in
                let bead = Bead.at(p, of: drop, angle: angle)
                // Jarak lebih dari sekadar bersentuhan: yang berdekatan ikut menyatu.
                let room = Drop(x: bead.x, y: bead.y, radius: bead.radius + 8)
                return room.x > room.radius && room.x < width - room.radius && room.y > room.radius && room.y < height - room.radius
                    && !labels.contains { $0.overlaps(room) }
                    && !drops.enumerated().contains { j, other in
                        j != i && hypot(other.x - room.x, other.y - room.y) < other.radius + room.radius
                    }
            }
        }
    }
}
