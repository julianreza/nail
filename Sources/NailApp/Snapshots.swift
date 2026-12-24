import AppKit
import NailCore
import SwiftUI

/// Satu layar yang difoto. Tinggi 0 berarti ukur sendiri dari isinya, supaya foto
/// tidak memotong komponen yang ditambahkan kemudian.
@MainActor
struct SnapshotCase {
    let name: String
    let size: CGSize
    let view: AnyView
    /// Lama menunggu sebelum difoto. Pekerjaan contoh berjalan sendiri, jadi fotonya
    /// menunggu lebih lama supaya gerakan rel dan agentnya selesai dulu.
    let settle: Double

    init(_ name: String, _ width: CGFloat, _ height: CGFloat = 0, settle: Double = 0.8, view: AnyView) {
        self.name = name
        size = CGSize(width: width, height: height)
        self.settle = settle
        self.view = view
    }
}

/// Menulis setiap layar menjadi PNG, terang dan gelap, untuk diperiksa tanpa Mac.
@MainActor
enum Snapshots {
    static let cases: [SnapshotCase] = kitCases + jobCases

    /// Halaman galeri komponen.
    private static let kitCases: [SnapshotCase] = KitPage.allCases.map { page in
        SnapshotCase("kit-\(page.rawValue)", 1440, view: AnyView(
            KitPageView(page: page, showsHeader: true)
                .padding(.horizontal, 48)
                .padding(.vertical, 44)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .background(Theme.base)
                .foregroundStyle(Theme.text)
        ))
    }

    /// Layar pekerjaan: lebar penuh, jendela sempit, dan yang padat.
    /// Dua yang pertama berisi pekerjaan contoh yang berjalan sendiri, jadi fotonya
    /// menunggu sampai gerakannya berhenti; yang padat diam, jadi cukup sebentar.
    private static let jobCases: [SnapshotCase] = [
        SnapshotCase("job", 1440, 900, settle: 4, view: AnyView(screen(AppModel.demo(speed: 0)))),
        SnapshotCase("job-sempit", 1000, 640, settle: 4, view: AnyView(screen(AppModel.demo(speed: 0)))),
        SnapshotCase("job-padat", 1440, 900, view: AnyView(screen(crowded))),
    ]

    private static func screen(_ model: AppModel) -> some View {
        RootView(model: model)
            .background(Theme.base)
            .foregroundStyle(Theme.text)
    }

    static func write(to directory: URL, only: String? = nil) throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for item in cases where only == nil || item.name.hasPrefix(only!) {
            for (suffix, name) in [("terang", NSAppearance.Name.aqua), ("gelap", .darkAqua)] {
                let url = directory.appendingPathComponent("\(item.name)-\(suffix).png")
                try render(item, appearance: name).write(to: url)
                print(url.lastPathComponent)
            }
        }
    }

    // `ImageRenderer` tidak menggambar kontrol AppKit dan tidak menggambar isi ScrollView,
    // jadi view dimuat di jendela di luar layar.
    private static func render(_ item: SnapshotCase, appearance: NSAppearance.Name) throws -> Data {
        Capture.isOffscreen = true
        defer { Capture.isOffscreen = false }

        let look = NSAppearance(named: appearance)!
        var size = item.size
        let host = NSHostingView(rootView: item.view.frame(width: size.width))
        host.appearance = look
        host.layoutSubtreeIfNeeded()
        if size.height == 0 {
            size.height = max(600, host.fittingSize.height.rounded(.up))
        }
        let frame = CGRect(origin: .zero, size: size)
        host.frame = frame
        let window = NSWindow(contentRect: frame.offsetBy(dx: -20000, dy: 0), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = look
        window.contentView = host
        window.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(item.settle))
        defer { window.close() }
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { throw CocoaError(.fileWriteUnknown) }
        look.performAsCurrentDrawingAppearance { host.cacheDisplay(in: host.bounds, to: bitmap) }
        guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        return png
    }
}

// MARK: - Pekerjaan padat

private extension Snapshots {
    /// Pekerjaan dengan 12 tahap, 20 ticket, dan judul 90 huruf (Review Focus 5).
    /// Built tanpa runner yang berjalan, jadi fotonya selalu sama.
    static var crowded: AppModel {
        let workflow = crowdedWorkflow
        var job = Job(project: "toko", title: crowdedTitle,
                      request: "Pembayaran QRIS, rekap harian, dan laporan bulanan untuk toko kecil.",
                      workflow: workflow)
        _ = job.apply(.start)
        _ = job.apply(.conversationAccepted(stageID: "brainstorm", draft: brainstormNote))
        _ = job.apply(.conversationAccepted(stageID: "grill", draft: grillNote))
        _ = job.apply(.documentReady(stageID: "spec", text: specNote))
        _ = job.apply(.approved(stageID: "spec"))
        _ = job.apply(.documentReady(stageID: "desain-ui", text: uiNote))
        _ = job.apply(.approved(stageID: "desain-ui"))
        _ = job.apply(.ticketsProposed(crowdedTickets, specPoints: []))
        _ = job.apply(.approved(stageID: "ticket"))

        let perTicket = workflow.stages.filter { $0.kind.isPerTicket }
        for (index, ticket) in crowdedTickets.enumerated() {
            let id = ticket.id
            switch index {
            case 0...3:
                break                                              // antre di Develop
            case 4...7:
                _ = job.apply(.ticketStarted(ticketID: id, stageID: perTicket[0].id))
            case 8...10:
                advance(&job, id, perTicket, through: 1)            // berjalan di Test
            case 11...12:
                advance(&job, id, perTicket, through: perTicket.count - 1)
            case 13:
                _ = job.apply(.ticketStarted(ticketID: id, stageID: perTicket[0].id))
                _ = job.apply(.ticketFailed(ticketID: id, .quotaExceeded))
            case 14:
                _ = job.apply(.ticketStarted(ticketID: id, stageID: perTicket[0].id))
                _ = job.apply(.ticketFailed(ticketID: id, .interrupted))
            default:
                merge(&job, id, perTicket, findings: index < 16
                      ? ["Label harga terpotong di layar sempit", "Struk tanpa nomor urut"]
                      : [])
            }
        }

        let runner = JobRunner(job: job, adapters: [:], slots: AgentSlots(), operations: FakeOperations())
        return AppModel(runners: [runner])
    }

    /// Menjalankan ticket melewati tahap per ticket sampai tahap `stop`, tanpa agent.
    static func advance(_ job: inout Job, _ id: String, _ stages: [Stage], through stop: Int) {
        for (index, stage) in stages.enumerated() where index <= stop {
            _ = job.apply(.ticketStarted(ticketID: id, stageID: stage.id))
            if index == 0 {
                _ = job.apply(.workFinished(ticketID: id, stageID: stage.id))
            } else {
                _ = job.apply(.checkFinished(ticketID: id, stageID: stage.id, passed: true, findings: []))
            }
        }
    }

    /// Menjalankan ticket sampai digabung, dengan temuan yang disimpan di tahap Cek terakhir.
    static func merge(_ job: inout Job, _ id: String, _ stages: [Stage], findings: [String]) {
        advance(&job, id, stages, through: stages.count - 2)
        let last = stages[stages.count - 1]
        _ = job.apply(.ticketStarted(ticketID: id, stageID: last.id))
        _ = job.apply(.checkFinished(ticketID: id, stageID: last.id, passed: true, findings: findings))
        _ = job.apply(.ticketMerged(ticketID: id))
    }

    /// Judul 90 huruf.
    static var crowdedTitle: String {
        "Rapikan alur pembayaran QRIS agar rekap harian benar dan laporan bulanan ini dapat ditutup"
    }

    static var crowdedWorkflow: Workflow {
        Workflow(id: "toko-padat", name: "Fitur baru dan cek tambahan",
                 purpose: "Menguji rel 12 tahap dengan banyak ticket", stages: [
                    Stage(id: "brainstorm", name: "Brainstorm", kind: .conversation, skill: "brainstorm"),
                    Stage(id: "grill", name: "Grill me", kind: .conversation, skill: "grill", inputs: ["brainstorm"]),
                    Stage(id: "spec", name: "Spec", kind: .document, skill: "spec",
                          inputs: ["brainstorm", "grill"], needsApproval: true),
                    Stage(id: "desain-ui", name: "Desain UI", kind: .document, skill: "desain-ui",
                          inputs: ["spec"], needsApproval: true, isOptional: true),
                    Stage(id: "ticket", name: "Ticket", kind: .ticketSplit, skill: "ticket",
                          inputs: ["spec", "desain-ui"], needsApproval: true),
                    Stage(id: "develop", name: "Develop", kind: .work, skill: "develop",
                          inputs: ["spec"], canRunCommands: true),
                    Stage(id: "test", name: "Test", kind: .check, skill: "test",
                          inputs: ["spec"], canRunCommands: true),
                    Stage(id: "keamanan", name: "Cek keamanan", kind: .check, skill: "keamanan",
                          inputs: ["spec"], canRunCommands: true),
                    Stage(id: "performa", name: "Cek performa", kind: .check, skill: "performa"),
                    Stage(id: "review", name: "Review", kind: .check, skill: "review", inputs: ["spec"]),
                    Stage(id: "coba", name: "Coba", kind: .tryOut, skill: "", needsApproval: true),
                    Stage(id: "catat", name: "Catat", kind: .document, skill: "catat",
                          inputs: ["spec"], needsApproval: true, isOptional: true),
                 ])
    }

    static var crowdedTickets: [Ticket] {
        let titles = [
            "Pembayaran QRIS", "Rekap harian", "Laporan bulanan", "Impor produk",
            "Ekspor laporan", "Pencarian produk", "Hak akses kasir", "Struk digital",
            "Diskon per cabang", "Pajak pembelian", "Cetak ulang struk", "Notifikasi stok",
            "Riwayat transaksi", "Setor tunai", "Tutup kasir",
            "Kolom status pembayaran memakai teks dan ikon, bukan warna saja",
            "Sinkronisasi produk antar cabang lewat koneksi yang putus nyambung",
            "Pengaturan harga grosir per pelanggan", "Pengingat stok menipis",
            "Laporan laba rugi sederhana",
        ]
        return titles.enumerated().map { index, title in
            Ticket(id: String(format: "T%02d", index + 1), title: title)
        }
    }

    static var brainstormNote: String {
        """
        # Brainstorm

        ## Masalah
        Pemilik toko mencatat pembayaran manual, jadi rekap harian sering salah.

        ## Arah
        - QRIS dibuat per transaksi.
        - Rekap harian dibuat otomatis dari transaksi.
        """
    }

    static var grillNote: String {
        """
        # Grill me

        ## Keputusan
        - Hanya admin yang boleh menghapus laporan yang sudah dibayar.
        - Laporan yang ditutup diubah dengan membuat salinan baru.
        """
    }

    static var specNote: String {
        """
        # Spec

        ## Tujuan
        Pembeli bisa membayar dengan QRIS dan pemilik melihat rekap harian.

        ## Poin
        S1 Login kasir
        S2 Bayar dengan QRIS
        S3 Laporan penjualan
        """
    }

    static var uiNote: String {
        """
        # Desain UI

        - Layar bayar: nominal besar, satu tombol bayar.
        - Rekap: tabel per hari, angka rata kanan.
        """
    }
}
