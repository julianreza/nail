import SwiftUI

/// Keadaan kosong: satu ikon atau Tetes, satu kalimat, satu tombol.
struct EmptyState: View {
    let title: String
    var detail: String?
    var symbol = "tray"
    /// Menggantikan ikonnya di layar kosong yang utama.
    var mascot: Tetes?
    /// Judul tombol dan tindakannya; kosong berarti tanpa tombol.
    var action: (title: String, run: () -> Void)?

    init(title: String, detail: String? = nil, symbol: String = "tray", mascot: Tetes? = nil, action: (title: String, run: () -> Void)? = nil) {
        self.title = title
        self.detail = detail
        self.symbol = symbol
        self.mascot = mascot
        self.action = action
    }

    var body: some View {
        VStack(spacing: 12) {
            if let mascot {
                mascot
            } else {
                ZStack {
                    Well(shape: Circle(), width: 60, depth: .raised, amount: 0.8)
                    Image(systemName: symbol)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Theme.secondary)
                }
            }
            Text(title).font(.nail(16, .bold))
            if let detail {
                Text(detail)
                    .font(.nail(13))
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 280)
            }
            if let action {
                KitButton(action.title, role: .secondary, action: action.run)
                    .padding(.top, 4)
            }
        }
        .padding(.vertical, 26)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
        .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous), .sunken, amount: 1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}
