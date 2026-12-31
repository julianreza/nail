import AppKit
import NailCloud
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

    /// Job screen: full width, narrow window, crowded workflow, plus the Task 9 screens
    /// (conversation, broken ticket plan, ticket waiting for the owner, permission,
    /// failed try-out, and Butuh Anda).
    private static let jobCases: [SnapshotCase] = [
        SnapshotCase("job", 1440, 900, view: AnyView(screen(frozenFeature))),
        SnapshotCase("job-sempit", 1000, 640, view: AnyView(screen(frozenFeature))),
        SnapshotCase("job-padat", 1440, 900, view: AnyView(screen(crowded))),
        SnapshotCase("kru-padat", 1440, 1300, view: AnyView(screen(chained))),
        SnapshotCase("kru-padat-sempit", 1000, 1900, view: AnyView(screen(chained))),
        SnapshotCase("kru-dokumen", 972, 1300, view: AnyView(
            JobView(model: chained, runner: chained.runners[0], documentsOpen: true)
                .background(Theme.base).foregroundStyle(Theme.text))),
        SnapshotCase("kru-satu-kolom", 520, 1900, view: AnyView(
            JobView(model: chained, runner: chained.runners[0])
                .background(Theme.base).foregroundStyle(Theme.text))),
        SnapshotCase("kru-butuh-anda", 1440, 900, view: AnyView(screen(needsOwnerCrew))),
        SnapshotCase("kru-selesai", 1440, 900, view: AnyView(screen(finishedCrew))),
        SnapshotCase("tetes", 1100, 560, view: AnyView(tetes)),
        SnapshotCase("tetes-gerak", 1300, 1290, view: AnyView(tetesFrames)),
        SnapshotCase("huruf-piksel", 1100, 420, view: AnyView(pixelLetters)),
        SnapshotCase("huruf-piksel-bukan-retina", 1100, 420, view: AnyView(pixelLetters.environment(\.displayScale, 1))),
        SnapshotCase("judul-piksel", 1100, 700, view: AnyView(pixelTitles)),
        SnapshotCase("judul-piksel-tombol", 1440, 640, view: AnyView(screen(longestPixelTitle))),
        SnapshotCase("judul-piksel-tombol-sempit", 1000, 640, view: AnyView(screen(longestPixelTitle))),
        SnapshotCase("tetes-judul-panjang", 1000, 640, view: AnyView(screen(longTitle))),
        SnapshotCase("rel-status", 1200, 400, view: AnyView(railStatuses)),
        SnapshotCase("tahap-selesai-percakapan", 1440, 900, settle: 2, view: AnyView(screen(reopened("Pembayaran QRIS", "brainstorm")))),
        SnapshotCase("tahap-selesai-dokumen", 1000, 640, settle: 2, view: AnyView(screen(reopened("Pembayaran QRIS", "spec")))),
        SnapshotCase("desain-komentar", 1440, 900, settle: 4, view: AnyView(screen(designReview))),
        SnapshotCase("desain-sempit", 1000, 1500, settle: 4, view: AnyView(screen(designReview))),
        SnapshotCase("desain-selesai", 1440, 1250, settle: 4, view: AnyView(screen(reopened("Pembayaran QRIS", "desain-ui")))),
        SnapshotCase("tahap-selesai-ticket", 1440, 900, settle: 2, view: AnyView(screen(reopened("Pembayaran QRIS", "ticket")))),
        SnapshotCase("tahap-selesai-kerja", 1440, 900, settle: 2, view: AnyView(screen(reopened("Tombol login mati", "test")))),
        SnapshotCase("percakapan", 1440, 900, view: AnyView(screen(demo(selecting: "Laporan bulanan")))),
        SnapshotCase("pertanyaan", 1440, 1300, settle: 2, view: AnyView(screen(questionDemo))),
        SnapshotCase("papan-ide-tanpa-pertanyaan", 1440, 1300, settle: 2, view: AnyView(screen(brainstormTalk(answered: true)))),
        SnapshotCase("papan-ide-menjawab", 1440, 900, settle: 1, view: AnyView(screen(brainstormTalk(answered: false)))),
        SnapshotCase("papan-ide-koreksi", 1136, 860, view: AnyView(IdeaMapView(
            board: IdeaBoard(brainstormNote)!, center: .init(board: IdeaBoard(brainstormNote), jobTitle: "Aplikasi kasir"),
            correction: .init(hint: "Jawaban yang sudah Anda pilih ikut dikirim.",
                              draft: { _ in .constant("Dua toko sejak awal") }, send: { _ in false }),
            correcting: IdeaBoard(brainstormNote)!.assumptions[0])
            .padding(32).background(Theme.base).foregroundStyle(Theme.text))),
        SnapshotCase("latar-cair", 1100, 520, view: AnyView(LagoonBackground())),
    ] + treeCases + mapCases + [
        SnapshotCase("brainstorm-bekerja", 1440, 900, settle: 2, view: AnyView(screen(brainstormWorking))),
        SnapshotCase("brainstorm-bekerja-sempit", 1000, 900, settle: 2, view: AnyView(screen(brainstormWorking))),
        SnapshotCase("brainstorm-percakapan", 1440, 900, settle: 2, view: AnyView(screen(brainstormChat))),
        SnapshotCase("brainstorm-percakapan-sempit", 1000, 700, settle: 2, view: AnyView(screen(brainstormChat))),
        SnapshotCase("pertanyaan-sempit", 1000, 1700, view: AnyView(screen(questionDemo))),
        SnapshotCase("spec-poin", 1440, 1200, settle: 3, view: AnyView(screen(specReview))),
        SnapshotCase("spec-poin-sempit", 1000, 1700, settle: 3, view: AnyView(screen(specReview))),
        SnapshotCase("dokumen-polos", 1440, 900, settle: 3, view: AnyView(screen(plainDocument))),
        SnapshotCase("spec-selesai", 1440, 1200, settle: 3, view: AnyView(screen(reopened("Pembayaran QRIS", "spec")))),
        SnapshotCase("peta-ticket", 1440, 1200, settle: 3, view: AnyView(screen(planReview))),
        SnapshotCase("peta-ticket-sempit", 1000, 1400, settle: 3, view: AnyView(screen(planReview))),
        SnapshotCase("rencana-ticket-bermasalah", 1440, 900,
                     view: AnyView(screen(brokenPlan))),
        SnapshotCase("ticket-butuh-anda", 1440, 900,
                     view: AnyView(screen(needsOwnerTicket))),
        SnapshotCase("izin", 1440, 900, settle: 2,
                     view: AnyView(screen(permissionDemo))),
        SnapshotCase("coba-tes-gagal", 1440, 900,
                     view: AnyView(screen(demo(selecting: "Tombol login mati")))),
        SnapshotCase("butuh-anda", 1440, 900, settle: 4,
                     view: AnyView(screen(attentionDemo))),
        SnapshotCase("pekerjaan-baru", 1100, 820, settle: 1.2,
                     view: AnyView(NewJobSheet(model: newJobForm))),
        SnapshotCase("tema-pekerjaan-baru", 1100, 1300, settle: 3, view: AnyView(NewJobSheet(model: themedForm))),
        SnapshotCase("tema-pekerjaan-bebas", 980, 1300, settle: 2, view: AnyView(NewJobSheet(model: folderForm))),
        SnapshotCase("project-pertama", 1100, 1040, settle: 1.2, view: AnyView(NewJobSheet(model: firstForm))),
        SnapshotCase("project-baru", 1100, 900, settle: 1.2, view: AnyView(NewJobSheet(model: folderForm))),
        SnapshotCase("project-rencana", 1440, 1200, settle: 3, view: AnyView(screen(folderJob(.plan)))),
        SnapshotCase("project-file-berubah", 1000, 900, settle: 3, view: AnyView(screen(folderJob(.conflict)))),
        SnapshotCase("tema-asli", 1440, 1250, settle: 4, view: AnyView(screen(themed(.original)))),
        SnapshotCase("tema-malam", 1440, 1250, settle: 4, view: AnyView(screen(themed(DesignTheme.presets[3].theme)))),
        SnapshotCase("tema-kopi-sempit", 1000, 1900, settle: 4, view: AnyView(screen(themed(DesignTheme.presets[1].theme)))),
        SnapshotCase("tema-disetujui", 1440, 1250, settle: 4, view: AnyView(screen(approvedDesign))),
        SnapshotCase("banyak-layar-lebar", 1440, 900, settle: 4, view: AnyView(screen(folderJob(.design)))),
        SnapshotCase("banyak-layar-sempit", 1000, 900, settle: 4, view: AnyView(screen(folderJob(.design)))),
        SnapshotCase("project-bekerja", 1440, 900, settle: 2, view: AnyView(screen(folderJob(.working)))),
        SnapshotCase("siapkan-ringkas", 1440, 900, settle: 2, view: AnyView(screen(setupJob()))),
        SnapshotCase("siapkan-rincian", 1440, 1500, settle: 2, view: AnyView(setupCard(1000))),
        SnapshotCase("siapkan-sempit", 1000, 900, settle: 2, view: AnyView(screen(setupJob(trial: true)))),
        // Folder kosong: isiannya terbuka dan tinggi, rencananya harus tetap terjangkau.
        SnapshotCase("siapkan-kosong", 1440, 900, settle: 2, view: AnyView(screen(setupJob(.needsProfile(ProjectProfile()), emptyFolder: true)))),
        SnapshotCase("siapkan-git", 1440, 1000, settle: 2, view: AnyView(screen(setupJob(.needsGit([".env", "package.json", "src/app.js", "src/kasir.js", "test/kasir.test.js"]))))),
        SnapshotCase("siapkan-folder", 1000, 900, settle: 2, view: AnyView(screen(setupJob(.folderTooWide)))),
        SnapshotCase("ticket-perubahan", 1440, 1300, settle: 2, view: AnyView(ticketChanges(1100))),
        SnapshotCase("ticket-perubahan-sempit", 700, 1300, settle: 2, view: AnyView(ticketChanges(640))),
        SnapshotCase("ticket-detail", 1440, 1300, settle: 2, view: AnyView(screen(realTicket(.running)))),
        SnapshotCase("ticket-peran", 1440, 900, settle: 2, view: AnyView(screen(staffedTicket))),
        SnapshotCase("ticket-izin-situs", 1440, 900, settle: 2, view: AnyView(screen(permission(.site("registry.npmjs.org"))))),
        SnapshotCase("ticket-terhenti", 1000, 1000, settle: 2, view: AnyView(screen(realTicket(.interrupted)))),
        SnapshotCase("kuota-habis", 1440, 900, settle: 2, view: AnyView(screen(realTicket(.quota)))),
        SnapshotCase("coba-berjalan", 1440, 1100, settle: 2, view: AnyView(screen(realTicket(.tryOut)))),
        SnapshotCase("gabung-siap", 1440, 900, settle: 2, view: AnyView(screen(realTicket(.merge(nil))))),
        SnapshotCase("gabung-terhalang", 1000, 900, settle: 2,
                     view: AnyView(screen(realTicket(.merge("Folder project berisi perubahan pada file yang sama: src/kasir.js. Simpan atau batalkan dulu, lalu coba lagi."))))),
        SnapshotCase("penyusun-alur", 1440, 900,
                     view: AnyView(screen(workflowEditor))),
        SnapshotCase("penyusun-alur-tidak-sah", 1440, 900,
                     view: AnyView(screen(invalidWorkflowEditor))),
        SnapshotCase("alur-peran", 1440, 900, view: AnyView(screen(staffedEditor))),
        SnapshotCase("alur-peran-sempit", 1000, 900, view: AnyView(screen(staffedEditor))),
        SnapshotCase("alur-tanpa-peran", 1440, 900, view: AnyView(screen(unstaffedEditor))),
        SnapshotCase("ubah-alur", 1000, 700, view: AnyView(
            JobWorkflowEditor(runner: demo(selecting: "Tombol login mati").runners.first { $0.job.title == "Tombol login mati" }!,
                              team: []) {}.background(Theme.base).foregroundStyle(Theme.text))),
        SnapshotCase("tahap-pekerjaan-baru", 1000, 700, view: AnyView(
            JobDraftSheet(workflow: .constant(newJobForm.workflows[0]), inFolder: false, team: [])
                .background(Theme.base).foregroundStyle(Theme.text))),
        SnapshotCase("tim", 1440, 900, view: AnyView(screen(teamDemo()))),
        SnapshotCase("tim-sempit", 1000, 900, view: AnyView(screen(teamDemo()))),
        SnapshotCase("tim-tegak", 700, 1200, view: AnyView(TeamScreen(model: teamDemo(), selecting: "qa").background(Theme.base).foregroundStyle(Theme.text))),
        SnapshotCase("tim-peran-baru", 1200, 900, view: AnyView(teamPage("baru"))),
        SnapshotCase("tim-panjang", 1200, 1000, view: AnyView(teamPage("qa"))),
        SnapshotCase("job-peran-panjang", 1440, 900, settle: 2, view: AnyView(screen(longRoleJob))),
        SnapshotCase("tim-kosong", 1440, 900, view: AnyView(screen(teamDemo([])))),
        SnapshotCase("dokumen-setuju", 1000, 640,
                     view: AnyView(screen(documentApproval))),
        SnapshotCase("butuh-anda-padat", 1000, 640,
                     view: AnyView(screen(attentionCrowded))),
        SnapshotCase("pencarian", 1440, 900, settle: 2, view: AnyView(screen(paletteDemo))),
        SnapshotCase("cari-lap", 720, 620, view: AnyView(
            CommandPalette(entries: AppModel.demo(speed: 0).paletteEntries, query: "lap") {}
                .padding(40).background(Theme.base).foregroundStyle(Theme.text))),
        SnapshotCase("dashboard", 1440, 900, settle: 3, view: AnyView(screen(dashboardDemo))),
        SnapshotCase("dashboard-sempit", 1000, 640, settle: 3, view: AnyView(screen(dashboardDemo))),
        SnapshotCase("dashboard-penyimpanan", 1440, 900, settle: 3, view: AnyView(screen(storeProblemDemo))),
        SnapshotCase("dashboard-penyimpanan-sempit", 1000, 640, settle: 3, view: AnyView(screen(storeProblemDemo))),
        SnapshotCase("dashboard-penyimpanan-banyak", 1440, 900, settle: 3, view: AnyView(screen(storeProblemsDemo))),
        SnapshotCase("dashboard-penyimpanan-banyak-sempit", 1000, 640, settle: 3, view: AnyView(screen(storeProblemsDemo))),
        SnapshotCase("dashboard-minggu", 1160, 1100, settle: 3, view: AnyView(
            DashboardScreen(model: AppModel.demo(speed: 0), windowWidth: 1160, span: .week)
                .background(Theme.base).foregroundStyle(Theme.text))),
        SnapshotCase("dashboard-kosong", 1440, 900, view: AnyView(screen(AppModel(selection: .dashboard)))),
        SnapshotCase("linimasa", 1440, 900, settle: 3, view: AnyView(screen(timelineDemo))),
        SnapshotCase("linimasa-sempit", 1000, 640, settle: 3, view: AnyView(screen(timelineDemo))),
        SnapshotCase("linimasa-minggu", 1160, 600, settle: 3, view: AnyView(
            TimelineScreen(model: AppModel.demo(speed: 0), span: .week)
                .background(Theme.base).foregroundStyle(Theme.text))),
        SnapshotCase("jadwal", 1440, 900, view: AnyView(screen(scheduleDemo))),
        SnapshotCase("jadwal-kosong", 1000, 640, view: AnyView(screen(emptySchedule))),
        SnapshotCase("pekerjaan", 1440, 900, settle: 2, view: AnyView(screen(jobsDemo))),
        SnapshotCase("pekerjaan-sempit", 1000, 640, settle: 2, view: AnyView(screen(jobsDemo))),
        SnapshotCase("pekerjaan-kosong", 1000, 640, view: AnyView(screen(AppModel(selection: .jobs)))),
        SnapshotCase("sidebar-tutup", 320, 640, view: AnyView(
            SidebarView(model: dashboardDemo, isExpanded: .constant(false))
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.base).foregroundStyle(Theme.text))),
        SnapshotCase("setting", 1440, 900, view: AnyView(screen(settingsDemo))),
        SnapshotCase("setting-sempit", 1000, 640, view: AnyView(screen(settingsDemo))),
        SnapshotCase("setting-supabase-keluar", 1440, 1000, view: AnyView(screen(cloudDemo(.signedOut(expired: false))))),
        SnapshotCase("setting-supabase-keluar-sempit", 1000, 1300, view: AnyView(screen(cloudDemo(.signedOut(expired: false))))),
        SnapshotCase("setting-supabase-masuk", 1440, 1000, view: AnyView(screen(cloudDemo(cloudDone)))),
        SnapshotCase("setting-supabase-masuk-sempit", 1000, 1300, view: AnyView(screen(cloudDemo(cloudDone)))),
        SnapshotCase("setting-supabase-ditolak", 1440, 1000, view: AnyView(screen(cloudDemo(cloudRejected)))),
        SnapshotCase("setting-supabase-ditolak-sempit", 1000, 1300, view: AnyView(screen(cloudDemo(cloudRejected)))),
        SnapshotCase("belum-dimulai", 1440, 900, view: AnyView(screen(notStarted))),
        SnapshotCase("log-aktivitas", 1440, 900, settle: 2, view: AnyView(screen(activityDemo))),
        SnapshotCase("menu-bar", 340, 0, settle: 2, view: AnyView(MenuBarView(model: menuBarDemo))),
    ]

    /// The rail with every stage status, and the rail of a finished job.
    private static var railStatuses: some View {
        let stages = Workflow.builtIns[0].stages
        let mixed: [StageStatus] = [.done, .skipped, .needsReview, .done, .done, .running,
                                    .waitingQuota, .failed("Agent berhenti"), .notStarted, .notStarted]
        func rail(_ statuses: [StageStatus]) -> PipelineView {
            PipelineView(items: zip(stages, statuses).map {
                PipelineItem(id: $0.id, name: $0.name, agent: $0.agent, status: $1)
            }, stages: stages)
        }
        return VStack(spacing: 40) {
            rail(mixed)
            rail(stages.map { _ in .done })
        }
        .padding(32)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.base)
        .foregroundStyle(Theme.text)
    }

    /// A demo model with one job selected, without waiting for its background runs.
    private static func demo(selecting title: String) -> AppModel {
        let model = AppModel.demo(speed: 0)
        if let runner = model.runners.first(where: { $0.job.title == title }) {
            model.select(.job(runner.id))
        }
        return model
    }

    private static let treeQuestions = [
        AgentQuestion("Siapa yang paling sering memakainya?", why: "Jawabannya menentukan layar mana yang dibuat lebih dulu.",
                      options: ["Kasir", "Pemilik toko", "Pembeli"],
                      effects: ["Kasir": ["Layar kasir dengan tombol besar dibuat lebih dulu", "Rekap dibuka pemilik dari ponsel"],
                                "Pemilik toko": ["Rekap dan laporan dulu, kasir menyusul"],
                                "Pembeli": ["Halaman pesan dibuat lebih dulu", "Pengerjaannya paling lama"]]),
        AgentQuestion("Seberapa lengkap versi pertamanya?", why: "Batasnya menentukan kapan toko bisa mulai memakainya.",
                      options: [
                          "Dasar: catat penjualan dan lihat total harian",
                          "Lengkap: ditambah daftar produk, stok, laporan per periode, beberapa cabang, dan pengguna dengan peran yang berbeda-beda",
                          "Sedang: ditambah daftar produk", "Hanya percobaan di satu toko",
                      ],
                      effects: ["Dasar: catat penjualan dan lihat total harian": ["Bisa dicoba paling cepat"],
                                "Lengkap: ditambah daftar produk, stok, laporan per periode, beberapa cabang, dan pengguna dengan peran yang berbeda-beda":
                                    ["Toko baru bisa memakainya setelah semua bagian ini selesai dibuat dan diuji", "Setiap pengguna perlu akun"],
                                "Sedang: ditambah daftar produk": ["Harga tidak perlu diketik ulang"]]),
        AgentQuestion("Dari mana datanya masuk?", options: ["Diketik satu per satu", "Impor dari file"]),
    ]

    private static var treeCases: [SnapshotCase] {
        func tree(_ name: String, _ asked: [AgentQuestion], _ answers: [Int: QuestionAnswer] = [:], locked: Bool = false,
                  reply: String? = nil) -> [SnapshotCase] {
            [("", 1136.0), ("-sempit", 704.0)].map { suffix, width in
                SnapshotCase("pohon-\(name)\(suffix)", width, width > 1000 ? 860 : 1100, view: AnyView(
                    DecisionTreeView(questions: asked, answers: .constant(answers), marksSuggestion: true,
                                     status: locked ? AgentStatus(text: "Membaca README.md", isWorking: true)
                                         : AgentStatus(text: "Claude menunggu jawaban Anda"),
                                     reply: reply, isLocked: locked, send: {})
                        .padding(32).frame(maxHeight: .infinity, alignment: .top)
                        .background(Theme.base).foregroundStyle(Theme.text)))
            }
        }
        let first = [treeQuestions[0]], long = [treeQuestions[1]]
        return tree("dipilih", first, [0: .option("Kasir")], reply: "Satu hal dulu supaya arahnya jelas.")
            + tree("kosong", treeQuestions)
            + tree("tulis-sendiri", first, [0: .own("Kasir pagi dan kasir malam bergantian")])
            + tree("tanpa-akibat", [treeQuestions[2]], [0: .option("Impor dari file")])
            + tree("tanpa-pilihan", [AgentQuestion("Apa nama tokonya?", options: [])])
            + tree("bekerja", first, [0: .option("Kasir")], locked: true)
            + tree("selesai", [], reply: "Semua sudah jelas. Anda bisa lanjut.")
            + tree("panjang", long, [0: .option(treeQuestions[1].options[1])], reply: String(repeating: "Project ini sudah punya layar kasir, jadi sebagian idenya tinggal disambung. ", count: 8))
    }

    private static var mapCases: [SnapshotCase] {
        func map(_ name: String, _ note: String, label: String? = nil, center: String? = nil, height: Double = 1000, opened: String? = nil,
                 status: AgentStatus? = nil, reply: String? = nil, chat: Bool = false, canCorrect: Bool = false) -> [SnapshotCase] {
            [("", 1136.0), ("-sempit", 704.0)].map { suffix, width in
                SnapshotCase("peta-ide-\(name)\(suffix)", width, width > 1000 ? height : height * 1.7, view: AnyView(
                    IdeaMapView(board: IdeaBoard(note)!, center: .init(board: IdeaBoard(center ?? note), jobTitle: "Aplikasi kasir", label: label),
                                status: status, reply: reply, chat: chat ? .init(count: 6) {} : nil,
                                correction: canCorrect ? .init(draft: { _ in .constant("") }, send: { _ in false }) : nil, opened: opened)
                        .padding(32).frame(maxHeight: .infinity, alignment: .top)
                        .background(Theme.base).foregroundStyle(Theme.text)))
            }
        }
        return map("besar", bigNote, height: 1250, opened: "assumptions-3", status: AgentStatus(text: "Tidak ada pertanyaan lagi"),
                   reply: "Semua sudah jelas. Periksa asumsinya, lalu lanjut.", canCorrect: true)
            + map("lama", brainstormNote, height: 760, chat: true)
            + map("grill", bigGrillNote, label: "Diuji di Grill me", center: bigNote, opened: "decisions-2", chat: true)
            + map("sedikit", "## Keputusan\n- Hanya mencoba alurnya.\n## Masih terbuka\n- Ide yang ingin dibangun.", height: 480, chat: true)
            + map("satu-sisi", "## Yang dibangun\nKasir mencatat penjualan.\n## Risiko\n- **PIN bocor:** bisa diganti.\n- Internet putus.", height: 480)
            + map("kosong", "## Keputusan\n- (belum ada)", height: 360)
    }

    private static let bigNote = """
        ## Masalah dan pemakai
        Bengkel mencatat servis di buku tulis, jadi riwayat motor sulit dicari. Dua pemakai:
        - **Mekanik:** mencatat pekerjaan
        - **Pemilik:** melihat pendapatan
        ## Yang dibangun
        Aplikasi catatan servis untuk satu bengkel motor
        **Alur mekanik**
        1. Mekanik mencari nomor polisi.
        2. Mekanik mencatat pekerjaan dan suku cadangnya.
        3. Pelanggan membayar:
        - **Tunai:** kembalian dihitung otomatis.
        - **Transfer:** ditandai lunas setelah dicek.
        **Alur pemilik**
        - Melihat pendapatan harian.
        ## Keputusan
        - **Satu bengkel dulu**
        - **Dipakai di tablet:** layarnya cukup besar untuk tangan yang kotor.
        - **Riwayat per nomor polisi**
        - **Tunai dan transfer**
        - **Data tersimpan online:** tetap aman kalau tablet rusak.
        - **Nota dikirim lewat WhatsApp**
        - **Tanpa stok suku cadang**
        - **Pendapatan harian untuk pemilik**
        ## Asumsi
        - **Project baru dari nol:** foldernya masih kosong.
        - **Semua mekanik berbagi satu akun**
        - **Butuh internet:** mencatat saat offline tidak masuk versi pertama.
        - **Harga diisi manual:** setiap pekerjaan berbeda, jadi daftar harga tetap baru dibuat kalau pemilik memintanya.
        - Pengingat servis berikutnya belum dibuat karena pemilik tidak menyebutkannya dan pelanggan belum tentu mau dihubungi.
        - **Bahasa Indonesia saja**
        - **Tanpa pajak dan diskon:** pemilik tidak menyebutkannya.
        ## Tidak termasuk
        - Banyak bengkel
        - **Stok suku cadang:** tetap di buku.
        - Pembayaran kartu
        - Jadwal mekanik
        ## Masih terbuka
        - **Nomor WhatsApp pengirim nota:** nomor bengkel atau nomor pemilik.
        """
    private static let bigGrillNote = """
        ## Keputusan
        - **Catatan bentrok disimpan dua-duanya**
        - **Nota lama tidak berubah:** harga disalin saat nota dibuat.
        - **Hapus catatan hanya oleh pemilik:** catatan ditandai batal beserta alasannya, supaya pekerjaan tidak hilang tanpa jejak.
        - **Backend kecil di internet.** Menyimpan data dan mengirim nota.
        ## Risiko
        - Kalau layanan online gangguan, bengkel kembali ke buku tulis. Catatannya dimasukkan ulang nanti.
        - **Akun bersama:** tidak terlihat mekanik mana yang mencatat.
        - **Nomor polisi salah ketik:** riwayatnya terpisah.
        ## Masih terbuka
        - **Batas hari pendapatan:** usulan pukul 00.00.
        - Motor yang ganti pemilik tetap memakai riwayat lama?
        """

    /// Three questions waiting: one picked, one typed, one with an option longer than its row.
    private static var questionDemo: AppModel {
        let asked = treeQuestions
        let adapter = FakeAdapter { _ in
            [.init(event: .finished(.conversation(reply: "Tiga hal dulu supaya arahnya jelas.",
                                                  draft: brainstormNote, questions: asked)))]
        }
        let job = Job(project: "toko", title: "Aplikasi kasir", request: "Saya punya ide aplikasi kasir.",
                      workflow: Workflow.builtIns[0])
        let runner = JobRunner(job: job, adapters: [.claude: adapter], slots: AgentSlots(), operations: FakeOperations())
        runner.send(.start)
        let model = AppModel(runners: [runner])
        model.setAnswers([0: .option("Kasir"), 2: .own("Dari mesin kasir lama")], to: asked,
                         jobID: runner.id, stageID: "brainstorm")
        return model
    }

    /// Reading files for the first questions.
    private static var brainstormWorking: AppModel {
        let adapter = FakeAdapter { _ in
            [.init(event: .activity("Membaca README.md")),
             .init(delay: .seconds(600), event: .finished(.conversation(reply: "", draft: "", questions: [])))]
        }
        let job = Job(project: "toko", title: "Aplikasi kasir", request: "Saya punya ide aplikasi kasir.",
                      workflow: Workflow.builtIns[0])
        let runner = JobRunner(job: job, adapters: [.claude: adapter], slots: AgentSlots(), operations: FakeOperations())
        runner.send(.start)
        return AppModel(runners: [runner])
    }

    private static var brainstormChat: AppModel {
        let reply = "Dua hal sudah jelas:\n- **Kasir** memakai layar transaksi\n- Rekap dihitung otomatis\n\nSaya membaca `README.md`, dan perintahnya:\n```\nnpm run dev\n```"
        let next = [treeQuestions[2]]
        let adapter = FakeAdapter { request in
            [.init(event: .finished(.conversation(reply: request.message == nil ? "Siapa yang memakainya?" : reply,
                                                  draft: brainstormNote, questions: request.message == nil ? [] : next)))]
        }
        let job = Job(project: "toko", title: "Aplikasi kasir", request: "Saya punya ide aplikasi kasir.",
                      workflow: Workflow.builtIns[0])
        let runner = JobRunner(job: job, adapters: [.claude: adapter], slots: AgentSlots(), operations: FakeOperations())
        runner.send(.start)
        let model = AppModel(runners: [runner])
        Task {
            await runner.waitUntilIdle()
            runner.say("Siapa yang memakainya?\nKasir pagi dan malam", stageID: "brainstorm")
            await runner.waitUntilIdle()
            model.showsChat = true
        }
        return model
    }

    /// Brainstorm after one reply from the owner: answered without new questions, or still being answered.
    private static func brainstormTalk(answered: Bool) -> AppModel {
        let adapter = FakeAdapter { request in
            [.init(delay: request.message == nil || answered ? .zero : .seconds(600),
                   event: .finished(.conversation(reply: request.message == nil ? "Siapa yang memakainya?" : "Semua sudah jelas. Anda bisa lanjut.",
                                                  draft: brainstormNote, questions: [])))]
        }
        let job = Job(project: "toko", title: "Aplikasi kasir", request: "Saya punya ide aplikasi kasir.",
                      workflow: Workflow.builtIns[0])
        let runner = JobRunner(job: job, adapters: [.claude: adapter], slots: AgentSlots(), operations: FakeOperations())
        runner.send(.start)
        Task {
            while runner.thinking.contains("brainstorm") || runner.drafts["brainstorm"] == nil {
                try? await Task.sleep(for: .milliseconds(20))
            }
            runner.say("Kasir.", stageID: "brainstorm")
        }
        return AppModel(runners: [runner])
    }

    /// A document without numbered points, with a comment on the whole document.
    private static var plainDocument: AppModel {
        let sample = demo(selecting: "Tombol login mati").selected!.job
        var job = Job(project: "nail", title: sample.title, request: sample.request, workflow: sample.workflow)
        _ = job.apply(.start)
        _ = job.apply(.documentReady(stageID: "cari-penyebab", text: sample.documents["cari-penyebab"] ?? ""))
        let runner = JobRunner(job: job, adapters: [:], slots: AgentSlots(), operations: FakeOperations())
        runner.comment(onSection: "", text: "Sebutkan sejak versi berapa.", stageID: "cari-penyebab")
        return AppModel(runners: [runner])
    }

    /// A spec waiting for the owner, with one saved comment.
    private static var specReview: AppModel {
        let sample = demo(selecting: "Pembayaran QRIS").runners[0].job
        var job = Job(project: "nail", title: sample.title, request: sample.request, workflow: sample.workflow)
        _ = job.apply(.start)
        for id in ["brainstorm", "grill"] {
            _ = job.apply(.conversationAccepted(stageID: id, draft: sample.documents[id] ?? ""))
        }
        _ = job.apply(.documentReady(stageID: "spec", text: sample.documents["spec"] ?? ""))
        let runner = JobRunner(job: job, adapters: [:], slots: AgentSlots(), operations: FakeOperations())
        runner.comment(onSection: "S1 Login", text: "Kasir tetap masuk setelah app ditutup.", stageID: "spec")
        return AppModel(runners: [runner])
    }

    /// A ticket plan waiting for the owner, with one saved comment.
    private static var planReview: AppModel {
        let sample = demo(selecting: "Pembayaran QRIS").runners[0].job
        var job = Job(project: "nail", title: sample.title, request: sample.request, workflow: sample.workflow)
        _ = job.apply(.start)
        for id in ["brainstorm", "grill"] {
            _ = job.apply(.conversationAccepted(stageID: id, draft: sample.documents[id] ?? ""))
        }
        _ = job.apply(.documentReady(stageID: "spec", text: sample.documents["spec"] ?? ""))
        _ = job.apply(.approved(stageID: "spec"))
        _ = job.apply(.skipped(stageID: "desain-ui"))
        _ = job.apply(.ticketsProposed(sample.tickets.map {
            Ticket(id: $0.id, title: $0.title, body: $0.body, doneWhen: $0.doneWhen, covers: $0.covers, dependsOn: $0.dependsOn,
                   isScreen: $0.isScreen)
        }, specPoints: ["S1", "S2", "S3", "S4"]))
        let runner = JobRunner(job: job, adapters: [:], slots: AgentSlots(), operations: FakeOperations())
        runner.comment(onTicket: job.tickets[0], text: "Kasir tetap masuk setelah app ditutup.")
        return AppModel(runners: [runner])
    }

    /// A design waiting for the owner, with two comments pinned to its elements.
    private static var designReview: AppModel {
        let model = demo(selecting: "Kasir di ponsel")
        model.selected?.comment(on: ("body > main:nth-of-type(1) > section:nth-of-type(2) > svg:nth-of-type(1)", "Gambar: Kode QR"),
                                screenID: "bayar", text: "QR terlalu kecil dan nominalnya salah.", stageID: "desain-ui")
        model.selected?.comment(on: ("body > main:nth-of-type(1) > button:nth-of-type(1)", "Tombol: Cek status pembayaran"),
                                screenID: "bayar", text: "Teksnya kurang kontras.", stageID: "desain-ui")
        return model
    }

    private static func themed(_ theme: DesignTheme) -> AppModel {
        let model = demo(selecting: "Kasir di ponsel")
        model.selected?.setTheme(theme)
        return model
    }

    /// Desain project nyata yang sudah disetujui, dibuka lagi untuk mengganti temanya.
    private static var approvedDesign: AppModel {
        let model = folderJob(.approved)
        if let runner = model.selected {
            runner.setTheme(DesignTheme.presets[2].theme)
            model.toggleStage(Stage.designID, jobID: runner.id)
        }
        return model
    }

    /// A demo job with one finished stage reopened from the rail.
    private static func reopened(_ title: String, _ stageID: String) -> AppModel {
        let model = demo(selecting: title)
        if let job = model.selected?.job { model.toggleStage(stageID, jobID: job.id) }
        return model
    }

    /// All four demo jobs with "Butuh Anda" selected.
    private static var attentionDemo: AppModel {
        let model = AppModel.demo(speed: 0)
        model.select(.attention)
        return model
    }

    private static var jobsDemo: AppModel {
        let model = AppModel.demo(speed: 0)
        model.showJobs()
        return model
    }

    /// The owner's very first job: no example jobs and no folder yet.
    private static var firstForm: AppModel {
        let model = AppModel.owner()
        model.beginNewJob()
        model.newJobText = "Tombol login tidak bisa ditekan"
        return model
    }

    /// The new-job form with a request already typed, so the 400 ms suggestion appears
    /// during the snapshot's settle time.
    private static var newJobForm: AppModel {
        let model = AppModel.demo(speed: 0)
        model.newJobText = "Tombol login error waktu diklik dan tidak bisa ditekan lagi"
        model.newJobProject = "nail"
        return model
    }

    /// Folder contoh di tempat sementara, dibuat ulang setiap foto.
    private static func sampleFolder(_ use: String) -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "nail-foto/\(ProcessInfo.processInfo.processIdentifier)/\(use)/kasir")
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private static var folderForm: AppModel {
        let model = AppModel.demo(speed: 0)
        _ = model.addFolder(sampleFolder("baru"))
        model.newJobText = "App untuk mencatat penjualan harian di toko"
        return model
    }

    private static var themedForm: AppModel {
        let model = folderForm
        model.newJobTheme = DesignTheme.presets[1].theme
        return model
    }

    /// Setiap foto memiliki foldernya sendiri, karena semua contoh dibuat sebelum foto pertama.
    private static var folderCount = 0

    private enum FolderState { case plan, conflict, working, design, approved }

    /// Pekerjaan nyata tanpa agent, supaya fotonya tidak memakai kuota.
    private static func folderJob(_ state: FolderState) -> AppModel {
        folderCount += 1
        let folder = sampleFolder("\(state)-\(folderCount)")
        var job = Job(project: "kasir", title: "Catat penjualan", request: "Catat penjualan harian.",
                      workflow: Workflow.builtIns[0], folder: folder.path)
        _ = job.apply(.start)
        _ = job.apply(.conversationAccepted(stageID: "brainstorm", draft: brainstormNote))
        _ = job.apply(.conversationAccepted(stageID: "grill", draft: grillNote))
        if state != .working {
            _ = job.apply(.documentReady(stageID: "spec", text: specNote))
            _ = job.apply(.approved(stageID: "spec"))
        }
        if state == .design {
            // Jumlah dan panjang nama seperti hasil Claude untuk aplikasi yang besar.
            let names = ["Masuk kasir (PIN)", "Pesanan (kasir)", "Bayar tunai", "Bayar QRIS (menunggu)",
                         "Transaksi hari ini – batalkan transaksi", "Laporan harian & menu terlaris (pemilik)", "Atur menu", "Atur kasir"]
            let html = "<body style='font:16px sans-serif;margin:24px'><h1>Pesanan</h1><p>Matcha Latte Rp22.000</p></body>"
            _ = job.apply(.designReady(stageID: "desain-ui", text: "## Layar\n\nDelapan layar.", screens: names.enumerated().map {
                DesignScreen(id: "layar-\($0.offset)", name: $0.element, html: html, isWide: true)
            }))
        } else if state != .working {
            if state == .approved {
                _ = job.apply(.designReady(stageID: "desain-ui", text: "## Layar\n\nDua layar.", screens: DemoDesign.screens(revised: true)))
                _ = job.apply(.approved(stageID: "desain-ui"))
            } else {
                _ = job.apply(.skipped(stageID: "desain-ui"))
            }
            _ = job.apply(.ticketsProposed([
                Ticket(id: "T01", title: "Layar catat penjualan", body: "Form dan daftar dengan data tiruan.", doneWhen: ["Form bisa diisi"], isScreen: true),
                Ticket(id: "T02", title: "Simpan penjualan", body: "Ganti data tiruan dengan data asli.", dependsOn: ["T01"]),
                Ticket(id: "T03", title: "Total harian", dependsOn: ["T02"]),
            ], specPoints: []))
        }
        let runner = JobRunner(job: job, adapters: [:], slots: AgentSlots(), operations: FakeOperations())
        runner.syncFiles()
        if state == .conflict {
            try? Data("Diubah di editor".utf8).write(to: folder.appending(path: "docs/ai/catat-penjualan/03-spec.md"))
            runner.syncFiles()
        }
        let model = AppModel(runners: [runner])
        model.select(.job(runner.id))
        return model
    }

    // MARK: - Develop

    private static func setupJob(_ readiness: Readiness? = nil, trial: Bool = false, emptyFolder: Bool = false) -> AppModel {
        let model = folderJob(.plan), runner = model.runners[0], path = runner.job.folder ?? ""
        if !emptyFolder { try? Data("{}".utf8).write(to: URL(filePath: path).appending(path: "package.json")) }
        model.setups[runner.id] = readiness ?? .needsProfile(nodeProfile)
        if trial {
            model.trials[path] = .done(passed: false, message: "Tes project ini sudah gagal sebelum ada perubahan.",
                                       output: "> kasir@1.0.0 test\n> node --test\n\n✖ menghitung total\n  Expected 15000, got 14000\n\n1 gagal, 11 lulus")
        }
        return model
    }

    private static var nodeProfile: ProjectProfile {
        ProjectProfile(setup: "npm ci", test: "npm test", run: "npm run dev", sites: ["registry.npmjs.org"], copiedFiles: [".env"])
    }

    private static func setupCard(_ width: CGFloat) -> some View {
        let model = setupJob()
        return ProjectSetupCard(model: model, runner: model.runners[0], readiness: .needsProfile(nodeProfile), showsDetails: true)
            .frame(width: width).padding(32).background(Theme.base).foregroundStyle(Theme.text)
    }

    private static let changes = [FileChange(path: "src/kasir.js", kind: .modified), FileChange(path: "src/layar/penjualan/daftar-penjualan-harian.js", kind: .added),
                                  FileChange(path: "test/kasir.test.js", kind: .added), FileChange(path: "src/lama.js", kind: .deleted)]

    private static func diff(_ path: String) -> String {
        switch path {
        case "src/kasir.js": """
            @@ -1,6 +1,7 @@
             export function total(items) {
            -  return items.length * 1000
            +  const subtotal = items.reduce((sum, item) => sum + item.harga * item.jumlah, 0)
            +  return subtotal
             }
            @@ -20,2 +21,2 @@
             // akhir
            """
        case "src/lama.js": "@@ -1 +0,0 @@\n-lama"
        default: "@@ -0,0 +1,14 @@\n" + String(repeating: "+baris\n", count: 14)
        }
    }

    private static func ticketChanges(_ width: CGFloat) -> some View {
        TicketChangesView(changes: changes) { diff($0) }
            .frame(width: width).padding(32).background(Theme.base).foregroundStyle(Theme.text)
    }

    /// App yang sudah menyala, untuk foto layar Coba.
    private struct RunningApp: JobOperations {
        func launch(_ job: Job) async -> Result<LaunchedApp, AgentFailure> {
            let (lines, line) = AsyncStream.makeStream(of: String.self), (address, found) = AsyncStream.makeStream(of: URL.self)
            for text in ["> kasir@1.0.0 dev", "> vite", "", "  Local: http://localhost:5173/"] { line.yield(text) }
            if let url = URL(string: "http://localhost:5173/") { found.yield(url) }
            return .success(LaunchedApp(lines: lines, address: address) { line.finish() })
        }
    }

    private enum RealState { case running, interrupted, quota, tryOut, merge(String?) }

    /// Ticket pekerjaan nyata di berbagai keadaan, tanpa agent dan tanpa git.
    private static func realTicket(_ state: RealState) -> AppModel {
        var job = folderJob(.plan).runners[0].job
        let stages = job.workflow.stages.filter(\.kind.isPerTicket)
        _ = job.apply(.approved(stageID: "ticket"))
        _ = job.apply(.gitPrepared(JobGit(target: "main", base: "a", branch: "nail/catat-penjualan")))
        func record(_ id: String) {
            _ = job.apply(.ticketRecorded(ticketID: id, git: TicketGit(branch: "nail/\(id)", base: "a", head: "b"), changes: changes,
                                          tests: TestRun(command: "npm test", passed: true, output: "12 tes lulus"),
                                          suggestions: ["Pisahkan perhitungan total ke file sendiri."]))
        }
        var selection: AppModel.Selection?
        switch state {
        case .running:
            advance(&job, "T01", stages, through: 0)
            record("T01")
            _ = job.apply(.ticketStarted(ticketID: "T01", stageID: stages[1].id))
        case .interrupted:
            _ = job.apply(.ticketStarted(ticketID: "T01", stageID: stages[0].id))
            record("T01")
            _ = job.apply(.ticketFailed(ticketID: "T01", .interrupted))
        case .quota:
            _ = job.apply(.ticketStarted(ticketID: "T01", stageID: stages[0].id))
            _ = job.apply(.ticketFailed(ticketID: "T01", .quotaExceeded))
        case .tryOut, .merge:
            for ticket in job.tickets {
                record(ticket.id)
                merge(&job, ticket.id, stages, findings: [])
            }
            _ = job.apply(.combinedTestsFinished(CombinedTests(passed: true, summary: "Semua tes lulus")))
        }
        if case .merge(let problem) = state {
            for stage in job.workflow.stages where job.stageStatus[stage.id] != .done { _ = job.apply(.approved(stageID: stage.id)); _ = job.apply(.skipped(stageID: stage.id)) }
            if let problem {
                _ = job.apply(.mergeConfirmed)
                _ = job.apply(.mergeStopped(problem))
            }
        }
        let runner = JobRunner(job: job, adapters: [:], slots: AgentSlots(), operations: RunningApp())
        if case .tryOut = state { Task { _ = await runner.launch() } }
        let model = AppModel(runners: [runner])
        switch state {
        case .running, .interrupted: selection = .ticket(job: runner.id, id: "T01")
        default: selection = .job(runner.id)
        }
        if let selection { model.select(selection) }
        return model
    }

    private static var workflowEditor: AppModel {
        let model = AppModel.demo(speed: 0)
        model.select(.workflows)
        return model
    }

    private static var staffedEditor: AppModel {
        let model = AppModel.demo(speed: 0)
        model.team[4].model = "sonnet"
        model.openStage("test", in: "fitur-baru")
        return model
    }

    private static var unstaffedEditor: AppModel {
        let model = AppModel.demo(speed: 0)
        model.workflows[2].stages[1].roleID = nil
        model.openStage("test", in: "perubahan-kecil")
        return model
    }

    /// Rincian ticket yang dipegang QA dengan model sendiri.
    private static var staffedTicket: AppModel {
        let model = realTicket(.running)
        var team = Role.builtIns
        team[4].model = "sonnet"
        if let runner = model.runners.first { try? runner.editWorkflow(runner.job.workflow.staffed(by: team)) }
        return model
    }

    private static func teamDemo(_ team: [Role] = Role.builtIns) -> AppModel {
        let model = AppModel.demo(speed: 0)
        model.team = team
        model.select(.team)
        return model
    }

    /// Semua tahap dipegang peran bernama panjang.
    private static var longRoleJob: AppModel {
        let model = AppModel.demo(speed: 0)
        let team = Role.builtIns.map { role in
            var role = role
            role.name = "Penanggung jawab keamanan"
            return role
        }
        if let runner = model.runners.first { try? runner.editWorkflow(runner.job.workflow.staffed(by: team)) }
        return model
    }

    /// Peran baru tanpa tahap, nama yang panjang, dan cara kerja yang panjang.
    private static func teamPage(_ id: String) -> some View {
        var team = Role.builtIns
        team[4].name = "Penanggung jawab keamanan dan mutu"
        team[4].model = "claude-opus-5-6"
        team[4].way = Array(repeating: Role.builtIns[4].way, count: 40).joined(separator: "\n")
        team.append(Role(id: "baru", name: "Peran baru", symbol: "person", way: ""))
        return TeamScreen(model: teamDemo(team), selecting: id).background(Theme.base).foregroundStyle(Theme.text)
    }

    /// An invalid workflow loaded in the editor: Review sits before Develop.
    private static var invalidWorkflowEditor: AppModel {
        let model = AppModel.demo(speed: 0)
        var draft = WorkflowDraft(Workflow.builtIns[0])
        draft.move("review", to: 0)
        model.workflows[0] = draft.workflow
        model.select(.workflows)
        return model
    }

    /// A document stage waiting for approval; shown wide even at 1000x640.
    private static var documentApproval: AppModel {
        var job = Job(project: "nail", title: "Pembayaran QRIS",
                      request: "Tambahkan pembayaran QRIS di halaman bayar.",
                      workflow: Workflow.builtIns[0])
        _ = job.apply(.start)
        _ = job.apply(.conversationAccepted(stageID: "brainstorm", draft: brainstormNote))
        _ = job.apply(.conversationAccepted(stageID: "grill", draft: grillNote))
        _ = job.apply(.documentReady(stageID: "spec", text: specNote))
        let runner = JobRunner(job: job, adapters: [:], slots: AgentSlots(), operations: FakeOperations())
        let model = AppModel(runners: [runner])
        model.select(.job(runner.id))
        return model
    }

    /// Twenty tickets waiting for the owner, to prove "Butuh Anda" scrolls at 1000x640.
    private static var attentionCrowded: AppModel {
        let runners = (1...20).map { number -> JobRunner in
            var job = Job(project: "toko", title: String(format: "Pekerjaan %02d", number),
                          request: "Perbaiki bagian \(number).", workflow: Workflow.builtIns[2])
            _ = job.apply(.start)
            _ = job.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
            _ = job.apply(.ticketFailed(ticketID: "T01", .interrupted))
            return JobRunner(job: job, adapters: [:], slots: AgentSlots(), operations: FakeOperations())
        }
        let model = AppModel(runners: runners)
        model.select(.attention)
        return model
    }

    private static var paletteDemo: AppModel {
        let model = AppModel.demo(speed: 0)
        model.showsPalette = true
        return model
    }

    private static var dashboardDemo: AppModel {
        let model = AppModel.demo(speed: 0)
        model.select(.dashboard)
        return model
    }

    private static var storeProblemDemo: AppModel {
        let model = AppModel.demo(speed: 0, storeProblem: "Data Nail tidak bisa dibuka: SQLite error 26: file is not a database. Perubahan tidak akan disimpan.")
        model.select(.dashboard)
        return model
    }

    private static var storeProblemsDemo: AppModel {
        let model = AppModel.demo(speed: 0, storeProblem: [
            "Pekerjaan lama sudah masuk, tetapi file lamanya belum bisa dipindah ke cadangan.",
            "2 file pekerjaan lama tidak bisa dibaca dan dibiarkan di tempatnya.",
            "3 pekerjaan punya versi lebih baru dari Nail lama.",
            "Data Nail tidak bisa dibuka: SQLite error 11: database disk image is malformed - while executing `SELECT * FROM job ORDER BY createdAt`. Perubahan tidak akan disimpan.",
        ].joined(separator: "\n"))
        model.select(.dashboard)
        return model
    }

    private static var timelineDemo: AppModel {
        let model = AppModel.demo(speed: 0)
        model.away = DateInterval(start: Date().addingTimeInterval(-3000), end: Date().addingTimeInterval(60))
        model.select(.timeline)
        return model
    }

    /// Dua pekerjaan yang belum dimulai; satu sudah punya jadwal.
    private static var scheduleDemo: AppModel {
        let model = AppModel.demo(speed: 0)
        for title in ["Promo akhir tahun", "Kirim ulang struk"] {
            model.prepareSchedule(project: "toko", title: title, request: title, workflow: Workflow.builtIns[2])
        }
        let first = model.schedulables.prefix(1)
        let picks = model.schedulePicks
        model.schedule(Array(first), at: Date().addingTimeInterval(26 * 3600))
        model.schedulePicks = picks
        return model
    }

    private static var emptySchedule: AppModel {
        let model = AppModel.demo(speed: 0)
        model.select(.schedule)
        return model
    }

    private static var settingsDemo: AppModel {
        let model = AppModel.demo(speed: 0)
        model.select(.settings)
        return model
    }

    private static let cloudDone = CloudStatus.upToDate(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 12, minute: 3))!)
    private static let cloudRejected = CloudStatus.failed("new row for relation \"messages\" violates check constraint \"messages_text_check\"")

    /// Hanya statusnya yang diisi; `cloud` tetap nil, jadi jaringan dan Keychain tidak dibuka.
    private static func cloudDemo(_ status: CloudStatus) -> AppModel {
        let model = settingsDemo
        model.cloudStatus = status
        if case .signedOut = status { return model }
        model.cloudUser = CloudUser(id: UUID(), email: "pemilik@example.com")
        return model
    }

    private static var notStarted: AppModel {
        let model = scheduleDemo
        model.toasts = []
        if let start = model.scheduled.first { model.select(.job(start.jobID)) }
        return model
    }

    /// Rinci T02: gagal Review sekali, lalu lulus. T03 menunggu izin.
    private static var activityDemo: AppModel {
        let model = AppModel.demo(speed: 0)
        model.select(.ticket(job: model.runners[0].id, id: "T02"))
        return model
    }

    /// Jeda panjang, supaya agentnya masih bekerja saat difoto.
    private static var menuBarDemo: AppModel {
        AppModel(runners: DemoData.runners(speed: 30))
    }

    private static func screen(_ model: AppModel) -> some View {
        RootView(model: model)
            .background(Theme.base)
            .foregroundStyle(Theme.text)
    }

    static func write(to directory: URL, only: String? = nil) throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // Berselang-seling, supaya layar yang berat terbagi rata.
        let part = only?.split(separator: "/").compactMap { Int($0) } ?? []
        let chosen = if part.count == 2, part[1] > 0, (1...part[1]).contains(part[0]) {
            cases.enumerated().filter { $0.offset % part[1] == part[0] - 1 }.map(\.element)
        } else {
            cases.filter { only == nil || $0.name.hasPrefix(only!) }
        }
        // Salah ketik tidak boleh tampak berhasil.
        guard !chosen.isEmpty else { throw CocoaError(.featureUnsupported) }
        for item in chosen {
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
    /// A feature job frozen mid-work: T01 is in Test and T02 is in Develop, so the rail
    /// and ticket rows show live stages without a background run changing the photo.
    static var frozenFeature: AppModel {
        let runner = JobRunner(job: frozenFeatureJob, adapters: [:],
                               slots: AgentSlots(), operations: FakeOperations())
        let model = AppModel.demo(speed: 0)
        if let index = model.runners.firstIndex(where: { $0.job.title == "Pembayaran QRIS" }) {
            model.runners[index] = runner
        }
        model.select(.job(runner.id))
        return model
    }

    static var frozenFeatureJob: Job {
        var job = featureThroughTickets([Ticket(id: "T01", title: "Login", covers: ["S1"]),
                                         Ticket(id: "T02", title: "Bayar", covers: ["S2"]),
                                         Ticket(id: "T03", title: "Laporan", covers: ["S3"]),
                                         Ticket(id: "T04", title: "Rekap harian", covers: ["S4"], dependsOn: ["T02"])],
                                        specPoints: ["S1", "S2", "S3", "S4"])
        _ = job.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
        _ = job.apply(.workFinished(ticketID: "T01", stageID: "develop"))
        _ = job.apply(.ticketStarted(ticketID: "T01", stageID: "test"))
        _ = job.apply(.ticketStarted(ticketID: "T02", stageID: "develop"))
        return job
    }

    /// A ticket plan that cannot be approved: T01 waits for a ticket that does not exist,
    /// and S3 has no ticket.
    static var brokenPlan: AppModel {
        var job = Job(project: "nail", title: "Pembayaran QRIS",
                      request: "Tambahkan pembayaran QRIS di halaman bayar.",
                      workflow: Workflow.builtIns[0])
        _ = job.apply(.start)
        _ = job.apply(.conversationAccepted(stageID: "brainstorm", draft: brainstormNote))
        _ = job.apply(.conversationAccepted(stageID: "grill", draft: grillNote))
        _ = job.apply(.documentReady(stageID: "spec", text: specNote))
        _ = job.apply(.approved(stageID: "spec"))
        _ = job.apply(.skipped(stageID: "desain-ui"))
        _ = job.apply(.ticketsProposed([
            Ticket(id: "T01", title: "Login", body: "Form login dan sesi kasir.",
                   covers: ["S1"], dependsOn: ["T09"]),
            Ticket(id: "T02", title: "Bayar", body: "Nominal, QRIS, dan struk.",
                   covers: ["S2"], dependsOn: ["T01"]),
        ], specPoints: ["S1", "S2", "S3"]))
        let runner = JobRunner(job: job, adapters: [:], slots: AgentSlots(), operations: FakeOperations())
        return AppModel(runners: [runner])
    }

    /// T01 failed Test three times, so it needs the owner and has findings.
    static var needsOwnerTicket: AppModel {
        var job = featureThroughTickets([Ticket(id: "T01", title: "Login", covers: ["S1"]),
                                         Ticket(id: "T02", title: "Bayar", covers: ["S2"])],
                                        specPoints: ["S1", "S2"])
        for _ in 1...3 {
            _ = job.apply(.ticketStarted(ticketID: "T01", stageID: "develop"))
            _ = job.apply(.workFinished(ticketID: "T01", stageID: "develop"))
            _ = job.apply(.ticketStarted(ticketID: "T01", stageID: "test"))
            _ = job.apply(.checkFinished(ticketID: "T01", stageID: "test", passed: false,
                                         findings: ["Label harga terpotong di layar sempit"]))
        }
        let runner = JobRunner(job: job, adapters: [:], slots: AgentSlots(), operations: FakeOperations())
        let model = AppModel(runners: [runner])
        model.select(.ticket(job: runner.id, id: "T01"))
        return model
    }

    /// A live permission request, parked until it is answered.
    static var permissionDemo: AppModel { permission(.command("npm install chart-lib")) }

    static func permission(_ ask: PermissionAsk) -> AppModel {
        let job = Job(project: "nail", title: "Pembayaran QRIS",
                      request: "Tambahkan pembayaran QRIS di halaman bayar.",
                      workflow: Workflow.builtIns[2])
        let adapter = FakeAdapter { request in
            guard request.stage.kind == .work else { return [] }
            return [.init(delay: .milliseconds(40),
                          event: .permission(id: UUID(), ask)),
                    .init(event: .finished(.work(changedFiles: ["Sources/Laporan.swift"])))]
        }
        let runner = JobRunner(job: job, adapters: [.claude: adapter],
                               slots: AgentSlots(), operations: FakeOperations())
        runner.send(.start)
        return AppModel(runners: [runner])
    }

    /// Advances a feature job to an approved ticket list and returns it with every ready
    /// ticket scheduled at Develop.
    static func featureThroughTickets(_ tickets: [Ticket], specPoints: [String]) -> Job {
        var job = Job(project: "nail", title: "Pembayaran QRIS",
                      request: "Tambahkan pembayaran QRIS di halaman bayar.",
                      workflow: Workflow.builtIns[0])
        _ = job.apply(.start)
        _ = job.apply(.conversationAccepted(stageID: "brainstorm", draft: brainstormNote))
        _ = job.apply(.conversationAccepted(stageID: "grill", draft: grillNote))
        _ = job.apply(.documentReady(stageID: "spec", text: specNote))
        _ = job.apply(.approved(stageID: "spec"))
        _ = job.apply(.documentReady(stageID: "desain-ui", text: uiNote))
        _ = job.apply(.approved(stageID: "desain-ui"))
        _ = job.apply(.ticketsProposed(tickets, specPoints: specPoints))
        _ = job.apply(.approved(stageID: "ticket"))
        return job
    }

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

    /// Dua puluh ticket yang saling menunggu, di setiap status kartu kru.
    static let chained: AppModel = {
        let waits = ["T09": ["T05"], "T10": ["T05"], "T11": ["T06"], "T12": ["T06", "T07"], "T13": ["T08"],
                     "T14": ["T13"], "T17": ["T16"]]
        let plan = crowdedTickets.map { ticket in
            Ticket(id: ticket.id, title: ticket.title, dependsOn: waits[ticket.id] ?? [])
        }
        var job = featureThroughTickets(plan, specPoints: [])
        let stages = job.workflow.stages.filter { $0.kind.isPerTicket }
        for id in ["T01", "T02", "T03", "T04", "T05", "T18", "T19"] { merge(&job, id, stages, findings: []) }
        _ = job.apply(.ticketCancelled(ticketID: "T20"))
        _ = job.apply(.ticketStarted(ticketID: "T06", stageID: "develop"))
        failThreeTimes(&job, "T07")
        advance(&job, "T08", stages, through: 1)
        _ = job.apply(.ticketStarted(ticketID: "T08", stageID: "review"))
        advance(&job, "T09", stages, through: 0)
        _ = job.apply(.ticketStarted(ticketID: "T09", stageID: "test"))
        advance(&job, "T15", stages, through: 0)
        _ = job.apply(.ticketStarted(ticketID: "T16", stageID: "develop"))
        _ = job.apply(.ticketFailed(ticketID: "T16", .quotaExceeded))
        return shown(job)
    }()

    /// Tetes di setiap suasana, dalam ukuran terbesar dan terkecilnya.
    static var tetes: some View {
        HStack(spacing: 20) {
            ForEach([Mood.idle, .working, .waiting, .done, .failed], id: \.self) { mood in
                VStack(spacing: 70) {
                    Tetes(mood, size: 160)
                    Tetes(mood, size: 72)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(40)
        .frame(maxHeight: .infinity)
        .background(Theme.base)
    }

    /// Gerak Tetes sebagai rangkaian gambar: tiap suasana, saat jatuh, dan saat berganti suasana.
    private static var tetesFrames: some View {
        VStack(spacing: 10) {
            ForEach([Mood.idle, .working, .waiting, .done, .failed], id: \.self) { mood in
                strip(mood == .idle ? 0.55 : 0.12) { TetesFrame(mood: mood, time: $0, size: $1) }
            }
            strip(0.12) { TetesFrame(mood: .idle, time: $0, size: $1, enter: $0) }
            strip(0.08) { TetesFrame(mood: .waiting, time: $0, size: $1, from: .working) }
            strip(0.08) { TetesFrame(mood: .failed, time: $0, size: $1, from: .working) }
            strip(0.08) { TetesFrame(mood: .idle, time: $0, size: $1, from: .failed) }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.base)
    }
    private static func strip(_ step: Double, _ frame: @escaping (Double, CGFloat) -> TetesFrame) -> some View {
        HStack(spacing: 4) {
            ForEach(0..<10, id: \.self) { i in frame(Double(i) * step, i < 5 ? 100 : 72).frame(maxWidth: .infinity) }
        }
        .frame(height: 130)
    }

    /// Semua huruf piksel dalam dua ukuran yang dipakai.
    private static var pixelLetters: some View {
        let letters = PixelFont.characters.sorted().filter { $0 != " " }
        let lines = stride(from: 0, to: letters.count, by: 26).map { String(letters[$0..<min($0 + 26, letters.count)]) }
        return VStack(alignment: .leading, spacing: 10) {
            ForEach([3, 2.5] as [CGFloat], id: \.self) { dot in
                ForEach(lines, id: \.self) { line in
                    if let layout = PixelFont.layout(line) { PixelText(line, layout: layout, dot: dot, font: .nail(28, .bold)) }
                }
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.base)
    }

    /// Nama pendek, tepat 24 huruf, lebih panjang, dan beremoji; lebar lalu sempit.
    private static var pixelTitles: some View {
        HStack(alignment: .top, spacing: 40) {
            ForEach([700, 300] as [CGFloat], id: \.self) { width in
                VStack(alignment: .leading, spacing: 24) {
                    ForEach(["Aplikasi kasir", "Laporan penjualan harian", "Laporan penjualan harian untuk pemilik", "Kasir ☕"], id: \.self) { title in
                        VStack(alignment: .leading, spacing: 2) {
                            PixelTitle(title, .page)
                            Text("Teks di bawah judul").font(.nail(14)).foregroundStyle(Theme.secondary)
                        }
                    }
                }
                .frame(width: width, alignment: .leading)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.base)
        .foregroundStyle(Theme.text)
    }

    /// Nama terpanjang yang masih piksel, di samping tombol "Ubah alur".
    private static var longestPixelTitle: AppModel {
        var job = frozenFeatureJob
        job.title = "Laporan penjualan harian"
        return shown(job)
    }

    static var longTitle: AppModel {
        var job = Job(project: "nail", title: "Pindahkan seluruh pembayaran lama ke penyedia baru tanpa menghentikan layanan pelanggan",
                      request: "x", workflow: Workflow.builtIns[0])
        _ = job.apply(.start)
        _ = job.apply(.conversationAccepted(stageID: "brainstorm", draft: "# Ide"))
        _ = job.apply(.conversationAccepted(stageID: "grill", draft: "# Grill"))
        _ = job.apply(.stageFailed(stageID: "spec", .notInstalled))
        return shown(job)
    }

    static var needsOwnerCrew: AppModel {
        var job = frozenFeatureJob
        failThreeTimes(&job, "T03")
        return shown(job)
    }

    static var finishedCrew: AppModel {
        var job = frozenFeatureJob
        let stages = job.workflow.stages.filter { $0.kind.isPerTicket }
        for id in ["T02", "T03", "T04"] { merge(&job, id, stages, findings: []) }
        _ = job.apply(.ticketCancelled(ticketID: "T01"))
        return shown(job)
    }

    static func shown(_ job: Job) -> AppModel {
        let runner = JobRunner(job: job, adapters: [:], slots: AgentSlots(), operations: FakeOperations())
        let model = AppModel(runners: [runner])
        model.select(.job(runner.id))
        return model
    }

    static func failThreeTimes(_ job: inout Job, _ id: String) {
        for _ in 1...3 {
            _ = job.apply(.ticketStarted(ticketID: id, stageID: "develop"))
            _ = job.apply(.workFinished(ticketID: id, stageID: "develop"))
            _ = job.apply(.ticketStarted(ticketID: id, stageID: "test"))
            _ = job.apply(.checkFinished(ticketID: id, stageID: "test", passed: false, findings: ["Label terpotong"]))
        }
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

    nonisolated static var brainstormNote: String {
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
