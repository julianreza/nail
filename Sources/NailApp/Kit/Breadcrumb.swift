import SwiftUI

/// Lokasi saat ini di dalam app, mis. nail › Pembayaran QRIS › Dokumen › 03 Spec.
struct KitBreadcrumb: View {
    let items: [String]
    /// Menyembunyikan bagian tengah kalau jalurnya panjang.
    var collapsed = false

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(shown.enumerated()), id: \.offset) { index, item in
                if index > 0 {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.secondary)
                }
                if index == shown.count - 1 {
                    Text(item).font(.nail(14, .semibold)).foregroundStyle(Theme.text)
                } else {
                    Text(item).font(.nail(14)).foregroundStyle(Theme.secondary)
                }
            }
            if collapsed {
                IconButton(systemImage: "ellipsis", help: "Tampilkan semua", size: 32) {}
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .frame(minHeight: 40)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(items.joined(separator: ", "))
    }

    /// Saat diciutkan, hanya dua item pertama dan satu terakhir yang tampil.
    private var shown: [String] {
        guard collapsed, items.count > 3 else { return items }
        return Array(items.prefix(2)) + [items[items.count - 1]]
    }
}
