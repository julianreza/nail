import SwiftUI

/// Kabar singkat setelah satu tindakan, mis. "Alur disimpan". Yang harus dijawab
/// pemilik tidak boleh memakai ini, karena hilang sendiri.
struct KitToast: Identifiable {
    let id = UUID()
    let text: String
    var symbol = "checkmark"
    var actionTitle: String?
    var action: () -> Void = {}
}

/// Tumpukan toast di sudut kanan bawah; yang terbaru paling bawah. Kursor di atasnya
/// menahan toast supaya sempat dibaca atau ditekan.
struct KitToaster: View {
    let toasts: [KitToast]
    let onDismiss: (UUID) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false

    var body: some View {
        VStack(alignment: .trailing, spacing: 12) {
            ForEach(toasts) { toast in
                row(toast)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    .task(id: hovered) {
                        guard !hovered else { return }
                        try? await Task.sleep(for: .seconds(toast.actionTitle == nil ? 4 : 7))
                        if !Task.isCancelled { onDismiss(toast.id) }
                    }
            }
        }
        .onHover { hovered = $0 }
        .animation(Theme.ease(reduceMotion), value: toasts.map(\.id))
    }

    private func row(_ toast: KitToast) -> some View {
        HStack(spacing: 12) {
            Image(systemName: toast.symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.secondary)
            Text(toast.text).font(.nail(14, .semibold)).lineLimit(2)
            if let title = toast.actionTitle {
                Button(title) {
                    toast.action()
                    onDismiss(toast.id)
                }
                .buttonStyle(.plain)
                .font(.nail(13, .bold))
                .foregroundStyle(Theme.coralText)
            }
            IconButton(systemImage: "xmark", help: "Tutup kabar", size: 28) { onDismiss(toast.id) }
        }
        .padding(.leading, 18)
        .padding(.trailing, 10)
        .frame(minHeight: 48)
        .surface(Capsule(), fill: Theme.knob)
        .frame(maxWidth: 480, alignment: .trailing)
        .accessibilityElement(children: .contain)
    }
}
