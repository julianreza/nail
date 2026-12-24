import SwiftUI

/// Daftar warna dari tabel token di spec bagian 10. Ditampilkan di galeri supaya
/// pemilik bisa memeriksa tokennya sendiri.
struct ColorSwatches: View {
    private static let tokens: [(name: String, light: String, color: Color)] = [
        ("Dasar", "#EBE9E5", Theme.base),
        ("Cahaya", "#FFFFFF", Theme.light),
        ("Bayangan", "#CDC8C1", Theme.shade),
        ("Teks", "#2B2A2D", Theme.text),
        ("Teks kedua", "#635F5B", Theme.secondary),
        ("Hijau laut", "#2FB3A8", Theme.coral),
        ("Teks hijau laut", "#0B625B", Theme.coralText),
        ("Gagal", "#A3352A", Theme.danger),
        ("Lulus", "#4F6814", Theme.success),
        ("Baca", "#F8F7F5", Theme.reading),
    ]

    var body: some View {
        KitFlow(spacing: 20, rowSpacing: 20) {
            ForEach(Self.tokens, id: \.name) { token in
                VStack(alignment: .leading, spacing: 8) {
                    Color.clear
                        .frame(width: 96, height: 56)
                        .surface(RoundedRectangle(cornerRadius: 20, style: .continuous), .raised, amount: 0.6, fill: token.color)
                    Text(token.name).font(.nail(13, .semibold))
                    Text(token.light).font(.nail(12)).foregroundStyle(Theme.secondary)
                }
                .frame(width: 96, alignment: .leading)
            }
        }
    }
}
