import NailCore
import SwiftUI

/// Try-out screen: the combined test result, a button that runs the project's app, the owner's note, and
/// the two actions the engine supports — make a new ticket from the note, or accept the
/// result with Puas.
///
/// NailCore only carries a pass flag, a summary, and the raw output for the combined
/// tests, so no per-test list is invented here.
struct TryOutView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var model: AppModel
    let runner: JobRunner
    let stage: Stage
    /// Coba yang sudah diterima: hanya hasil tesnya yang masih bisa dibaca.
    var readOnly = false

    @State private var launchMessage: String?
    @State private var isLaunching = false

    /// Catatan disimpan di AppModel per pekerjaan dan per tahap, seperti teks percakapan.
    private var note: Binding<String> {
        Binding {
            noteText
        } set: { text in
            model.setText(text, jobID: runner.job.id, stageID: stage.id)
        }
    }
    private var noteText: String { model.text(for: runner.job.id, stageID: stage.id) }

    private var job: Job { runner.job }
    private var waiting: Bool { job.stageStatus[stage.id] == .waitingOwner }
    private var tests: (passed: Bool, summary: String)? {
        guard let tests = job.combinedTests else { return nil }
        return (tests.passed, tests.summary)
    }

    var body: some View {
        if readOnly { testsCard } else { tryOut }
    }

    private var tryOut: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 28) {
                leftColumn.frame(minWidth: 420, maxWidth: .infinity)
                notesCard.frame(width: 400)
            }
            VStack(alignment: .leading, spacing: 22) {
                leftColumn
                notesCard
            }
        }
    }

    private var leftColumn: some View {
        VStack(alignment: .leading, spacing: 22) {
            readyCard
            testsCard
        }
    }

    private var readyCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            KitDial(size: 150) {
                Image(systemName: tests?.passed == false ? "exclamationmark" : "play")
                    .font(.system(size: 38, weight: .semibold))
            }
            .accessibilityLabel("Coba hasil")
            Text(tests?.passed == false ? "Perlu dicoba lagi" : "Siap dicoba")
                .font(.system(size: 24, weight: .bold))
                .tracking(-0.02)
            Text("Semua perubahan sudah digabung di salinan terpisah. Kode utama belum berubah.")
                .font(.nail(14))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            launcher
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
    }

    /// Menyalakan app dari salinan terpisah. App berhenti sendiri setelah Puas dan saat Nail ditutup.
    @ViewBuilder
    private var launcher: some View {
        if runner.launched != nil {
            VStack(alignment: .leading, spacing: 14) {
                if let address = runner.launchAddress {
                    Text(address.absoluteString).font(.nailMono(13)).textSelection(.enabled)
                } else {
                    HStack(spacing: 10) {
                        Spinner(size: 16)
                        Text("App sedang dinyalakan…").font(.nail(13)).foregroundStyle(Theme.secondary)
                    }
                }
                KitFlow(spacing: 12, rowSpacing: 12) {
                    if let address = runner.launchAddress {
                        KitButton("Buka", role: .primary, symbol: "safari") { NSWorkspace.shared.open(address) }
                            .accessibilityLabel("Buka app di browser")
                    }
                    KitButton("Hentikan", symbol: "stop.fill") { runner.stopLaunched() }
                }
                if !runner.launchLines.isEmpty { CommandOutput(text: runner.launchLines.joined(separator: "\n")) }
            }
        } else {
            KitButton(isLaunching ? "Menyiapkan…" : "Jalankan app", role: .primary, symbol: isLaunching ? nil : "play.fill") {
                guard job.folder != nil else { return launchMessage = "Mode demo: tidak ada app yang dijalankan." }
                isLaunching = true
                launchMessage = nil
                Task {
                    launchMessage = await runner.launch()
                    isLaunching = false
                }
            }
            .disabled(isLaunching)
            if let launchMessage {
                Text(launchMessage).font(.nail(13)).foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // App yang mati sendiri meninggalkan alasannya di sini.
            if !isLaunching, !runner.launchLines.isEmpty { CommandOutput(text: runner.launchLines.joined(separator: "\n")) }
        }
    }

    private var testsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text("Tes gabungan").font(.nail(16, .bold))
                Spacer(minLength: 12)
                if let tests {
                    Badge(tests.passed ? "Lulus" : "Gagal", tone: tests.passed ? .success : .danger)
                }
            }
            if let tests {
                Text(tests.1)
                    .font(.nail(14))
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                if !tests.0, let output = job.combinedTests?.output, !output.isEmpty { CommandOutput(text: output) }
                if !tests.0, !readOnly {
                    Text("Perbaiki dulu lewat catatan di samping, atau terima hasilnya dengan Puas.")
                        .font(.nail(13))
                        .foregroundStyle(Theme.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text("Belum ada hasil tes gabungan.")
                    .font(.nail(13))
                    .foregroundStyle(Theme.secondary)
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tes gabungan")
    }

    private var notesCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Catatan Anda").font(.nail(16, .bold))
            Text("Tulis yang terasa kurang. Catatan bisa langsung menjadi ticket baru.")
                .font(.nail(13))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            KitTextArea("Catatan", text: note,
                        placeholder: "Contoh: tombolnya masih lambat",
                        limit: 400, compact: true)
                .disabled(!waiting)
                .accessibilityLabel("Catatan untuk hasil Coba")

            KitButton("Jadikan ticket", symbol: "plus") {
                model.sendFeedback(noteText, on: runner)
                model.setText("", jobID: runner.job.id, stageID: stage.id)
            }
            .disabled(!waiting || noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .help(waiting ? "Buat ticket baru dari catatan ini" : "Catatan hanya bisa dikirim saat Coba menunggu Anda")
            .accessibilityLabel("Jadikan ticket dari catatan")

            KitSeparator("Puas")

            Text("Kalau sudah puas, tahap Catat dibuka. Penggabungan ke kode utama tetap lewat tombol Gabung.")
                .font(.nail(12))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)

            KitButton("Puas", role: .primary, symbol: "checkmark") {
                model.decide(.satisfied(stageID: stage.id), on: runner)
            }
            .disabled(!waiting)
            .help(waiting ? "Terima hasil Coba" : "Coba sudah tidak menunggu keputusan")
            .accessibilityLabel("Puas, terima hasil Coba")
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Catatan dan keputusan Coba")
        .animation(Theme.ease(reduceMotion), value: waiting)
    }
}
