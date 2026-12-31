import NailCore
import SwiftUI

/// Penyusun alur pustaka: rel tahap, pengatur tahap, dan pengatur skill. Semua
/// perubahan lewat `WorkflowDraft`; Simpan menulis ke `AppModel.workflows`.
struct WorkflowEditorView: View {
    let model: AppModel

    @State private var selectedID: String
    @State private var draft: WorkflowDraft
    @State private var saved: Workflow
    @State private var selectedStageID: String?
    @State private var pendingSwitch: String?
    @State private var pendingDelete = false

    init(model: AppModel) {
        self.model = model
        let first = model.workflows.first
            ?? Workflow(id: "kosong", name: "Alur baru", purpose: "", stages: [])
        _selectedID = State(initialValue: first.id)
        _draft = State(initialValue: WorkflowDraft(first))
        _saved = State(initialValue: first)
        _selectedStageID = State(initialValue: first.stages.first?.id)
    }

    private var hasChanges: Bool { draft.workflow != saved }
    private var issues: [WorkflowIssue] { draft.issues }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                if model.workflows.isEmpty {
                    EmptyState(
                        title: "Belum ada alur",
                        detail: "Pulihkan empat alur bawaan untuk mulai menyusun.",
                        symbol: "arrow.triangle.branch",
                        action: ("Pulihkan alur bawaan", {
                            model.restoreWorkflows()
                            if let first = model.workflows.first { load(first) }
                        })
                    )
                } else {
                    if !issues.isEmpty {
                        issueBanner
                    }
                    WorkflowCanvas(draft: $draft, selectedStageID: $selectedStageID, team: model.team)
                    StageInspector(
                        draft: $draft,
                        stageID: selectedStageID ?? "",
                        team: model.team,
                        issues: issues,
                        onMove: moveSelected,
                        onDelete: deleteSelectedStage
                    )
                }
            }
            .padding(.top, 24)
            .padding(.leading, 20)
            .padding(.trailing, 32)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { selectedStageID = selectedStageID ?? draft.workflow.stages.first?.id }
        .onChange(of: model.requestedWorkflowID, initial: true) { _, id in
            guard let id else { return }
            let stageID = model.requestedStageID
            requestSwitch(to: id)
            // Dari layar Tim. Kalau alurnya menunggu konfirmasi, tahapnya tidak dipilih.
            if id == selectedID, let stageID, draft.workflow.stage(stageID) != nil { selectedStageID = stageID }
            model.requestedWorkflowID = nil
            model.requestedStageID = nil
        }
        .onChange(of: draft.workflow, initial: true) { _, _ in
            selectedStageID = selectedStageID ?? draft.workflow.stages.first?.id
        }
        .onChange(of: hasChanges, initial: true) { _, dirty in
            model.editorHasUnsaved = { dirty }
        }
        .onDisappear {
            model.editorHasUnsaved = nil
            model.discardEditor = nil
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Alur \(draft.workflow.name)")
                        .font(.system(size: 28, weight: .bold))
                        .tracking(-0.03)
                        .lineLimit(1)
                    Text("Tekan tahap untuk mengaturnya, atau tanda + untuk menyisipkan tahap")
                        .font(.nail(14))
                        .foregroundStyle(Theme.secondary)
                }
                Spacer(minLength: 16)
                HStack(spacing: 12) {
                    KitButton("Gandakan", symbol: "doc.on.doc") { duplicate() }
                        .help("Buat salinan alur ini sebagai alur baru")
                    KitButton("Simpan alur", role: .primary, symbol: "checkmark") { save() }
                        .disabled(!draft.canSave || !hasChanges)
                        .help(saveHelp)
                    KitButton("Hapus alur", role: .destructive, symbol: "trash") {
                        pendingDelete = true
                    }
                    .disabled(model.workflows.count <= 1)
                    .help(model.workflows.count <= 1
                          ? "Alur terakhir tidak bisa dihapus."
                          : "Hapus alur ini dari daftar.")
                }
            }
            HStack(alignment: .center, spacing: 12) {
                KitSelect(
                    selection: Binding(
                        get: { selectedID },
                        set: { id in requestSwitch(to: id) }
                    ),
                    options: model.workflows.map { KitOption($0.id, $0.name, detail: $0.purpose) },
                    label: nil
                )
                .frame(maxWidth: 320)
                .accessibilityLabel("Pilih alur yang disunting")
                if hasChanges {
                    Text("Ada perubahan yang belum disimpan.")
                        .font(.nail(13))
                        .foregroundStyle(Theme.coralText)
                        .accessibilityLabel("Ada perubahan yang belum disimpan")
                }
                Spacer(minLength: 0)
            }
        }
        .confirmationDialog("Buang perubahan alur ini?", isPresented: switchPrompt, titleVisibility: .visible) {
            Button("Buang perubahan", role: .destructive) {
                if let id = pendingSwitch, let workflow = model.workflows.first(where: { $0.id == id }) {
                    load(workflow)
                }
                pendingSwitch = nil
            }
            Button("Tetap di sini", role: .cancel) { pendingSwitch = nil }
        } message: {
            Text("Perubahan yang belum disimpan akan hilang.")
        }
        .confirmationDialog("Hapus alur \(draft.workflow.name)?", isPresented: $pendingDelete, titleVisibility: .visible) {
            Button("Hapus alur", role: .destructive) { deleteWorkflow() }
            Button("Batal", role: .cancel) {}
        } message: {
            Text("Alur ini dihapus dari daftar. Pekerjaan yang sudah ada memakai salinannya sendiri.")
        }
    }

    private var switchPrompt: Binding<Bool> {
        Binding(get: { pendingSwitch != nil }, set: { if !$0 { pendingSwitch = nil } })
    }

    private var saveHelp: String {
        if let issue = issues.first { return "Simpan mati: \(issue.message)" }
        if !hasChanges { return "Belum ada perubahan untuk disimpan." }
        return "Simpan perubahan alur ini."
    }

    private var issueBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.danger)
                Text("\(issues.count) isu harus dibereskan sebelum alur disimpan.")
                    .font(.nail(13, .semibold))
            }
            ForEach(issues.prefix(4), id: \.self) { issue in
                Text("• \(issue.message)")
                    .font(.nail(12))
                    .foregroundStyle(Theme.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(RoundedRectangle(cornerRadius: 18, style: .continuous), .sunken, amount: 0.8)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Actions

    private func requestSwitch(to id: String) {
        guard id != selectedID else { return }
        guard hasChanges else {
            if let workflow = model.workflows.first(where: { $0.id == id }) { load(workflow) }
            return
        }
        pendingSwitch = id
    }

    private func load(_ workflow: Workflow) {
        selectedID = workflow.id
        draft = WorkflowDraft(workflow)
        saved = workflow
        selectedStageID = workflow.stages.first?.id
        model.discardEditor = nil
    }

    private func save() {
        guard draft.canSave else { return }
        model.saveWorkflow(draft.workflow)
        saved = draft.workflow
    }

    private func duplicate() {
        let copy = WorkflowDraft.duplicate(draft.workflow)
        model.saveWorkflow(copy)
        load(copy)
    }

    private func deleteWorkflow() {
        model.deleteWorkflow(selectedID)
        if let first = model.workflows.first {
            load(first)
        }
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

// MARK: - Reusable stage canvas

/// Rel tahap yang dipakai penyusun alur dan layar Ubah alur pekerjaan. Tahap bisa
/// dipilih, digeser dengan seret, dan disisipi lewat tanda +.
struct WorkflowCanvas: View {
    @Binding var draft: WorkflowDraft
    @Binding var selectedStageID: String?
    let team: [Role]
    /// Alur pekerjaan yang diubah: tahap yang tidak disentuh memakai salinan perannya.
    var keeping: Workflow?

    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(Array(draft.workflow.staffed(by: team, keeping: keeping).stages.enumerated()), id: \.element.id) { index, stage in
                    column(stage, index: index)
                    insertMenu(after: stage, at: index + 1)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minHeight: 190, alignment: .top)
        }
        .scrollIndicators(.automatic)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Susunan tahap alur, \(draft.workflow.stages.count) tahap")
    }

    private func column(_ stage: Stage, index: Int) -> some View {
        let selected = stage.id == selectedStageID
        let issues = draft.issues.filter { $0.stageID == stage.id }
        return Button {
            selectedStageID = stage.id
        } label: {
            VStack(spacing: 6) {
                KitDial(progress: nil, size: 64) {
                    Image(systemName: symbol(stage.kind))
                        .font(.system(size: 22, weight: .medium))
                }
                .accessibilityHidden(true)
                Text(stage.name)
                    .font(.nail(13, selected ? .bold : .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .help(stage.name)
                Text(stage.worker)
                    .font(.nail(12))
                    .lineLimit(1)
                    .help(stage.worker)
                    .foregroundStyle(Theme.secondary)
                if stage.isOptional {
                    Text("opsional")
                        .font(.nail(11, .semibold))
                        .foregroundStyle(Theme.secondary)
                }
                if !issues.isEmpty {
                    Badge("\(issues.count) isu", tone: .danger, symbol: "exclamationmark")
                }
            }
            .padding(8)
            .frame(width: 108)
            .surface(RoundedRectangle(cornerRadius: 20, style: .continuous),
                     selected ? .sunken : .flat, amount: 0.8)
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .focusable(interactions: .activate)
        .accessibilityLabel(accessibilityText(stage, issues: issues, selected: selected))
        .accessibilityHint("Pilih tahap ini untuk diatur")
        .draggable(stage.id)
        .dropDestination(for: String.self) { items, _ in
            guard let id = items.first else { return false }
            move(id, to: index)
            return true
        }
        .help("Seret untuk memindah tahap")
    }

    private func insertMenu(after stage: Stage, at index: Int) -> some View {
        Menu {
            ForEach(StageKind.allCases, id: \.self) { kind in
                Button(kind.label) { insert(kind, at: index) }
            }
        } label: {
            ZStack {
                Well(shape: Circle(), width: 32, depth: .raised, amount: 0.7)
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.coralText)
            }
            .frame(width: 32, height: 32)
            .contentShape(Circle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .padding(.top, 16)
        .accessibilityLabel("Sisipkan tahap setelah \(stage.name)")
        .help("Sisipkan tahap setelah \(stage.name)")
    }

    private func accessibilityText(_ stage: Stage, issues: [WorkflowIssue], selected: Bool) -> String {
        var parts = ["\(stage.name), \(stage.kind.label), \(stage.worker)"]
        if stage.isOptional { parts.append("opsional") }
        if !issues.isEmpty { parts.append("\(issues.count) isu") }
        if selected { parts.append("dipilih") }
        return parts.joined(separator: ", ")
    }

    private func move(_ id: String, to index: Int) {
        draft.move(id, to: index)
        selectedStageID = id
    }

    private func insert(_ kind: StageKind, at index: Int) {
        let skill = SkillInfo.builtIns.first { $0.kinds.contains(kind) }?.id ?? ""
        let id = draft.insert(kind: kind, name: name(for: kind), skill: kind == .tryOut ? "" : skill, at: index)
        selectedStageID = id
    }

    private func name(for kind: StageKind) -> String {
        switch kind {
        case .conversation: "Percakapan"
        case .document: "Dokumen"
        case .ticketSplit: "Pecah ticket"
        case .work: "Kerja"
        case .check: "Cek"
        case .tryOut: "Coba"
        }
    }

    private func symbol(_ kind: StageKind) -> String {
        switch kind {
        case .conversation: "bubble.left.and.bubble.right"
        case .document: "doc.text"
        case .ticketSplit: "list.bullet.rectangle"
        case .work: "chevron.left.forwardslash.chevron.right"
        case .check: "flask"
        case .tryOut: "play"
        }
    }
}

// MARK: - Editing one job's workflow copy

/// "Ubah alur" pada satu pekerjaan: salinan alur pekerjaan itu, disimpan lewat
/// `JobRunner.editWorkflow`. Mesin menolak perubahan pada tahap yang sudah mulai.
struct JobWorkflowEditor: View {
    let runner: JobRunner
    /// Tim sekarang, ditambah peran di pekerjaan ini yang sudah dihapus dari tim.
    let team: [Role]
    let onClose: () -> Void

    @State private var draft: WorkflowDraft
    @State private var selectedStageID: String?
    @State private var error: String?

    init(runner: JobRunner, team: [Role], onClose: @escaping () -> Void) {
        self.runner = runner
        let known = Set(team.map(\.id))
        self.team = team + runner.job.workflow.stages.compactMap(\.role).reduce(into: [Role]()) { gone, role in
            if !known.contains(role.id), !gone.contains(where: { $0.id == role.id }) { gone.append(role) }
        }
        self.onClose = onClose
        _draft = State(initialValue: WorkflowDraft(runner.job.workflow))
        _selectedStageID = State(initialValue: runner.job.workflow.stages.first?.id)
    }

    private var hasChanges: Bool { draft.workflow != runner.job.workflow }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ubah alur \(runner.job.title)")
                            .font(.system(size: 24, weight: .bold))
                            .tracking(-0.03)
                        Text("Perubahan hanya untuk pekerjaan ini. Tahap yang sudah mulai tidak bisa diubah jenisnya.")
                            .font(.nail(13))
                            .foregroundStyle(Theme.secondary)
                    }
                    Spacer(minLength: 16)
                    KitButton("Batal") { onClose() }
                    KitButton("Simpan alur", role: .primary, symbol: "checkmark") { save() }
                        .disabled(!draft.canSave || !hasChanges)
                        .help(draft.canSave
                              ? (hasChanges ? "Simpan alur pekerjaan ini" : "Belum ada perubahan")
                              : (draft.issues.first?.message ?? "Alur belum sah"))
                }
                if let error {
                    Text(error)
                        .font(.nail(13))
                        .foregroundStyle(Theme.danger)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .surface(RoundedRectangle(cornerRadius: 18, style: .continuous), .sunken, amount: 0.8)
                        .accessibilityLabel(error)
                }
                if !draft.issues.isEmpty {
                    Text(draft.issues.map(\.message).joined(separator: " "))
                        .font(.nail(13))
                        .foregroundStyle(Theme.danger)
                }
                WorkflowCanvas(draft: $draft, selectedStageID: $selectedStageID, team: team, keeping: runner.job.workflow)
                StageInspector(
                    draft: $draft,
                    stageID: selectedStageID ?? "",
                    team: team,
                    issues: draft.issues,
                    inFolder: runner.job.folder != nil,
                    onMove: moveSelected,
                    onDelete: deleteSelectedStage
                )
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(minWidth: 900, minHeight: 700)
        .background(Theme.base)
        .foregroundStyle(Theme.text)
    }

    private func save() {
        // Tahap sesudah rencana ticket belum dijalankan, jadi yang diperiksa hanya bagian depannya.
        if runner.job.folder != nil, let issue = draft.workflow.folderIssue {
            error = issue
            return
        }
        do {
            try runner.editWorkflow(draft.workflow.staffed(by: team, keeping: runner.job.workflow))
            onClose()
        } catch {
            self.error = message(for: error)
        }
    }

    private func message(for error: WorkflowEditError) -> String {
        switch error {
        case .invalid(let issues):
            return "Alur belum bisa disimpan: \(issues.first?.message ?? "susunannya tidak sah")"
        case .changesStartedStage(let id):
            let name = runner.job.stage(id)?.name ?? id
            return "\(name) sudah mulai, jadi jenis atau keberadaannya tidak bisa diubah. Selesaikan atau hentikan pekerjaan ini dulu."
        }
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
