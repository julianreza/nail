import NailCore
import SwiftUI

/// Kolom kiri: pencarian, Dashboard, "Butuh Anda", pekerjaan per project, dan menu lain.
///
/// Hanya daftar pekerjaan yang digulir; pencarian, "Butuh Anda", menu, dan tombol
/// Pekerjaan baru tetap terlihat di jendela 640. Layar yang belum dibuat ditampilkan
/// nonaktif dengan keterangan "Segera", jadi tidak ada tombol yang tidak bereaksi.
struct SidebarView: View {
    let model: AppModel
    @Binding var query: String

    @FocusState private var attentionFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Lebar kolom kiri, sama seperti desain di jendela 1440.
    static let width: CGFloat = 294

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            search
            VStack(spacing: 10) {
                menuButton(symbol: "square.grid.2x2", title: "Dashboard", selected: model.selection == .dashboard) {
                    model.select(.dashboard)
                }
                attentionRow
            }
            jobsScroll
            menu
            newJob
        }
        .liquidMarker(.vertical) { Surface(shape: $0, depth: .sunken, amount: 1) }
        .padding(.horizontal, 18)
        .padding(.top, 44)
        .padding(.bottom, 24)
        .animation(Theme.hover(reduceMotion), value: model.selection)
        .frame(width: Self.width, alignment: .topLeading)
        .frame(maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Daftar pekerjaan")
    }

    // MARK: - Pencarian

    /// Galeri tidak punya komponen pencarian, jadi pilnya disusun di sini seperti desain.
    private var search: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.secondary)
            TextField("Cari", text: $query)
                .textFieldStyle(.plain)
                .font(.nail(14))
                .accessibilityLabel("Cari pekerjaan atau ticket")
            Button { model.showsPalette = true } label: {
                Text("⌘K")
                    .font(.nail(12))
                    .foregroundStyle(Theme.secondary)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Pencarian cepat (⌘K)")
            .accessibilityLabel("Pencarian cepat")
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
        .surface(Capsule(), .sunken, amount: 1)
    }

    // MARK: - Butuh Anda

    /// Baris ini membuka kotak semua keputusan dari semua project.
    private var attentionRow: some View {
        Button {
            model.showAttention()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "bell")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 18)
                Text("Butuh Anda").font(.nail(14, .bold))
                Spacer(minLength: 8)
                if model.attention.count > 0 {
                    CountBadge(count: model.attention.count)
                }
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        }
        .buttonStyle(KitPressStyle(shape: Capsule(), depth: isAttentionSelected ? .flat : .raised, fill: isAttentionSelected ? .clear : Theme.base))
        .markerSpot("butuh", isAttentionSelected, radius: 24)
        .meltCard(24)
        .focusable(interactions: .activate)
        .focused($attentionFocused)
        .kitFocusRing(attentionFocused, Capsule())
        .accessibilityLabel("Butuh Anda, \(model.attention.count) menunggu")
        .accessibilityAddTraits(isAttentionSelected ? [.isSelected] : [])
        .help("Semua keputusan dari semua project")
    }

    private var isAttentionSelected: Bool {
        model.selection == .attention
    }

    // MARK: - Pekerjaan

    /// Hanya daftar ini yang digulir, supaya menu dan tombol di bawahnya tidak terpotong.
    private var jobsScroll: some View {
        // Barisnya tidak timbul; ruangnya cukup untuk cincin fokus.
        ShadowScrollView(room: 4) {
            jobs
        }
        .scrollIndicators(.automatic)
        .frame(maxHeight: .infinity, alignment: .top)
        .clipsMarker()
        .accessibilityLabel("Pekerjaan")
    }

    private var jobs: some View {
        let groups = model.projects(matching: query)
        return VStack(alignment: .leading, spacing: 20) {
            if groups.isEmpty {
                Text("Tidak ada pekerjaan yang cocok.")
                    .font(.nail(13))
                    .foregroundStyle(Theme.secondary)
                    .padding(.horizontal, 16)
            }
            ForEach(groups) { group in
                VStack(alignment: .leading, spacing: 4) {
                    Text(group.name)
                        .font(.nail(13, .semibold))
                        .foregroundStyle(Theme.secondary)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 4)
                    ForEach(group.jobs) { runner in
                        JobSidebarRow(job: runner.job, isSelected: isSelected(runner.id)) {
                            model.select(.job(runner.id))
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Ticket yang dibuka tetap menandai pekerjaannya.
    private func isSelected(_ id: UUID) -> Bool {
        switch model.selection {
        case .job(let job), .ticket(let job, _): job == id
        default: false
        }
    }

    // MARK: - Menu

    private var menu: some View {
        VStack(alignment: .leading, spacing: 2) {
            soonRow(symbol: "doc.text", title: "Dokumen")
            menuButton(symbol: "arrow.triangle.branch", title: "Alur",
                       selected: model.selection == .workflows) {
                model.select(.workflows)
            }
            menuButton(symbol: "calendar", title: "Jadwal", selected: model.selection == .schedule) {
                model.select(.schedule)
            }
            menuButton(symbol: "clock", title: "Linimasa", selected: model.selection == .timeline) {
                model.select(.timeline)
            }
        }
    }

    private var newJob: some View {
        Button {
            model.beginNewJob()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "plus").font(.system(size: 15, weight: .semibold))
                Text("Pekerjaan baru").font(.nail(14, .semibold))
                Spacer(minLength: 8)
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 48)
        }
        .buttonStyle(KitPressStyle(shape: Capsule(), amount: 0.9))
        .meltCard(24)
        .focusable(interactions: .activate)
        .accessibilityLabel("Pekerjaan baru")
        .help("Buat pekerjaan baru (⌘N)")
    }

    /// Baris menu yang sudah punya layar, mis. Alur.
    private func menuButton(symbol: String, title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 18)
                Text(title).font(.nail(14, selected ? .bold : .semibold))
                Spacer(minLength: 8)
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .markerSpot(title, selected, radius: 22)
        .focusable(interactions: .activate)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    /// Baris menu yang layarnya belum ada. Selalu dengan keterangan "Segera".
    private func soonRow(symbol: String, title: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 18)
            Text(title).font(.nail(14, .semibold))
            Spacer(minLength: 8)
            Text("Segera").font(.nail(12)).foregroundStyle(Theme.secondary)
        }
        .foregroundStyle(Theme.secondary)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityLabel("\(title), segera")
        .help("Segera")
        .disabled(true)
    }
}

/// Satu pekerjaan di sidebar: judul, tahap yang sedang berjalan, dan tanda terpilih.
private struct JobSidebarRow: View {
    let job: Job
    let isSelected: Bool
    let select: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        Button(action: select) {
            VStack(alignment: .leading, spacing: 1) {
                Text(job.title)
                    .font(.nail(14, isSelected ? .bold : .medium))
                    .lineLimit(1)
                    .help(job.title)
                Text(job.statusLine)
                    .font(.nail(12))
                    .foregroundStyle(isSelected ? Theme.coralText : Theme.secondary)
                    .lineLimit(1)
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .markerSpot(job.id, isSelected, radius: 20)
        .focusable(interactions: .activate)
        .focused($focused)
        .kitFocusRing(focused, RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityLabel("\(job.title), \(job.statusLine)")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}
