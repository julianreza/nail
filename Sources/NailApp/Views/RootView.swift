import NailCore
import SwiftUI

/// Kerangka app: sidebar di kiri, layar yang dipilih di kanan. Satu material untuk
/// keduanya, tanpa jendela bergaya lain (spec bagian 10).
struct RootView: View {
    let model: AppModel

    @State private var query = ""

    var body: some View {
        GeometryReader { geometry in
            HStack(alignment: .top, spacing: 0) {
                SidebarView(model: model, query: $query)
                content(windowWidth: geometry.size.width)
            }
        }
        .frame(minWidth: 1000, minHeight: 640)
        .background(Theme.base)
        .foregroundStyle(Theme.text)
    }

    @ViewBuilder
    private func content(windowWidth: CGFloat) -> some View {
        if let runner = model.selected {
            JobView(model: model, runner: runner, windowWidth: windowWidth)
        } else {
            // Layar Alur dan Pengaturan agent baru dibuat Task 10 dan 11; sidebar
            // menampilkan keduanya nonaktif dengan keterangan "Segera".
            EmptyState(title: "Segera", detail: "Layar ini menyusul.", symbol: "clock")
                .frame(maxWidth: 420)
                .padding(32)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
