import NailCore
import SwiftUI

/// Kerangka app: sidebar di kiri, layar yang dipilih di kanan. Satu material untuk
/// keduanya, tanpa jendela bergaya lain (spec bagian 10).
struct RootView: View {
    let model: AppModel
    /// Hanya jendela app yang dibuka pemilik yang memutar pembuka, bukan foto layar.
    var splash = false

    @AppStorage("sidebarExpanded") private var sidebarExpanded = true
    /// Pilihan terpisah untuk layar Pekerjaan di jendela sempit, yang mulai dengan menu tertutup.
    @State private var tightExpanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            HStack(alignment: .top, spacing: 0) {
                SidebarView(model: model, isExpanded: model.isInJobs && width < 1200 ? $tightExpanded : $sidebarExpanded)
                // Di luar lelehan, supaya daftarnya diam saat pindah pekerjaan.
                if model.isInJobs { JobsPanel(model: model) }
                screen(width: width)
                    .melts(on: model.selection)
            }
        }
        // Bilah judulnya tersembunyi, jadi isinya boleh memakai ruangnya.
        .ignoresSafeArea(.container, edges: .top)
        .splash(splash)
        .frame(minWidth: 1000, minHeight: 640)
        .background(Theme.base)
        .overlay(alignment: .bottomTrailing) {
            KitToaster(toasts: model.toasts) { model.dismissToast($0) }.padding(28)
        }
        .overlay {
            ZStack { if model.showsPalette { palette.transition(.opacity) } }
                .animation(Theme.hover(reduceMotion), value: model.showsPalette)
        }
        .foregroundStyle(Theme.text)
        .sheet(item: Binding(get: { model.openDocument }, set: { model.openDocument = $0 })) { document in
            DocumentSheet(document: document) { model.openDocument = nil }
        }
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

    private var palette: some View {
        ZStack(alignment: .top) {
            Theme.scrim
                .contentShape(Rectangle())
                .onTapGesture { model.showsPalette = false }
                .accessibilityHidden(true)
            CommandPalette(entries: model.paletteEntries) { model.showsPalette = false }
                .padding(.top, 96)
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func screen(width: CGFloat) -> some View {
        switch model.selection {
        case .dashboard:
            DashboardScreen(model: model, windowWidth: width)
        case .attention:
            AttentionView(model: model)
        case .jobs:
            EmptyState(title: "Belum ada pekerjaan", detail: "Tekan Pekerjaan baru untuk memulai.",
                       mascot: Tetes(.idle, size: 160, enters: true))
                .frame(maxWidth: 420)
                .padding(32)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .job, .ticket:
            if let runner = model.selected {
                JobView(model: model, runner: runner)
            } else {
                placeholder
            }
        case .workflows:
            WorkflowEditorView(model: model)
        case .team:
            TeamScreen(model: model)
        case .timeline:
            TimelineScreen(model: model)
        case .schedule:
            ScheduleScreen(model: model)
        case .settings:
            SettingsScreen(model: model)
        case nil:
            placeholder
        }
    }

    /// Belum ada yang dipilih, atau pekerjaannya sudah tidak ada.
    private var placeholder: some View {
        EmptyState(title: "Segera", detail: "Layar ini menyusul.", symbol: "clock")
            .frame(maxWidth: 420)
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
