import Testing
@testable import NailCore

private typealias Cell = MascotSprite.Cell

struct MascotSpriteTests {
    static let moods: [Mood] = [.idle, .working, .waiting, .done, .failed]

    /// Banyaknya gumpalan yang saling bersentuhan, termasuk lewat sudut.
    private func parts(_ cells: Set<Cell>) -> Int {
        var left = cells, count = 0
        while let first = left.popFirst() {
            count += 1
            var queue = [first]
            while let c = queue.popLast() {
                for x in -1...1 { for y in -1...1 {
                    if let next = left.remove(Cell(c.column + x, c.row + y)) { queue.append(next) }
                } }
            }
        }
        return count
    }

    @Test(arguments: moods, MascotSprite.Grid.allCases)
    func `dua mata dan mulut tidak pernah bersentuhan`(mood: Mood, grid: MascotSprite.Grid) {
        #expect(parts(Set(grid.face(mood).keys)) == 3)
        #expect(parts(Set(grid.face(mood, blinking: true).keys)) == 3)
    }

    @Test(arguments: moods, MascotSprite.Grid.allCases)
    func `wajah simetris`(mood: Mood, grid: MascotSprite.Grid) {
        let cells = Set(grid.face(mood).keys)
        #expect(cells == Set(cells.map { Cell(-$0.column, $0.row) }))
    }

    @Test(arguments: MascotSprite.Grid.allCases)
    func `berkedip menutup mata tanpa mengubah mulut`(grid: MascotSprite.Grid) {
        let open = grid.face(.idle), shut = grid.face(.idle, blinking: true)
        #expect(open.values.contains(.white))
        #expect(!shut.values.contains(.white))
        #expect(open.filter { $0.key.row < -1 } == shut.filter { $0.key.row < -1 })
    }

    @Test(arguments: MascotSprite.Grid.allCases)
    func `tangan kiri dan kanan bercermin`(grid: MascotSprite.Grid) {
        let left = grid.hand(at: Cell(-9, 5)), right = grid.hand(at: Cell(9, 5))
        #expect(right == Set(left.map { Cell(-$0.column, $0.row) }))
    }

    @Test(arguments: MascotSprite.Grid.allCases)
    func `cahaya datang dari kiri atas`(grid: MascotSprite.Grid) {
        let body = Set((0..<9).flatMap { x in (0..<9).map { Cell(x, $0) } })
        let tones = grid.shaded(body)
        #expect(Set(tones.keys) == body)
        #expect(tones[Cell(0, 8)] == .light)
        #expect(tones[Cell(8, 0)] == .dark)
        #expect(tones[Cell(4, 4)] == .body)
    }

    @Test func `ukuran kecil memakai ubin yang lebih besar`() {
        #expect(MascotSprite.Grid.fitting(72) == .small)
        #expect(MascotSprite.Grid.fitting(112) == .large)
        #expect(MascotSprite.Grid.small.cell > MascotSprite.Grid.large.cell)
    }
}
