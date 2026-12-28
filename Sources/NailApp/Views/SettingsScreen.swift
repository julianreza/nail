import NailCore
import SwiftUI

/// Setting: cara kerja yang berlaku untuk semua project, dan daftar agent.
struct SettingsScreen: View {
    let model: AppModel

    @Environment(\.colorScheme) private var colorScheme
    @State private var claude: AgentHealth?

    /// Di bawah lebar ini kartu bertumpuk.
    private static let cardWidth: CGFloat = 340

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 28) {
                        VStack(spacing: 28) {
                            look
                            work
                        }
                        .frame(minWidth: Self.cardWidth)
                        VStack(spacing: 28) {
                            StitchCard(model: model)
                            // Tanpa ini, status yang panjang membuat semua kartu bertumpuk.
                            CloudCard(model: model).frame(idealWidth: Self.cardWidth)
                            agents
                        }
                        .frame(minWidth: Self.cardWidth)
                    }
                    VStack(alignment: .leading, spacing: 26) {
                        look
                        work
                        StitchCard(model: model)
                        CloudCard(model: model)
                        agents
                    }
                }
            }
            .padding(.top, 24)
            .padding(.leading, 20)
            .padding(.trailing, 32)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task {
            // Foto layar tidak menjalankan Claude Code pemilik.
            claude = Capture.isOffscreen ? AgentHealth(installed: true, version: "2.1.348", loggedIn: true)
                : await AppModel.folderAgents(.temporaryDirectory)[.claude]?.health()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Setting").font(.system(size: 28, weight: .bold)).tracking(-0.03)
            Text("Berlaku untuk semua project").font(.nail(14)).foregroundStyle(Theme.secondary)
        }
    }

    private var look: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Tampilan").font(.nail(16, .bold))
            KitSwitch("Mode gelap", detail: model.settings.appearance == .system
                      ? "Mengikuti Mac sampai Anda mengubahnya" : "Hanya untuk Nail", isOn: Binding(
                get: { model.settings.appearance == .dark
                    || model.settings.appearance == .system && colorScheme == .dark },
                set: { model.setAppearance($0 ? .dark : .light) }))
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
    }

    private var work: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Cara kerja").font(.nail(16, .bold))
            KitNumberInput(label: "Agent bersamaan", value: Binding(
                get: { model.settings.agentLimit },
                set: { model.setAgentLimit($0) }), range: AgentSlots.range, detail: "\(AgentSlots.range.lowerBound) sampai \(AgentSlots.range.upperBound), sisanya antre")
            KitSeparator()
            KitSwitch("Cegah Mac tidur", detail: "Selama agent bekerja atau ada jadwal", isOn: Binding(
                get: { model.settings.keepsAwake },
                set: { model.setKeepsAwake($0) }))
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
    }

    private var agents: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Agent").font(.nail(16, .bold))
            ForEach(AgentID.general, id: \.self) { agent in
                HStack(spacing: 14) {
                    KitAvatar(initials: "", size: 40, symbol: agent.symbol).accessibilityHidden(true)
                    Text(agent.name).font(.nail(14, .bold))
                    Spacer(minLength: 8)
                    Text(status(agent)).font(.nail(13)).foregroundStyle(Theme.secondary)
                }
                .frame(minHeight: 56)
                .accessibilityElement(children: .combine)
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
    }

    private func status(_ agent: AgentID) -> String {
        switch agent {
        case .claude:
            switch claude {
            case nil: "Memeriksa…"
            case let health? where !health.installed: "Belum terpasang"
            case let health? where !health.loggedIn: "Belum login"
            case let health?: "Siap, versi \(health.version ?? "?")"
            }
        case .codex, .hermes, .stitch: "Menyusul"
        }
    }
}

/// Google Stitch untuk tahap Desain UI: sakelar, kunci, dan pemeriksaan sambungan.
private struct StitchCard: View {
    let model: AppModel

    private enum KeyState: Equatable {
        case checking, missing, saved, works
        case problem(String)
    }

    @State private var state = KeyState.checking
    @State private var key = ""
    @State private var replacing = false

    private var showsField: Bool { state == .missing || replacing }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Google Stitch").font(.nail(16, .bold))
            KitSwitch("Pakai untuk Desain UI", detail: "Permintaan, komentar desain, dan dokumen project Anda dikirim ke Google", isOn: Binding(
                get: { model.settings.usesStitch }, set: { model.setUsesStitch($0) }))
                .disabled(state == .missing && !model.settings.usesStitch)
            KitSeparator()
            Text(status).font(.nail(13)).foregroundStyle(isProblem ? Theme.danger : Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if showsField {
                KitTextField("Kunci API", text: $key, placeholder: "Tempel kunci dari Stitch", isSecret: true)
                HStack(spacing: 10) {
                    KitButton("Simpan kunci", symbol: "key") { Task { await save() } }
                        .disabled(!StitchKey.isValid(trimmed))
                    if replacing { KitButton("Batal", role: .ghost) { key = ""; replacing = false } }
                }
            } else {
                HStack(spacing: 10) {
                    KitButton("Cek sambungan", symbol: "network", loading: state == .checking) { Task { await check() } }
                    KitButton("Ganti kunci", role: .ghost) { replacing = true }
                }
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .task {
            // Foto layar tidak membaca Keychain pemilik.
            guard !Capture.isOffscreen else { return state = .saved }
            state = await StitchKey.read() == nil ? .missing : .saved
        }
    }

    private var trimmed: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isProblem: Bool { if case .problem = state { true } else { false } }

    private var status: String {
        switch state {
        case .checking: "Memeriksa…"
        case .missing: "Belum ada kunci. Buat di Stitch, menu Settings, bagian API keys."
        case .saved: "Kunci tersimpan di Keychain."
        case .works: "Tersambung. Kunci tersimpan di Keychain."
        case .problem(let message): message
        }
    }

    private func save() async {
        let saved = await StitchKey.save(trimmed)
        key = ""
        guard saved else { return state = .problem("Kunci tidak bisa disimpan di Keychain.") }
        replacing = false
        await check()
    }

    /// Hanya membaca daftar project, jadi tidak memakai kuota desain.
    private func check() async {
        state = .checking
        do {
            try await StitchClient(key: { await StitchKey.read() }).check()
            state = .works
        } catch AgentFailure.quotaExceeded {
            state = .problem("Kuota Stitch habis.")
        } catch AgentFailure.other(let message) {
            state = .problem(message)
        } catch {
            state = .problem("Sambungan tidak bisa diperiksa.")
        }
    }
}
