import NailCore
import SwiftUI

/// Pertanyaan agent, satu per satu, dijawab dengan klik atau teks sendiri. Semua jawaban dikirim sekaligus.
///
/// Setiap pertanyaan punya satu jawaban: mengetik sendiri melepas pilihannya, dan memilih mengosongkan teksnya.
struct QuestionCard: View {
    let questions: [AgentQuestion]
    @Binding var answers: [Int: QuestionAnswer]
    /// Skill bawaan menaruh saran agent di pilihan pertama.
    var marksSuggestion = false
    let send: () -> Void

    static let noPreference = "Terserah agent"

    @State private var index: Int

    init(questions: [AgentQuestion], answers: Binding<[Int: QuestionAnswer]>, marksSuggestion: Bool = false,
         send: @escaping () -> Void) {
        self.questions = questions
        self._answers = answers
        self.marksSuggestion = marksSuggestion
        self.send = send
        // Dibuka lagi di pertanyaan pertama yang belum dijawab.
        let next = questions.indices.first { answers.wrappedValue[$0]?.value.isEmpty != false }
        _index = State(initialValue: next ?? max(0, questions.count - 1))
    }

    private var isLast: Bool { index == questions.count - 1 }
    private var answered: Int {
        questions.indices.count { answers[$0]?.value.isEmpty == false }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            row(questions[index])
                .id(index)
            HStack(spacing: 14) {
                if index > 0 {
                    KitButton("Sebelumnya", symbol: "chevron.left") { index -= 1 }
                }
                Text(caption).font(.nail(12)).foregroundStyle(Theme.secondary)
                Spacer(minLength: 8)
                if isLast {
                    KitButton("Kirim jawaban", role: .primary, action: send)
                        .disabled(answered == 0)
                } else {
                    KitButton("Berikutnya", role: .primary) { index += 1 }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Pertanyaan agent")
    }

    private var caption: String {
        if answered == 0 { return isLast ? "Pilih atau tulis minimal satu jawaban." : "Boleh dilewati dulu." }
        return answered == questions.count ? "Semua sudah dijawab." : "\(answered) dari \(questions.count) dijawab. Sisanya boleh kosong."
    }

    private func row(_ question: AgentQuestion) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                if questions.count > 1 {
                    Text("Pertanyaan \(index + 1) dari \(questions.count)").font(.nail(12, .semibold)).foregroundStyle(Theme.secondary)
                }
                Text(question.text)
                    .font(.nail(20, .bold))
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            VStack(spacing: 12) {
                ForEach(question.options, id: \.self) { option in
                    choice(option, isSuggested: marksSuggestion && question.options.count > 1 && option == question.options[0])
                }
                if !question.options.contains(Self.noPreference) { choice(Self.noPreference) }
            }
            KitTextField("", text: own, placeholder: question.options.isEmpty ? "Tulis jawaban" : "Atau tulis jawaban sendiri")
                .onSubmit {
                    guard answers[index]?.value.isEmpty == false else { return }
                    if isLast { send() } else { index += 1 }
                }
                .accessibilityLabel("Jawaban sendiri untuk: \(question.text)")
        }
        .frame(maxWidth: 680, alignment: .leading)
    }

    private func choice(_ option: String, isSuggested: Bool = false) -> some View {
        QuestionOption(title: option, isSuggested: isSuggested, isPicked: answers[index] == .option(option)) {
            answers[index] = answers[index] == .option(option) ? nil : .option(option)
        }
    }

    private var own: Binding<String> {
        // Isian yang baru ditutup tidak boleh menulis ke pertanyaan berikutnya.
        let index = index
        return Binding {
            if case .own(let text) = answers[index] { text } else { "" }
        } set: { text in
            // TextField bisa menulis ulang teks kosong saat fokusnya pindah; pilihan tidak boleh ikut lepas.
            if text.isEmpty, case .option = answers[index] { return }
            answers[index] = text.isEmpty ? nil : .own(text)
        }
    }
}

private struct QuestionOption: View {
    let title: String
    let isSuggested: Bool
    let isPicked: Bool
    let action: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        Button(action: action) {
            HStack(spacing: 10) {
                Text(title)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if isSuggested {
                    Text("Saran agent").font(.nail(12)).foregroundStyle(isPicked ? Theme.coralText : Theme.secondary)
                }
                if isPicked { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)) }
            }
            .font(.nail(14, .semibold))
            .foregroundStyle(isPicked ? Theme.coralText : Theme.text)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: Theme.controlHeight, alignment: .leading)
        }
        .buttonStyle(KitPressStyle(shape: shape, depth: isPicked ? .sunken : .raised, amount: 0.8,
                                   fill: isPicked ? Theme.highlight : Theme.base))
        .focusable(interactions: .activate)
        .focused($focused)
        .kitFocusRing(focused, shape)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }
}
