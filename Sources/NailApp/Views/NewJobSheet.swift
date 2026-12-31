import NailCore
import SwiftUI

/// Pekerjaan baru: tulis permintaan, lihat saran alur 400 ms setelah berhenti
/// mengetik, ubah tahap untuk pekerjaan ini saja, lalu mulai. Project berfolder dikerjakan
/// Claude asli; project contoh dikerjakan agent contoh.
///
/// Isi formulirnya hanya bertahan selama app terbuka.
struct NewJobSheet: View {
    let model: AppModel

    @State private var suggestion: WorkflowSuggestion?
    @State private var jobWorkflow: Workflow
    /// Salinan asli alur terpilih; dipakai untuk menyalakan lagi tahap yang dimatikan.
    @State private var originalWorkflow: Workflow
    @State private var showsStages = false
    @State private var folderProblem: String?
    @State private var showsThemeDetails = false

    init(model: AppModel) {
        self.model = model
        let workflow = model.workflows.first { $0.id == model.newJobWorkflowID }
            ?? model.workflows.first
            ?? Workflow(id: "kosong", name: "Alur baru", purpose: "", stages: [])
        _jobWorkflow = State(initialValue: workflow)
        _originalWorkflow = State(initialValue: workflow)
    }

    private var request: Binding<String> {
        Binding(get: { model.newJobText }, set: { model.newJobText = $0 })
    }

    private var project: Binding<String> {
        Binding(get: { model.newJobProject }, set: { model.newJobProject = $0 })
    }

    private var hasFolder: Bool { model.folder(named: model.newJobProject) != nil }

    /// Dikerjakan Claude di folder, walau foldernya belum dipilih.
    private var inFolder: Bool { hasFolder || model.needsFolder }

    private func issue(_ workflow: Workflow) -> String? { inFolder ? workflow.folderIssue : nil }

    private var selectedWorkflow: Workflow? {
        model.workflows.first { $0.id == model.newJobWorkflowID }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                requestField
                suggestionCard
                if jobWorkflow.stage(Stage.designID) != nil { themeCard }
                alternatives
                startRow
            }
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minWidth: 980, idealWidth: 1100, minHeight: 720)
        .background(Theme.base)
        .foregroundStyle(Theme.text)
        .task(id: "\(model.newJobProject)\n\(model.newJobText)") { await refreshSuggestion() }
        .sheet(isPresented: $showsStages) {
            JobDraftSheet(workflow: $jobWorkflow, inFolder: inFolder, team: model.team)
        }
    }

    // MARK: - Header and request

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Apa yang ingin dikerjakan?")
                    .font(.system(size: 28, weight: .bold))
                    .tracking(-0.03)
                Text("Tulis dengan bahasa biasa. Nail menyarankan alur dan memasang skill-nya.")
                    .font(.nail(14))
                    .foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 16)
            KitButton("Batal") { model.showsNewJob = false }
                .keyboardShortcut(.escape, modifiers: [])
                .accessibilityLabel("Batal membuat pekerjaan")
        }
    }

    private var requestField: some View {
        KitTextArea("Apa yang ingin dikerjakan?", text: request,
                    placeholder: "Contoh: tombol login tidak bisa ditekan",
                    limit: 600)
            .accessibilityLabel("Apa yang ingin dikerjakan?")
    }

    // MARK: - Suggestion

    @ViewBuilder
    private var suggestionCard: some View {
        if let workflow = selectedWorkflow {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 18) {
                    KitDial(progress: nil, size: 72) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 24, weight: .semibold))
                    }
                    .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(suggestion == nil ? "Alur pilihan Anda" : "Saran alur")
                            .font(.nail(13))
                            .foregroundStyle(Theme.secondary)
                        Text(workflow.name)
                            .font(.nail(20, .bold))
                        Text(why(workflow))
                            .font(.nail(14))
                            .foregroundStyle(Theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 12)
                    KitButton("Ubah tahap", symbol: "slider.horizontal.3") {
                        showsStages = true
                    }
                    .help("Sisipkan atau atur tahap untuk pekerjaan ini")
                    .accessibilityLabel("Ubah tahap untuk pekerjaan ini")
                }
                stageToggles
            }
            .kitCard(padding: 22, radius: Theme.sectionRadius)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Saran alur \(workflow.name). \(why(workflow))")
        } else {
            EmptyState(title: "Tulis pekerjaan dulu",
                       detail: "Saran alur muncul 400 ms setelah Anda berhenti mengetik.",
                       symbol: "text.cursor")
        }
    }

    /// Setiap tahap bisa dimatikan untuk pekerjaan ini saja. Alur asli tidak berubah.
    private var stageToggles: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Tahap untuk pekerjaan ini")
                .font(.nail(12, .semibold))
                .foregroundStyle(Theme.secondary)
            KitFlow(spacing: 8, rowSpacing: 8) {
                ForEach(originalWorkflow.stages) { stage in
                    let on = jobWorkflow.stages.contains { $0.id == stage.id }
                    Button {
                        toggle(stage)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: on ? "checkmark" : "minus")
                                .font(.system(size: 10, weight: .bold))
                            Text(stage.name)
                            if stage.isOptional {
                                Text("opsional").foregroundStyle(Theme.secondary)
                            }
                        }
                        .font(.nail(12, .semibold))
                        .foregroundStyle(on ? Theme.text : Theme.secondary)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 36)
                        .surface(Capsule(), on ? .raised : .flat, amount: 0.7)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(stage.name), \(on ? "dipakai" : "dimatikan")")
                    .accessibilityHint("Nyalakan atau matikan tahap ini untuk pekerjaan baru")
                }
            }
        }
    }

    private func toggle(_ stage: Stage) {
        if jobWorkflow.stages.contains(where: { $0.id == stage.id }) {
            jobWorkflow.stages.removeAll { $0.id == stage.id }
        } else if let index = originalWorkflow.stages.firstIndex(where: { $0.id == stage.id }) {
            jobWorkflow.stages.insert(stage, at: min(index, jobWorkflow.stages.count))
        }
    }

    private func why(_ workflow: Workflow) -> String {
        if let suggestion, suggestion.workflowID == workflow.id { return suggestion.reason }
        return "Alur ini dipilih sendiri; tahapnya bisa diubah untuk pekerjaan ini saja."
    }

    // MARK: - Tema

    /// Tema boleh dikosongkan; tanpa pilihan, Claude yang menentukan gayanya.
    private var themeCard: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Tema tampilan").font(.nail(16, .bold))
                    Text("Bebas berarti Claude yang menentukan. Masih bisa diganti setelah desainnya jadi.")
                        .font(.nail(13)).foregroundStyle(Theme.secondary)
                }
                DesignThemePicker(theme: Binding { model.newJobTheme } set: { model.newJobTheme = $0 }, unset: "Bebas",
                                  showsDetails: showsThemeDetails)
                KitButton(showsThemeDetails ? "Tutup rincian" : "Atur sendiri", role: .ghost, symbol: "slider.horizontal.3", compact: true) {
                    showsThemeDetails.toggle()
                }
                .help("Pilih warna, latar, huruf, dan sudut satu per satu")
            }
            Spacer(minLength: 0)
            if model.newJobTheme != .original {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Contoh").font(.nail(13)).foregroundStyle(Theme.secondary)
                    DesignWebView(html: Self.sample.html, css: model.newJobTheme.css(for: Self.sample), pageWidth: 300,
                                  picking: false, pins: []) { _, _ in }
                        .frame(width: 210, height: 206)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                        .accessibilityLabel("Contoh tampilan dengan tema ini")
                }
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tema tampilan")
    }

    /// Layar kecil untuk melihat temanya; bagian yang bebas tampil abu-abu netral.
    private static let sample = DesignScreen(id: "contoh", name: "Contoh", html: """
        <!DOCTYPE html><html lang="id"><head><meta charset="utf-8"><style>
        :root{--utama:#6B7280;--di-atas-utama:#fff;--utama-teks:#4B5563;--latar:#F3F4F6;--permukaan:#fff;--teks:#1F2937;\
        --teks-pelengkap:#5B6472;--garis:#DDE0E5;--huruf:-apple-system,system-ui,sans-serif;--sudut:10px}
        *{box-sizing:border-box;margin:0}
        body{background:var(--latar);color:var(--teks);font:15px/1.4 var(--huruf);padding:20px;height:100vh}
        h1{font-size:22px;margin-bottom:14px}
        .kartu{background:var(--permukaan);border:1px solid var(--garis);border-radius:var(--sudut);padding:14px;margin-bottom:12px}
        .baris{display:flex;justify-content:space-between;font-weight:600}
        small{font-size:13px;color:var(--teks-pelengkap)}
        .harga{color:var(--utama-teks)}
        .tombol{background:var(--utama);color:var(--di-atas-utama);border-radius:var(--sudut);padding:13px;text-align:center;font-weight:700}
        </style></head><body><h1>Judul layar</h1>
        <div class="kartu"><div class="baris"><span>Barang pertama</span><span class="harga">Rp18.000</span></div><small>Keterangan singkat</small></div>
        <div class="kartu"><div class="baris"><span>Barang kedua</span><span class="harga">Rp12.000</span></div><small>Keterangan singkat</small></div>
        <div class="tombol">Tombol utama</div></body></html>
        """)

    // MARK: - Alternatives

    private var alternatives: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Pilih alur lain").font(.nail(13, .semibold)).foregroundStyle(Theme.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 20, alignment: .top)], alignment: .leading, spacing: 16) {
                ForEach(model.workflows) { workflow in
                    altCard(workflow)
                }
            }
        }
    }

    private func altCard(_ workflow: Workflow) -> some View {
        let selected = workflow.id == model.newJobWorkflowID
        let issue = issue(workflow)
        return Button {
            choose(workflow)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(workflow.name).font(.nail(15, .bold))
                Text(issue ?? workflow.purpose)
                    .font(.nail(13))
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(issue != nil ? "Belum tersedia" : selected ? "Dipakai" : "\(workflow.stages.count) tahap")
                    .font(.nail(12, .semibold))
                    .foregroundStyle(selected ? Theme.coralText : Theme.secondary)
            }
            .foregroundStyle(Theme.text)
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
            .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous),
                     selected ? .sunken : .raised, amount: 0.8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(issue != nil)
        .accessibilityLabel("\(workflow.name). \(issue ?? workflow.purpose). \(selected ? "Dipakai" : "")")
    }

    // MARK: - Start

    private var startRow: some View {
        VStack(alignment: .leading, spacing: 14) {
            startControls
            Text(folderProblem ?? projectNote)
                .font(.nail(13))
                .foregroundStyle(folderProblem == nil ? Theme.secondary : Theme.danger)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var projectNote: String {
        !hasFolder && model.needsFolder ? "Pilih folder project di Mac ini. Claude mengerjakannya di sana."
            : inFolder ? "Dikerjakan Claude dan memakai kuota langganan Anda. Dokumennya disimpan di docs/ai/, dan kode project baru berubah setelah Anda menekan Gabung."
            : "Project contoh, dikerjakan agent contoh tanpa kuota. Pilih folder untuk memakai Claude."
    }

    private var startControls: some View {
        HStack(alignment: .bottom, spacing: 22) {
            if !model.projectNames.isEmpty {
                KitSelect(
                    selection: project,
                    options: model.projectNames.map { name in
                        let folder = model.folder(named: name)
                        return KitOption(name, name, detail: folder.map { ($0.path as NSString).abbreviatingWithTildeInPath } ?? "Contoh",
                                         symbol: folder == nil ? "sparkles" : "folder")
                    },
                    label: "Project"
                )
                .frame(width: 240)
            }
            KitButton("Pilih folder", symbol: "folder.badge.plus") { folderProblem = model.pickFolder() }
                .help("Tambah project dari folder di Mac ini")
            VStack(alignment: .leading, spacing: 8) {
                Text("Mulai").font(.nail(13)).foregroundStyle(Theme.secondary)
                HStack(spacing: 14) {
                    KitButton("Mulai pekerjaan", role: .primary, symbol: "play.fill") {
                        start()
                    }
                    .disabled(startBlocker != nil)
                    .help(startBlocker ?? "Mulai pekerjaan ini sekarang")
                    .accessibilityLabel("Mulai pekerjaan")
                    KitButton("Jadwalkan", symbol: "calendar") { scheduleLater() }
                        .disabled(startBlocker != nil)
                        .help(startBlocker ?? "Simpan pekerjaan ini dan pilih jam mulainya")
                    if let blocker = startBlocker {
                        Text(blocker)
                            .font(.nail(12))
                            .foregroundStyle(Theme.coralText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    /// Alasan Mulai masih mati, atau nil kalau sudah bisa ditekan.
    private var startBlocker: String? {
        let text = model.newJobText.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return "Tulis dulu apa yang ingin dikerjakan." }
        if model.workflows.isEmpty { return "Belum ada alur yang bisa dipakai." }
        if let issue = jobWorkflow.validate().first { return issue.message }
        if let issue = issue(jobWorkflow) { return issue }
        if model.needsFolder, !hasFolder { return "Pilih folder project dulu." }
        if model.newJobProject.trimmingCharacters(in: .whitespaces).isEmpty { return "Pilih project dulu." }
        return nil
    }

    private func start() {
        guard startBlocker == nil else { return }
        model.startJob(project: model.newJobProject, title: title(from: model.newJobText),
                       request: model.newJobText, workflow: jobWorkflow, theme: model.newJobTheme)
    }

    private func scheduleLater() {
        guard startBlocker == nil else { return }
        model.prepareSchedule(project: model.newJobProject, title: title(from: model.newJobText),
                              request: model.newJobText, workflow: jobWorkflow, theme: model.newJobTheme)
    }

    private func title(from request: String) -> String {
        let firstLine = request.split(separator: "\n", omittingEmptySubsequences: false).first.map(String.init) ?? request
        let trimmed = firstLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "Pekerjaan baru" }
        guard trimmed.count > 60 else { return trimmed }
        let cut = String(trimmed.prefix(60))
        if let space = cut.lastIndex(of: " ") {
            return String(cut[..<space]) + "…"
        }
        return cut + "…"
    }

    // MARK: - Suggestion timing

    /// Menunggu 400 ms setelah ketikan terakhir, lalu meminta saran dari NailCore.
    private func refreshSuggestion() async {
        // Project baru bisa saja tidak mendukung alur yang tadi dipilih.
        if let selected = selectedWorkflow, issue(selected) != nil { model.newJobWorkflowID = nil }
        let text = model.newJobText
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            suggestion = nil
            return
        }
        try? await Task.sleep(for: .milliseconds(400))
        guard !Task.isCancelled else { return }
        let found = suggestWorkflow(for: text, from: model.workflows.filter { issue($0) == nil })
        suggestion = found
        if model.newJobWorkflowID == nil, let found,
           let workflow = model.workflows.first(where: { $0.id == found.workflowID }) {
            model.newJobWorkflowID = workflow.id
            jobWorkflow = workflow
            originalWorkflow = workflow
        }
    }

    private func choose(_ workflow: Workflow) {
        model.newJobWorkflowID = workflow.id
        jobWorkflow = workflow
        originalWorkflow = workflow
    }
}

/// Penyunting tahap untuk pekerjaan baru. Perubahan baru dipakai saat Selesai ditekan,
/// jadi alur asli di daftar tidak ikut berubah.
private struct JobDraftSheet: View {
    @Binding var workflow: Workflow
    let inFolder: Bool
    let team: [Role]

    @Environment(\.dismiss) private var dismiss
    @State private var draft: WorkflowDraft
    @State private var selectedStageID: String?

    init(workflow: Binding<Workflow>, inFolder: Bool, team: [Role]) {
        _workflow = workflow
        self.inFolder = inFolder
        self.team = team
        _draft = State(initialValue: WorkflowDraft(workflow.wrappedValue))
        _selectedStageID = State(initialValue: workflow.wrappedValue.stages.first?.id)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tahap untuk pekerjaan ini")
                            .font(.system(size: 24, weight: .bold))
                            .tracking(-0.03)
                        Text("Alur asli tidak berubah. Sisipkan atau atur tahap, lalu tekan Selesai.")
                            .font(.nail(13))
                            .foregroundStyle(Theme.secondary)
                    }
                    Spacer(minLength: 16)
                    KitButton("Batal") { dismiss() }
                    KitButton("Selesai", role: .primary, symbol: "checkmark") {
                        workflow = draft.workflow
                        dismiss()
                    }
                    .disabled(!draft.canSave)
                    .help(draft.canSave ? "Pakai susunan ini untuk pekerjaan baru" : (draft.issues.first?.message ?? "Alur belum sah"))
                }
                if !draft.issues.isEmpty {
                    Text(draft.issues.map(\.message).joined(separator: " "))
                        .font(.nail(13))
                        .foregroundStyle(Theme.danger)
                }
                WorkflowCanvas(draft: $draft, selectedStageID: $selectedStageID, team: team)
                StageInspector(
                    draft: $draft,
                    stageID: selectedStageID ?? "",
                    team: team,
                    issues: draft.issues,
                    inFolder: inFolder,
                    onMove: { moveSelected($0) },
                    onDelete: { deleteSelectedStage() }
                )
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(minWidth: 900, minHeight: 680)
        .background(Theme.base)
        .foregroundStyle(Theme.text)
    }

    private func moveSelected(_ delta: Int) {
        guard let id = selectedStageID,
              let index = draft.workflow.stages.firstIndex(where: { $0.id == id }) else { return }
        let target = min(max(index + delta, 0), draft.workflow.stages.count - 1)
        guard target != index else { return }
        draft.move(id, to: target)
    }

    private func deleteSelectedStage() {
        guard let id = selectedStageID,
              let index = draft.workflow.stages.firstIndex(where: { $0.id == id }) else { return }
        draft.remove(id)
        let stages = draft.workflow.stages
        selectedStageID = stages.isEmpty ? nil : stages[min(index, stages.count - 1)].id
    }
}
