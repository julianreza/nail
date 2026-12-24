import SwiftUI

/// Dialog di atas layar yang diredupkan. Tidak ada tombol yang jalan dengan Return
/// kalau tindakannya berbahaya, jadi tombol utama harus dipilih sendiri.
struct KitDialog: View {
    let title: String
    var detail: String?
    var primary: String
    var secondary: String?
    var isPresented: Bool
    var onPrimary: () -> Void = {}
    var onSecondary: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if isPresented {
                Theme.scrim
                    .ignoresSafeArea()
                panel
                    .transition(.opacity)
            }
        }
        .animation(Theme.ease(reduceMotion), value: isPresented)
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.nail(17, .bold))
            if let detail {
                Text(detail)
                    .font(.nail(14))
                    .foregroundStyle(Theme.secondary)
                    .padding(.top, 6)
                    .padding(.bottom, 20)
            }
            HStack(spacing: 14) {
                Spacer(minLength: 0)
                if let secondary {
                    KitButton(secondary, action: onSecondary)
                }
                KitButton(primary, role: .primary, action: onPrimary)
            }
        }
        .padding(24)
        .frame(maxWidth: 380, alignment: .leading)
        .surface(RoundedRectangle(cornerRadius: Theme.sectionRadius, style: .continuous))
        .shadow(color: .black.opacity(0.28), radius: 22, y: 9)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}
