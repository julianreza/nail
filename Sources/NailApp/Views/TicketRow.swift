import NailCore
import SwiftUI

/// Satu baris ticket: agent, judul, kegiatan terakhir atau alasan Butuh Anda, status,
/// dan tombol Ulangi kalau ticket itu menunggu pemilik.
///
/// Baris ini belum bisa dibuka; layar rinci ticket menyusul di Task 9.
struct TicketRow: View {
    let job: Job
    let ticket: Ticket
    /// Kegiatan terakhir agent untuk ticket ini.
    let activity: String?
    let onRetry: () -> Void

    var body: some View {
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
            if isWaiting {
                KitButton("Ulangi", symbol: "arrow.clockwise", compact: true, action: onRetry)
                    .help("Jalankan ulang tahap ticket ini")
            }
            Badge(ticket.statusLabel(in: job.workflow), tone: tone, symbol: symbol)
        }
        .padding(.horizontal, 8)
        .frame(minHeight: 68)
        .accessibilityElement(children: .contain)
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

    /// Agent dibedakan dengan simbol dan nama, bukan warna.
    private var agent: AgentID? { job.agent(forTicket: ticket.id) }

    private var subtitle: String {
        if case .needsOwner(let reason) = ticket.status { return reason.message }
        if let activity { return [agent?.name, activity].compactMap { $0 }.joined(separator: ", ") }
        return [agent?.name, ticket.statusLabel(in: job.workflow)].compactMap { $0 }.joined(separator: ", ")
    }

    private var isWaiting: Bool {
        switch ticket.status {
        case .needsOwner, .waitingQuota: true
        default: false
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
