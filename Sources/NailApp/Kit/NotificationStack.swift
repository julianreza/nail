import SwiftUI

/// Satu kabar di tumpukan notifikasi.
struct KitNotice: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
    /// Kosong berarti tanpa tombol.
    var action: String?
}

/// Kabar terbaru di depan, yang lama mengintip di belakangnya.
struct KitNotificationStack: View {
    let notices: [KitNotice]
    var onAction: (KitNotice) -> Void = { _ in }
    /// Nil untuk kabar yang harus tetap terlihat: tidak ada tombol Tutup.
    var onDismiss: ((KitNotice) -> Void)? = { _ in }

    var body: some View {
        ZStack(alignment: .top) {
            if notices.count > 1 {
                Color.clear
                    .frame(height: 60)
                    .frame(maxWidth: .infinity)
                    .surface(RoundedRectangle(cornerRadius: 24, style: .continuous), .raised, amount: 0.6)
                    .padding(.horizontal, 24)
                    .offset(y: 16)
                    .zIndex(0)
            }
            if let given = notices.first {
                Color.clear
                    .frame(height: 60)
                    .frame(maxWidth: .infinity)
                    .surface(RoundedRectangle(cornerRadius: 26, style: .continuous), .raised, amount: 0.8)
                    .padding(.horizontal, 12)
                    .offset(y: 8)
                    .zIndex(1)
                card(given).zIndex(2)
            } else {
                HStack(spacing: 8) {
                    Text("Semua sudah dibaca.").font(.nail(13)).foregroundStyle(Theme.secondary)
                    Spacer(minLength: 8)
                    Button("Tampilkan lagi") {}
                        .buttonStyle(.plain)
                        .font(.nail(13, .semibold))
                        .foregroundStyle(Theme.coralText)
                }
                .padding(.vertical, 22)
                .padding(.horizontal, 4)
            }
        }
        .padding(.top, notices.count > 1 ? 16 : 0)
    }

    private func card(_ notice: KitNotice) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text(notice.title).font(.nail(14, .bold))
                Spacer(minLength: 8)
                if let onDismiss {
                    IconButton(systemImage: "xmark", help: "Tutup", size: 32) { onDismiss(notice) }
                }
            }
            Text(notice.detail)
                .font(.nail(13))
                .foregroundStyle(Theme.secondary)
                .padding(.top, 2)
            if let action = notice.action {
                Button(action) { onAction(notice) }
                    .buttonStyle(.plain)
                    .font(.nail(13, .semibold))
                    .foregroundStyle(Theme.coralText)
                    .padding(.top, 14)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }
}
