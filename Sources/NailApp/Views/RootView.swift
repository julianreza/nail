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
                screen(width: geometry.size.width)
            }
        }
        .frame(minWidth: 1000, minHeight: 640)
        .background(Theme.base)
        .foregroundStyle(Theme.text)
        .sheet(isPresented: Binding(
            get: { model.showsNewJob },
            set: { model.showsNewJob = $0 }
        )) {
            NewJobSheet(model: model)
        }
        .confirmationDialog("Buang perubahan alur?", isPresented: Binding(
            get: { model.showsDiscardPrompt },
            set: { if !$0 { model.cancelDiscard() } }
        ), titleVisibility: .visible) {
            Button("Buang perubahan", role: .destructive) { model.confirmDiscard() }
            Button("Tetap di sini", role: .cancel) { model.cancelDiscard() }
        } message: {
            Text("Perubahan alur yang belum disimpan akan hilang.")
        }
    }

    @ViewBuilder
    private func screen(width: CGFloat) -> some View {
        switch model.selection {
        case .attention:
            AttentionView(model: model)
        case .job, .ticket:
            if let runner = model.selected {
                JobView(model: model, runner: runner, windowWidth: width)
            } else {
                placeholder
            }
        case .workflows:
            WorkflowEditorView(model: model)
        case .agents, nil:
            placeholder
        }
    }

    /// Layar Alur dan Pengaturan agent baru dibuat Task 10 dan 11; sidebar
    /// menampilkan keduanya nonaktif dengan keterangan "Segera".
    private var placeholder: some View {
        EmptyState(title: "Segera", detail: "Layar ini menyusul.", symbol: "clock")
            .frame(maxWidth: 420)
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
