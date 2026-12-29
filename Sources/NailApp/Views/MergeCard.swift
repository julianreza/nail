import NailCore
import SwiftUI

/// Penggabungan terakhir: satu-satunya saat folder project berubah.
struct MergeCard: View {
    let model: AppModel
    let runner: JobRunner

    @State private var showsOutput = false

    private var job: Job { runner.job }
    private var target: String { job.git?.target ?? "branch utama" }
    private var isMerging: Bool { job.phase == .merging }
    /// Hanya project nyata yang mencatat filenya.
    private var summary: String {
        let tickets = job.tickets.count { $0.status == .merged }
        return "\(tickets) ticket\(job.changedFiles > 0 ? ", \(job.changedFiles) file" : "") ke \(target)."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(isMerging ? "Menggabung ke \(target)…" : job.mergeProblem == nil ? "Siap digabung" : "Belum bisa digabung")
                        .font(.nail(16, .bold))
                    Text(isMerging ? "Tunggu sebentar. Jangan mengubah file project dulu." : job.mergeProblem ?? summary)
                        .font(.nail(14)).foregroundStyle(Theme.secondary)
                    if !isMerging, testsFailed {
                        Text("Tes gabungan gagal. Menggabung sekarang berarti Anda menerima tes yang gagal.")
                            .font(.nail(13)).foregroundStyle(Theme.danger)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 16)
                if isMerging {
                    Spinner(size: 22)
                } else {
                    if testsFailed, output != nil {
                        KitButton(showsOutput ? "Tutup hasil tes" : "Lihat hasil tes") { showsOutput.toggle() }
                    }
                    KitButton(job.mergeProblem == nil ? "Gabung" : "Coba lagi", role: .primary, symbol: "arrow.triangle.merge") {
                        model.decide(.merge, on: runner)
                    }
                    .accessibilityLabel("\(job.mergeProblem == nil ? "Gabung" : "Coba lagi"). \(summary)")
                }
            }
            if showsOutput, !isMerging, let output { CommandOutput(text: output) }
        }
        .kitCard(padding: 20, radius: Theme.cardRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Gabung")
    }

    private var testsFailed: Bool { job.combinedTests?.passed == false }
    private var output: String? { job.combinedTests?.output.flatMap { $0.isEmpty ? nil : $0 } }
}
