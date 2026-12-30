import NailCore
import SwiftUI

/// Tahap percakapan: pohon keputusan selama ada pertanyaan, dan peta ide atau draf dokumennya. Kotak pesannya
/// `ConversationComposer`, dan riwayatnya `ChatDrawer`; keduanya dipasang oleh `JobView`.
struct ConversationView: View {
    let model: AppModel
    let runner: JobRunner
    let stage: Stage
    /// Tahap yang sudah selesai: percakapan dan dokumennya hanya bisa dibaca.
    var readOnly = false

    @State private var showsBoard = false
    /// Pertanyaan yang baru dijawab tetap terlihat selama agent menulis balasannya.
    @State private var asked: Asked?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Asked: Equatable {
        let questions: [AgentQuestion]
        var answers: [Int: QuestionAnswer] = [:]
    }

    private var job: Job { runner.job }
    private var messages: [ChatMessage] { runner.chats[stage.id] ?? [] }
    private var thinking: Bool { runner.thinking.contains(stage.id) }
    private var canEdit: Bool { job.stageStatus[stage.id] == .waitingOwner }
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
        isMapped ? draft.flatMap(IdeaBoard.init) : nil
    }
    /// Skill yang drafnya memakai bagian papan ide.
    private var isMapped: Bool { ["brainstorm", "grill"].contains(stage.skill) }
    private var isBusy: Bool { !readOnly && (thinking || !questions.isEmpty) }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            // Tanpa pertanyaan, status dan balasannya menjadi baris atas peta.
            if board == nil, readOnly { chatButton } else if board == nil || isBusy { turn }
            if let board {
                boardPanel(board)
            } else {
                draftPanel
            }
        }
        .onChange(of: questions) { old, new in
            if new.isEmpty, !old.isEmpty, asked?.questions != old { asked = Asked(questions: old) }
        }
        .onChange(of: thinking) { _, isThinking in
            if !isThinking { asked = nil }
        }
    }

    // MARK: - Giliran

    private var turn: some View {
        let shown = thinking ? asked : nil
        return DecisionTreeView(
            questions: shown?.questions ?? questions, answers: shown.map { .constant($0.answers) } ?? answers,
            marksSuggestion: isMapped, status: status, reply: reply, isLocked: thinking,
            // Pesan yang sedang diketik di kotak bawah tidak boleh kehilangan kursornya.
            takesFocus: model.text(for: job.id, stageID: stage.id).isEmpty && !model.showsChat, send: sendAnswers)
    }

    private var status: AgentStatus {
        if thinking {
            let run = runner.records.last { $0.stageID == stage.id && $0.end == nil }
            let step = runner.log[stage.id]?.last { $0.runID == run?.id }?.text
            return AgentStatus(text: step ?? "\(agent.name) sedang berpikir", since: run?.start, isWorking: true)
        }
        if !questions.isEmpty { return AgentStatus(text: "\(agent.name) menunggu jawaban Anda") }
        if canEdit { return AgentStatus(text: "Tidak ada pertanyaan lagi") }
        return AgentStatus(text: job.hasStarted ? "\(agent.name) berhenti" : "Belum dimulai")
    }

    private var reply: String? {
        guard !thinking, let last = messages.last, !last.fromOwner else { return nil }
        return last.text
    }

    private func sendAnswers() {
        let sent = Asked(questions: questions, answers: answers.wrappedValue)
        guard let reply = questionReply(sent.questions, answers: sent.answers) else { return }
        asked = sent
        guard runner.say(reply, stageID: stage.id) else { return }
        model.setAnswers([:], to: [], jobID: runner.job.id, stageID: stage.id)
    }

    /// Tahap selesai tidak punya kotak pesan, jadi tombolnya berdiri sendiri.
    private var chatButton: some View {
        KitButton("Lihat percakapan", symbol: "bubble.left.and.bubble.right") { model.showsChat = true }
            .accessibilityLabel("Lihat percakapan tahap \(stage.name), \(messages.count) pesan")
    }

    // MARK: - Papan ide

    /// Ringkas selama ada pertanyaan; lengkap begitu tinggal diperiksa.
    @ViewBuilder
    private func boardPanel(_ board: IdeaBoard) -> some View {
        if isBusy, !showsBoard, !board.summary.isEmpty {
            IdeaSummaryStrip(summary: board.summary, showAll: { toggleBoard(true) },
                             correct: correction == nil ? nil : { toggleBoard(true) })
        } else {
            if isBusy, !board.summary.isEmpty {
                HStack {
                    Text("Papan ide").font(.nail(16, .bold))
                    Spacer(minLength: 12)
                    KitButton("Ringkas", compact: true) { toggleBoard(false) }.help("Kembali ke ringkasan papan ide")
                }
            }
            IdeaMapView(board: board, center: center(board), status: readOnly || isBusy ? nil : status, reply: isBusy || readOnly ? nil : reply,
                        chat: readOnly ? .init(count: messages.count) { model.showsChat = true } : nil,
                        correction: correction, isStill: isBusy)
        }
    }

    /// Grill me menguji ide dari Brainstorm, jadi itulah yang ada di tengah petanya.
    private func center(_ board: IdeaBoard) -> IdeaMapView.Center {
        guard stage.skill == "grill" else { return .init(board: board, jobTitle: job.title) }
        let source = job.workflow.stages.first { $0.skill == "brainstorm" }.flatMap { job.documents[$0.id] }
        return .init(board: source.flatMap(IdeaBoard.init), jobTitle: job.title, label: "Diuji di \(stage.name)")
    }

    private func toggleBoard(_ shows: Bool) {
        withAnimation(Theme.ease(reduceMotion)) { showsBoard = shows }
    }

    private var correction: IdeaMapView.Correction? {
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
