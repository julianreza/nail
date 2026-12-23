import SwiftUI

/// Balasan agent bisa disalin, diulang, dan dinilai. Satu baris ikon, tidak lebih.
struct MessageActions: View {
    var copied = false
    var version: (index: Int, total: Int)?
    var rating: Int?
    var speaking = false
    var onCopy: () -> Void = {}
    var onRetry: () -> Void = {}
    var onVersion: (Int) -> Void = { _ in }
    var onRate: (Int) -> Void = { _ in }
    var onSpeak: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                IconButton(systemImage: copied ? "checkmark" : "doc.on.doc",
                           help: copied ? "Tersalin" : "Salin", size: 40, action: onCopy)
                IconButton(systemImage: "arrow.clockwise", help: "Buat ulang", size: 40, action: onRetry)
                if let version {
                    HStack(spacing: 0) {
                        IconButton(systemImage: "chevron.left", help: "Versi sebelumnya", size: 28) {
                            onVersion(version.index - 1)
                        }
                        Text("\(version.index)/\(version.total)")
                            .font(.nail(13))
                            .foregroundStyle(Theme.secondary)
                            .frame(minWidth: 34)
                        IconButton(systemImage: "chevron.right", help: "Versi berikutnya", size: 28) {
                            onVersion(version.index + 1)
                        }
                    }
                }
                IconButton(systemImage: "hand.thumbsup", help: "Bagus", isOn: rating == 1, size: 40) {
                    onRate(rating == 1 ? 0 : 1)
                }
                IconButton(systemImage: "hand.thumbsdown", help: "Kurang", isOn: rating == -1, size: 40) {
                    onRate(rating == -1 ? 0 : -1)
                }
                IconButton(systemImage: speaking ? "pause.fill" : "speaker.wave.2", help: "Bacakan", size: 40, action: onSpeak)
            }
            if rating == -1 {
                KitFlow(spacing: 10, rowSpacing: 10) {
                    ForEach(["Salah paham", "Terlalu panjang", "Kode keliru"], id: \.self) { reason in
                        KitButton(reason, compact: true) { onRate(-2) }
                    }
                }
            }
        }
    }
}
