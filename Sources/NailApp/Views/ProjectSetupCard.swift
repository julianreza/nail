import NailCore
import SwiftUI

/// Yang harus diselesaikan sebelum ticket pertama: git, folder yang tepat, dan cara menjalankan project.
/// Isiannya diringkas menjadi satu kalimat dan baru dibuka kalau pemilik ingin mengubahnya.
struct ProjectSetupCard: View {
    let model: AppModel
    let runner: JobRunner
    let readiness: Readiness

    @State var showsDetails: Bool?
    @State private var isWorking = false
    @State private var problem: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var path: String { runner.job.folder ?? "" }
    private var root: URL { URL(filePath: path, directoryHint: .isDirectory) }
    private var name: String { root.lastPathComponent }

    var body: some View {
        switch readiness {
        case .ready(let warning):
            if let warning {
                HStack(spacing: 10) {
                    Image(systemName: "info.circle").foregroundStyle(Theme.coralText).accessibilityHidden(true)
                    Text(warning).font(.nail(13)).foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        case .needsGit(let files): gitCard(files)
        case .needsProfile(let profile): profileCard(profile)
        case .folderTooWide:
            stopCard("Pilih folder khusus untuk project ini",
                     "\(name) berisi banyak project sekaligus, jadi ticket tidak bisa dikerjakan di sana. Dokumen pekerjaan ini disalin, dan yang lama tetap ada.",
                     canMove: true)
        case .folderIssue(let issue):
            stopCard("Folder project belum bisa dipakai", issue.message, canMove: issue == .notTheRoot || issue == .hasSubmodules)
        case .claudeChanged(let version):
            stopCard("Claude Code perlu diperiksa", "Claude Code versi \(version) belum dikenali Nail. Develop tidak dimulai.")
        case .blocked(let reason):
            stopCard("Ticket belum bisa dimulai", reason, canMove: runner.job.canMove && !FileManager.default.fileExists(atPath: path))
        }
    }

    // MARK: - Tidak bisa dimulai

    private func stopCard(_ title: String, _ detail: String, canMove: Bool = false) -> some View {
        card(title, detail) {
            KitFlow(spacing: 12, rowSpacing: 12) {
                if canMove {
                    KitButton("Pindahkan ke folder lain", role: .primary, symbol: "folder") { problem = model.pickMove(runner) }
                }
                KitButton("Periksa lagi", symbol: "arrow.clockwise") { work { await model.refreshSetup(of: runner) } }
            }
        }
    }

    // MARK: - Git

    private func gitCard(_ files: [String]) -> some View {
        let secrets = files.filter { file in
            let name = (file as NSString).lastPathComponent.lowercased()
            return name.hasPrefix(".env") || [".pem", ".p12", ".key"].contains(where: name.hasSuffix)
        }
        return card("\(name) belum memakai git", "Nail memakai git supaya setiap ticket dikerjakan terpisah dan bisa dibatalkan. "
                    + (files.isEmpty ? "Folder ini masih kosong, jadi commit pertamanya juga kosong." : "\(files.count) file ini akan masuk commit pertama:")) {
            if !files.isEmpty {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(files.prefix(500), id: \.self) { Text($0).font(.nailMono(12)) }
                        if files.count > 500 { Text("dan \(files.count - 500) file lainnya").font(.nail(12)) }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: min(150, CGFloat(min(files.count, 6)) * 22 + 28))
                .surface(RoundedRectangle(cornerRadius: Theme.rowRadius, style: .continuous), .flat, fill: Theme.reading)
            }
            if !secrets.isEmpty {
                Text("\(secrets.prefix(3).joined(separator: ", ")) mungkin berisi rahasia. Tambahkan ke .gitignore dulu kalau tidak boleh masuk git.")
                    .font(.nail(13)).foregroundStyle(Theme.danger).fixedSize(horizontal: false, vertical: true)
            }
            KitFlow(spacing: 12, rowSpacing: 12) {
                KitButton("Siapkan git", role: .primary, symbol: "checkmark") { work { await model.prepareGit(for: runner) } }
                KitButton("Periksa lagi", symbol: "arrow.clockwise") { work { await model.refreshSetup(of: runner) } }
            }
        }
    }

    // MARK: - Isian project

    private func profileCard(_ profile: ProjectProfile) -> some View {
        let kind = ProjectProfile.kind(at: root)
        let isOpen = showsDetails ?? (kind == nil && profile == ProjectProfile())
        let trial = model.trials[path]
        return card(kind.map { "Nail mengenali project \($0)" } ?? "Siapkan \(name)", summary(profile)) {
            if isOpen { details(profile).transition(.opacity) }
            if let trial { result(trial) }
            KitFlow(spacing: 12, rowSpacing: 12) {
                KitButton("Simpan", role: .primary, symbol: "checkmark") { work { await model.saveProfile(profile, for: runner) } }
                KitButton(trial == .running ? "Sedang dicoba…" : "Coba dulu", symbol: trial == .running ? nil : "play") {
                    Task { await model.tryProfile(profile, for: runner) }
                }
                .disabled(trial == .running || profile.setup.isEmpty && profile.test.isEmpty)
                .help("Memasang dan menjalankan tes di folder sementara, tanpa mengubah project")
                KitButton(isOpen ? "Tutup rincian" : "Ubah rinciannya", role: .ghost, symbol: isOpen ? "chevron.up" : "chevron.down") {
                    withAnimation(Theme.ease(reduceMotion)) { showsDetails = !isOpen }
                }
                if model.hasProfile(runner) {
                    KitButton("Batal", role: .ghost) { model.closeSetup(of: runner) }
                }
            }
        }
    }

    private func summary(_ profile: ProjectProfile) -> String {
        let test = profile.test.isEmpty ? "Belum ada perintah tes" : "Dites dengan \(profile.test)"
        let run = profile.run.isEmpty ? "" : ", dijalankan dengan \(profile.run)"
        let sites = profile.sites.isEmpty ? "Agent bertanya dulu sebelum membuka situs apa pun."
            : "Agent boleh membuka \(profile.sites.joined(separator: ", ")), dan bertanya dulu untuk situs lain."
        return "\(test)\(run). \(sites)"
    }

    private func details(_ profile: ProjectProfile) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            KitTextField("Pasang kebutuhan", text: text(\.setup), placeholder: "Contoh: npm ci")
            KitTextField("Tes", text: text(\.test), placeholder: "Contoh: npm test")
            KitTextField("Jalankan app", text: text(\.run), placeholder: "Contoh: npm run dev")
            KitTagInput(label: "Situs yang boleh dibuka agent", tags: sites, placeholder: "Contoh: pub.dev")
            KitTagInput(label: "File yang ikut disalin", tags: files, placeholder: "Contoh: .env",
                        hint: "Agent bisa membaca isi file ini. File ini tidak pernah masuk commit.")
            ListField(label: "Pola file tes", placeholder: "Contoh: **/*.test.*", items: list(\.testPatterns))
            Text("Agent Test hanya boleh mengubah file yang cocok dengan pola ini.").font(.nail(12)).foregroundStyle(Theme.secondary)
            ListField(label: "Folder alat di luar project", placeholder: "Contoh: /Users/nama/flutter", items: list(\.toolFolders))
            KitSwitch("Tes satu per satu", detail: "Nyalakan kalau tesnya memakai port atau database yang sama",
                      isOn: Binding { current.testsOneByOne } set: { change(\.testsOneByOne, $0) })
        }
    }

    private var current: ProjectProfile {
        if case .needsProfile(let profile) = model.setups[runner.id] ?? readiness { profile } else { ProjectProfile() }
    }

    private func change<T>(_ part: WritableKeyPath<ProjectProfile, T>, _ value: T) {
        var profile = current
        profile[keyPath: part] = value
        // Isian yang tadinya kosong terbuka sendiri, dan tidak boleh menutup begitu mulai diketik.
        if showsDetails == nil { showsDetails = true }
        model.setups[runner.id] = .needsProfile(profile)
        problem = nil
        // Hasil coba yang lama tidak berlaku untuk isian yang baru.
        if model.trials[path] != .running { model.trials[path] = nil }
    }

    private func list(_ part: WritableKeyPath<ProjectProfile, [String]>) -> Binding<[String]> {
        Binding { current[keyPath: part] } set: { change(part, $0) }
    }

    private func text(_ part: WritableKeyPath<ProjectProfile, String>) -> Binding<String> {
        Binding { current[keyPath: part] } set: { change(part, $0) }
    }

    private var sites: Binding<[String]> {
        Binding { current.sites } set: { new in
            var checked = ProjectProfile()
            let refused = new.filter { !checked.allow(site: $0) }
            change(\.sites, checked.sites)
            if let site = refused.first { problem = "\(site) bukan nama situs yang sah. Tulis namanya saja, misalnya pub.dev." }
        }
    }

    private var files: Binding<[String]> {
        Binding { current.copiedFiles } set: { new in
            let refused = new.lazy.compactMap { file in current.issue(copying: file, in: root).map { (file, $0) } }.first
            change(\.copiedFiles, new.filter { current.issue(copying: $0, in: root) == nil })
            if let (file, reason) = refused { problem = "\(file): \(reason)" }
        }
    }

    @ViewBuilder
    private func result(_ trial: ProfileTrial) -> some View {
        switch trial {
        case .running:
            HStack(spacing: 10) {
                Spinner(size: 16)
                Text("Memasang dan menjalankan tes di folder sementara. Ini bisa beberapa menit.")
                    .font(.nail(13)).foregroundStyle(Theme.secondary)
            }
        case .done(let passed, let message, let output):
            VStack(alignment: .leading, spacing: 10) {
                Label(message, systemImage: passed ? "checkmark" : "exclamationmark.triangle")
                    .font(.nail(13, .semibold))
                    .foregroundStyle(passed ? Theme.success : Theme.danger)
                    .fixedSize(horizontal: false, vertical: true)
                if !output.isEmpty { CommandOutput(text: output) }
            }
        }
    }

    // MARK: - Kerangka

    private func work(_ body: @escaping () async -> Void) {
        problem = nil
        isWorking = true
        Task {
            await body()
            isWorking = false
        }
    }

    private func card(_ title: String, _ detail: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.nail(16, .bold))
                Text(detail).font(.nail(13)).foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            content()
            if let problem {
                Text(problem).font(.nail(13)).foregroundStyle(Theme.danger).fixedSize(horizontal: false, vertical: true)
            }
        }
        .disabled(isWorking)
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

/// Daftar yang dipisah koma. Teksnya disimpan di sini, supaya koma yang baru diketik tidak langsung hilang.
private struct ListField: View {
    let label: String
    let placeholder: String
    @Binding var items: [String]
    @State private var draft: String?

    var body: some View {
        KitTextField(label, text: Binding { draft ?? items.joined(separator: ", ") } set: { text in
            draft = text
            items = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }, placeholder: placeholder)
    }
}

/// Keluaran perintah. Yang panjang hanya ditampilkan bagian akhirnya, tempat kesalahannya biasanya berada.
struct CommandOutput: View {
    let text: String
    var limit = 200

    var body: some View {
        let lines = text.trimmingCharacters(in: .newlines).split(separator: "\n", omittingEmptySubsequences: false)
        VStack(alignment: .leading, spacing: 8) {
            if lines.count > limit {
                Text("\(limit) baris terakhir dari \(lines.count)").font(.nail(12)).foregroundStyle(Theme.secondary)
            }
            ScrollView {
                Text(lines.suffix(limit).joined(separator: "\n"))
                    .font(.nailMono(12))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
            }
            .defaultScrollAnchor(.bottom)
            .frame(height: min(220, CGFloat(min(lines.count, limit)) * 17 + 30))
            .surface(RoundedRectangle(cornerRadius: Theme.rowRadius, style: .continuous), .flat, fill: Theme.reading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Keluaran perintah")
    }
}
