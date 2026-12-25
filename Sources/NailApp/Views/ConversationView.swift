import NailCore
import SwiftUI

/// Conversation stage: the chat on the left, the agent's draft on the right, and a
/// composer that only sends while the agent is not answering.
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
    @State private var listHeight: CGFloat = 0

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

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 28) {
                chatPanel
                    .frame(minWidth: 420, maxWidth: .infinity)
                draftPanel
                    .frame(width: 360)
            }
            VStack(alignment: .leading, spacing: 22) {
                chatPanel
                draftPanel
            }
        }
    }

    // MARK: - Chat

    private var chatPanel: some View {
        VStack(alignment: .leading, spacing: 18) {
            chatHeader
            messagesPanel
            if !questions.isEmpty {
                QuestionCard(questions: questions, answers: answers, send: sendAnswers)
            }
            if !readOnly { composer }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Percakapan tahap \(stage.name)")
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
            if !readOnly { agentPicker }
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

    /// Percakapan yang sudah selesai ditampilkan utuh; layarnya yang digulir.
    @ViewBuilder
    private var messagesPanel: some View {
        if readOnly {
            messageList
        } else {
            ScrollViewReader { proxy in
                ShadowScrollView {
                    messageList.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0 }
                }
                    // Percakapan panjang dibuka di pesan terakhirnya.
                    .defaultScrollAnchor(.bottom, for: .initialOffset)
                    .defaultScrollAnchor(.bottom, for: .sizeChanges)
                    .scrollIndicators(.automatic)
                    .frame(height: questions.isEmpty ? 330 : min(max(listHeight, 60), 210))
                    .onChange(of: messages.count) { _, _ in
                        proxy.scrollTo("bottom", anchor: .bottom)
                    }
                    .onChange(of: thinking) { _, _ in
                        proxy.scrollTo("bottom", anchor: .bottom)
                    }
            }
        }
    }

    private var messageList: some View {
        LazyVStack(alignment: .leading, spacing: 16) {
            if messages.isEmpty {
                Text(emptyText)
                    .font(.nail(13))
                    .foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(messages) { chat in
                bubble(chat)
            }
            if thinking {
                HStack {
                    ThinkingLoader(phase: "Agent menulis jawaban")
                    Spacer(minLength: 0)
                }
            }
            Color.clear.frame(height: 1).id("bottom")
        }
    }

    private var emptyText: String {
        if readOnly { return "Percakapan tahap ini tidak tersimpan." }
        return thinking
            ? "Agent menyiapkan pertanyaan pertama."
            : "Belum ada pesan. Tulis jawaban atau pertanyaan untuk memulai."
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
        if !questions.isEmpty { return "Atau tulis pesan bebas di sini" }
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
                ScrollView {
                    MarkdownText(draft)
                        .padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .surface(RoundedRectangle(cornerRadius: 18, style: .continuous), .flat, fill: Theme.reading)
                }
                .frame(height: 390)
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
