import SwiftUI

/// Isian angka dengan tombol kurang dan tambah. Nilainya dijepit di rentangnya.
struct KitNumberInput: View {
    let label: String
    @Binding var value: Int
    var range: ClosedRange<Int>
    var suffix: String?
    var detail: String?

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.nail(14, .semibold))
                if let detail { Text(detail).font(.nail(13)).foregroundStyle(Theme.secondary) }
            }
            Spacer(minLength: 12)
            HStack(spacing: 0) {
                step(symbol: "minus", help: "Kurangi \(label)", enabled: value > range.lowerBound) { value -= 1 }
                Text(suffix == nil ? "\(value)" : "\(value) \(suffix!)")
                    .font(.nail(14, .bold))
                    .frame(minWidth: 64)
                    .multilineTextAlignment(.center)
                step(symbol: "plus", help: "Tambah \(label)", enabled: value < range.upperBound) { value += 1 }
            }
            .padding(.horizontal, 4)
            .frame(height: Theme.fieldHeight)
            .surface(Capsule(), .sunken, amount: 1)
        }
        .frame(minHeight: 52)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
        .accessibilityValue("\(value)")
    }

    private func step(symbol: String, help: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        IconButton(systemImage: symbol, help: help, look: .raised, size: 40) {
            guard enabled else { return }
            action()
        }
        .disabled(!enabled)
    }
}
