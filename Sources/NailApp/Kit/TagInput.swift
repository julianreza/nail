import SwiftUI

/// Isian label: pil-pil yang sudah dipakai, dan kotak untuk menambah yang baru.
struct KitTagInput: View {
    let label: String
    @Binding var tags: [String]
    var placeholder = "Tambah label"
    var hint: String?

    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(.nail(13)).foregroundStyle(Theme.secondary)
            HStack(spacing: 10) {
                ForEach(tags, id: \.self) { tag in
                    HStack(spacing: 8) {
                        Text(tag).font(.nail(13, .semibold))
                        Button {
                            tags.removeAll { $0 == tag }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Theme.secondary)
                                .padding(4)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Lepas label \(tag)")
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 36)
                    .surface(Capsule(), .raised, amount: 0.6)
                }
                TextField(placeholder, text: $draft)
                    .textFieldStyle(.plain)
                    .font(.nail(14))
                    .focused($focused)
                    .onSubmit(add)
                    .frame(minWidth: 120)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 52, alignment: .leading)
            .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous), .sunken, amount: 1.1)
            .kitFocusRing(focused, RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            if let hint {
                Text(hint).font(.nail(12)).foregroundStyle(Theme.secondary)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func add() {
        let tag = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tag.isEmpty, !tags.contains(tag) else { draft = ""; return }
        tags.append(tag)
        draft = ""
    }
}
