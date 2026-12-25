import SwiftUI

/// Pilihan satu nilai dari daftar. Tertutup tampak seperti isian; terbuka seperti menu.
struct KitSelect<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [KitOption]
    var label: String?
    var placeholder = "Pilih"
    let id: (Value) -> String
    let decode: (String) -> Value?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let label {
                Text(label).font(.nail(13)).foregroundStyle(Theme.secondary)
            }
            Button {
                withAnimation(Theme.ease(reduceMotion)) { open.toggle() }
            } label: {
                HStack(spacing: 12) {
                    if let symbol = currentOption?.symbol {
                        Image(systemName: symbol).font(.system(size: 14, weight: .semibold))
                    }
                    Text(currentOption?.name ?? placeholder)
                        .font(.nail(14)).foregroundStyle(Theme.text)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.secondary)
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
                .padding(.horizontal, 16)
                .frame(minHeight: Theme.fieldHeight)
                .surface(Capsule(), .raised, amount: 0.9)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .focusable(interactions: .activate)
            .focused($focused)
            .kitFocusRing(focused, Capsule())
            .popover(isPresented: $open, arrowEdge: .bottom) {
                panel
            }
        }
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(options) { option in
                let on = option.id == id(selection)
                Button {
                    if let value = decode(option.id) { selection = value }
                    withAnimation(Theme.ease(reduceMotion)) { open = false }
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.name).font(.nail(14, .medium))
                            if let detail = option.detail {
                                Text(detail).font(.nail(12)).foregroundStyle(Theme.secondary)
                            }
                        }
                        Spacer(minLength: 12)
                        if on { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)) }
                    }
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 52, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isSelected] : [])
            }
        }
        .frame(minWidth: 240, alignment: .leading)
        .padding(8)
        .background(Theme.base)
        .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    private var currentOption: KitOption? {
        options.first { $0.id == id(selection) }
    }
}

extension KitSelect where Value: RawRepresentable, Value.RawValue == String {
    init(selection: Binding<Value>, options: [KitOption], label: String? = nil, placeholder: String = "Pilih") {
        self.init(selection: selection, options: options, label: label, placeholder: placeholder,
                  id: { $0.rawValue }, decode: { Value(rawValue: $0) })
    }
}

extension KitSelect where Value == String {
    init(selection: Binding<String>, options: [KitOption], label: String? = nil, placeholder: String = "Pilih") {
        self.init(selection: selection, options: options, label: label, placeholder: placeholder,
                  id: { $0 }, decode: { $0 })
    }
}
