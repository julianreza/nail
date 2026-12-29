import NailCore
import SwiftUI

/// Tab Perubahan: satu daftar file, dan isi perubahannya dibuka di tempat. Hanya untuk dibaca.
struct TicketChangesView: View {
    let changes: [FileChange]
    /// Isi perubahan satu file; nil kalau tidak bisa dibaca.
    let load: (String) async -> String?

    private enum Loaded { case text(DiffText), failed }

    @State private var loaded: [String: Loaded] = [:]
    /// Nil sampai pemilik memilih; file pertama terbuka dari awal.
    @State private var opened: Set<String>?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                Text("Perubahan").font(.nail(16, .bold))
                Spacer(minLength: 8)
                Text("\(changes.count) file").font(.nail(13)).foregroundStyle(Theme.secondary)
            }
            .padding(.bottom, 8)
            if changes.isEmpty {
                Text("Belum ada file yang berubah.").font(.nail(13)).foregroundStyle(Theme.secondary)
            }
            ForEach(changes, id: \.path) { change in
                row(change)
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .task(id: changes) {
            loaded = [:]
            // Satu per satu, supaya ticket dengan ratusan file tidak menyalakan ratusan git sekaligus.
            for change in changes {
                guard !Task.isCancelled else { return }
                let text = await load(change.path)
                loaded[change.path] = text.map { .text(DiffText($0)) } ?? .failed
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Perubahan, \(changes.count) file")
    }

    private var open: Set<String> { opened ?? Set(changes.prefix(1).map(\.path)) }

    private func row(_ change: FileChange) -> some View {
        let isOpen = open.contains(change.path)
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(Theme.ease(reduceMotion)) { opened = open.symmetricDifference([change.path]) }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.secondary)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                    Text(change.path).font(.nail(14, .semibold)).lineLimit(1).truncationMode(.head)
                    Spacer(minLength: 8)
                    Text(note(change)).font(.nail(12)).foregroundStyle(Theme.secondary).lineLimit(1).layoutPriority(1)
                }
                .frame(minHeight: 40)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(change.path)
            .accessibilityLabel("\(change.path), \(note(change))")
            .accessibilityHint(isOpen ? "Tutup isinya" : "Buka isinya")
            if isOpen { content(change).padding(.bottom, 10).transition(.opacity) }
        }
    }

    private func note(_ change: FileChange) -> String {
        let kind = switch change.kind {
        case .added: "baru"
        case .modified: "diubah"
        case .deleted: "dihapus"
        case .renamed: "ganti nama"
        }
        guard case .text(let diff) = loaded[change.path], !diff.summary.isEmpty, change.kind != .deleted else { return kind }
        return "\(kind), \(diff.summary)"
    }

    @ViewBuilder
    private func content(_ change: FileChange) -> some View {
        switch loaded[change.path] {
        case nil: ShimmerBand().frame(height: 60)
        case .failed: message("Isinya tidak bisa dibaca dari git.")
        case .text(let diff) where diff.lines.isEmpty:
            message(change.kind == .renamed ? "Hanya namanya yang berubah." : "Tidak ada teks yang bisa ditampilkan, misalnya karena ini gambar.")
        case .text(let diff):
            VStack(alignment: .leading, spacing: 8) {
                DiffLines(diff: diff)
                if diff.isCut {
                    message("Hanya \(DiffText.limit.formatted()) baris pertama yang ditampilkan. Buka project untuk melihat semuanya.")
                }
            }
        }
    }

    private func message(_ text: String) -> some View {
        Text(text).font(.nail(13)).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

/// Baris baru dan yang dihapus dibedakan dengan tanda selain warna.
private struct DiffLines: View {
    let diff: DiffText

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(Array(diff.lines.enumerated()), id: \.offset) { _, line in
                if line.kind == .gap {
                    Text("⋯").font(.nailMono(12)).foregroundStyle(Theme.gutter).padding(.horizontal, 14).padding(.vertical, 4)
                        .accessibilityLabel("Bagian yang tidak berubah")
                } else {
                    HStack(alignment: .top, spacing: 10) {
                        Text(line.kind == .added ? "+" : line.kind == .removed ? "−" : " ")
                            .foregroundStyle(line.kind == .added ? Theme.success : Theme.danger)
                            .accessibilityLabel(line.kind == .added ? "Baru" : line.kind == .removed ? "Dihapus" : "")
                        Text(line.text.isEmpty ? " " : line.text)
                            .foregroundStyle(Theme.text)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                        Spacer(minLength: 0)
                    }
                    .font(.nailMono(12))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 2)
                    .background(background(line.kind))
                }
            }
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(RoundedRectangle(cornerRadius: Theme.rowRadius, style: .continuous), .flat, fill: Theme.reading)
    }

    private func background(_ kind: DiffText.Kind) -> Color {
        switch kind {
        case .added: Theme.success.opacity(0.14)
        case .removed: Theme.danger.opacity(0.12)
        case .same, .gap: .clear
        }
    }
}
