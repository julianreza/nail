import SwiftUI

/// Pindah halaman di daftar panjang.
struct KitPagination: View {
    @Binding var page: Int
    let pageCount: Int
    var rangeLabel: String?

    var body: some View {
        HStack(spacing: 4) {
            if let rangeLabel {
                Text(rangeLabel).font(.nail(13)).foregroundStyle(Theme.secondary).padding(.trailing, 8)
            }
            IconButton(systemImage: "chevron.left", help: "Sebelumnya", look: .raised, size: 40) {
                page = max(1, page - 1)
            }
            .disabled(page <= 1)
            ForEach(1...max(1, pageCount), id: \.self) { index in
                Button {
                    page = index
                } label: {
                    Text("\(index)")
                        .font(.nail(13, .semibold))
                        .foregroundStyle(index == page ? Theme.onCoral : Theme.text)
                        .frame(width: 36, height: 36)
                        .surface(Circle(), .flat, fill: index == page ? Theme.coral : .clear)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Halaman \(index)")
                .accessibilityAddTraits(index == page ? [.isSelected] : [])
            }
            IconButton(systemImage: "chevron.right", help: "Berikutnya", look: .raised, size: 40) {
                page = min(pageCount, page + 1)
            }
            .disabled(page >= pageCount)
        }
    }
}
