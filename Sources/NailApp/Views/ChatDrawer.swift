import NailCore
import SwiftUI

/// Riwayat percakapan satu tahap, dari sisi kanan layar pekerjaan.
struct ChatDrawer: View {
    let messages: [ChatMessage]
    let agent: AgentID
    let emptyText: String
    @Binding var isOpen: Bool

    static let width: CGFloat = 420

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text("Percakapan").font(.nail(16, .bold))
                Text("\(messages.count) pesan").font(.nail(13)).foregroundStyle(Theme.secondary)
                Spacer(minLength: 8)
                IconButton(systemImage: "xmark", help: "Tutup percakapan", size: 36) { isOpen = false }
                    .keyboardShortcut(.escape, modifiers: [])
            }
            .padding(.leading, 22)
            .padding([.top, .trailing], 14)
            .padding(.bottom, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if messages.isEmpty {
                        Text(emptyText).font(.nail(13)).foregroundStyle(Theme.secondary)
                    }
                    ForEach(messages) { bubble($0) }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 22)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .defaultScrollAnchor(.bottom)
        }
        .frame(width: Self.width)
        .frame(maxHeight: .infinity)
        .surface(RoundedRectangle(cornerRadius: Theme.sectionRadius, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Percakapan, \(messages.count) pesan")
        .accessibilityAddTraits(.isModal)
    }

    @ViewBuilder
    private func bubble(_ chat: ChatMessage) -> some View {
        if chat.fromOwner {
            Text(chat.text)
                .font(.nail(14))
                .foregroundStyle(Theme.onCoral)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(Theme.coral, in: UnevenRoundedRectangle(
                    topLeadingRadius: 20, bottomLeadingRadius: 20, bottomTrailingRadius: 6, topTrailingRadius: 20, style: .continuous))
                .padding(.leading, 48)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityLabel("Anda: \(chat.text)")
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Label(agent.name, systemImage: agent.symbol).font(.nail(13, .bold)).foregroundStyle(Theme.coralText)
                MarkdownText(chat.text)
            }
            .accessibilityElement(children: .combine)
        }
    }
}
