import SwiftUI

/// Draf kabar rilis yang ditulis agent, siap disalin pemilik.
struct KitEmailDraft: View {
    let title: String
    var detail: String?
    let to: String
    @Binding var body_: String
    var attachment: String?
    var tags: [String] = []
    var author = "Ditulis Claude"
    var onDismiss: () -> Void = {}
    var onCopy: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.nail(14, .bold))
                    if let detail {
                        Text(detail).font(.nail(13)).foregroundStyle(Theme.secondary)
                    }
                }
                Spacer(minLength: 12)
                Badge("Draf", tone: .neutral)
            }

            HStack(spacing: 10) {
                Text("Kepada").font(.nail(13)).foregroundStyle(Theme.secondary)
                HStack(spacing: 8) {
                    Text(to).font(.nail(13, .semibold))
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .surface(Capsule(), .raised, amount: 0.6)
                if let attachment {
                    HStack(spacing: 8) {
                        Image(systemName: "paperclip").font(.system(size: 12, weight: .semibold))
                        Text(attachment).font(.nail(13))
                        Button {
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Theme.secondary)
                                .padding(4)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Lepas lampiran")
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 36)
                    .surface(Capsule(), .raised, amount: 0.6)
                }
            }
            .padding(.vertical, 14)

            KitTextArea("", text: $body_, placeholder: "Isi kabar", compact: true)

            if !tags.isEmpty {
                KitFlow(spacing: 10, rowSpacing: 10) {
                    ForEach(tags, id: \.self) { tag in
                        KitButton(tag, compact: true) {}
                    }
                }
                .padding(.vertical, 14)
            }

            HStack(spacing: 12) {
                Text(author).font(.nail(13)).foregroundStyle(Theme.secondary)
                Spacer(minLength: 12)
                KitButton("Buang", role: .ghost, action: onDismiss)
                KitButton("Salin kabar", role: .primary, symbol: "doc.on.doc", action: onCopy)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }
}
