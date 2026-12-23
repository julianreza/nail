import SwiftUI

/// Penilaian 1 sampai 5 bintang untuk hasil satu ticket.
struct KitRating: View {
    @Binding var value: Int
    var maximum = 5
    var label: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let label {
                Text(label).font(.nail(13)).foregroundStyle(Theme.secondary)
            }
            HStack(spacing: 10) {
                ForEach(1...maximum, id: \.self) { index in
                    Button {
                        value = value == index ? 0 : index
                    } label: {
                        Image(systemName: index <= value ? "star.fill" : "star")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(index <= value ? Theme.coralText : Theme.secondary)
                            .frame(width: 40, height: 40)
                            .surface(Circle(), index <= value ? .raised : .flat, amount: 0.6)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(index) dari \(maximum)")
                }
                Text(value == 0 ? "Belum dinilai" : "\(value) dari \(maximum)")
                    .font(.nail(13)).foregroundStyle(Theme.secondary)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label ?? "Nilai")
        .accessibilityValue("\(value)")
    }
}
