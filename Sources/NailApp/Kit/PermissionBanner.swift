import NailCore
import SwiftUI

/// Permintaan izin satu perintah. Perintahnya ditulis dengan huruf mono supaya tidak
/// ada yang bisa salah baca, dan tidak ada tombol yang jalan dengan Return.
struct PermissionBanner: View {
    let command: String
    var title = "Agent minta izin menjalankan perintah"
    var detail: String?
    var onDecide: (PermissionChoice) -> Void = { _ in }

    enum PermissionChoice {
        case once, always, deny

        /// Maps the kit's choice to the engine's decision, so screens do not repeat it.
        var decision: PermissionDecision {
            switch self {
            case .once: .once
            case .always: .always
            case .deny: .deny
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(Theme.base).frame(width: 36, height: 36)
                    Image(systemName: "lock.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.coralText)
                }
                .surface(Circle(), .sunken, amount: 0.7)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.nail(14, .bold))
                    if let detail {
                        Text(detail).font(.nail(13)).foregroundStyle(Theme.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            Text(command)
                .font(.nailMono(13))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .padding(.horizontal, 4)
                .surface(RoundedRectangle(cornerRadius: 16, style: .continuous), .flat, fill: Theme.reading)
                .padding(.top, 14)
            KitFlow(spacing: 12, rowSpacing: 12) {
                KitButton("Izinkan sekali", role: .primary) { onDecide(.once) }
                KitButton("Izinkan untuk project ini") { onDecide(.always) }
                KitButton("Tolak", role: .ghost) { onDecide(.deny) }
            }
            .padding(.top, 16)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Permintaan izin")
    }
}

extension PermissionBanner {
    init(_ permission: PendingPermission, in job: Job, onDecide: @escaping (PermissionChoice) -> Void) {
        let agent = job.stage(forTicket: permission.ticketID)?.worker ?? "Agent"
        if case .site(let site) = permission.ask {
            self.init(command: site, title: "\(permission.ticketID) ingin membuka situs ini.",
                      detail: "\(agent) menunggu jawaban Anda. Ticket lain tetap berjalan.", onDecide: onDecide)
        } else {
            self.init(command: permission.ask.text, detail: "\(permission.ticketID) · \(agent) ingin \(permission.ask.purpose).", onDecide: onDecide)
        }
    }
}
