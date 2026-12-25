/// Yang diubah pemilik pada pustaka alur. Hanya ini yang disimpan, supaya alur bawaan yang tidak
/// disentuh tetap ikut diperbaiki di versi Nail berikutnya.
public struct WorkflowChanges: Codable, Equatable, Sendable {
    /// Alur buatan dan alur bawaan yang isinya diubah.
    public var changed: [Workflow]
    public var deleted: [String]
    public var order: [String]

    public init(library: [Workflow], base: [Workflow]) {
        changed = library.filter { !base.contains($0) }
        order = library.map(\.id)
        let kept = Set(order)
        deleted = base.map(\.id).filter { !kept.contains($0) }
    }

    /// Alur di `base` yang belum dikenal `order` ditaruh di akhir.
    public func library(base: [Workflow]) -> [Workflow] {
        let byID = Dictionary((base + changed).map { ($0.id, $0) }, uniquingKeysWith: { _, mine in mine })
        let known = Set(order + deleted)
        return order.compactMap { byID[$0] } + base.filter { !known.contains($0.id) }
    }
}
