import Foundation
import Testing
@testable import NailCore

private let big = UUID(), small = UUID()
private let targets = [big: Drop(x: 200, y: 170, radius: 110), small: Drop(x: 360, y: 200, radius: 40)]
private func run(_ pool: inout DropPool, _ seconds: Double, _ targets: [UUID: Drop], pointer: Drop? = nil) {
    for _ in 0..<Int(seconds * 60) { pool.step(1.0 / 60, toward: targets, pointer: pointer) }
}

@Test func poolPoursFromOneSpotAndSettlesOnItsTargets() {
    var pool = DropPool()
    pool.step(1.0 / 60, toward: targets)
    #expect(hypot(pool.blobs[big]!.x - pool.blobs[small]!.x, pool.blobs[big]!.y - pool.blobs[small]!.y) < 20)
    run(&pool, 3, targets)
    for (id, target) in targets {
        let blob = pool.blobs[id]!
        #expect(abs(blob.x - target.x) < 0.5 && abs(blob.y - target.y) < 0.5 && abs(blob.radius - target.radius) < 0.5)
    }
}

@Test func removedDropsDrainIntoTheLargestAndDisappear() {
    var pool = DropPool()
    run(&pool, 3, targets)
    run(&pool, 3, [big: targets[big]!])
    #expect(Array(pool.blobs.keys) == [big])
    run(&pool, 1, [:])
    #expect(pool.blobs.isEmpty)
}

@Test func liquidStaysNearItsDropAfterALongPause() {
    var pool = DropPool()
    run(&pool, 3, targets)
    pool.step(3600, toward: targets)
    for t in stride(from: 0.0, to: 30, by: 0.1) {
        // Riaknya kecil: luas tetes tetap mewakili waktunya, dan tulisan di luarnya tidak tersentuh.
        for (id, target) in targets {
            for part in pool.parts(of: id, at: t) {
                #expect(hypot(part.x - target.x, part.y - target.y) + part.radius < target.radius * 1.12)
            }
        }
    }
}

@Test func liquidLeansTowardThePointerOnlyWhenItIsNear() {
    var pool = DropPool()
    run(&pool, 3, targets)
    run(&pool, 2, targets, pointer: Drop(x: 290, y: 170, radius: 0))
    #expect(pool.blobs[big]!.leanX > 20)
    #expect(abs(pool.blobs[small]!.leanX) < 0.5)
    run(&pool, 2, targets)
    #expect(abs(pool.blobs[big]!.leanX) < 0.5)
}

@Test func beadsAvoidDropsLabelsAndEdges() {
    let drops = labeledDrops([391, 91, 63, 34], width: 700, height: 248, largest: 118, roomy: 58)
        .map { Drop(x: $0.x + 36, y: $0.y + 50, radius: $0.radius) }
    let angles = beadAngles(drops, width: 772, height: 348, roomy: 58)
    #expect(angles.count == 4 && angles.contains { $0 != nil })
    for (i, angle) in angles.enumerated() {
        guard let angle else { continue }
        for p in stride(from: 0.3, through: 0.7, by: 0.05) {
            let bead = Bead.at(p, of: drops[i], angle: angle)
            #expect(bead.x > bead.radius && bead.x < 772 - bead.radius && bead.y > bead.radius && bead.y < 348 - bead.radius)
            for (j, other) in drops.enumerated() where j != i {
                #expect(hypot(bead.x - other.x, bead.y - other.y) > bead.radius + other.radius)
            }
            for (j, drop) in drops.enumerated() {
                let label = DropLabel(drop, index: j, roomy: 58)
                #expect(label.isInside || !label.overlaps(bead))
            }
        }
    }
}
