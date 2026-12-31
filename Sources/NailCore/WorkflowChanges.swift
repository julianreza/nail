public typealias WorkflowChanges = LibraryChanges<Workflow>
public typealias TeamChanges = LibraryChanges<Role>

/// Yang diubah pemilik pada pustaka alur atau tim. Hanya ini yang disimpan, supaya bawaan yang tidak
/// disentuh tetap ikut diperbaiki di versi Nail berikutnya.
public struct LibraryChanges<Item: Identifiable & Codable & Equatable & Sendable>: Codable, Equatable, Sendable
where Item.ID == String {
    /// Buatan pemilik dan bawaan yang isinya diubah.
    public var changed: [Item]
    public var deleted: [String]
    public var order: [String]

    public init(library: [Item], base: [Item]) {
        changed = library.filter { !base.contains($0) }
        order = library.map(\.id)
        let kept = Set(order)
        deleted = base.map(\.id).filter { !kept.contains($0) }
    }

    /// Isi `base` yang belum dikenal `order` ditaruh di akhir.
    public func library(base: [Item]) -> [Item] {
        let byID = Dictionary((base + changed).map { ($0.id, $0) }, uniquingKeysWith: { _, mine in mine })
        let known = Set(order + deleted)
        return order.compactMap { byID[$0] } + base.filter { !known.contains($0.id) }
    }
}
