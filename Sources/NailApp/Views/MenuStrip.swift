import NailCore
import SwiftUI

/// Strip menu paling kiri: logo, lalu ikon saja; namanya muncul di kanan ikon.
///
/// Kapsulnya digambar `SidebarView` di belakang penanda pilihan. Kalau kapsul menjadi
/// latar strip ini, penanda cekungnya tertutup.
struct MenuStrip: View {
    let model: AppModel
    /// Foto layar menampilkan semua nama sekaligus.
    var showsNames = false

    static let width: CGFloat = 56

    var body: some View {
        VStack(spacing: 6) {
            NailLogo().frame(width: 44, height: 44)
            item("square.grid.2x2", "Dashboard", .dashboard) { model.select(.dashboard) }
            item("bell", attentionName, .attention, count: model.attention.count) { model.showAttention() }
            item("arrow.triangle.branch", "Alur", .workflows) { model.select(.workflows) }
            item("calendar", "Jadwal", .schedule) { model.select(.schedule) }
            item("clock", "Linimasa", .timeline) { model.select(.timeline) }
            documents
            Spacer(minLength: 0)
            item("gearshape", "Setting", .settings) { model.openSettings() }
        }
        .padding(.vertical, 6)
        .frame(width: Self.width)
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Menu")
    }

    private var attentionName: String {
        let count = model.attention.count
        return count > 0 ? "Butuh Anda, \(count) menunggu" : "Butuh Anda"
    }

    private func item(_ symbol: String, _ name: String, _ screen: AppModel.Selection, count: Int = 0,
                      action: @escaping () -> Void) -> some View {
        MenuStripItem(symbol: symbol, name: name, id: screen, isSelected: model.selection == screen,
                      count: count, showsName: showsNames, action: action)
    }

    /// Layarnya belum ada, jadi redup dan bukan tombol.
    private var documents: some View {
        KitTooltip(text: "Dokumen, segera", forceShown: showsNames, placement: .right) {
            MenuStripIcon(symbol: "doc.text").foregroundStyle(Theme.secondary)
        }
    }
}

private struct MenuStripIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .semibold))
            .frame(width: 44, height: 44)
            .contentShape(Circle())
    }
}

/// Satu ikon menu dengan nama dan, untuk Butuh Anda, jumlah yang menunggu.
private struct MenuStripItem: View {
    let symbol: String
    let name: String
    let id: AppModel.Selection
    let isSelected: Bool
    let count: Int
    let showsName: Bool
    let action: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        // Jendela foto memberi fokus ke ikon pertama; namanya tidak boleh ikut terfoto.
        KitTooltip(text: name, forceShown: showsName || (focused && !Capture.isOffscreen), placement: .right) {
            Button(action: action) {
                MenuStripIcon(symbol: symbol)
                    .foregroundStyle(Theme.text)
                    .overlay(alignment: .topLeading) {
                        // Mulai dari sudut kanan atas lonceng; angka panjang melebar ke kanan.
                        if count > 0 { CountBadge(count: count, small: true).fixedSize().offset(x: 24, y: 3) }
                    }
            }
            .buttonStyle(.plain)
            .markerSpot(id, isSelected, radius: 22)
            .focusable(interactions: .activate)
            .focused($focused)
            .kitFocusRing(focused, Circle())
            .accessibilityLabel(name)
            .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        }
    }
}
