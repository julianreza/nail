import NailCore
import SwiftUI

/// Kolom kiri: pencarian, "Butuh Anda", pekerjaan per project, dan menu lain.
///
/// Layar yang belum dibuat ditampilkan nonaktif dengan keterangan "Segera", jadi tidak
/// ada tombol yang tidak bereaksi.
struct SidebarView: View {
    let model: AppModel
    @Binding var query: String

    /// Lebar kolom kiri, sama seperti desain di jendela 1440.
    static let width: CGFloat = 294

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            search
            soonRow(symbol: "bell", title: "Butuh Anda", count: model.attention.count, highlight: true)
            jobs
            Spacer(minLength: 12)
            menu
            newJob
        }
        .padding(.horizontal, 18)
        .padding(.top, 44)
        .padding(.bottom, 24)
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
            Text("⌘K").font(.nail(12)).foregroundStyle(Theme.secondary)
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
        .surface(Capsule(), .sunken, amount: 1)
    }

    // MARK: - Pekerjaan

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
                        JobSidebarRow(job: runner.job, isSelected: model.selection == .job(runner.id)) {
                            model.selection = .job(runner.id)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Menu

    private var menu: some View {
        VStack(alignment: .leading, spacing: 2) {
            soonRow(symbol: "doc.text", title: "Dokumen")
            soonRow(symbol: "arrow.triangle.branch", title: "Alur")
            soonRow(symbol: "calendar", title: "Jadwal")
            soonRow(symbol: "clock", title: "Linimasa")
        }
    }

    private var newJob: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus").font(.system(size: 15, weight: .semibold))
            Text("Pekerjaan baru").font(.nail(14, .semibold))
            Spacer(minLength: 8)
            Text("Segera").font(.nail(12)).foregroundStyle(Theme.secondary)
        }
        .foregroundStyle(Theme.secondary)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: 48)
        .surface(Capsule(), .flat)
        .accessibilityLabel("Pekerjaan baru, segera")
        .disabled(true)
    }

    /// Baris menu yang layarnya belum ada. Selalu dengan keterangan "Segera".
    /// `count` mengisi lencana coral, mis. jumlah "Butuh Anda"; `highlight` membuat barisnya timbul.
    private func soonRow(symbol: String, title: String, count: Int? = nil, highlight: Bool = false) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 18)
            Text(title).font(.nail(14, highlight ? .bold : .semibold))
            Spacer(minLength: 8)
            Text("Segera").font(.nail(12)).foregroundStyle(Theme.secondary)
            if let count { CountBadge(count: count) }
        }
        .foregroundStyle(highlight ? Theme.text : Theme.secondary)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: highlight ? 48 : 44, alignment: .leading)
        .surface(Capsule(), highlight ? .raised : .flat)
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
            .surface(RoundedRectangle(cornerRadius: 20, style: .continuous),
                     isSelected ? .sunken : .flat, amount: 1)
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .focusable()
        .focused($focused)
        .kitFocusRing(focused, RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityLabel("\(job.title), \(job.statusLine)")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}
