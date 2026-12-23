import Foundation

/// Status satu langkah di `ProgressTracker`.
///
/// Mesin pekerjaan (Task 4) belum ada saat komponen ini dibuat, jadi komponen memakai
/// enumnya sendiri; Task 4 memetakan `StageStatus` ke sini.
enum TrackerState {
    case notStarted, running, done, waiting, failed, skipped

    var isDone: Bool { self == .done || self == .skipped }
}

/// Keadaan satu pekerjaan agent yang tampil di daftar dan kartu.
enum RunState {
    case running(since: Date)
    case success(Duration)
    case failed(String)
}

/// Satu keputusan yang menunggu pemilik: persetujuan, izin, atau pertanyaan.
struct Decision: Identifiable {
    let id: String
    let title: String
    let detail: String?
    let primary: String
    let secondary: String?
}

/// Satu langkah di `ProgressTracker`.
struct TrackerStep: Identifiable {
    let id: String
    let label: String
    let state: TrackerState

    init(_ id: String, _ label: String, _ state: TrackerState) {
        self.id = id
        self.label = label
        self.state = state
    }
}

/// Satu berkas atau folder di `DocTree`.
struct DocNode: Identifiable {
    let id: String
    let name: String
    var children: [DocNode]?

    init(_ id: String, _ name: String, children: [DocNode]? = nil) {
        self.id = id
        self.name = name
        self.children = children
    }
}

/// Satu pilihan di `KitSelect`, `KitDropdownMenu`, dan `KitSegmented`.
struct KitOption: Identifiable, Equatable {
    let id: String
    let name: String
    var detail: String?
    var symbol: String?

    init(_ id: String, _ name: String, detail: String? = nil, symbol: String? = nil) {
        self.id = id
        self.name = name
        self.detail = detail
        self.symbol = symbol
    }
}
