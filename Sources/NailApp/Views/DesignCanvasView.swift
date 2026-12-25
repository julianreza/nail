import NailCore
import SwiftUI

/// Kanvas tahap Desain UI: layar yang hidup, komentar per elemen, dan catatan desainnya.
///
/// Komentar baru dikirim saat "Minta revisi" ditekan, semuanya sekaligus. Setelah tahapnya
/// selesai layar ini hanya untuk dibaca.
struct DesignCanvasView: View {
    let model: AppModel
    let runner: JobRunner
    let stage: Stage
    var readOnly = false

    @State private var picked: Element?
    @State private var screenID: String?
    /// Nil berarti mengikuti ukuran yang dirancang.
    @State private var chosenDevice: Device?
    @State private var picking = false
    @State private var width: CGFloat = 900
    /// Tema yang sedang dicoba di kanvas.
    @State private var trial: DesignTheme?

    struct Element: Equatable {
        let path: String
        let label: String
    }

    private enum Device: String {
        case phone, desktop
        var pageWidth: CGFloat { self == .phone ? 390 : 1024 }
    }

    private static let canvasHeight: CGFloat = 620
    private static let phoneWidth: CGFloat = 320
    private static let sideWidth: CGFloat = 290

    private var job: Job { runner.job }
    private var screens: [DesignScreen] { job.designs[stage.id] ?? [] }
    private var screen: DesignScreen? { screens.first { $0.id == screenID } ?? screens.first }
    private var device: Device { chosenDevice ?? (screen?.isWide == true ? .desktop : .phone) }
    private var waiting: Bool { !readOnly && job.stageStatus[stage.id] == .waitingOwner }
    private var working: Bool { !readOnly && job.stageStatus[stage.id] == .running }
    private var all: [DesignComment] { runner.designComments[stage.id] ?? [] }
    private var open: [DesignComment] { all.filter { !$0.resolved } }

    /// Nomor pin tetap sama walaupun komentar lain sudah selesai.
    private func number(_ comment: DesignComment) -> Int {
        (all.firstIndex { $0.id == comment.id } ?? 0) + 1
    }

    /// Teks yang sedang ditulis disimpan di AppModel, supaya tidak hilang saat pindah layar.
    private var draft: Binding<String> {
        Binding { model.text(for: job.id, stageID: stage.id) }
            set: { model.setText($0, jobID: job.id, stageID: stage.id) }
    }

    private var wish: Binding<String> {
        Binding { model.text(for: job.id, stageID: "\(stage.id)/gaya") }
            set: { model.setText($0, jobID: job.id, stageID: "\(stage.id)/gaya") }
    }

    var body: some View {
        let wide = width >= 760
        // AnyLayout menjaga halaman yang sama saat jendelanya dilebarkan atau disempitkan.
        let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 28))
                          : AnyLayout(VStackLayout(alignment: .leading, spacing: 22))
        layout {
            canvasCard
            VStack(alignment: .leading, spacing: 22) {
                // Isian komentar harus terlihat saat dipakai, jadi kartu Tema yang tinggi turun dulu.
                let commenting = picking || !open.isEmpty
                if commenting { commentsCard }
                if job.canRestyle, stage.id == Stage.designID {
                    DesignThemeCard(runner: runner, trial: $trial, wish: wish)
                }
                if !commenting, !readOnly || !all.isEmpty { commentsCard }
                if let notes = job.documents[stage.id] { notesCard(notes) }
            }
            .frame(width: wide ? Self.sideWidth : nil)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onChange(of: waiting) { _, waiting in
            if !waiting {
                stopPicking()
                trial = nil
            }
        }
    }

    private func stopPicking() {
        picking = false
        picked = nil
    }

    // MARK: - Kanvas

    private var canvasCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                // Nama layar datang dari agent, jadi jumlah dan panjangnya tidak bisa ditebak.
                ViewThatFits(in: .horizontal) {
                    KitSegmented(selection: shown, options: options, label: "Layar desain").fixedSize()
                    KitSelect(selection: shown, options: options).accessibilityLabel("Layar desain")
                }
                Spacer(minLength: 8)
                IconButton(systemImage: "iphone", help: "Lebar ponsel", look: .raised, isOn: device == .phone) { chosenDevice = .phone }
                IconButton(systemImage: "desktopcomputer", help: "Lebar desktop", look: .raised, isOn: device == .desktop) { chosenDevice = .desktop }
            }
            if !readOnly {
                HStack(spacing: 14) {
                    Text(hint).font(.nail(13)).foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    KitButton(picking ? "Selesai memilih" : "Komentar", symbol: picking ? "checkmark" : "text.bubble") {
                        if picking { stopPicking() } else { picking = true }
                    }
                    .disabled(!waiting)
                }
            }
            if let screen {
                preview(screen)
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Kanvas \(stage.name)")
    }

    private var options: [KitOption] { screens.map { KitOption($0.id, $0.name) } }
    private var shown: Binding<String> {
        Binding { screen?.id ?? "" } set: { screenID = $0; picked = nil }
    }

    private var hint: String {
        if working { return "\(agentName) sedang merevisi. Desain baru muncul di sini." }
        if !waiting { return "Komentar bisa ditulis saat desain menunggu Anda." }
        return picking ? "Klik bagian desain yang ingin dikomentari." : "Tekan Komentar, lalu klik bagian desainnya."
    }

    private var agentName: String { job.stage(stage.id)?.agent.name ?? "Agent" }

    private func preview(_ screen: DesignScreen) -> some View {
        let shape = RoundedRectangle(cornerRadius: device == .phone ? 30 : 14, style: .continuous)
        return DesignWebView(html: screen.html, css: (trial ?? job.theme ?? .original).css(for: screen), pageWidth: device.pageWidth, picking: picking,
                             pins: pins(on: screen)) { path, label in
            picked = Element(path: path, label: label)
        }
        .clipShape(shape)
        .overlay { shape.strokeBorder(Theme.gutter.opacity(0.5), lineWidth: 1) }
        .opacity(working ? 0.45 : 1)
        .overlay { if working { ThinkingLoader(phase: "Merevisi desain") } }
        .frame(maxWidth: device == .phone ? Self.phoneWidth : .infinity)
        .padding(18)
        .frame(maxWidth: .infinity)
        .frame(height: Self.canvasHeight)
        .surface(RoundedRectangle(cornerRadius: 22, style: .continuous), .sunken, amount: 0.9)
    }

    private func pins(on screen: DesignScreen) -> [DesignPin] {
        var pins = open.filter { $0.screenID == screen.id }.map { DesignPin(number: number($0), path: $0.path) }
        if let picked { pins.append(DesignPin(number: all.count + 1, path: picked.path)) }
        return pins
    }

    // MARK: - Komentar

    private var commentsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Komentar").font(.nail(16, .bold))
                Spacer(minLength: 8)
                if !open.isEmpty {
                    Text("\(open.count) belum dikirim").font(.nail(12)).foregroundStyle(Theme.secondary)
                }
            }
            if all.isEmpty, picked == nil {
                Text("Belum ada komentar.").font(.nail(13)).foregroundStyle(Theme.secondary)
            }
            ForEach(all) { row($0) }
            if let picked, let screen {
                // Elemen lain berarti isian baru, jadi kursornya kembali ke sana.
                composer(picked, screen).id(picked.path)
            }
            if !readOnly {
                KitButton("Minta revisi", symbol: "arrow.triangle.2.circlepath", loading: working) {
                    runner.requestRevision(stageID: stage.id)
                }
                .disabled(!waiting || open.isEmpty || picked != nil)
                .help(open.isEmpty ? "Tulis komentar dulu" : "Kirim semua komentar ke \(agentName)")
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Komentar desain")
    }

    private func row(_ comment: DesignComment) -> some View {
        CommentRow(number: number(comment), title: comment.label, text: comment.text,
                   note: screens.first { $0.id == comment.screenID }?.name, resolved: comment.resolved,
                   delete: waiting ? { runner.removeComment(comment.id, stageID: stage.id) } : nil)
    }

    private func composer(_ element: Element, _ screen: DesignScreen) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                CommentBadge(number: all.count + 1)
                Text(element.label).font(.nail(13, .bold)).lineLimit(2)
            }
            KitTextArea("", text: draft, placeholder: "Apa yang perlu diubah?", compact: true, autofocus: true) { add(element, screen) }
                .accessibilityLabel("Komentar untuk \(element.label)")
            HStack(spacing: 10) {
                KitButton("Simpan", symbol: "plus", compact: true) { add(element, screen) }
                    .disabled(draft.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                KitButton("Batal", role: .ghost, compact: true) { picked = nil }
            }
        }
    }

    private func add(_ element: Element, _ screen: DesignScreen) {
        guard runner.comment(on: (element.path, element.label), screenID: screen.id,
                             text: draft.wrappedValue, stageID: stage.id) else { return }
        draft.wrappedValue = ""
        picked = nil
    }

    private func notesCard(_ notes: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Catatan desain").font(.nail(16, .bold))
            MarkdownText(notes.droppingTitle(stage.name))
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
    }
}

extension String {
    /// Judul dokumen yang sama dengan judul kartunya tidak perlu ditulis dua kali.
    func droppingTitle(_ title: String) -> String {
        guard hasPrefix("# \(title)\n") else { return self }
        return String(dropFirst(title.count + 3)).trimmingCharacters(in: .newlines)
    }
}
