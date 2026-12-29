import NailCore
import SwiftUI

/// Conversation stage: the agent's questions on top, its draft below, and the chat folded
/// at the bottom. A Brainstorm draft shows as an idea board. The composer only sends while
/// the agent is not answering.
///
/// Return sends, Shift-Return adds a line. The typed text is kept until `say` accepts it,
/// so a refused message never disappears.
struct ConversationView: View {
    let model: AppModel
    let runner: JobRunner
    let stage: Stage
    /// Tahap yang sudah selesai: percakapan dan dokumennya hanya bisa dibaca.
    var readOnly = false

    @FocusState private var composerFocused: Bool
    @State private var showsChat = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Teks disimpan di AppModel per pekerjaan dan per tahap, jadi pindah layar tidak
    /// menghilangkannya dan pekerjaan lain tidak mewarisinya.
    private var message: Binding<String> {
        Binding {
            agentRunnerText
        } set: { text in
            model.setText(text, jobID: runner.job.id, stageID: stage.id)
        }
    }

    private var agentRunnerText: String {
        model.text(for: runner.job.id, stageID: stage.id)
    }
    private var job: Job { runner.job }
    private var messages: [ChatMessage] { runner.chats[stage.id] ?? [] }
    private var thinking: Bool { runner.thinking.contains(stage.id) }
    /// Mengetik tetap boleh selama agent menjawab; hanya pengiriman yang dikunci.
    private var canEdit: Bool {
        job.stageStatus[stage.id] == .waitingOwner
    }
    private var canSend: Bool {
        canEdit && !thinking && !agentRunnerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    private var questions: [AgentQuestion] {
        canEdit && !readOnly && !thinking ? runner.questions[stage.id] ?? [] : []
    }
    private var answers: Binding<[Int: QuestionAnswer]> {
        Binding {
            model.answers(to: questions, jobID: runner.job.id, stageID: stage.id)
        } set: { value in
            model.setAnswers(value, to: questions, jobID: runner.job.id, stageID: stage.id)
        }
    }
    private var draft: String? {
        readOnly ? job.documents[stage.id] : runner.drafts[stage.id] ?? job.documents[stage.id]
    }
    private var agent: AgentID {
        job.stage(stage.id)?.agent ?? stage.agent
    }

    private var board: IdeaBoard? {
        stage.skill == "brainstorm" ? draft.flatMap(IdeaBoard.init) : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if !readOnly { turnCard }
            if let board {
                IdeaBoardView(board: board, correction: correction)
            } else {
                draftPanel
            }
            chatPanel
        }
        .onAppear(perform: showUnsentText)
        .onChange(of: questions) { _, _ in showUnsentText() }
    }

    /// Pesan bebas pindah ke percakapan saat ada pertanyaan; teks yang belum dikirim harus tetap terlihat.
    private func showUnsentText() {
        if !questions.isEmpty, !agentRunnerText.isEmpty { showsChat = true }
    }

    // MARK: - Giliran

    /// Satu tempat untuk membalas: pertanyaan agent, atau pesan bebas kalau tidak ada pertanyaan.
    private var turnCard: some View {
        VStack(alignment: .leading, spacing: 20) {
            chatHeader
            if thinking {
                ThinkingLoader(phase: messages.isEmpty ? "Agent menyiapkan pertanyaan pertama" : "Agent menulis jawaban")
            } else if let last = messages.last, !last.fromOwner {
                Text(last.text)
                    .font(.nail(14))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 680, alignment: .leading)
                    .accessibilityLabel("\(agent.name): \(last.text)")
            }
            if questions.isEmpty {
                composer
            } else {
                DecisionTreeView(questions: questions, answers: answers,
                                 marksSuggestion: ["brainstorm", "grill"].contains(stage.skill),
                                 status: AgentStatus(text: "\(agent.name) menunggu jawaban Anda"), reply: nil,
                                 isLocked: false, send: sendAnswers)
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Giliran Anda di tahap \(stage.name)")
    }

    private var correction: IdeaBoardView.Correction? {
        guard canEdit, !readOnly, !thinking else { return nil }
        let hasAnswers = questionReply(questions, answers: answers.wrappedValue) != nil
        return .init(hint: hasAnswers ? "Jawaban yang sudah Anda pilih ikut dikirim." : nil,
                     draft: correctionText, send: sendCorrection)
    }

    private func correctionText(_ assumption: String) -> Binding<String> {
        let key = "\(stage.id)/asumsi/\(assumption)"
        return Binding { model.text(for: job.id, stageID: key) } set: { model.setText($0, jobID: job.id, stageID: key) }
    }

    private func sendCorrection(_ assumption: String) -> Bool {
        let text = correctionText(assumption)
        guard let reply = correctionReply(to: assumption, correction: text.wrappedValue, questions: questions,
                                          answers: answers.wrappedValue),
              runner.say(reply, stageID: stage.id) else { return false }
        text.wrappedValue = ""
        model.setAnswers([:], to: [], jobID: job.id, stageID: stage.id)
        return true
    }

    // MARK: - Percakapan

    /// Riwayat pesan, dilipat supaya hasilnya yang terlihat dulu.
    private var chatPanel: some View {
        VStack(alignment: .leading, spacing: 18) {
            Button {
                withAnimation(Theme.ease(reduceMotion)) { showsChat.toggle() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "bubble.left.and.bubble.right").foregroundStyle(Theme.secondary)
                    Text("Percakapan").font(.nail(16, .bold))
                    Text("\(messages.count) pesan").font(.nail(13)).foregroundStyle(Theme.secondary)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.secondary)
                        .rotationEffect(.degrees(showsChat ? 180 : 0))
                }
                .frame(minHeight: 28)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Percakapan tahap \(stage.name), \(messages.count) pesan")
            .accessibilityValue(showsChat ? "terbuka" : "tertutup")
            if showsChat {
                messageList
                if !questions.isEmpty { composer }
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
    }

    private var chatHeader: some View {
        HStack(spacing: 12) {
            KitAvatar(initials: "", size: 40, symbol: agent.symbol)
            VStack(alignment: .leading, spacing: 2) {
                Text(agent.name).font(.nail(15, .bold))
                Text(job.folder.map { "Skill \(stage.skill), membaca folder \(($0 as NSString).lastPathComponent)" } ?? "Skill \(stage.skill) terpasang otomatis")
                    .font(.nail(13))
                    .foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 12)
            agentPicker
        }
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
        .frame(width: 156)
        .disabled(!runner.canChangeAgent(stageID: stage.id))
        .help(runner.canChangeAgent(stageID: stage.id)
              ? "Ganti agent tahap ini"
              : "Agent hanya bisa diganti sebelum tahap mulai, saat gagal, atau menunggu kuota.")
        .accessibilityLabel("Ganti agent tahap \(stage.name)")
    }

    private var messageList: some View {
        VStack(alignment: .leading, spacing: 16) {
            if messages.isEmpty {
                Text(emptyText)
                    .font(.nail(13))
                    .foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(messages) { chat in
                bubble(chat)
            }
        }
    }

    private var emptyText: String {
        readOnly ? "Percakapan tahap ini tidak tersimpan." : "Belum ada pesan."
    }

    @ViewBuilder
    private func bubble(_ chat: ChatMessage) -> some View {
        if chat.fromOwner {
            HStack(alignment: .top) {
                Spacer(minLength: 40)
                Text(chat.text)
                    .font(.nail(14))
                    .foregroundStyle(Theme.text)
                    .textSelection(.enabled)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                    .frame(maxWidth: 520, alignment: .leading)
                    .surface(RoundedRectangle(cornerRadius: 24, style: .continuous), .sunken, amount: 0.8)
            }
            .accessibilityLabel("Anda: \(chat.text)")
        } else {
            HStack(alignment: .top, spacing: 14) {
                KitAvatar(initials: "", size: 36, symbol: agent.symbol)
                    .accessibilityHidden(true)
                Text(chat.text)
                    .font(.nail(14))
                    .foregroundStyle(Theme.text)
                    .textSelection(.enabled)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                    .frame(maxWidth: 520, alignment: .leading)
                    .surface(RoundedRectangle(cornerRadius: 24, style: .continuous), .raised, amount: 0.8)
                Spacer(minLength: 40)
            }
            .accessibilityLabel("\(agent.name): \(chat.text)")
        }
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 14) {
            ZStack(alignment: .topLeading) {
                if agentRunnerText.isEmpty {
                    Text(placeholder)
                        .font(.nail(14))
                        .foregroundStyle(Theme.secondary)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)
                        .allowsHitTesting(false)
                }
                TextEditor(text: message)
                    .font(.nail(14))
                    .foregroundStyle(Theme.text)
                    .scrollContentBackground(.hidden)
                    .focused($composerFocused)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .frame(height: 88)
                    .onKeyPress(.return, phases: .down) { press in
                        if press.modifiers.contains(.shift) { return .ignored }
                        send()
                        return .handled
                    }
                    .disabled(!canEdit)
                    .accessibilityLabel("Jawaban Anda")
            }
            .surface(RoundedRectangle(cornerRadius: 24, style: .continuous), .sunken, amount: 1)

            IconButton(systemImage: "arrow.up", help: "Kirim jawaban", look: .raised) {
                send()
            }
            .disabled(!canSend)
            .keyboardShortcut(.return, modifiers: [.command])
            .help(thinking ? "Agent sedang menjawab; kirim setelah balasannya masuk." : "Kirim jawaban")
        }
        .accessibilityElement(children: .contain)
    }

    private var placeholder: String {
        if !canEdit { return "Tahap ini tidak sedang menunggu jawaban" }
        if !questions.isEmpty { return "Tulis pesan bebas; pertanyaan di atas ditutup" }
        if thinking { return "Agent menjawab. Anda bisa mengetik pesan berikutnya" }
        return "Enter mengirim, Shift-Enter baris baru"
    }

    /// `say` returns false when the message is blank or the agent is still answering;
    /// only an accepted message clears the field.
    private func send() {
        guard canSend else { return }
        guard runner.say(agentRunnerText, stageID: stage.id) else { return }
        model.setAnswers([:], to: [], jobID: runner.job.id, stageID: stage.id)
        model.setText("", jobID: runner.job.id, stageID: stage.id)
        composerFocused = true
    }

    private func sendAnswers() {
        guard let reply = questionReply(questions, answers: answers.wrappedValue),
              runner.say(reply, stageID: stage.id) else { return }
        model.setAnswers([:], to: [], jobID: runner.job.id, stageID: stage.id)
    }

    // MARK: - Draft

    private var draftPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Text(draftTitle).font(.nail(16, .bold))
                Spacer(minLength: 8)
                Text("dari agent").font(.nail(13)).foregroundStyle(Theme.secondary)
            }
            if let draft {
                MarkdownText(draft.droppingTitle(stage.name))
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .surface(RoundedRectangle(cornerRadius: 18, style: .continuous), .flat, fill: Theme.reading)
            } else {
                EmptyState(
                    title: thinking ? "Agent sedang menulis" : "Belum ada draf",
                    detail: thinking
                        ? "Draf muncul setelah balasan agent masuk."
                        : "Jawab pertanyaan agent; draf akan muncul di sini.",
                    symbol: thinking ? "pencil" : "doc.text"
                )
            }
            if !readOnly {
                Text("Draf ikut berubah setiap agent menjawab. Lanjut memakai draf terakhir.")
                    .font(.nail(12))
                    .foregroundStyle(Theme.secondary)
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(draftTitle)
    }

    private var draftTitle: String {
        "\(readOnly ? "Dokumen" : "Draf") \(documentNumber) \(stage.name)"
    }

    /// Conversation and document stages are numbered like `NN-<stage>.md` in the project.
    private var documentNumber: String {
        var number = 0
        for stage in job.workflow.stages {
            if stage.kind == .conversation || stage.kind == .document { number += 1 }
            if stage.id == self.stage.id { break }
        }
        return String(format: "%02d", max(1, number))
    }
}
