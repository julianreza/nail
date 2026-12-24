import SwiftUI

/// Logo Nail: huruf N bersambungan cair, dengan satu tetes coral yang dioper ke ujungnya
/// seperti pekerjaan yang berpindah agent di rel alur.
///
/// Semua ukuran di kotak 100 × 100. Warnanya dari pemakainya: hurufnya permukaan app yang
/// timbul, jadi bentuknya terbaca dari bayangan, bukan dari warna.
nonisolated enum NailMark {
    static let stroke: CGFloat = 18
    /// Ujung dan sambungan huruf, urut sesuai goresannya, dengan satu titik di tengah miring.
    static let nodes = [
        CGPoint(x: 26, y: 77), CGPoint(x: 26, y: 23), CGPoint(x: 50, y: 50), CGPoint(x: 74, y: 77), CGPoint(x: 74, y: 52),
    ]
    static let drop = CGPoint(x: 74, y: 23)
    static let dropSize: CGFloat = 24

    /// Goresan yang disatukan, lalu sudut dalamnya diisi supaya sambungannya tampak meleleh.
    static let letter: Path = {
        let bar = StrokeStyle(lineWidth: stroke, lineCap: .round, lineJoin: .round)
        let bars = zip(nodes, nodes.dropFirst()).map { a, b in
            Path { $0.move(to: a); $0.addLine(to: b) }.strokedPath(bar)
        }
        let letter = bars.dropFirst().reduce(bars[0]) { $0.union($1) }
        let fillet = StrokeStyle(lineWidth: 20, lineCap: .round, lineJoin: .round)
        let grown = letter.union(letter.strokedPath(fillet))
        return grown.subtracting(grown.strokedPath(fillet))
    }()
}
