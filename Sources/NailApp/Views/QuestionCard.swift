import NailCore
import SwiftUI

/// Pertanyaan agent yang bisa dijawab dengan klik. Setiap pertanyaan punya satu jawaban:
/// mengetik sendiri melepas pilihannya, dan memilih mengosongkan teksnya.
struct QuestionCard: View {
    let questions: [AgentQuestion]
    @Binding var answers: [Int: QuestionAnswer]
    let send: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            ForEach(Array(questions.enumerated()), id: \.offset) { index, question in
                row(index, question)
            }
            HStack(spacing: 14) {
                Text(caption).font(.nail(12)).foregroundStyle(Theme.secondary)
                Spacer(minLength: 8)
                KitButton("Kirim jawaban", role: .primary, action: send)
                    .disabled(answered == 0)
            }
        }
        .padding(20)
        .surface(RoundedRectangle(cornerRadius: 24, style: .continuous), .raised, amount: 0.8)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Pertanyaan agent")
    }

    private var answered: Int {
        questions.indices.count { answers[$0]?.value.isEmpty == false }
    }

    private var caption: String {
        if answered == 0 { return "Pilih atau tulis minimal satu jawaban." }
        return answered == questions.count ? "Semua sudah dijawab." : "\(answered) dari \(questions.count) dijawab. Sisanya boleh kosong."
    }

    private func row(_ index: Int, _ question: AgentQuestion) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(questions.count > 1 ? "\(index + 1). \(question.text)" : question.text)
                .font(.nail(14, .semibold))
                .fixedSize(horizontal: false, vertical: true)
            if !question.options.isEmpty {
                KitFlow(spacing: 12, rowSpacing: 12) {
                    ForEach(question.options, id: \.self) { option in
                        QuestionOption(title: option, isPicked: answers[index] == .option(option)) {
                            answers[index] = answers[index] == .option(option) ? nil : .option(option)
                        }
                    }
                }
            }
            KitTextField("", text: own(index), placeholder: question.options.isEmpty ? "Tulis jawaban" : "Jawaban lain")
                .accessibilityLabel("Jawaban sendiri untuk: \(question.text)")
        }
    }

    private func own(_ index: Int) -> Binding<String> {
        Binding {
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
    let isPicked: Bool
    let action: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        Button(action: action) {
            HStack(spacing: 8) {
                if isPicked { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)) }
                Text(title).multilineTextAlignment(.leading)
            }
            .font(.nail(13, .semibold))
            .foregroundStyle(isPicked ? Theme.coralText : Theme.text)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(minHeight: Theme.smallControlHeight)
        }
        .buttonStyle(KitPressStyle(shape: shape, depth: isPicked ? .sunken : .raised, amount: 0.8,
                                   fill: isPicked ? Theme.highlight : Theme.base))
        .focusable(interactions: .activate)
        .focused($focused)
        .kitFocusRing(focused, shape)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }
}
