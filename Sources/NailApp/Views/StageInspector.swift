import NailCore
import SwiftUI

/// Pengatur satu tahap: jenis, nama, skill, agent, model, dokumen masukan, dan
/// persetujuan. Semua perubahan ditulis lewat `WorkflowDraft`.
struct StageInspector: View {
    @Binding var draft: WorkflowDraft
    let stageID: String
    let team: [Role]
    var issues: [WorkflowIssue]
    /// Pekerjaan di project nyata hanya menawarkan agent yang sudah tersambung.
    var inFolder = false
    var onMove: (Int) -> Void
    var onDelete: () -> Void

    @State private var confirmDelete = false

    private var stage: Stage? { draft.workflow.stage(stageID) }
    private var stageIssues: [WorkflowIssue] { issues.filter { $0.stageID == stageID } }

    var body: some View {
        if let stage {
            VStack(alignment: .leading, spacing: 18) {
                header(stage)
                fields(stage)
                inputs(stage)
                toggles(stage)
                if !stageIssues.isEmpty {
                    issueBox
                }
            }
            .kitCard(padding: 22, radius: Theme.sectionRadius)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Pengaturan tahap \(stage.name)")
            .confirmationDialog("Hapus tahap \(stage.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Hapus tahap", role: .destructive, action: onDelete)
                Button("Batal", role: .cancel) {}
            } message: {
                Text("Tahap ini dihapus dari alur dan dari daftar masukan tahap lain. Pekerjaan yang sudah berjalan memakai salinan alurnya sendiri.")
            }
        } else {
            EmptyState(title: "Pilih tahap",
                       detail: "Tekan satu tahap di rel untuk mengatur jenis, skill, dan agent-nya.",
                       symbol: "hand.tap")
                .kitCard(padding: 22, radius: Theme.sectionRadius)
        }
    }

    private func header(_ stage: Stage) -> some View {
        HStack(spacing: 12) {
            Text(stage.name).font(.nail(16, .bold))
            if stage.isOptional {
                Badge("opsional", tone: .neutral)
            }
            Spacer(minLength: 12)
            KitButton("Kiri", symbol: "arrow.left", compact: true) { onMove(-1) }
                .keyboardShortcut(.leftArrow, modifiers: [.option])
                .help("Geser tahap ke kiri (⌥←)")
                .accessibilityLabel("Geser \(stage.name) ke kiri")
            KitButton("Kanan", symbol: "arrow.right", compact: true) { onMove(1) }
                .keyboardShortcut(.rightArrow, modifiers: [.option])
                .help("Geser tahap ke kanan (⌥→)")
                .accessibilityLabel("Geser \(stage.name) ke kanan")
            KitButton("Hapus tahap", role: .destructive, symbol: "trash", compact: true) {
                confirmDelete = true
            }
            .help("Hapus tahap ini dari alur")
            .accessibilityLabel("Hapus tahap \(stage.name)")
        }
    }

    private func fields(_ stage: Stage) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 18)], spacing: 18) {
            KitTextField("Nama", text: Binding(
                get: { stage.name },
                set: { name in draft.update(stageID) { $0.name = name } }
            ), placeholder: "Nama tahap")

            KitSelect(
                selection: Binding(
                    get: { stage.kind },
                    set: { kind in setKind(kind) }
                ),
                options: StageKind.allCases.map { KitOption($0.rawValue, $0.label) },
                label: "Jenis tahap"
            )

            if stage.kind != .tryOut {
                KitSelect(
                    selection: Binding(
                        get: { role(of: stage)?.id ?? "" },
                        set: { id in draft.update(stageID) { $0.roleID = id.isEmpty ? nil : id } }
                    ),
                    options: [KitOption("", "Tanpa peran", detail: "Dikerjakan atas nama agent-nya")]
                        + team.map { KitOption($0.id, $0.name, symbol: $0.symbol) },
                    label: "Peran"
                )
            }

            KitSelect(
                selection: Binding(
                    get: { stage.agent },
                    set: { agent in draft.update(stageID) { $0.agent = agent } }
                ),
                options: AgentID.choices(forStage: stageID, inFolder: inFolder).map { KitOption($0.rawValue, $0.name, symbol: $0.symbol) },
                label: "Agent"
            )

            KitTextField("Model", text: Binding(
                get: { stage.model ?? "" },
                set: { model in draft.update(stageID) { $0.model = model.isEmpty ? nil : model } }
            ), placeholder: inheritedModel(stage))

            SkillPicker(
                skill: Binding(
                    get: { stage.skill },
                    set: { skill in draft.update(stageID) { $0.skill = skill } }
                ),
                kind: stage.kind
            )
        }
    }

    private func role(of stage: Stage) -> Role? { team.first { $0.id == stage.roleID } }

    /// Model yang dipakai kalau isiannya kosong.
    private func inheritedModel(_ stage: Stage) -> String {
        guard stage.agent == .claude, let role = role(of: stage), let model = role.model, !model.isEmpty else { return "Bawaan agent" }
        return "Ikut \(role.name): \(Role.modelName(model))"
    }

    private func inputs(_ stage: Stage) -> some View {
        let documents = draft.workflow.stages.filter {
            $0.id != stage.id && ($0.kind == .conversation || $0.kind == .document)
        }
        return VStack(alignment: .leading, spacing: 8) {
            Text("Membaca dokumen").font(.nail(13)).foregroundStyle(Theme.secondary)
            if documents.isEmpty {
                Text("Belum ada dokumen sebelumnya yang bisa dibaca.")
                    .font(.nail(13))
                    .foregroundStyle(Theme.secondary)
            } else {
                KitToggleGroup(
                    options: documents.map { KitOption($0.id, $0.name) },
                    selection: Binding(
                        get: { Set(stage.inputs) },
                        set: { chosen in
                            let ordered = draft.workflow.stages.map(\.id).filter(chosen.contains)
                            draft.update(stageID) { $0.inputs = ordered }
                        }
                    ),
                    label: "Membaca dokumen"
                )
            }
        }
    }

    private func toggles(_ stage: Stage) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            KitSwitch("Tunggu persetujuan saya",
                      detail: "Tahap berhenti dan menunggu Setujui sebelum lanjut.",
                      isOn: Binding(
                        get: { stage.needsApproval },
                        set: { value in draft.update(stageID) { $0.needsApproval = value } }
                      ))
            KitSwitch("Boleh dilewati",
                      detail: "Tombol Lewati muncul saat tahap menunggu, gagal, atau menunggu kuota.",
                      isOn: Binding(
                        get: { stage.isOptional },
                        set: { value in draft.update(stageID) { $0.isOptional = value } }
                      ))
        }
    }

    private var issueBox: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(stageIssues, id: \.self) { issue in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.danger)
                        .frame(width: 16)
                    Text(issue.message)
                        .font(.nail(13))
                        .foregroundStyle(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(RoundedRectangle(cornerRadius: 18, style: .continuous), .sunken, amount: 0.8)
    }

    /// Mengganti jenis tahap juga menyesuaikan skill kalau skill lama tidak cocok.
    private func setKind(_ kind: StageKind) {
        guard kind != stage?.kind else { return }
        let allowed = SkillInfo.builtIns.first { $0.kinds.contains(kind) }?.id ?? ""
        draft.update(stageID) { stage in
            stage.kind = kind
            let current = SkillInfo.builtIns.first { $0.id == stage.skill }
            if kind == .tryOut {
                stage.roleID = nil
                stage.skill = ""
            } else if current?.kinds.contains(kind) != true {
                stage.skill = allowed
            }
            if kind == .tryOut {
                stage.canRunCommands = false
            }
        }
    }
}
