import NailCore
import SwiftUI

/// File di docs/ai yang diubah di luar Nail, atau yang gagal ditulis. Satu per satu,
/// karena setiap file punya jawabannya sendiri.
struct FileConflictCard: View {
    let runner: JobRunner

    var body: some View {
        if let problem = runner.filesError {
            row("Dokumen belum tersimpan di folder project", problem) {
                KitButton("Coba lagi", symbol: "arrow.clockwise") { runner.syncFiles() }
            }
        } else if let conflict = runner.conflicts.first {
            let name = (conflict.path as NSString).lastPathComponent
            row("\(name) berubah di luar Nail",
                conflict.stageID == nil ? "Biarkan filenya, atau timpa dengan ticket dari Nail."
                                        : "Pakai isi file itu, atau timpa dengan versi Nail. Tahap berikutnya membaca yang Anda pilih.") {
                KitButton("Timpa filenya") { runner.resolve(conflict, useFile: false) }
                KitButton(conflict.stageID == nil ? "Biarkan" : "Pakai isi file", role: .primary) {
                    runner.resolve(conflict, useFile: true)
                }
            }
            .disabled(conflict.stageID.map { runner.job.stageStatus[$0] == .running } ?? false)
        }
    }

    private func row(_ title: String, _ detail: String, @ViewBuilder buttons: () -> some View) -> some View {
        HStack(spacing: 16) {
            Image(systemName: "doc.badge.ellipsis").font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.coralText).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.nail(14, .bold))
                Text(detail).font(.nail(13)).foregroundStyle(Theme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 16)
            buttons()
        }
        .kitCard(padding: 18, radius: Theme.cardRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}
