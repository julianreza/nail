import NailCore
import SwiftUI

/// Setting: cara kerja yang berlaku untuk semua project, dan daftar agent.
struct SettingsScreen: View {
    let model: AppModel

    /// Di bawah lebar ini kartu bertumpuk.
    private static let cardWidth: CGFloat = 340

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 28) {
                        work.frame(minWidth: Self.cardWidth)
                        agents.frame(minWidth: Self.cardWidth)
                    }
                    VStack(alignment: .leading, spacing: 26) {
                        work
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
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Setting").font(.system(size: 28, weight: .bold)).tracking(-0.03)
            Text("Berlaku untuk semua project").font(.nail(14)).foregroundStyle(Theme.secondary)
        }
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
            ForEach(AgentID.allCases, id: \.self) { agent in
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
        case .claude: "Agent contoh"
        case .codex, .hermes: "Menyusul"
        }
    }
}
