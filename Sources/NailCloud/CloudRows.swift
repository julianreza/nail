import Foundation
import NailCore
import NailStore

/// Semua yang boleh keluar dari Mac. Kolomnya disusun satu per satu, jadi yang tidak disebut di sini
/// tidak ikut terkirim. Pekerjaan contoh dilewati.
public func cloudRows(_ source: CloudSource, workflows: [Workflow]) -> [CloudRow] {
    var rows: [CloudRow] = []
    // Hanya project yang ikut dikirim yang boleh dirujuk pekerjaan.
    var projects: [String: CloudValue] = [:]
    for (position, folder) in source.state.folders.enumerated() {
        guard let id = source.projectIDs[folder.path] else { continue }
        projects[folder.path] = .text(id.uuidString)
        rows.append(CloudRow(table: .projects, jobID: nil, values: [
            "id": .text(id.uuidString), "name": .text(folder.name), "position": .int(position),
        ]))
    }
    for (position, workflow) in workflows.filter({ $0.folderIssue == nil }).enumerated() {
        rows.append(CloudRow(table: .workflows, jobID: nil, values: [
            "id": .text(workflow.id), "name": .text(workflow.name), "purpose": .text(workflow.purpose),
            "position": .int(position),
            "stages": .json(workflow.stages.map(stageValues)),
        ]))
    }
    for saved in source.state.jobs {
        guard let folder = saved.folder else { continue }
        rows += jobRows(saved, projectID: projects[folder] ?? .null)
    }
    // Rencana yang salah bisa memiliki dua ticket dengan id yang sama, dan Postgres menolak kunci
    // yang berulang dalam satu kiriman.
    var seen = Set<[String]>()
    return rows.filter { seen.insert([$0.table.rawValue, $0.key]).inserted }
}

private func jobRows(_ saved: SavedJob, projectID: CloudValue) -> [CloudRow] {
    let job = saved.job, jobID = CloudValue.text(job.id.uuidString)
    var rows: [CloudRow] = []
    func add(_ table: CloudTable, _ values: [String: CloudValue]) {
        rows.append(CloudRow(table: table, jobID: job.id, values: values))
    }
    func diagnostic(_ message: String?) -> CloudValue { text(message.map(saved.withoutPrivateDetails)) }

    let tickets = job.tickets.map(ticketValues)
    add(.jobs, [
        "id": jobID, "project_id": projectID, "title": .text(job.title), "request": .text(job.request),
        "workflow_name": .text(job.workflow.name), "phase": .text(job.phase.rawValue),
        // Statusnya sama dengan yang tampil di Mac.
        "stages": .json(zip(job.workflow.stages, pipeline(for: job)).map { stage, item in
            stageValues(stage).merging(["status": .text(item.status.name), "message": diagnostic(item.status.message)]) { $1 }
        }),
        "tickets": .json(zip(job.tickets, tickets).map { ticket, values in
            values.merging(["status": .text(ticket.status.name), "message": diagnostic(ticket.status.message)]) { $1 }
        }),
        // Tanpa status, supaya versinya hanya berubah kalau rencananya berubah.
        "tickets_version": .text(sha256(encoded(tickets))),
        "created_at": time(saved.createdAt),
    ])
    for (stageID, messages) in saved.chats.sorted(by: { $0.key < $1.key }) {
        for (position, message) in messages.enumerated() {
            add(.messages, [
                "job_id": jobID, "id": .text(message.id.uuidString), "stage_id": .text(stageID),
                "position": .int(position), "from_owner": .bool(message.fromOwner), "text": .text(message.text),
            ])
        }
    }
    for (stageID, questions) in saved.questions.sorted(by: { $0.key < $1.key }) {
        add(.questions, [
            "job_id": jobID, "stage_id": .text(stageID),
            "items": .json(questions.map(questionValues)),
        ])
    }
    for (kind, documents) in [("final", job.documents), ("draft", saved.drafts)] {
        for (stageID, text) in documents.sorted(by: { $0.key < $1.key }) {
            add(.documents, [
                "job_id": jobID, "stage_id": .text(stageID), "kind": .text(kind), "text": .text(text),
                "version": .text(sha256(Data(withoutNUL(text).utf8))),
            ])
        }
    }
    for (stageID, comments) in saved.documentComments.sorted(by: { $0.key < $1.key }) {
        for (position, comment) in comments.enumerated() {
            add(.comments, [
                "job_id": jobID, "id": .text(comment.id.uuidString), "kind": .text("document"),
                "stage_id": .text(stageID), "ticket_id": .null, "section": .text(comment.section),
                "position": .int(position), "text": .text(comment.text), "resolved": .bool(comment.resolved),
            ])
        }
    }
    for (position, comment) in saved.ticketComments.enumerated() {
        add(.comments, [
            "job_id": jobID, "id": .text(comment.id.uuidString), "kind": .text("ticket"),
            "stage_id": .null, "ticket_id": .text(comment.ticketID), "section": .text(comment.title),
            "position": .int(position), "text": .text(comment.text), "resolved": .bool(comment.resolved),
        ])
    }
    for record in saved.records {
        add(.runs, [
            "job_id": jobID, "id": .text(record.id.uuidString), "stage_id": .text(record.stageID),
            "stage_name": .text(record.stageName), "ticket_id": text(record.ticketID),
            "agent": .text(record.agent.rawValue), "started_at": time(record.start),
            "ended_at": record.end.map(time) ?? .null, "outcome": text(record.outcome?.rawValue),
        ])
    }
    for item in attention(for: saved) {
        add(.attention, [
            "id": .text(item.id), "job_id": jobID, "stage_id": text(item.stageID),
            "ticket_id": text(item.ticketID), "title": .text(item.title), "detail": diagnostic(item.detail),
        ])
    }
    return rows
}

private func stageValues(_ stage: Stage) -> [String: CloudValue] {
    ["id": .text(stage.id), "name": .text(stage.name), "kind": .text(stage.kind.rawValue),
     "agent": .text(stage.agent.rawValue)]
}

/// Isi ticket tanpa statusnya.
private func ticketValues(_ ticket: Ticket) -> [String: CloudValue] {
    ["id": .text(ticket.id), "title": .text(ticket.title), "body": .text(ticket.body),
     "done_when": .json(ticket.doneWhen), "covers": .json(ticket.covers), "depends_on": .json(ticket.dependsOn),
     "is_screen": .bool(ticket.isScreen)]
}

private func text(_ value: String?) -> CloudValue { value.map(CloudValue.text) ?? .null }

/// ISO 8601 UTC dengan milidetik.
private func time(_ date: Date) -> CloudValue {
    .text(date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
}

private extension StageStatus {
    var name: String {
        switch self {
        case .notStarted: "notStarted"
        case .running: "running"
        case .waitingOwner: "waitingOwner"
        case .done: "done"
        case .needsReview: "needsReview"
        case .skipped: "skipped"
        case .waitingQuota: "waitingQuota"
        case .failed: "failed"
        }
    }

    var message: String? {
        if case .failed(let message) = self { message } else { nil }
    }
}

private extension TicketStatus {
    var name: String {
        switch self {
        case .queued: "queued"
        case .running: "running"
        case .waitingQuota: "waitingQuota"
        case .needsOwner: "needsOwner"
        case .merged: "merged"
        case .cancelled: "cancelled"
        }
    }

    var message: String? {
        if case .needsOwner(let reason) = self { reason.message } else { nil }
    }
}

/// Akibatnya sejajar dengan urutan pilihan, supaya teks pilihan tidak menjadi kunci JSON.
private func questionValues(_ question: AgentQuestion) -> [String: CloudValue] {
    var values: [String: CloudValue] = ["text": .text(question.text), "options": .json(question.options)]
    if let why = question.why { values["why"] = .text(why) }
    if !question.effects.isEmpty { values["effects"] = .json(question.options.map { question.effects[$0] ?? [] }) }
    return values
}
