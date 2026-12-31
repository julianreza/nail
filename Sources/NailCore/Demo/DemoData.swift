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
                let draft = corrected(document(for: request.stage.id),
                                      by: seen.messages(adding: request.message, to: request.jobID))
                let reply = request.message.map { "Baik, saya masukkan ke draf: \($0.prefix(60))" }
                    ?? "Saya mulai dari pertanyaan paling dasar."
                return [.init(delay: pause, event: .activity("Menulis draf \(request.stage.name)")),
                        .init(event: .finished(.conversation(
                            reply: reply, draft: draft,
                            questions: request.message == nil ? questions(for: request.stage.id) : [])))]

            case .document where request.stage.id == "desain-ui":
                let revised = request.message != nil
                return [.init(delay: pause, event: .activity(revised ? "Merevisi desain" : "Menggambar layar")),
                        .init(delay: pause, event: .finished(.design(
                            document(for: "desain-ui"), screens: DemoDesign.screens(revised: revised))))]

            case .document where !request.documentComments.isEmpty:
                return [.init(delay: pause, event: .activity("Merevisi \(request.stage.name)")),
                        .init(delay: pause, event: .finished(.document(revised(
                            request.documents[request.stage.id] ?? document(for: request.stage.id),
                            by: request.documentComments))))]

            case .document:
                return [.init(delay: pause, event: .activity("Menulis \(request.stage.name)")),
                        .init(event: .finished(.document(document(for: request.stage.id))))]

            // Contoh revisi: setiap komentar menjadi kriteria selesai di ticketnya.
            case .ticketSplit where !request.ticketComments.isEmpty:
                let revised = request.plan.map { ticket in
                    var ticket = ticket
                    ticket.doneWhen += request.ticketComments.filter { $0.ticketID == ticket.id }.map(\.text)
                    return ticket
                }
                return [.init(delay: pause, event: .activity("Merevisi rencana ticket")),
                        .init(delay: pause, event: .finished(.tickets(revised, specPoints: ["S1", "S2", "S3", "S4"])))]

            case .ticketSplit:
                return [.init(delay: pause, event: .activity("Memecah spec menjadi ticket")),
                        .init(event: .finished(.tickets(tickets, specPoints: ["S1", "S2", "S3", "S4"])))]

            case .work where request.ticket?.id == "T03":
                return [.init(delay: pause, event: .activity("Membuat grafik laporan")),
                        .init(event: .permission(id: UUID(), .command("npm install chart-lib"))),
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
        return Dictionary(uniqueKeysWithValues: AgentID.general.map { agent in
            (agent, FakeAdapter(id: agent, script: script) as any AgentAdapter)
        })
    }

    /// Lima pekerjaan contoh untuk layar demo.
    @MainActor
    public static func runners(speed: Double, slots: AgentSlots = AgentSlots(), now: Date = Date()) -> [JobRunner] {
        let adapter = adapters(speed: speed)
        let operations = FakeOperations()

        func runner(_ job: Job, _ past: [PastRun]) -> JobRunner {
            JobRunner(job: job, adapters: adapter, slots: slots, operations: operations,
                      records: past.map { $0.record(in: job, now: now) })
        }

        let qris = runner(qrisJob(), [
            PastRun("brainstorm", from: 235, minutes: 22), PastRun("grill", from: 205, minutes: 18),
            PastRun("spec", from: 170, minutes: 24), PastRun("desain-ui", from: 128, minutes: 15),
            PastRun("ticket", from: 40, minutes: 12),
        ])
        qris.seedChats(["brainstorm": brainstormChat, "grill": grillChat])
        qris.send(.approved(stageID: "ticket"))

        let laporan = runner(grillJob(), [
            PastRun("brainstorm", from: 100, minutes: 20), PastRun("grill", from: 66, minutes: 14),
        ])
        laporan.seedChats([
            "brainstorm": brainstormChat,
            "grill": [
                ChatMessage(fromOwner: false, text: "Siapa yang boleh menghapus laporan yang sudah dibayar?"),
                ChatMessage(fromOwner: true, text: "Hanya admin."),
                ChatMessage(fromOwner: false, text: "Kalau laporan bulan lalu diubah setelah ditutup, apa yang terjadi?"),
                ChatMessage(fromOwner: true, text: "Buat salinan baru, laporan lama tidak berubah."),
                ChatMessage(fromOwner: false, text: "Saya tulis dua keputusan itu ke draf."),
            ],
        ], drafts: ["grill": Self.document(for: "grill")], questions: ["grill": questions(for: "grill")])

        let login = runner(loginBugJob(), [
            PastRun("cari-penyebab", from: 190, minutes: 16),
            PastRun("develop", ticket: "T01", from: 160, minutes: 34, waited: 9),
            PastRun("test", ticket: "T01", from: 125, minutes: 12),
            PastRun("review", ticket: "T01", from: 112, minutes: 10),
        ])
        let kasir = runner(kasirJob(), [
            // Diulang beberapa hari, supaya grafik harian contoh tidak hanya berisi hari ini.
            PastRun("brainstorm", from: 5 * 24 * 60 + 150, minutes: 48),
            PastRun("grill", from: 3 * 24 * 60 + 220, minutes: 135, waited: 25),
            PastRun("spec", from: 2 * 24 * 60 + 260, minutes: 190, waited: 40),
            PastRun("brainstorm", from: 24 * 60 + 200, minutes: 30), PastRun("grill", from: 24 * 60 + 160, minutes: 25),
            PastRun("spec", from: 24 * 60 + 120, minutes: 28),
        ])
        kasir.seedChats(["brainstorm": brainstormChat, "grill": grillChat])
        let kasirPonsel = runner(designJob(), [
            PastRun("brainstorm", from: 90, minutes: 14), PastRun("grill", from: 72, minutes: 10),
            PastRun("spec", from: 55, minutes: 12), PastRun("desain-ui", from: 30, minutes: 6),
        ])
        kasirPonsel.seedChats(["brainstorm": brainstormChat, "grill": grillChat])
        return [qris, laporan, login, kasir, kasirPonsel]
    }

    /// Contoh koreksi: asumsi yang dikoreksi hilang, dan bunyi yang benar menjadi keputusan.
    private static func corrected(_ draft: String, by messages: [String]) -> String {
        var lines = draft.components(separatedBy: "\n")
        for message in messages {
            let first = String(message.prefix { $0 != "\n" })
            guard let index = lines.firstIndex(where: { $0.hasPrefix("- ") && first.hasPrefix("Koreksi asumsi \"\($0.dropFirst(2))\": ") }),
                  let end = lines.firstIndex(of: "## Asumsi") else { continue }
            let text = first.dropFirst("Koreksi asumsi \"\": ".count + lines[index].count - 2)
            lines.remove(at: index)
            lines.insert("- \(text)", at: end - 1)
        }
        return lines.joined(separator: "\n")
    }

    private static func questions(for stageID: String) -> [AgentQuestion] {
        switch stageID {
        case "brainstorm":
            [AgentQuestion("Siapa yang paling sering memakainya?",
                           why: "Jawabannya menentukan layar mana yang dibuat lebih dulu.",
                           options: ["Saya sendiri", "Kasir", "Pembeli"],
                           effects: ["Saya sendiri": ["Layar laporan dibuat lebih dulu", "Kasir belum bisa ikut mencatat"],
                                     "Kasir": ["Layar transaksi dibuat lebih dulu", "Setiap kasir perlu masuk dengan akunnya"],
                                     "Pembeli": ["Halaman pesan dibuat lebih dulu", "Pengerjaannya paling lama"]]),
             AgentQuestion("Apa yang harus langsung terlihat saat dibuka?",
                           why: "Bagian ini memakai tempat paling besar di layar pertama.",
                           options: ["Penjualan hari ini", "Tombol transaksi baru", "Pembayaran yang belum masuk"],
                           effects: ["Penjualan hari ini": ["Omzet terbaca tanpa menekan apa pun"],
                                     "Tombol transaksi baru": ["Mencatat lebih cepat saat ramai", "Omzet dilihat di layar lain"],
                                     "Pembayaran yang belum masuk": ["Tagihan yang terlewat cepat ketahuan"]]),
             AgentQuestion("Dari mana datanya masuk?",
                           why: "Cara masuknya menentukan seberapa banyak pekerjaan kasir.",
                           options: ["Diketik satu per satu", "Impor dari file"],
                           effects: ["Diketik satu per satu": ["Bisa dipakai sejak hari pertama", "Lambat kalau transaksinya banyak"],
                                     "Impor dari file": ["Data lama ikut terbawa", "Format filenya harus selalu sama"]])]
        case "grill":
            [AgentQuestion("Kalau internet toko putus, apa yang boleh dilakukan kasir?",
                           why: "Sekarang transaksi gagal tersimpan saat koneksi putus.",
                           options: ["Tetap mencatat, dikirim nanti", "Hanya melihat data", "Berhenti sampai tersambung"],
                           effects: ["Tetap mencatat, dikirim nanti": ["Toko tetap bisa berjualan", "Dua catatan bisa bentrok saat tersambung lagi"],
                                     "Hanya melihat data": ["Tidak ada catatan yang bentrok", "Penjualan dicatat di kertas dulu"],
                                     "Berhenti sampai tersambung": ["Paling cepat dikerjakan", "Penjualan berhenti selama internet putus"]])]
        default: []
        }
    }

    /// Percakapan tahap yang sudah selesai, supaya layarnya tidak kosong saat dibuka lagi.
    private static var brainstormChat: [ChatMessage] {
        [ChatMessage(fromOwner: false, text: "Masalah apa yang paling sering terjadi di kasir sekarang?"),
         ChatMessage(fromOwner: true, text: "Pembayaran dicatat manual, jadi rekap harian sering salah."),
         ChatMessage(fromOwner: false, text: "Rekapnya dihitung sendiri dari transaksi, atau tetap diisi kasir?"),
         ChatMessage(fromOwner: true, text: "Dihitung otomatis dari transaksi."),
         ChatMessage(fromOwner: false, text: "Baik, masalah dan arahnya saya tulis ke dokumen.")]
    }

    private static var grillChat: [ChatMessage] {
        [ChatMessage(fromOwner: false, text: "Siapa yang boleh menghapus laporan yang sudah dibayar?"),
         ChatMessage(fromOwner: true, text: "Hanya admin."),
         ChatMessage(fromOwner: false, text: "Apa yang terjadi kalau notifikasi pembayaran terlambat?"),
         ChatMessage(fromOwner: true, text: "Itu risiko yang perlu dicatat, terutama saat jaringan putus."),
         ChatMessage(fromOwner: false, text: "Keputusan dan risikonya sudah saya tulis.")]
    }

    /// Jalan yang sudah lewat, supaya Linimasa contoh tidak kosong.
    private struct PastRun {
        let stageID: String, ticket: String?
        let from: Double, minutes: Double, waited: Double

        /// `from` adalah menit yang lalu.
        init(_ stageID: String, ticket: String? = nil, from: Double, minutes: Double, waited: Double = 0) {
            self.stageID = stageID
            self.ticket = ticket
            self.from = from
            self.minutes = minutes
            self.waited = waited
        }

        func record(in job: Job, now: Date) -> RunRecord {
            let start = now.addingTimeInterval(-from * 60)
            let stage = job.stage(stageID)
            return RunRecord(
                jobID: job.id, ticketID: ticket, stageID: stageID, stageName: stage?.name ?? stageID,
                agent: stage?.agent ?? .claude, start: start, end: start.addingTimeInterval(minutes * 60),
                waits: waited > 0 ? [DateInterval(start: start.addingTimeInterval(minutes * 30), duration: waited * 60)] : [],
                outcome: .succeeded)
        }
    }

    // MARK: - Pekerjaan contoh

    private static func qrisJob() -> Job {
        var job = Job(project: "nail", title: "Pembayaran QRIS",
                      request: "Tambahkan pembayaran QRIS di halaman bayar.",
                      workflow: Workflow.builtIns[0].staffed(by: Role.builtIns))
        _ = job.apply(.start)
        _ = job.apply(.conversationAccepted(stageID: "brainstorm", draft: document(for: "brainstorm")))
        _ = job.apply(.conversationAccepted(stageID: "grill", draft: document(for: "grill")))
        _ = job.apply(.documentReady(stageID: "spec", text: document(for: "spec")))
        _ = job.apply(.approved(stageID: "spec"))
        _ = job.apply(.designReady(stageID: "desain-ui", text: document(for: "desain-ui"),
                                   screens: DemoDesign.screens(revised: true)))
        _ = job.apply(.approved(stageID: "desain-ui"))
        _ = job.apply(.ticketsProposed(tickets, specPoints: ["S1", "S2", "S3", "S4"]))
        return job
    }

    /// Desainnya menunggu persetujuan, supaya kanvas dan komentarnya bisa langsung dicoba.
    private static func designJob() -> Job {
        var job = Job(project: "nail", title: "Kasir di ponsel",
                      request: "Kasir bisa menerima QRIS dari ponsel.",
                      workflow: Workflow.builtIns[0].staffed(by: Role.builtIns))
        _ = job.apply(.start)
        _ = job.apply(.conversationAccepted(stageID: "brainstorm", draft: document(for: "brainstorm")))
        _ = job.apply(.conversationAccepted(stageID: "grill", draft: document(for: "grill")))
        _ = job.apply(.documentReady(stageID: "spec", text: document(for: "spec")))
        _ = job.apply(.approved(stageID: "spec"))
        _ = job.apply(.designReady(stageID: "desain-ui", text: document(for: "desain-ui"),
                                   screens: DemoDesign.screens(revised: false)))
        return job
    }

    private static func grillJob() -> Job {
        var job = Job(project: "toko", title: "Laporan bulanan",
                      request: "Tambah laporan penjualan bulanan.",
                      workflow: Workflow.builtIns[0].staffed(by: Role.builtIns))
        _ = job.apply(.start)
        _ = job.apply(.conversationAccepted(stageID: "brainstorm", draft: document(for: "brainstorm")))
        return job
    }

    private static func loginBugJob() -> Job {
        var job = Job(project: "nail", title: "Tombol login mati",
                      request: "Tombol login tidak bereaksi saat diklik.",
                      workflow: Workflow.builtIns[1].staffed(by: Role.builtIns))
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
                      workflow: Workflow.builtIns[3].staffed(by: Role.builtIns))
        _ = job.apply(.start)
        _ = job.apply(.conversationAccepted(stageID: "brainstorm", draft: document(for: "brainstorm")))
        _ = job.apply(.conversationAccepted(stageID: "grill", draft: document(for: "grill")))
        _ = job.apply(.documentReady(stageID: "spec", text: document(for: "spec")))
        _ = job.apply(.approved(stageID: "spec"))
        return job
    }

    private static let tickets = [
        Ticket(id: "T01", title: "Login", body: "Kasir masuk dengan akunnya sebelum menerima pembayaran.",
               doneWhen: ["Akun yang benar bisa masuk", "Sandi yang salah menampilkan pesan yang jelas"], covers: ["S1"]),
        Ticket(id: "T02", title: "Bayar", body: "Layar bayar dengan kode QR dan statusnya, memakai data tiruan.",
               doneWhen: ["Nominal di kode QR sama dengan total", "Status berubah setelah pembayaran tiruan masuk"], covers: ["S2"], isScreen: true),
        Ticket(id: "T03", title: "Laporan", body: "Pemilik melihat daftar penjualan beserta totalnya.",
               doneWhen: ["Penjualan bisa disaring per tanggal", "Total sama dengan jumlah barisnya"], covers: ["S3"]),
        Ticket(id: "T04", title: "Rekap harian", body: "Total pembayaran dirangkum otomatis per hari, dan layar Bayar memakai data asli.",
               doneWhen: ["Setiap hari memiliki satu total", "Hari tanpa penjualan tampil nol", "Layar Bayar tidak lagi memakai data tiruan"],
               covers: ["S2", "S4"], dependsOn: ["T02"]),
    ]

    // MARK: - Dokumen contoh

    /// Contoh revisi: komentar pada satu poin menjadi kriterianya, komentar lain ditulis di bagian Catatan.
    private static func revised(_ text: String, by comments: [DocComment]) -> String {
        var lines = text.components(separatedBy: "\n"), rest: [String] = []
        for comment in comments {
            let item = "- " + comment.text.replacingOccurrences(of: "\n", with: " ")
            if let start = lines.firstIndex(where: { specPoint(in: $0).map { "\($0.id) \($0.title)" } == comment.section }) {
                let end = lines[(start + 1)...].firstIndex { !$0.hasPrefix("- ") } ?? lines.endIndex
                lines.insert(item, at: end)
            } else {
                rest.append(item)
            }
        }
        if !rest.isEmpty { lines += (lines.contains("## Catatan") ? [] : ["", "## Catatan"]) + rest }
        return lines.joined(separator: "\n")
    }

    private static func document(for stageID: String) -> String {
        switch stageID {
        case "brainstorm":
            """
            # Brainstorm

            ## Masalah dan pemakai
            Pemilik toko mencatat pembayaran manual, jadi rekap harian sering salah.

            ## Yang dibangun
            Kasir membuat QRIS untuk tiap transaksi, dan pemilik melihat rekapnya tanpa menghitung ulang.

            ## Keputusan
            - QRIS dibuat per transaksi.
            - Rekap harian dibuat otomatis dari transaksi.

            ## Asumsi
            - Satu toko dulu, karena Anda belum menyebut cabang.
            - Rekap ditutup tengah malam, mengikuti tanggal di kalender.

            ## Tidak termasuk
            - Stok barang

            ## Masih terbuka
            - Apakah catatan lama perlu dipindahkan?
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
            - Akun yang benar bisa masuk
            - Sandi yang salah menampilkan pesan yang jelas
            S2 Bayar dengan QRIS
            - Nominal di kode QR sama dengan total
            - Status berubah setelah pembayaran masuk
            S3 Laporan penjualan
            - Penjualan bisa disaring per tanggal
            - Total sama dengan jumlah barisnya
            S4 Rekap harian
            - Setiap hari memiliki satu total
            - Hari tanpa penjualan tampil nol

            ## Tidak termasuk
            - Kartu kredit
            - Pengembalian dana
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
    private var said: [UUID: [String]] = [:]

    /// `true` kalau kunci ini belum pernah dilihat.
    func first(_ key: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return keys.insert(key).inserted
    }

    /// Semua pesan pemilik di pekerjaan ini, termasuk yang baru.
    func messages(adding message: String?, to jobID: UUID) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        if let message { said[jobID, default: []].append(message) }
        return said[jobID] ?? []
    }
}
