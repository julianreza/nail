import SwiftUI

/// Kotak centang dengan satu baris keterangan.
struct KitCheckbox: View {
    let title: String
    var detail: String?
    @Binding var isOn: Bool
    /// Sebagian isinya terpilih; kotaknya menampilkan garis.
    var mixed = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(spacing: 12) {
                box
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.nail(14))
                    if let detail { Text(detail).font(.nail(13)).foregroundStyle(Theme.secondary) }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isOn ? "dipilih" : "tidak dipilih")
    }

    private var box: some View {
        ZStack {
            Well(shape: RoundedRectangle(cornerRadius: 9, style: .continuous), width: 26,
                 depth: isOn || mixed ? .raised : .sunken,
                 amount: 0.7,
                 fill: isOn || mixed ? Theme.coral : Theme.base)
            if isOn || mixed {
                Image(systemName: mixed ? "minus" : "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.onCoral)
            }
        }
        .animation(Theme.hover(reduceMotion), value: isOn)
    }
}
