import SwiftUI

/// Satu komentar di sebuah bagian dokumen.
struct KitComment: Identifiable, Equatable {
    let id: String
    let author: String
    let initials: String
    let when: String
    var text: String
    var isOwner = false
}

/// Komentar per bagian dokumen; "Minta revisi" mengirim semuanya ke agent.
struct KitCommentThread: View {
    let title: String
    var subtitle: String?
    let comments: [KitComment]
    /// Agent sedang mengubah dokumen.
    var working: String?
    @Binding var draft: String
    var onSend: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title).font(.nail(14, .bold))
                Spacer(minLength: 12)
                if let subtitle {
                    Text(subtitle).font(.nail(13)).foregroundStyle(Theme.secondary)
                }
            }
            .padding(.bottom, 12)

            VStack(alignment: .leading, spacing: 18) {
                ForEach(comments) { comment in
                    HStack(alignment: .top, spacing: 12) {
                        KitAvatar(initials: comment.initials, size: 36, symbol: comment.isOwner ? nil : "asterisk")
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 8) {
                                Text(comment.author).font(.nail(14, .bold))
                                Text(comment.when).font(.nail(12)).foregroundStyle(Theme.secondary)
                            }
                            Text(comment.text).font(.nail(14))
                        }
                        Spacer(minLength: 0)
                    }
                }
                if let working {
                    HStack(spacing: 12) {
                        KitAvatar(initials: "", size: 36, symbol: "asterisk")
                        ShimmerText(working, size: 14, weight: .semibold)
                        Spacer(minLength: 0)
                    }
                }
            }

            HStack(spacing: 12) {
                KitTextField("", text: $draft, placeholder: "Tulis komentar")
                IconButton(systemImage: "paperplane.fill", help: "Kirim", look: .raised, size: 48, action: onSend)
            }
            .padding(.top, 18)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }
}
