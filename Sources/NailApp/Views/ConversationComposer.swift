import NailCore
import SwiftUI

/// Kotak pesan tahap percakapan, menempel di bawah layar pekerjaan.
///
/// Return mengirim, Shift-Return menambah baris. Teksnya disimpan di `AppModel` per pekerjaan dan per
/// tahap sampai `say` menerimanya, jadi pesan yang ditolak dan pindah layar tidak menghilangkannya.
struct ConversationComposer: View {
    let model: AppModel
    let runner: JobRunner
    let stage: Stage

    @FocusState private var focused: Bool
    @State private var width: CGFloat = 1072

    private var job: Job { runner.job }
    private var text: String { model.text(for: job.id, stageID: stage.id) }
    private var thinking: Bool { runner.thinking.contains(stage.id) }
    /// Mengetik tetap boleh selama agent menjawab; hanya pengiriman yang dikunci.
    private var canEdit: Bool { job.stageStatus[stage.id] == .waitingOwner }
    private var canSend: Bool {
        canEdit && !thinking && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    private var agent: AgentID { job.stage(stage.id)?.agent ?? stage.agent }

    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            ZStack(alignment: .topLeading) {
                // Teks tersembunyi ini membuat kotaknya setinggi isinya, sampai lima baris.
                Text(text.isEmpty ? placeholder : text + " ")
                    .font(.nail(14))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(text.isEmpty ? 1 : 5)
                    .padding(.vertical, 10)
                    .padding(.horizontal, 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .opacity(text.isEmpty ? 1 : 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                TextEditor(text: Binding { text } set: { model.setText($0, jobID: job.id, stageID: stage.id) })
                    .font(.nail(14))
                    .foregroundStyle(Theme.text)
                    .scrollContentBackground(.hidden)
                    .focused($focused)
                    .padding(.vertical, 10)
                    .onKeyPress(.return, phases: .down) { press in
                        if press.modifiers.contains(.shift) { return .ignored }
                        send()
                        return .handled
                    }
                    .disabled(!canEdit)
                    .accessibilityLabel("Pesan untuk agent")
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, 14)
            chatButton
            agentPicker
            IconButton(systemImage: "arrow.up", help: "Kirim pesan", look: .raised, isOn: canSend, size: 40, action: send)
                .disabled(!canSend)
                .keyboardShortcut(.return, modifiers: [.command])
                .help(thinking ? "Agent sedang menjawab; kirim setelah balasannya masuk." : "Kirim pesan")
        }
        .padding(8)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .surface(RoundedRectangle(cornerRadius: 28, style: .continuous), .sunken, amount: 1)
        .accessibilityElement(children: .contain)
    }

    /// Di jendela sempit cukup simbolnya, supaya isian tetap lega.
    @ViewBuilder
    private var chatButton: some View {
        let title = model.showsChat ? "Tutup percakapan" : "Lihat percakapan", symbol = "bubble.left.and.bubble.right"
        let note = "\(title), \((runner.chats[stage.id] ?? []).count) pesan"
        if width < 760 {
            IconButton(systemImage: symbol, help: note, isOn: model.showsChat, size: 40) { model.showsChat.toggle() }
        } else {
            KitButton(title, symbol: symbol, compact: true) { model.showsChat.toggle() }.help(note).padding(.bottom, 2)
        }
    }

    private var placeholder: String {
        if !canEdit { return "Tahap ini tidak sedang menunggu jawaban" }
        if thinking { return "Agent menjawab. Anda bisa mengetik pesan berikutnya" }
        if runner.questions[stage.id]?.isEmpty == false { return "Tulis pesan bebas; pertanyaan di atas ditutup" }
        return "Tulis jawaban lain atau ide baru"
    }

    /// `say` menolak pesan kosong dan pesan selagi agent menjawab; hanya yang diterima mengosongkan kotaknya.
    private func send() {
        guard canSend, runner.say(text, stageID: stage.id) else { return }
        model.setAnswers([:], to: [], jobID: job.id, stageID: stage.id)
        model.setText("", jobID: job.id, stageID: stage.id)
        focused = true
    }

    private var skillNote: String {
        job.folder.map { "Skill \(stage.skill), membaca folder \(($0 as NSString).lastPathComponent)." } ?? "Skill \(stage.skill) terpasang otomatis."
    }

    private var agentPicker: some View {
        KitSelect(
            selection: Binding(
                get: { agent.rawValue },
                set: { raw in
                    if let agent = AgentID(rawValue: raw) {
                        model.changeAgent(agent, stageID: stage.id, on: runner)
                    }
                }
            ),
            options: AgentID.choices(forStage: stage.id, inFolder: job.folder != nil).map { KitOption($0.rawValue, $0.name, symbol: $0.symbol) },
            label: nil
        )
        .frame(width: 168)
        .disabled(!runner.canChangeAgent(stageID: stage.id))
        .help(runner.canChangeAgent(stageID: stage.id)
              ? "Ganti agent tahap ini. " + skillNote
              : "Agent hanya bisa diganti sebelum tahap mulai, saat gagal, atau menunggu kuota.")
        .accessibilityLabel("Ganti agent tahap \(stage.name)")
    }
}
