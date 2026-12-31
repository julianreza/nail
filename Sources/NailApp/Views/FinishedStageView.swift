import NailCore
import SwiftUI

/// Layar tahap yang sudah selesai, dibuka lagi dari rel. Isinya sama dengan layar
/// tahapnya dulu, tanpa satu pun kontrol yang mengubah pekerjaan.
struct FinishedStageView: View {
    let model: AppModel
    let runner: JobRunner
    let stage: Stage

    var body: some View {
        switch stage.kind {
        case .conversation:
            ConversationView(model: model, runner: runner, stage: stage, readOnly: true)
        case .document where runner.job.designs[stage.id] != nil:
            DesignCanvasView(model: model, runner: runner, stage: stage, readOnly: true)
        case .document:
            StageDocumentView(model: model, runner: runner, stage: stage, readOnly: true)
        case .ticketSplit:
            TicketPlanView(model: model, runner: runner, stage: stage, readOnly: true)
        case .tryOut:
            TryOutView(model: model, runner: runner, stage: stage, readOnly: true)
        case .work, .check:
            ticketRuns
        }
    }

    /// Kerja dan Cek berjalan per ticket: satu kartu per ticket, hanya untuk tahap ini.
    @ViewBuilder
    private var ticketRuns: some View {
        let records = runner.records.filter { $0.stageID == stage.id }
        let tickets = runner.job.tickets.filter { ticket in records.contains { $0.ticketID == ticket.id } }
        if tickets.isEmpty {
            EmptyState(title: "Tidak ada aktivitas tersimpan",
                       detail: "Tahap ini selesai tanpa catatan dari agent.",
                       symbol: stage.symbol)
                .kitCard(padding: 22, radius: Theme.sectionRadius)
        } else {
            VStack(alignment: .leading, spacing: 22) {
                ForEach(tickets) { ticket in
                    ActivityLog(job: runner.job, records: records.filter { $0.ticketID == ticket.id },
                                entries: runner.log[ticket.id] ?? [], openWaits: runner.openWaits,
                                title: "\(ticket.id) \(ticket.title)")
                }
            }
        }
    }
}
