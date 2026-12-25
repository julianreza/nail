import NailCore
import SwiftUI

/// Satu komentar pemilik di kanvas desain atau Peta ticket.
struct CommentRow: View {
    let number: Int
    let title: String
    let text: String
    var note: String?
    let resolved: Bool
    /// Nil selama komentarnya tidak boleh dihapus.
    var delete: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            CommentBadge(number: number, resolved: resolved)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.nail(13, .bold)).lineLimit(2)
                Text(text).font(.nail(13)).textSelection(.enabled)
                let notes = [note, resolved ? "sudah direvisi" : nil].compactMap { $0 }
                if !notes.isEmpty {
                    Text(notes.joined(separator: ", ")).font(.nail(12)).foregroundStyle(Theme.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let delete, !resolved {
                IconButton(systemImage: "trash", help: "Hapus komentar \(number)", size: 32, action: delete)
            }
        }
        .accessibilityElement(children: .contain)
    }
}

struct CommentBadge: View {
    let number: Int
    var resolved = false

    var body: some View {
        Group {
            if resolved { Image(systemName: "checkmark") } else { Text("\(number)") }
        }
        .font(.nail(12, .bold))
        .foregroundStyle(resolved ? Theme.success : Theme.onCoral)
        .frame(width: 24, height: 24)
        .background(resolved ? Theme.reading : Theme.coral, in: Circle())
    }
}

/// Kartu komentar di layar dokumen dan Peta ticket: daftar, isian untuk bagian yang dipilih,
/// dan "Minta revisi".
struct CommentsCard: View {
    struct Item: Identifiable {
        let id: UUID
        let title: String
        let text: String
        let resolved: Bool
    }

    let model: AppModel
    let runner: JobRunner
    let stage: Stage
    let items: [Item]
    /// Bagian yang dikomentari, dan kunci teks yang belum disimpan.
    let target: String
    let key: String
    var readOnly = false
    /// Mengembalikan false kalau komentarnya ditolak.
    let add: (String) -> Bool
    let remove: (UUID) -> Void

    private var status: StageStatus? { runner.job.stageStatus[stage.id] }
    private var waiting: Bool { !readOnly && status == .waitingOwner }
    private var open: Int { runner.unsentComments(stageID: stage.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Komentar").font(.nail(16, .bold))
                Spacer(minLength: 8)
                if open > 0 { Text("\(open) belum dikirim").font(.nail(12)).foregroundStyle(Theme.secondary) }
            }
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                CommentRow(number: index + 1, title: item.title, text: item.text, resolved: item.resolved,
                           delete: waiting ? { remove(item.id) } : nil)
            }
            if waiting { composer }
            if !readOnly {
                KitButton("Minta revisi", symbol: "arrow.triangle.2.circlepath", loading: status == .running) {
                    runner.requestRevision(stageID: stage.id)
                }
                .disabled(!waiting || open == 0)
                .help(open == 0 ? "Tulis komentar dulu" : "Kirim semua komentar ke \(stage.agent.name)")
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Komentar \(stage.name)")
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 12) {
            KitTextArea("Untuk \(target)", text: draft, placeholder: "Apa yang perlu diubah?", compact: true) { save() }
            KitButton("Simpan", symbol: "plus", compact: true) { save() }
                .disabled(draft.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    /// Teks yang belum disimpan tetap ada per bagian, juga saat pindah pilihan atau layar.
    private var draft: Binding<String> {
        let key = "\(stage.id)/\(key)"
        return Binding { model.text(for: runner.id, stageID: key) } set: { model.setText($0, jobID: runner.id, stageID: key) }
    }

    private func save() {
        if add(draft.wrappedValue) { draft.wrappedValue = "" }
    }
}
