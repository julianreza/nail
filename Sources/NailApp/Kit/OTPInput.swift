import SwiftUI

/// Kode enam angka dari perangkat lain, satu kotak per angka.
struct KitOTPInput: View {
    let label: String
    @Binding var code: String
    var length = 6
    var message: String?
    var isInvalid = false

    @FocusState private var focused: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(label).font(.nail(13)).foregroundStyle(Theme.secondary)
            HStack(spacing: 10) {
                ForEach(0..<length, id: \.self) { index in
                    box(index)
                }
            }
            if let message {
                Text(message)
                    .font(.nail(13))
                    .foregroundStyle(isInvalid ? Theme.coralText : Theme.secondary)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func box(_ index: Int) -> some View {
        TextField("", text: binding(index))
            .textFieldStyle(.plain)
            .font(.nail(20, .bold))
            .multilineTextAlignment(.center)
            .focused($focused, equals: index)
            .frame(width: 56, height: 56)
            .surface(RoundedRectangle(cornerRadius: 18, style: .continuous), .sunken, amount: 1)
            .kitFocusRing(focused == index, RoundedRectangle(cornerRadius: 18, style: .continuous))
            .onChange(of: code) { _, newValue in
                code = String(newValue.filter(\.isNumber).prefix(length))
            }
            .accessibilityLabel("Angka ke-\(index + 1)")
    }

    private func binding(_ index: Int) -> Binding<String> {
        Binding(
            get: {
                let characters = Array(code)
                return index < characters.count ? String(characters[index]) : ""
            },
            set: { newValue in
                var characters = Array(code)
                while characters.count <= index { characters.append(" ") }
                let digit = newValue.last.map(String.init) ?? " "
                characters[index] = Character(digit)
                code = String(characters).trimmingCharacters(in: .whitespaces)
                if !digit.trimmingCharacters(in: .whitespaces).isEmpty, index + 1 < length {
                    focused = index + 1
                }
            }
        )
    }
}
