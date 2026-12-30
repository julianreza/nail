import NailCore
import SwiftUI

/// Yang sedang dilakukan agent, untuk pil di atas pohon.
struct AgentStatus: Equatable {
    var text: String
    var since: Date?
    var isWorking = false
}

/// Pertanyaan agent sebagai pohon: pertanyaan, pilihan, lalu akibat tiap pilihan.
///
/// Setiap pertanyaan punya satu jawaban: mengetik sendiri melepas pilihannya, dan memilih mengosongkan
/// teksnya. Semua jawaban dikirim sekaligus. Tanpa pertanyaan, panelnya hanya berisi status dan balasan agent.
struct DecisionTreeView: View {
    let questions: [AgentQuestion]
    @Binding var answers: [Int: QuestionAnswer]
    /// Skill bawaan menaruh saran agent di pilihan pertama.
    let marksSuggestion: Bool
    let status: AgentStatus
    let reply: String?
    /// Agent sedang bekerja: pohonnya memudar dan tidak bisa diubah.
    let isLocked: Bool
    /// Pohon menerima angka begitu tampil, kecuali pemilik sedang mengetik di tempat lain.
    var takesFocus = true
    let send: () -> Void

    @State private var place: Place
    @State private var width: CGFloat = 1072
    @FocusState private var focus: Spot?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Spot: Hashable { case tree, own }
    /// Halaman hanya berlaku untuk pertanyaan yang sama; kiriman baru dibuka dari awal tanpa gambar perantara.
    private struct Place { let questions: [AgentQuestion]; let index: Int }

    static let radius: CGFloat = 32
    private static let padding: CGFloat = 26
    /// Di bawah lebar ini pohonnya tegak.
    static let wideWidth: CGFloat = 900

    init(questions: [AgentQuestion], answers: Binding<[Int: QuestionAnswer]>, marksSuggestion: Bool, status: AgentStatus,
         reply: String?, isLocked: Bool, takesFocus: Bool = true, send: @escaping () -> Void) {
        self.questions = questions
        self._answers = answers
        self.marksSuggestion = marksSuggestion
        self.status = status
        self.reply = reply
        self.isLocked = isLocked
        self.takesFocus = takesFocus
        self.send = send
        _place = State(initialValue: Place(questions: questions, index: Self.firstOpen(questions, answers.wrappedValue)))
    }

    /// Dibuka lagi di pertanyaan pertama yang belum dijawab.
    private static func firstOpen(_ questions: [AgentQuestion], _ answers: [Int: QuestionAnswer]) -> Int {
        questions.indices.first { answers[$0]?.value.isEmpty != false } ?? max(0, questions.count - 1)
    }

    private var current: Int { place.questions == questions ? place.index : Self.firstOpen(questions, answers) }
    private var isLast: Bool { current >= questions.count - 1 }
    private var answered: Int { questions.indices.count { answers[$0]?.value.isEmpty == false } }
    private var isWide: Bool { width >= Self.wideWidth }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top, spacing: 16) {
                StatusPill(status: status)
                if isWide { replyCard }
                Spacer(minLength: 0)
                if questions.count > 1 { pager }
            }
            if !isWide { replyCard }
            if !questions.isEmpty {
                tree(questions[current])
                    .id(current)
                    .melts(on: questions[current])
                    .opacity(isLocked ? 0.45 : 1)
                if !(isWide && questions[current].hasEffects) { footer.opacity(isLocked ? 0.45 : 1) }
            }
        }
        .disabled(isLocked)
        .padding(isWide ? Self.padding : 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { LagoonBackground().clipShape(RoundedRectangle(cornerRadius: Self.radius, style: .continuous)) }
        .surface(RoundedRectangle(cornerRadius: Self.radius, style: .continuous))
        .meltCard(Self.radius)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .focusable(!questions.isEmpty && !isLocked)
        .focusEffectDisabled()
        .focused($focus, equals: .tree)
        .onKeyPress(phases: .down, action: press)
        .onAppear(perform: takeFocus)
        .onChange(of: questions) { _, new in
            place = Place(questions: new, index: Self.firstOpen(new, answers))
            takeFocus()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(questions.isEmpty ? "Status agent" : "Pertanyaan agent")
    }

    private func takeFocus() {
        guard takesFocus, !questions.isEmpty, !isLocked, !Capture.isOffscreen else { return }
        focus = .tree
    }

    // MARK: - Papan ketik

    /// Kotak ketik menerima tombolnya sendiri, jadi angka di sana tetap menjadi teks.
    private func press(_ press: KeyPress) -> KeyPress.Result {
        guard focus != .own, !questions.isEmpty, !isLocked, press.modifiers.subtracting(.numericPad).isEmpty else { return .ignored }
        if press.key == .return {
            advance()
            return .handled
        }
        guard let number = Int(press.characters),
              let branch = questions[current].branches(marksSuggestion: marksSuggestion).first(where: { $0.number == number })
        else { return .ignored }
        pick(branch)
        return .handled
    }

    private func pick(_ branch: DecisionBranch) {
        guard branch.kind != .own else {
            focus = .own
            return
        }
        withAnimation(Theme.ease(reduceMotion)) {
            answers[current] = answers[current] == .option(branch.title) ? nil : .option(branch.title)
        }
        focus = .tree
    }

    private func advance() {
        if !isLast { go(1) } else if answered > 0 { send() }
    }

    private func go(_ step: Int) {
        place = Place(questions: questions, index: min(max(current + step, 0), questions.count - 1))
        focus = .tree
    }

    // MARK: - Baris atas dan bawah

    @ViewBuilder
    private var replyCard: some View {
        if let reply, !reply.isEmpty { ReplyCard(text: reply).id(reply) }
    }

    private var pager: some View {
        HStack(spacing: 2) {
            IconButton(systemImage: "chevron.left", help: "Pertanyaan sebelumnya", size: 34) { go(-1) }
                .disabled(current == 0)
            Text("\(current + 1) dari \(questions.count)")
                .font(.nail(13, .semibold))
                .monospacedDigit()
                .accessibilityLabel("Pertanyaan \(current + 1) dari \(questions.count)")
            IconButton(systemImage: "chevron.right", help: "Pertanyaan berikutnya", size: 34) { go(1) }
                .disabled(isLast)
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 3)
        .floating(Capsule())
    }

    private var footer: some View {
        HStack {
            Spacer(minLength: 0)
            HStack(spacing: 14) {
                Text(caption).font(.nail(12)).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
                if isLast {
                    KitButton("Kirim jawaban", role: .primary, symbol: "arrow.up", action: advance).disabled(answered == 0).fixedSize()
                } else {
                    KitButton("Berikutnya", role: .primary, action: advance).fixedSize()
                }
            }
            .padding(.leading, 20)
            .padding(8)
            .floating(Capsule())
        }
    }

    private var caption: String {
        if answered == 0 { return isLast ? "Pilih atau tulis satu jawaban." : "Boleh dilewati dulu." }
        return answered == questions.count ? "Semua sudah dijawab." : "\(answered) dari \(questions.count) dijawab."
    }

    // MARK: - Pohon

    @ViewBuilder
    private func tree(_ question: AgentQuestion) -> some View {
        let branches = question.branches(marksSuggestion: marksSuggestion)
        let picked = branches.first(where: isPicked)?.number
        Group {
            if isWide {
                wide(question, branches, picked)
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    QuestionNode(question: question).melting(.question, radius: 24)
                    VStack(spacing: 14) {
                        ForEach(branches) { node($0, picked: picked, showsEffects: $0.number == picked) }
                    }
                    .padding(.leading, 44)
                }
            }
        }
        .backgroundPreferenceValue(NodesKey.self) { nodes in
            GeometryReader { area in
                ForEach(links(branches, nodes: nodes), id: \.self) { link in
                    if let from = nodes[link.from], let to = nodes[link.to] {
                        Branch(from: area[from], to: area[to], trunk: isWide ? nil : trunk(link, nodes: nodes, in: area),
                               isOn: link.isOn,
                               delay: link.from == .question ? 0 : 0.16)
                    }
                }
            }
            .accessibilityHidden(true)
        }
    }

    private func wide(_ question: AgentQuestion, _ branches: [DecisionBranch], _ picked: Int?) -> some View {
        let room = width - Self.padding * 2
        return HStack(spacing: room * 0.08) {
            QuestionNode(question: question)
                .melting(.question, radius: 24)
                .frame(width: room * 0.25)
            VStack(spacing: 11) {
                ForEach(branches) { branch in
                    HStack(spacing: room * 0.08) {
                        node(branch, picked: picked, showsEffects: false)
                            .frame(maxWidth: question.hasEffects ? room * 0.26 : .infinity)
                        if question.hasEffects {
                            // "Tulis sendiri" tidak punya akibat, jadi tombolnya memakai ruang itu.
                            if branch.kind == .own { footer } else { effects(of: branch, picked: picked) }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func effects(of branch: DecisionBranch, picked: Int?) -> some View {
        let isPicked = branch.number == picked
        VStack(spacing: 8) {
            // Dipilih: satu kartu per akibat. Selain itu cukup satu kartu, supaya pohonnya tidak penuh.
            ForEach(Array((isPicked ? branch.effects.map { [$0] } : branch.effects.isEmpty ? [] : [branch.effects]).enumerated()),
                    id: \.offset) { position, lines in
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(lines, id: \.self) { line in
                        Text(line).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .font(.nail(isPicked ? 14 : 13, isPicked ? .semibold : .medium))
                .foregroundStyle(isPicked ? Theme.text : Theme.secondary)
                .padding(.horizontal, 18)
                .padding(.vertical, isPicked ? 14 : 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .floating(RoundedRectangle(cornerRadius: 20, style: .continuous), fill: picked == nil || isPicked ? Theme.base : Theme.branchDim)
                .melting(.effect(branch.number, position), radius: 20)
            }
        }
        .frame(maxWidth: .infinity)
        // Akibatnya sudah dibacakan bersama pilihannya.
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func node(_ branch: DecisionBranch, picked: Int?, showsEffects: Bool) -> some View {
        let isPicked = branch.number == picked, isDim = picked != nil && !isPicked
        Group {
            if branch.kind == .own {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    NumberBadge(number: branch.number, isPicked: isPicked)
                    TextField("Tulis sendiri", text: own, prompt: Text("Tulis sendiri…").foregroundStyle(Theme.secondary), axis: .vertical)
                        .textFieldStyle(.plain)
                        .lineLimit(1...4)
                        .font(.nail(14, .semibold))
                        .focused($focus, equals: .own)
                        .onSubmit { if answers[current]?.value.isEmpty == false { advance() } }
                        .accessibilityLabel("Jawaban sendiri untuk: \(questions[current].text)")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { focus = .own }
                .floating(OptionNode.shape, fill: isDim ? Theme.branchDim : Theme.base)
                .outlined(isPicked: isPicked, isFocused: focus == .own)
            } else {
                OptionNode(branch: branch, isPicked: isPicked, isDim: isDim, showsEffects: showsEffects) { pick(branch) }
            }
        }
        .melting(.branch(branch.number), radius: 22)
    }

    private func isPicked(_ branch: DecisionBranch) -> Bool {
        switch answers[current] {
        case .option(let text): branch.kind != .own && branch.title == text
        case .own(let text): branch.kind == .own && !text.isEmpty
        case nil: false
        }
    }

    private var own: Binding<String> {
        // Isian yang baru ditutup tidak boleh menulis ke pertanyaan berikutnya.
        let index = current
        return Binding {
            if case .own(let text) = answers[index] { text } else { "" }
        } set: { text in
            // TextField bisa menulis ulang teks kosong saat fokusnya pindah; pilihan tidak boleh ikut lepas.
            if text.isEmpty, case .option = answers[index] { return }
            answers[index] = text.isEmpty ? nil : .own(text)
        }
    }

    // MARK: - Garis

    private struct Link: Hashable { let from, to: Node; let isOn: Bool }

    /// Batang pohon tegak: garis putus-putus dimulai dari cabang di atasnya, supaya titiknya tidak menumpuk.
    private func trunk(_ link: Link, nodes: [Node: Anchor<CGRect>], in area: GeometryProxy) -> CGFloat {
        let top = nodes[.question].map { area[$0].maxY } ?? 0
        guard !link.isOn, case .branch(let number) = link.to, let above = nodes[.branch(number - 1)] else { return top }
        return area[above].midY - Curve.bend
    }

    private func links(_ branches: [DecisionBranch], nodes: [Node: Anchor<CGRect>]) -> [Link] {
        branches.flatMap { branch -> [Link] in
            let on = isPicked(branch)
            return [Link(from: .question, to: .branch(branch.number), isOn: on)]
                + (0..<AgentQuestion.maxEffects).filter { nodes[.effect(branch.number, $0)] != nil }
                    .map { Link(from: .branch(branch.number), to: .effect(branch.number, $0), isOn: on) }
        }
        // Garis yang dipilih digambar terakhir, supaya tidak tertutup.
        .sorted { !$0.isOn && $1.isOn }
    }
}

// MARK: - Simpul

private nonisolated enum Node: Hashable, Sendable { case question, branch(Int), effect(Int, Int) }

private nonisolated struct NodesKey: PreferenceKey {
    static let defaultValue: [Node: Anchor<CGRect>] = [:]
    static func reduce(value: inout [Node: Anchor<CGRect>], nextValue: () -> [Node: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

private extension View {
    func node(_ node: Node) -> some View { anchorPreference(key: NodesKey.self, value: .bounds) { [node: $0] } }

    /// Kartu yang ikut meleleh saat pertanyaannya berganti.
    func melting(_ node: Node, radius: CGFloat) -> some View { self.node(node).meltCard(radius) }

    /// Kartu di atas latar cair. Bayangan terang milik `surface` menjadi pendar putih di atas warna, jadi tidak dipakai.
    func floating(_ shape: some Shape, fill: Color = Theme.base) -> some View {
        background { shape.fill(fill).shadow(color: .black.opacity(0.18), radius: 9, y: Capture.flip(5)) }
    }

    func outlined(isPicked: Bool, isFocused: Bool) -> some View {
        focusEffectDisabled().overlay {
            OptionNode.shape.strokeBorder(Theme.coralText, lineWidth: 3).opacity(isPicked ? 1 : 0)
            OptionNode.shape.strokeBorder(Theme.coralText, lineWidth: 2).padding(-5)
                .opacity(isFocused && !Capture.isOffscreen ? 1 : 0)
        }
    }
}

private struct QuestionNode: View {
    let question: AgentQuestion

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Perlu Anda")
                .font(.nail(12, .semibold))
                .foregroundStyle(Theme.coralText)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Theme.highlight, in: Capsule())
            Text(question.text).font(.nail(21, .bold)).textSelection(.enabled)
            if let why = question.why {
                Text(why).font(.nail(13)).foregroundStyle(Theme.secondary).textSelection(.enabled)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .floating(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

private struct NumberBadge: View {
    let number: Int
    let isPicked: Bool

    var body: some View {
        Text("\(number)")
            .font(.nail(12, .bold))
            .foregroundStyle(isPicked ? Theme.onCoral : Theme.secondary)
            .frame(width: 24, height: 24)
            .background(isPicked ? Theme.coral : Theme.skeleton, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .accessibilityHidden(true)
    }
}

private struct OptionNode: View {
    let branch: DecisionBranch
    let isPicked: Bool
    let isDim: Bool
    let showsEffects: Bool
    let action: () -> Void

    static let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

    @FocusState private var focused: Bool

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                NumberBadge(number: branch.number, isPicked: isPicked)
                VStack(alignment: .leading, spacing: 4) {
                    Text(branch.title).font(.nail(isPicked ? 16 : 14, isPicked ? .bold : .semibold))
                        .foregroundStyle(isDim ? Theme.secondary : Theme.text)
                    if branch.isSuggested {
                        Text("Saran agent").font(.nail(12, .semibold)).foregroundStyle(Theme.coralText)
                    }
                    if showsEffects {
                        ForEach(branch.effects, id: \.self) { effect in
                            Label(effect, systemImage: "arrow.turn.down.right").font(.nail(13)).foregroundStyle(Theme.text)
                        }
                        .padding(.top, 2)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Self.shape)
        }
        .buttonStyle(FloatingPress(fill: isDim ? Theme.branchDim : Theme.base))
        .focusable(interactions: .activate)
        .focused($focused)
        .outlined(isPicked: isPicked, isFocused: focused)
        .accessibilityLabel(branch.effects.isEmpty ? branch.title : "\(branch.title). Akibat: \(branch.effects.joined(separator: ". "))")
        .accessibilityHint(branch.isSuggested ? "Saran agent" : "")
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }
}

private struct FloatingPress: ButtonStyle {
    let fill: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.floating(OptionNode.shape, fill: fill).jelly(configuration.isPressed)
    }
}

// MARK: - Garis cabang

/// Satu garis: putus-putus, lalu tebal dan mengalir dari pangkalnya setelah dipilih.
private struct Branch: View {
    let from: CGRect
    let to: CGRect
    /// Awal garis di pohon tegak; `nil` di pohon lebar.
    let trunk: CGFloat?
    let isOn: Bool
    let delay: Double

    @State private var flow = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let curve = Curve(start: trunk.map { CGPoint(x: from.minX + 22, y: $0) } ?? CGPoint(x: from.maxX, y: from.midY),
                          end: CGPoint(x: to.minX, y: to.midY), isUpright: trunk != nil)
        if isOn {
            curve.trim(from: 0, to: Capture.isOffscreen || reduceMotion ? 1 : flow)
                .stroke(Theme.coralText, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .onAppear { withAnimation(Theme.ease(reduceMotion)?.delay(delay)) { flow = 1 } }
        } else {
            curve.stroke(Theme.coralText.opacity(0.65), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.5, 6]))
        }
    }
}

private nonisolated struct Curve: Shape {
    static let bend: CGFloat = 18

    var start: CGPoint
    var end: CGPoint
    let isUpright: Bool

    var animatableData: AnimatablePair<CGPoint.AnimatableData, CGPoint.AnimatableData> {
        get { AnimatablePair(start.animatableData, end.animatableData) }
        set { start.animatableData = newValue.first; end.animatableData = newValue.second }
    }

    func path(in _: CGRect) -> Path {
        Path { path in
            path.move(to: start)
            if isUpright {
                path.addLine(to: CGPoint(x: start.x, y: max(start.y, end.y - Self.bend)))
                path.addQuadCurve(to: end, control: CGPoint(x: start.x, y: end.y))
            } else {
                let middle = (start.x + end.x) / 2
                path.addCurve(to: end, control1: CGPoint(x: middle, y: start.y), control2: CGPoint(x: middle, y: end.y))
            }
        }
    }
}

// MARK: - Status dan balasan

private struct StatusPill: View {
    let status: AgentStatus

    var body: some View {
        HStack(spacing: 10) {
            if status.isWorking {
                Spinner(size: 14, color: Theme.coral)
            } else {
                Circle().fill(Theme.coral).frame(width: 8, height: 8)
            }
            Text(status.text).lineLimit(1).truncationMode(.middle)
            if let since = status.since {
                TimelineView(.periodic(from: since, by: 1)) { context in
                    Text(Self.duration(context.date.timeIntervalSince(since)))
                        .monospacedDigit()
                        .foregroundStyle(Theme.onPill.opacity(0.75))
                }
                .fixedSize()
                .accessibilityHidden(true)
            }
        }
        .font(.nail(13, .semibold))
        .foregroundStyle(Theme.onPill)
        .padding(.horizontal, 16)
        .frame(minHeight: 40)
        .floating(Capsule(), fill: Theme.pill)
        .accessibilityElement(children: .combine)
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let whole = max(0, Int(seconds))
        return whole < 60 ? "\(whole) dtk" : "\(whole / 60) mnt \(whole % 60) dtk"
    }
}

/// Balasan agent, tiga baris sampai pemilik membukanya.
private struct ReplyCard: View {
    let text: String

    @State private var isOpen = false
    @State private var shown: CGFloat = 0
    @State private var whole: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var preview: Text { Text(MarkdownText.preview(text)).font(.nail(14)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if isOpen {
                MarkdownText(text)
            } else {
                preview
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { shown = $0 }
                    .background(alignment: .top) {
                        preview
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { whole = $0 }
                            .hidden()
                    }
            }
            if isOpen || whole > shown + 2 {
                Button(isOpen ? "Ringkas" : "Selengkapnya") {
                    withAnimation(Theme.ease(reduceMotion)) { isOpen.toggle() }
                }
                .buttonStyle(.plain)
                .font(.nail(13, .semibold))
                .foregroundStyle(Theme.coralText)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 11)
        .frame(maxWidth: 720, alignment: .leading)
        .floating(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Balasan agent")
    }
}
