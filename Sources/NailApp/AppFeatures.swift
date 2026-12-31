import AppKit
import NailCore
import SwiftUI

// MARK: - Pencarian cepat

/// Satu hasil di pencarian cepat beserta yang terjadi saat dipilih.
struct PaletteEntry: Identifiable {
    var id: String { item.id }
    let item: PaletteItem
    let kind: String
    let symbol: String
    let run: () -> Void
}

/// Dokumen yang dibuka dari pencarian cepat.
struct OpenDocument: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let text: String
}

extension AppModel {
    /// Yang menunggu pemilik lebih dulu, lalu perintah, pekerjaan, ticket, dokumen, dan alur.
    var paletteEntries: [PaletteEntry] {
        var entries: [PaletteEntry] = attention.map { item in
            PaletteEntry(item: PaletteItem(id: "butuh-\(item.id)", title: item.title,
                                           subtitle: "\(jobTitle(item.jobID)) · \(item.detail)"),
                         kind: "Butuh Anda", symbol: "bell") { self.open(item) }
        }
        func command(_ id: String, _ title: String, _ subtitle: String, _ symbol: String, _ run: @escaping () -> Void) {
            entries.append(PaletteEntry(item: PaletteItem(id: "perintah-\(id)", title: title, subtitle: subtitle),
                                        kind: "Perintah", symbol: symbol, run: run))
        }
        command("baru", "Pekerjaan baru", "Tulis permintaan dan pilih alurnya", "plus") { self.beginNewJob() }
        command("butuh", "Buka Butuh Anda", "Semua keputusan dari semua project", "bell") { self.showAttention() }
        command("linimasa", "Buka Linimasa", "Kapan agent bekerja dan menunggu", "clock") { self.select(.timeline) }
        command("dashboard", "Buka Dashboard", "Waktu kerja agent dan hasilnya", "square.grid.2x2") { self.select(.dashboard) }
        command("pekerjaan", "Buka Pekerjaan", "Daftar pekerjaan per project", "square.stack") { self.showJobs() }
        command("setting", "Buka Setting", "Agent bersamaan dan cegah Mac tidur", "gearshape") { self.openSettings() }
        command("tim", "Buka Tim", "Peran, cara kerjanya, dan tahapnya", "person.2") { self.select(.team) }
        command("jadwal", "Buka Jadwal", "Mulai pekerjaan pada jam tertentu", "calendar") { self.select(.schedule) }
        for runner in runners {
            let job = runner.job
            entries.append(PaletteEntry(
                item: PaletteItem(id: "kerja-\(job.id)", title: job.title, subtitle: "\(job.project) · \(job.statusLine)"),
                kind: "Pekerjaan", symbol: "square.stack") { self.select(.job(job.id)) })
        }
        for runner in runners {
            let job = runner.job
            for ticket in job.tickets {
                entries.append(PaletteEntry(
                    item: PaletteItem(id: "ticket-\(job.id)-\(ticket.id)", title: "\(ticket.id) \(ticket.title)",
                                      subtitle: "\(job.title) · \(ticket.statusLabel(in: job.workflow))"),
                    kind: "Ticket", symbol: "ticket") { self.select(.ticket(job: job.id, id: ticket.id)) })
            }
        }
        for runner in runners {
            let job = runner.job
            for stage in job.workflow.stages {
                guard let text = job.documents[stage.id] else { continue }
                let id = "dokumen-\(job.id)-\(stage.id)"
                entries.append(PaletteEntry(
                    item: PaletteItem(id: id, title: stage.name, subtitle: job.title),
                    kind: "Dokumen", symbol: "doc.text") {
                        self.openDocument = OpenDocument(id: id, title: stage.name, subtitle: job.title, text: text)
                    })
            }
        }
        for workflow in workflows {
            entries.append(PaletteEntry(
                item: PaletteItem(id: "alur-\(workflow.id)", title: workflow.name, subtitle: workflow.purpose),
                kind: "Alur", symbol: "arrow.triangle.branch") {
                    self.requestedWorkflowID = workflow.id
                    self.select(.workflows)
                })
        }
        return entries
    }
}

// MARK: - Kabar singkat

extension AppModel {
    func toast(_ text: String, symbol: String = "checkmark", actionTitle: String? = nil,
               action: @escaping () -> Void = {}) {
        toasts.append(KitToast(text: text, symbol: symbol, actionTitle: actionTitle, action: action))
        // Lebih dari tiga sekaligus tidak terbaca; yang paling lama mengalah.
        if toasts.count > 3 { toasts.removeFirst(toasts.count - 3) }
        AccessibilityNotification.Announcement(text).post()
    }

    func dismissToast(_ id: UUID) {
        toasts.removeAll { $0.id == id }
    }
}

// MARK: - Selama pemilik pergi

/// Satu baris di ringkasan "Selama Anda pergi".
struct AwayItem: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let detail: String
    let button: String
    let target: AppModel.Selection
}

extension AppModel {
    /// Pergi lebih singkat dari ini tidak perlu ringkasan.
    static let shortestAway: TimeInterval = 60

    func jobTitle(_ id: UUID) -> String { runners.first { $0.id == id }?.job.title ?? "" }

    var records: [RunRecord] { runners.flatMap(\.records) }
    var openWaits: [UUID: Date] {
        runners.reduce(into: [:]) { $0.merge($1.openWaits) { first, _ in first } }
    }

    /// Ticket yang digabung dalam rentang ini, menurut jalan terakhirnya.
    func mergedTickets(in range: DateInterval) -> Int {
        runners.reduce(0) { total, runner in
            total + runner.job.tickets.count { ticket in
                guard ticket.status == .merged,
                      let end = runner.records.last(where: { $0.ticketID == ticket.id })?.end else { return false }
                return range.contains(end)
            }
        }
    }

    func leave(at now: Date = Date()) {
        leftAt = now
        attentionWhenLeft = Set(attention.map(\.id))
    }

    /// Menyiapkan ringkasan kalau ada yang berubah selama app tidak dilihat.
    func comeBack(at now: Date = Date()) {
        guard let since = leftAt else { return }
        leftAt = nil
        guard now.timeIntervalSince(since) > Self.shortestAway else { return }
        let new = attention.filter { !attentionWhenLeft.contains($0.id) }.count
        guard let summary = awaySummary(records: records, attention: new, since: since) else { return }
        away = DateInterval(start: since, end: now)
        toast("Selama Anda pergi: \(summary.sentence)", symbol: "clock", actionTitle: "Lihat") {
            self.select(.timeline)
        }
    }

    /// Yang menunggu pemilik, lalu yang gagal, lalu yang selesai selama pemilik pergi.
    var awayItems: [AwayItem] {
        guard let away else { return [] }
        let waiting = attention.map { item in
            AwayItem(id: item.id, symbol: "bell", title: item.title,
                     detail: "\(jobTitle(item.jobID)) · \(item.detail)", button: "Jawab",
                     target: item.ticketID.map { .ticket(job: item.jobID, id: $0) } ?? .job(item.jobID))
        }
        let ended = records.filter { record in
            guard let end = record.end else { return false }
            return end > away.start && end < away.end.addingTimeInterval(1)
        }
        // Satu ticket atau tahap cukup sekali, dengan hasil terakhirnya.
        var latest: [String: RunRecord] = [:]
        for record in ended where record.outcome != .cancelled {
            let key = "\(record.jobID)-\(record.ticketID ?? record.stageID)"
            if let old = latest[key], let a = old.end, let b = record.end, a > b { continue }
            latest[key] = record
        }
        let results = latest
            .filter { entry in !waiting.contains { $0.id == entry.key } }
            .sorted { ($0.value.end ?? away.start) > ($1.value.end ?? away.start) }
            .map { key, record -> (failed: Bool, item: AwayItem) in
                let failed = record.outcome != .succeeded
                let subject = record.ticketID.map { "\($0) \(record.stageName)" } ?? record.stageName
                return (failed, AwayItem(
                    id: key, symbol: failed ? "exclamationmark" : "checkmark",
                    title: "\(subject) \(failed ? "gagal" : "selesai")",
                    detail: "\(jobTitle(record.jobID)) · \(runners.first { $0.id == record.jobID }?.job.worker(of: record) ?? record.agent.name)", button: "Lihat",
                    target: record.ticketID.map { .ticket(job: record.jobID, id: $0) } ?? .job(record.jobID)))
            }
        return waiting + results.filter(\.failed).map(\.item) + results.filter { !$0.failed }.map(\.item)
    }
}

extension AwaySummary {
    var sentence: String {
        [(waiting, "menunggu Anda"), (failed, "gagal"), (finished, "selesai")]
            .filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }.joined(separator: ", ")
    }
}

// MARK: - Jadwal

/// Pekerjaan atau ticket yang masuk akal dimulai nanti.
struct Schedulable: Identifiable {
    let id: String
    let jobID: UUID
    let ticketID: String?
    let title: String
    let detail: String
}

extension AppModel {
    /// Pekerjaan yang belum dimulai, dan yang berhenti karena kuota.
    var schedulables: [Schedulable] {
        runners.flatMap { runner -> [Schedulable] in
            let job = runner.job
            func item(_ ticketID: String?, _ title: String, _ detail: String) -> Schedulable {
                Schedulable(id: Self.scheduleKey(job.id, ticketID), jobID: job.id, ticketID: ticketID,
                            title: title, detail: detail)
            }
            guard job.hasStarted else {
                return [item(nil, job.title, "\(job.project), belum dimulai")]
            }
            var items: [Schedulable] = []
            if let stage = job.activeStage, job.stageStatus[stage.id] == .waitingQuota {
                items.append(item(nil, job.title, "\(stage.name) menunggu kuota"))
            }
            if job.quotaTickets > 1 { items.append(item(nil, job.title, "\(job.quotaTickets) ticket menunggu kuota")) }
            for ticket in job.tickets {
                if case .waitingQuota = ticket.status {
                    items.append(item(ticket.id, "\(ticket.id) \(ticket.title)", "\(job.title), menunggu kuota"))
                }
            }
            return items
        }
    }

    nonisolated static func scheduleKey(_ jobID: UUID, _ ticketID: String?) -> String { "\(jobID)-\(ticketID ?? "")" }

    func scheduledTime(jobID: UUID, ticketID: String? = nil) -> Date? {
        scheduled.first { $0.jobID == jobID && $0.ticketID == ticketID }?.at
    }

    /// Menjadwalkan ulang yang sudah punya jadwal mengganti jamnya.
    func schedule(_ items: [Schedulable], at date: Date) {
        guard !items.isEmpty else { return }
        for item in items {
            scheduled.removeAll { $0.jobID == item.jobID && $0.ticketID == item.ticketID }
            scheduled.append(ScheduledStart(jobID: item.jobID, ticketID: item.ticketID, at: date))
        }
        scheduled.sort { $0.at < $1.at }
        schedulePicks = []
        updateSleep()
        toast("\(items.count == 1 ? items[0].title : "\(items.count) pekerjaan") dijadwalkan \(Clock.dayAndTime(date))",
              symbol: "calendar")
    }

    func cancelSchedule(_ start: ScheduledStart) {
        scheduled.removeAll { $0.id == start.id }
        updateSleep()
        toast("Jadwal dibatalkan", symbol: "xmark", actionTitle: "Urungkan") {
            self.scheduled.append(start)
            self.scheduled.sort { $0.at < $1.at }
            self.updateSleep()
        }
    }

    /// Memulai jadwal yang sudah waktunya. Jadwal hidup selama app terbuka, jadi tidak ada
    /// yang terlewat sebelum app dibuka; Mac yang baru bangun memulainya saat itu juga.
    func runDueSchedules(now: Date = Date()) {
        guard !scheduled.isEmpty else { return updateSleep() }
        let eligible = Set(schedulables.map(\.id))
        // Yang sudah dimulai sendiri oleh pemilik tidak perlu dijadwalkan lagi.
        scheduled.removeAll { !eligible.contains(Self.scheduleKey($0.jobID, $0.ticketID)) }
        for start in dueStarts(scheduled, now: now, appOpenedAt: .distantPast).start {
            scheduled.removeAll { $0.id == start.id }
            guard let runner = runners.first(where: { $0.id == start.jobID }) else { continue }
            if let ticketID = start.ticketID {
                resume(ticketID, on: runner)
            } else if !runner.job.hasStarted {
                if runner.job.startsWithTickets {
                    beginScheduled(runner)
                    continue
                }
                runner.send(.start)
            } else if runner.job.quotaTickets > 0 {
                resumeQuota(on: runner)
            } else if let stage = runner.job.activeStage {
                rerun(stage.id, on: runner)
            }
            toast("\(runner.job.title) dimulai sesuai jadwal", symbol: "play.fill", actionTitle: "Buka") {
                self.select(.job(start.jobID))
            }
        }
        updateSleep()
    }

    /// Menahan Mac tetap bangun hanya selama ada jadwal, atau agent yang masih bekerja.
    func updateSleep() {
        let needed = settings.keepsAwake && (!scheduled.isEmpty || !liveRuns.isEmpty)
        if needed, sleepBlocker == nil {
            sleepBlocker = ProcessInfo.processInfo.beginActivity(
                options: .idleSystemSleepDisabled, reason: "Agent Nail bekerja atau terjadwal")
        } else if !needed, let blocker = sleepBlocker {
            ProcessInfo.processInfo.endActivity(blocker)
            sleepBlocker = nil
        }
    }
}

// MARK: - Selama app terbuka

extension AppModel {
    /// Jadwal dan ringkasan kembali milik app, bukan jendela: menu bar tetap hidup
    /// walaupun jendela utama ditutup.
    func startAppDuties() {
        applyAppearance()
        Task {
            while !Task.isCancelled {
                runDueSchedules()
                try? await Task.sleep(for: .seconds(5))
            }
        }
        let center = NotificationCenter.default
        center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { self.leave() }
        }
        center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                self.comeBack()
                // Pemilik mungkin baru saja mengubah dokumen di editornya.
                self.syncFiles()
            }
        }
        center.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { self.quit() }
        }
    }

    /// Berlaku untuk semua jendela Nail; `nil` kembali mengikuti macOS.
    func applyAppearance() {
        NSApplication.shared.appearance = switch settings.appearance {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

// MARK: - Sedang berjalan

/// Satu jalan agent yang belum selesai, untuk menu bar.
struct LiveRun: Identifiable {
    let id: UUID
    let title: String
    let detail: String
    let worker: String
    let symbol: String
    let since: Date
    let target: AppModel.Selection
}

extension AppModel {
    /// Yang sedang menunggu pemilik tidak termasuk; itu sudah ada di "Butuh Anda".
    var liveRuns: [LiveRun] {
        runners.flatMap { runner in
            runner.records.filter { $0.end == nil && runner.openWaits[$0.id] == nil }.map { record in
                let ticket = record.ticketID.flatMap(runner.liveTicket)
                return LiveRun(
                    id: record.id, title: ticket.map { "\($0.id) \($0.title)" } ?? runner.job.title,
                    detail: runner.log[record.ticketID ?? record.stageID]?.last { $0.runID == record.id }?.text
                        ?? record.stageName,
                    worker: runner.job.worker(of: record), symbol: runner.job.stage(record.stageID)?.workerSymbol ?? record.agent.symbol,
                    since: record.start,
                    target: record.ticketID.map { .ticket(job: runner.id, id: $0) } ?? .job(runner.id))
            }
        }
    }
}
