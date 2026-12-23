import SwiftUI

/// Satu tip di panel tips.
struct KitTip: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
    var action: String
}

/// Panel tips: beberapa saran singkat dengan satu tombol masing-masing.
struct KitTipsPanel: View {
    var title = "Tips memakai Nail"
    let tips: [KitTip]
    var onRun: (KitTip) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.nail(14, .bold))
            ForEach(tips) { tip in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tip.title).font(.nail(14, .semibold))
                        Text(tip.detail).font(.nail(13)).foregroundStyle(Theme.secondary)
                    }
                    Spacer(minLength: 12)
                    KitButton(tip.action, compact: true) { onRun(tip) }
                }
                .frame(minHeight: 62)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }
}
