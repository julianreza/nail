import NailCore
import SwiftUI

/// Bagian kiri jendela: strip menu di dalam kapsul timbul, lalu kolom pekerjaan.
///
/// Hanya daftar pekerjaan yang digulir; menu, pencarian, dan tombol Pekerjaan baru tetap
/// terlihat di jendela 640. Satu penanda dipakai kedua kolom, jadi bisa mengalir dari
/// ikon menu ke pekerjaan.
struct SidebarView: View {
    let model: AppModel
    @Binding var query: String
    /// Foto layar menampilkan semua nama menu sekaligus.
    var showsNames = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Lebar strip dan kolom pekerjaan bersama, termasuk jaraknya.
    static let width: CGFloat = 312

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            // Di atas kolom pekerjaan, supaya nama menunya tidak tertutup.
            MenuStrip(model: model, showsNames: showsNames).zIndex(1)
            jobColumn
        }
        .liquidMarker(.vertical) { Surface(shape: $0, depth: .sunken, amount: 1) }
        // Sesudah penanda, jadi di belakangnya; kalau tidak, penandanya tertutup kapsul.
        .background(alignment: .leading) {
            Surface(shape: Capsule())
                .frame(width: MenuStrip.width)
                .meltCard(28)
        }
        .padding(.leading, 14)
        .padding(.trailing, 18)
        .padding(.top, 44)
        .padding(.bottom, 24)
        .animation(Theme.hover(reduceMotion), value: model.selection)
        .frame(width: Self.width, alignment: .topLeading)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var jobColumn: some View {
        VStack(alignment: .leading, spacing: 20) {
            search
            jobsScroll
            newJob
        }
        .frame(width: 210)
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

    // MARK: - Pekerjaan

    /// Hanya daftar ini yang digulir, supaya pencarian dan tombol Pekerjaan baru tetap terlihat.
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
