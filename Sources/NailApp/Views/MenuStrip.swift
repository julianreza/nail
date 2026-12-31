import NailCore
import SwiftUI

/// Isi sidebar: logo, tombol buka-tutup, lalu menu. Saat ditutup, nama menunya muncul di
/// kanan ikon ketika disentuh kursor.
///
/// Kapsulnya, dengan lekukan di menu terpilih, digambar `SidebarView`.
struct MenuStrip: View {
    let model: AppModel
    /// 0 tinggal ikon, 1 terbuka penuh.
    let openness: Double
    let width: CGFloat
    let toggle: () -> Void

    private var rowWidth: CGFloat { width - 12 }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            item("square.grid.2x2", "Dashboard", .dashboard) { model.select(.dashboard) }
            item("bell", "Butuh Anda", .attention, count: model.attention.count) { model.showAttention() }
            item("square.stack", "Pekerjaan", .jobs, isSelected: model.isInJobs) { model.showJobs() }
            item("arrow.triangle.branch", "Alur", .workflows) { model.select(.workflows) }
            item("person.2", "Tim", .team) { model.select(.team) }
            item("calendar", "Jadwal", .schedule) { model.select(.schedule) }
            item("clock", "Linimasa", .timeline) { model.select(.timeline) }
            documents
            Spacer(minLength: 0)
            item("gearshape", "Setting", .settings) { model.openSettings() }
        }
        .padding([.horizontal, .top], 6)
        // Ruang untuk sudut kapsul dan mulut lekukan di bawah Setting.
        .padding(.bottom, 28)
        .frame(width: width)
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Menu")
    }

    /// Tombolnya di kanan logo saat terbuka, dan turun ke bawah logo saat ditutup.
    private var header: some View {
        ZStack(alignment: .topLeading) {
            NailLogo().frame(width: 44, height: 44)
            IconButton(systemImage: "sidebar.left", help: openness > 0.5 ? "Tutup sidebar (⌃⌘S)" : "Buka sidebar (⌃⌘S)",
                       action: toggle)
                .keyboardShortcut("s", modifiers: [.control, .command])
                .offset(x: rowWidth - 44, y: 50 * (1 - openness))
        }
        .frame(width: rowWidth, height: 44 + 50 * (1 - openness), alignment: .topLeading)
    }

    private func item(_ symbol: String, _ name: String, _ screen: AppModel.Selection, isSelected: Bool? = nil,
                      count: Int = 0, action: @escaping () -> Void) -> some View {
        MenuStripItem(symbol: symbol, name: name, id: screen, isSelected: isSelected ?? (model.selection == screen),
                      count: count, openness: openness, width: rowWidth, action: action)
    }

    /// Layarnya belum ada, jadi redup dan bukan tombol.
    private var documents: some View {
        KitTooltip(text: "Dokumen, segera", placement: .right, isEnabled: openness < 0.5) {
            MenuStripRow(symbol: "doc.text", name: "Dokumen, segera", isBold: false, openness: openness, width: rowWidth)
                .foregroundStyle(Theme.secondary)
        }
    }
}

private struct MenuStripRow: View {
    let symbol: String
    let name: String
    let isBold: Bool
    let openness: Double
    let width: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 44)
            Text(name)
                .font(.nail(14, isBold ? .bold : .medium))
                .fixedSize()
                .padding(.leading, 4)
                .frame(width: max(0, width - 44), alignment: .leading)
                .clipped()
                .opacity(Liquid.smooth(0.3, 1, openness))
        }
        .frame(width: width, height: 44, alignment: .leading)
        .contentShape(Capsule())
    }
}

/// Satu menu dengan nama dan, untuk Butuh Anda, jumlah yang menunggu.
private struct MenuStripItem: View {
    let symbol: String
    let name: String
    let id: AppModel.Selection
    let isSelected: Bool
    let count: Int
    let openness: Double
    let width: CGFloat
    let action: () -> Void

    @FocusState private var focused: Bool

    private var fullName: String { count > 0 ? "\(name), \(count) menunggu" : name }

    var body: some View {
        // Jendela foto memberi fokus ke ikon pertama; namanya tidak boleh ikut terfoto.
        KitTooltip(text: fullName, forceShown: focused && !Capture.isOffscreen, placement: .right, isEnabled: openness < 0.5) {
            Button(action: action) {
                MenuStripRow(symbol: symbol, name: name, isBold: isSelected, openness: openness, width: width)
                    .foregroundStyle(Theme.text)
                    .overlay(alignment: .topLeading) {
                        // Di sudut lonceng saat ditutup, di ujung kanan baris saat terbuka.
                        if count > 0 {
                            CountBadge(count: count, small: true).fixedSize()
                                .offset(x: Liquid.mix(24, width - 34, openness), y: Liquid.mix(3, 13, openness))
                        }
                    }
            }
            .buttonStyle(.plain)
            .markerSpot(id, isSelected, radius: 22)
            .focusable(interactions: .activate)
            .focused($focused)
            .kitFocusRing(focused, Capsule())
            .accessibilityLabel(fullName)
            .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        }
    }
}
