import NailCore
import SwiftUI

/// Layar pekerjaan: judul, rel alur, keputusan yang menunggu, kartu izin, daftar ticket,
/// dan panel Dokumen.
///
/// Semua yang tampil dibaca dari `JobRunner` dan `Job`; tombol mengirim event lewat
/// `AppModel`, jadi tidak ada status mesin yang disalin menjadi teks di sini.
struct JobView: View {
    let model: AppModel
    let runner: JobRunner
    /// Lebar jendela, untuk menentukan panel Dokumen menjadi inspector atau tidak.
    let windowWidth: CGFloat

    /// Di bawah lebar ini panel Dokumen bisa dibuka dan ditutup.
    private static let inspectorWidth: CGFloat = 1200

    @State private var openDocuments: Bool?

    private var job: Job { runner.job }
    private var documentsOpen: Bool { openDocuments ?? (windowWidth >= Self.inspectorWidth) }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            header
            PipelineView(items: pipeline(for: job), stages: job.workflow.stages)
            decisionBar
            // Badan layar digulir seperti halaman desain, supaya alur 12 tahap dengan
            // 20 ticket tidak terpotong diam-diam di jendela pendek.
            ScrollView {
                HStack(alignment: .top, spacing: 28) {
                    VStack(alignment: .leading, spacing: 26) {
                        ForEach(runner.permissions) { permission in
                            PermissionCard(job: job, permission: permission) { decision in
                                model.answer(permission, on: runner, decision)
                            }
                        }
                        ticketList
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    if documentsOpen {
                        DocumentPanel(job: job)
                    }
                }
                .padding(.bottom, 2)
            }
            .frame(maxHeight: .infinity)
        }
        .padding(.top, 24)
        .padding(.leading, 20)
        .padding(.trailing, 32)
        .padding(.bottom, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Judul

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(job.title)
                    .font(.system(size: 28, weight: .bold))
                    .tracking(-0.03)
                    .lineLimit(2)
                Text(subtitle).font(.nail(14)).foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 16)
            HStack(spacing: 14) {
                // Penyusun alur baru ada di Task 10.
                KitButton("Ubah alur", symbol: "arrow.triangle.branch") {}
                    .disabled(true)
                    .help("Segera")
                IconButton(systemImage: "slider.horizontal.3",
                           help: documentsOpen ? "Tutup panel Dokumen" : "Buka panel Dokumen") {
                    openDocuments = !documentsOpen
                }
            }
        }
    }

    private var subtitle: String {
        let running = job.tickets.filter { if case .running = $0.status { true } else { false } }.count
        let waiting = job.tickets.filter { if case .needsOwner = $0.status { true } else { false } }.count
        var parts = ["Alur \(job.workflow.name)"]
        if running > 0 { parts.append("\(running) ticket berjalan") }
        if waiting > 0 { parts.append("\(waiting) menunggu Anda") }
        return parts.joined(separator: ", ")
    }

    // MARK: - Keputusan

    /// Tombol keputusan selalu di satu tempat: kanan bawah rel.
    @ViewBuilder
    private var decisionBar: some View {
        if let decision = job.ownerDecision {
            HStack(spacing: 16) {
                Text(decision.caption(in: job))
                    .font(.nail(14))
                    .foregroundStyle(Theme.secondary)
                Spacer(minLength: 16)
                KitButton(decision.button, role: .primary) { model.decide(decision, on: runner) }
            }
            .accessibilityElement(children: .contain)
        }
    }

    // MARK: - Ticket

    private var ticketList: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Text("Ticket").font(.nail(16, .bold))
                Spacer(minLength: 0)
                Text("\(job.tickets.count) ticket")
                    .font(.nail(13))
                    .foregroundStyle(Theme.secondary)
            }
            .frame(minHeight: 28)
            if job.tickets.isEmpty {
                Text("Ticket muncul setelah tahap Ticket disetujui.")
                    .font(.nail(13))
                    .foregroundStyle(Theme.secondary)
                    .padding(.vertical, 8)
            }
            ForEach(job.tickets) { ticket in
                TicketRow(job: job, ticket: ticket, activity: runner.activity[ticket.id]?.last) {
                    model.retry(ticket.id, on: runner)
                }
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
    }
}

/// Kartu izin: perintahnya ditulis utuh, dan pemilik memilih sekali, untuk project ini,
/// atau tolak. Tombolnya mengirim keputusan lewat `JobRunner`.
private struct PermissionCard: View {
    let job: Job
    let permission: PendingPermission
    let decide: (PermissionDecision) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 14) {
                KitDial(progress: 0.30, size: 64) {
                    Image(systemName: "shield").font(.system(size: 17, weight: .semibold))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Permintaan izin")
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(permission.ticketID) butuh izin Anda").font(.nail(16, .bold))
                    Text("\(agentName) ingin menjalankan perintah ini.")
                        .font(.nail(14))
                        .foregroundStyle(Theme.secondary)
                }
                Spacer(minLength: 0)
            }
            Text(permission.command)
                .font(.nailMono(13))
                .textSelection(.enabled)
                .padding(.horizontal, 18)
                .padding(.vertical, 13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .surface(RoundedRectangle(cornerRadius: 18, style: .continuous), .sunken, amount: 1)
            KitFlow(spacing: 14, rowSpacing: 14) {
                KitButton("Izinkan sekali", role: .primary) { decide(.once) }
                KitButton("Izinkan untuk project ini") { decide(.always) }
                KitButton("Tolak") { decide(.deny) }
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(permission.ticketID) butuh izin Anda")
    }

    private var agentName: String {
        job.agent(forTicket: permission.ticketID)?.name ?? "Agent"
    }
}
