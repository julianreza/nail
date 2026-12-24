import NailCore
import SwiftUI

/// Ticket plan: the tickets the agent proposed, their dependencies and covered spec
/// points, with the plan issues shown above. The approval button stays in the job's
/// decision bar and is disabled while an issue blocks approval.
struct TicketPlanView: View {
    let job: Job

    private var issues: [TicketPlanIssue] {
        checkTicketPlan(job.tickets, specPoints: job.specPoints)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Text("Rencana ticket").font(.nail(16, .bold))
                Spacer(minLength: 8)
                Text("\(job.tickets.count) ticket")
                    .font(.nail(13))
                    .foregroundStyle(Theme.secondary)
            }

            if issues.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.success)
                    Text("Setiap poin spec sudah punya ticket, dan ketergantungannya sah.")
                        .font(.nail(13))
                        .foregroundStyle(Theme.secondary)
                }
                .accessibilityElement(children: .combine)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(issues, id: \.self) { issue in
                        issueRow(issue)
                    }
                }
            }

            KitSeparator()

            VStack(alignment: .leading, spacing: 0) {
                ForEach(job.tickets) { ticket in
                    ticketRow(ticket)
                }
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Rencana ticket, \(job.tickets.count) ticket")
    }

    private func issueRow(_ issue: TicketPlanIssue) -> some View {
        let blocks = issue.blocksApproval
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: blocks ? "exclamationmark" : "info.circle")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(blocks ? Theme.coralText : Theme.secondary)
                .frame(width: 20)
            Text(issue.message)
                .font(.nail(13))
                .foregroundStyle(blocks ? Theme.text : Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 12)
            Badge(blocks ? "Menghalangi persetujuan" : "Peringatan", tone: blocks ? .danger : .neutral)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(issue.message) \(blocks ? "Menghalangi persetujuan." : "Peringatan.")")
    }

    private func ticketRow(_ ticket: Ticket) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                TicketTag(id: ticket.id)
                Text(ticket.title).font(.nail(15, .semibold))
                Spacer(minLength: 12)
                if !ticket.covers.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(ticket.covers, id: \.self) { point in
                            Text(point)
                                .font(.nail(12, .semibold))
                                .foregroundStyle(Theme.secondary)
                                .padding(.horizontal, 8)
                                .frame(minHeight: 24)
                                .surface(Capsule(), .flat, fill: Theme.reading)
                        }
                    }
                }
            }
            if !ticket.body.isEmpty {
                Text(ticket.body)
                    .font(.nail(13))
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !ticket.dependsOn.isEmpty {
                Text("Menunggu \(ticket.dependsOn.joined(separator: ", ")) selesai lebih dulu.")
                    .font(.nail(12))
                    .foregroundStyle(Theme.secondary)
            }
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText(ticket))
    }

    private func accessibilityText(_ ticket: Ticket) -> String {
        var parts = ["\(ticket.id) \(ticket.title)"]
        if !ticket.covers.isEmpty { parts.append("mencakup \(ticket.covers.joined(separator: ", "))") }
        if !ticket.dependsOn.isEmpty { parts.append("menunggu \(ticket.dependsOn.joined(separator: ", "))") }
        return parts.joined(separator: ", ")
    }
}
