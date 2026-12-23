import SwiftUI

/// Pilihan bersegmen: jalur cekung, satu pilihan timbul di dalamnya.
struct KitSegmented<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [KitOption]
    var label: String?
    /// Bagaimana nilai pemilihan menjadi id pilihan, dan sebaliknya.
    let id: (Value) -> String
    let decode: (String) -> Value?

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options) { option in
                let on = option.id == id(selection)
                Button {
                    if let value = decode(option.id) { selection = value }
                } label: {
                    HStack(spacing: 6) {
                        Text(option.name)
                        if let detail = option.detail {
                            Text(detail).font(.nail(12)).foregroundStyle(Theme.secondary)
                        }
                    }
                    .font(.nail(14, .semibold))
                    .foregroundStyle(on ? Theme.text : Theme.secondary)
                    .padding(.horizontal, 20)
                    .frame(minHeight: 42)
                    .surface(Capsule(), on ? .raised : .flat, amount: 0.7, fill: on ? Theme.knob : .clear)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.name)
                .accessibilityAddTraits(on ? [.isSelected] : [])
            }
        }
        .padding(5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(Capsule(), .sunken, amount: 1.1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label ?? "Pilihan")
    }
}

extension KitSegmented where Value: RawRepresentable, Value.RawValue == String {
    init(selection: Binding<Value>, options: [KitOption], label: String? = nil) {
        self.init(selection: selection, options: options, label: label,
                  id: { $0.rawValue }, decode: { Value(rawValue: $0) })
    }
}

extension KitSegmented where Value == String {
    init(selection: Binding<String>, options: [KitOption], label: String? = nil) {
        self.init(selection: selection, options: options, label: label,
                  id: { $0 }, decode: { $0 })
    }
}
