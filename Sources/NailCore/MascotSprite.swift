/// Bagian Tetes yang digambar dari ubin: wajah, tangan, dan cahayanya.
///
/// Kolom 0 di tengah badan; baris dihitung ke atas.
public enum MascotSprite {
    public struct Cell: Hashable, Sendable {
        public var column: Int, row: Int
        public init(_ column: Int, _ row: Int) { (self.column, self.row) = (column, row) }
    }

    public enum Tone: CaseIterable, Sendable {
        case body, light, dark, glint, ink, white, card, cardInk, shadow
    }

    /// Kepadatan ubin. Di ukuran kecil ubinnya lebih besar dan wajahnya lebih sederhana.
    public enum Grid: CaseIterable, Sendable {
        case small, large

        public static func fitting(_ size: Double) -> Grid { size < 100 ? .small : .large }

        /// Sisi satu ubin di kotak gambar Tetes yang 400 × 400.
        public var cell: Double { self == .small ? 18.75 : 14.3 }

        /// Wajah dengan baris 0 di tengah mata.
        public func face(_ mood: Mood, blinking: Bool = false) -> [Cell: Tone] {
            let (eye, eyeTop, mouth, mouthTop) = pattern(mood)
            var face: [Cell: Tone] = [:]
            func put(_ rows: [String], left: Int, top: Int, mirrored: Bool = false) {
                for (y, row) in rows.enumerated() {
                    for (x, mark) in (mirrored ? String(row.reversed()) : row).enumerated() where mark != "." {
                        face[Cell(left + x, top - y)] = mark == "o" ? .white : .ink
                    }
                }
            }
            // Mata yang sudah berupa garis tidak ikut berkedip.
            let shuts = blinking && eye.contains { $0.contains("o") }
            let rows = shuts ? ["kk"] : eye, top = shuts ? 0 : eyeTop
            let inner = self == .large && !eye[0].contains("o") ? 2 : self == .large ? 3 : 2
            put(rows, left: -inner - rows[0].count + 1, top: top)
            put(rows, left: inner, top: top)
            put(mouth, left: -(mouth[0].count / 2), top: mouthTop)
            return face
        }

        private func pattern(_ mood: Mood) -> (eye: [String], eyeTop: Int, mouth: [String], mouthTop: Int) {
            switch (self, mood) {
            case (.large, .idle), (.large, .working): (["ko", "kk", "kk"], 1, ["k...k", ".kkk."], -3)
            case (.large, .waiting): (["ko", "kk", "kk", "kk"], 2, ["kkk", "kkk"], -3)
            case (.large, .done): ([".kk.", "k..k"], 1, ["kkkkk", "kkkkk", ".kkk."], -2)
            case (.large, .failed): (["k..k", ".kk."], 1, [".kkk.", "k...k"], -2)
            case (.small, .idle), (.small, .working): (["ko", "kk"], 1, ["k...k", ".kkk."], -2)
            case (.small, .waiting): (["ko", "kk", "kk"], 2, ["k", "k"], -2)
            case (.small, .done): ([".k.", "k.k"], 1, ["kkk", "kkk"], -2)
            case (.small, .failed): (["kk"], 1, [".kkk.", "k...k"], -1)
            }
        }

        /// Butiran tangan yang bercermin di kiri dan kanan.
        public func hand(at center: Cell) -> Set<Cell> {
            let side = center.column < 0 ? -1 : 1
            // Dihitung dari ubin tengahnya ke arah badan.
            let reach = self == .small ? 0...1 : -1...2
            var cells: Set<Cell> = []
            for x in reach { for y in reach {
                if self == .large, x == -1 || x == 2, y == -1 || y == 2 { continue }
                cells.insert(Cell(center.column - side * x, center.row + y))
            } }
            return cells
        }

        /// Badan dengan tepi kiri terang serta tepi kanan dan bawah gelap.
        public func shaded(_ body: Set<Cell>) -> [Cell: Tone] {
            let depth = self == .small ? 1 : 2
            var tones: [Cell: Tone] = [:]
            for c in body {
                let isDark = !body.contains(Cell(c.column + depth, c.row)) || !body.contains(Cell(c.column + depth, c.row - depth))
                let isLight = !body.contains(Cell(c.column - 1, c.row)) || !body.contains(Cell(c.column - 1, c.row + 1))
                tones[c] = isDark ? .dark : isLight ? .light : .body
            }
            return tones
        }
    }
}
