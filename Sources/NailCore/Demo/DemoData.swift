import Foundation

/// Isi contoh untuk mode demo. Semua teks karangan, tanpa data pribadi.
public enum DemoData {
    /// `speed` 0 berarti tanpa jeda. Dipakai juga oleh tes.
    public static func script(speed: Double) -> @Sendable (AgentRequest) -> [FakeStep] {
        let seen = Seen()
        let pause = Duration.milliseconds(Int(400 * speed))
        return { request in
            switch request.stage.kind {
            case .conversation:
                let draft = document(for: request.stage.id)
                let reply = request.message.map { "Baik, saya masukkan ke draf: \($0.prefix(60))" }
                    ?? "Saya mulai dari pertanyaan paling dasar."
                return [.init(delay: pause, event: .activity("Menulis draf \(request.stage.name)")),
                        .init(event: .finished(.conversation(reply: reply, draft: draft)))]

            case .document:
                return [.init(delay: pause, event: .activity("Menulis \(request.stage.name)")),
                        .init(event: .finished(.document(document(for: request.stage.id))))]

            case .ticketSplit:
                return [.init(delay: pause, event: .activity("Memecah spec menjadi ticket")),
                        .init(event: .finished(.tickets(tickets, specPoints: ["S1", "S2", "S3", "S4"])))]

            case .work where request.ticket?.id == "T03":
                return [.init(delay: pause, event: .activity("Membuat grafik laporan")),
                        .init(event: .permission(id: UUID(), command: "npm install chart-lib")),
                        .init(event: .activity("Memasang chart-lib")),
                        .init(event: .finished(.work(changedFiles: ["Sources/Laporan.swift"])))]

            case .work:
                return [.init(delay: pause, event: .activity("Membaca 2 file terkait")),
                        .init(event: .activity("Menjalankan tes cepat")),
                        .init(event: .finished(.work(changedFiles: ["Sources/Bayar.swift"])))]

            case .check:
                if request.ticket?.id == "T02", request.stage.id == "review", seen.first("T02-review") {
                    return [.init(delay: pause, event: .activity("Memeriksa perubahan")),
                            .init(event: .finished(.verdict(
                                passed: false, report: "Perlu perbaikan.",
                                findings: ["Label harga terpotong di layar kecil"])))]
                }
                return [.init(delay: pause, event: .activity("Menjalankan tes")),
                        .init(event: .finished(.verdict(passed: true, report: "12 tes lulus.", findings: [])))]

            case .tryOut:
                return []
            }
        }
    }

    /// Agent palsu untuk Claude, Codex, dan Hermes. Pekerjaan baru memakai ketiganya,
    /// supaya ganti agent bisa dicoba tanpa kuota.
    public static func adapters(speed: Double) -> [AgentID: any AgentAdapter] {
        let script = script(speed: speed)
        return Dictionary(uniqueKeysWithValues: AgentID.allCases.map { agent in
            (agent, FakeAdapter(id: agent, script: script) as any AgentAdapter)
        })
    }

    /// Empat pekerjaan contoh untuk layar demo.
    @MainActor
    public static func runners(speed: Double) -> [JobRunner] {
        let adapter = adapters(speed: speed)
        let slots = AgentSlots()
        let operations = FakeOperations()

        let qris = JobRunner(job: qrisJob(), adapters: adapter, slots: slots, operations: operations)
        qris.send(.approved(stageID: "ticket"))

        let laporan = JobRunner(job: grillJob(), adapters: adapter, slots: slots, operations: operations)
        laporan.seedChats([
            "grill": [
                ChatMessage(fromOwner: false, text: "Siapa yang boleh menghapus laporan yang sudah dibayar?"),
                ChatMessage(fromOwner: true, text: "Hanya admin."),
                ChatMessage(fromOwner: false, text: "Kalau laporan bulan lalu diubah setelah ditutup, apa yang terjadi?"),
                ChatMessage(fromOwner: true, text: "Buat salinan baru, laporan lama tidak berubah."),
                ChatMessage(fromOwner: false, text: "Saya tulis dua keputusan itu ke draf."),
            ],
        ], drafts: ["grill": Self.document(for: "grill")])

        let login = JobRunner(job: loginBugJob(), adapters: adapter, slots: slots, operations: operations)
        let kasir = JobRunner(job: kasirJob(), adapters: adapter, slots: slots, operations: operations)
        return [qris, laporan, login, kasir]
    }

    // MARK: - Pekerjaan contoh

    private static func qrisJob() -> Job {
        var job = Job(project: "nail", title: "Pembayaran QRIS",
                      request: "Tambahkan pembayaran QRIS di halaman bayar.",
                      workflow: Workflow.builtIns[0])
        _ = job.apply(.start)
        _ = job.apply(.conversationAccepted(stageID: "brainstorm", draft: document(for: "brainstorm")))
        _ = job.apply(.conversationAccepted(stageID: "grill", draft: document(for: "grill")))
        _ = job.apply(.documentReady(stageID: "spec", text: document(for: "spec")))
        _ = job.apply(.approved(stageID: "spec"))
        _ = job.apply(.documentReady(stageID: "desain-ui", text: document(for: "desain-ui")))
        _ = job.apply(.approved(stageID: "desain-ui"))
        _ = job.apply(.ticketsProposed(tickets, specPoints: ["S1", "S2", "S3", "S4"]))
        return job
    }

    private static func grillJob() -> Job {
        var job = Job(project: "toko", title: "Laporan bulanan",
                      request: "Tambah laporan penjualan bulanan.",
                      workflow: Workflow.builtIns[0])
        _ = job.apply(.start)
        _ = job.apply(.conversationAccepted(stageID: "brainstorm", draft: document(for: "brainstorm")))
        return job
    }

    private static func loginBugJob() -> Job {
        var job = Job(project: "nail", title: "Tombol login mati",
                      request: "Tombol login tidak bereaksi saat diklik.",
                      workflow: Workflow.builtIns[1])
        _ = job.apply(.start)
        _ = job.apply(.documentReady(stageID: "cari-penyebab", text: document(for: "cari-penyebab")))
        _ = job.apply(.approved(stageID: "cari-penyebab"))
        _ = job.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
        _ = job.apply(.workFinished(ticketID: "T01", stageID: "develop"))
        _ = job.apply(.ticketStarted(ticketID: "T01", stageID: "test"))
        _ = job.apply(.checkFinished(ticketID: "T01", stageID: "test", passed: true, findings: []))
        _ = job.apply(.ticketStarted(ticketID: "T01", stageID: "review"))
        _ = job.apply(.checkFinished(ticketID: "T01", stageID: "review", passed: true, findings: []))
        _ = job.apply(.ticketMerged(ticketID: "T01"))
        _ = job.apply(.combinedTestsFinished(.init(passed: false, summary: "2 tes gagal: login tanpa email")))
        return job
    }

    private static func kasirJob() -> Job {
        var job = Job(project: "toko", title: "Aplikasi kasir",
                      request: "Saya punya ide aplikasi kasir untuk toko kecil.",
                      workflow: Workflow.builtIns[3])
        _ = job.apply(.start)
        _ = job.apply(.conversationAccepted(stageID: "brainstorm", draft: document(for: "brainstorm")))
        _ = job.apply(.conversationAccepted(stageID: "grill", draft: document(for: "grill")))
        _ = job.apply(.documentReady(stageID: "spec", text: document(for: "spec")))
        _ = job.apply(.approved(stageID: "spec"))
        return job
    }

    private static let tickets = [
        Ticket(id: "T01", title: "Login", covers: ["S1"]),
        Ticket(id: "T02", title: "Bayar", covers: ["S2"]),
        Ticket(id: "T03", title: "Laporan", covers: ["S3"]),
        Ticket(id: "T04", title: "Rekap harian", covers: ["S4"], dependsOn: ["T02"]),
    ]

    // MARK: - Dokumen contoh

    private static func document(for stageID: String) -> String {
        switch stageID {
        case "brainstorm":
            """
            # Brainstorm

            ## Masalah
            Pemilik toko mencatat pembayaran manual, jadi rekap harian sering salah.

            ## Arah
            - QRIS dibuat per transaksi.
            - Rekap harian dibuat otomatis dari transaksi.
            """
        case "grill":
            """
            # Grill me

            ## Keputusan
            - Hanya admin yang boleh menghapus laporan yang sudah dibayar.
            - Laporan yang sudah ditutup diubah dengan membuat salinan baru.

            ## Risiko
            - Notifikasi pembayaran bisa terlambat kalau jaringan putus.
            """
        case "spec":
            """
            # Spec

            ## Tujuan
            Pembeli bisa membayar dengan QRIS dan pemilik melihat rekap harian.

            ## Poin
            S1 Login
            S2 Bayar dengan QRIS
            S3 Laporan penjualan
            S4 Rekap harian
            """
        case "desain-ui":
            """
            # Desain UI

            - Layar bayar: nominal besar, satu tombol bayar.
            - Rekap: tabel per hari, angka rata kanan.
            - Status pembayaran selalu memakai teks, bukan warna saja.
            """
        case "catat":
            """
            # Catatan

            - Tes pembayaran memakai akun sandbox.
            - Nominal uang disimpan sebagai bilangan bulat rupiah.
            """
        case "cari-penyebab":
            """
            # Cari penyebab

            Tombol login tidak menerima klik karena lapisan transparan menutupinya.
            Perbaikan: lapisan itu dipindah ke belakang tombol.
            """
        default:
            "# \(stageID)"
        }
    }
}

private final class Seen: @unchecked Sendable {
    private let lock = NSLock()
    private var keys: Set<String> = []

    /// `true` kalau kunci ini belum pernah dilihat.
    func first(_ key: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return keys.insert(key).inserted
    }
}
