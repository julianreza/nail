import NailCore
import SwiftUI

/// One ticket row: agent, title, last activity or the reason it needs the owner, status,
/// and an Ulangi button when the ticket waits for the owner.
///
/// The title area is a button that opens the ticket detail; the Ulangi button sits outside
/// it so two actions never nest.
struct TicketRow: View {
    let job: Job
    let ticket: Ticket
    /// Last activity of the agent for this ticket.
    let activity: String?
    let onOpen: () -> Void
    let onRetry: () -> Void

    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 14) {
            Button(action: onOpen) {
                HStack(spacing: 14) {
                    agentMark
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(ticket.id).font(.nail(14, .bold))
                            Text(ticket.title).font(.nail(14, .semibold)).lineLimit(1).help(ticket.title)
                        }
                        Text(subtitle)
                            .font(.nail(13))
                            .foregroundStyle(Theme.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 12)
                    Badge(ticket.statusLabel(in: job.workflow), tone: tone, symbol: symbol)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusable(interactions: .activate)
            .focused($focused)
            .kitFocusRing(focused, RoundedRectangle(cornerRadius: Theme.rowRadius, style: .continuous))
            .accessibilityLabel("\(ticket.id) \(ticket.title), \(ticket.statusLabel(in: job.workflow))")
            .accessibilityHint("Buka rincian ticket")

            // A ticket waiting for a permission already has its card, so Ulangi is not offered.
            if isWaiting {
                KitButton("Ulangi", symbol: "arrow.clockwise", compact: true, action: onRetry)
                    .help("Jalankan ulang tahap ticket ini")
                    .accessibilityLabel("Ulangi \(ticket.id) \(ticket.title)")
            }
        }
        .padding(.horizontal, 8)
        .frame(minHeight: 68)
        .contentTransition(.opacity)
        .animation(Theme.ease(reduceMotion), value: ticket.status)
    }

    private var agentMark: some View {
        ZStack {
            Well(shape: Circle(), width: 40, depth: .raised, amount: 0.9)
            Image(systemName: agent?.symbol ?? "questionmark")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.text)
        }
        .accessibilityHidden(true)
    }

    /// Agents are told apart by symbol and name, never colour.
    private var agent: AgentID? { job.agent(forTicket: ticket.id) }

    private var subtitle: String {
        if case .needsOwner(let reason) = ticket.status { return reason.message }
        if let activity { return [agent?.name, activity].compactMap { $0 }.joined(separator: ", ") }
        return [agent?.name, ticket.statusLabel(in: job.workflow)].compactMap { $0 }.joined(separator: ", ")
    }

    private var isWaiting: Bool {
        switch ticket.status {
        case .needsOwner(let reason):
            if case .permission = reason { return false }
            return true
        case .waitingQuota: return true
        case .cancelled: return job.combinedTests == nil
        default: return false
        }
    }

    private var tone: Badge.Tone {
        switch ticket.status {
        case .queued, .waitingQuota, .cancelled: .neutral
        case .running: .running
        case .needsOwner: .waiting
        case .merged: .success
        }
    }

    private var symbol: String? {
        switch ticket.status {
        case .running: "play"
        case .waitingQuota: "hourglass"
        case .cancelled: "xmark"
        default: nil
        }
    }
}
