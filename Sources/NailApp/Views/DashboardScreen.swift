import NailCore
import SwiftUI

/// Dashboard: berapa lama agent bekerja, untuk apa, hasilnya, dan apa yang menunggu pemilik.
struct DashboardScreen: View {
    let model: AppModel
    let windowWidth: CGFloat

    enum Span: String { case today = "hari", week = "minggu" }
    @State private var span: Span

    init(model: AppModel, windowWidth: CGFloat, span: Span = .today) {
        self.model = model
        self.windowWidth = windowWidth
        _span = State(initialValue: span)
    }

    var body: some View {
        ScrollView {
            // Jalan yang masih berlangsung bertambah seiring waktu.
            TimelineView(.periodic(from: .now, by: 10)) { context in
                content(now: context.date)
            }
            .padding(.top, 24)
            .padding(.leading, 20)
            .padding(.trailing, 32)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func content(now: Date) -> some View {
        let range = recentDays(span == .today ? 1 : 7, now: now)
        let summary = workSummary(model.records, openWaits: model.openWaits, in: range, now: now)
        let wide = windowWidth > 1240
        VStack(alignment: .leading, spacing: 28) {
            header(summary, now: now)
            if let problem = model.storeProblem {
                KitNotificationStack(notices: [KitNotice(id: "penyimpanan", title: "Penyimpanan bermasalah", detail: problem)],
                                     onDismiss: nil)
                    .meltCard(Theme.cardRadius)
            }
            pair(wide) {
                WorkDropsCard(model: model, span: span, jobs: summary.jobs)
                ResultsCard(summary: summary, merged: model.mergedTickets(in: range), wide: wide)
                    .frame(width: wide ? 300 : nil)
            }
            pair(wide) {
                WeekCard(days: workDays(model.records, openWaits: model.openWaits, days: 7, now: now))
                WaitingCard(model: model, hasMascot: !summary.jobs.isEmpty)
            }
        }
    }

    /// Dua kartu sama tinggi, atau bertumpuk di jendela sempit.
    @ViewBuilder
    private func pair(_ wide: Bool, @ViewBuilder cards: () -> some View) -> some View {
        if wide {
            HStack(alignment: .top, spacing: 28) { cards() }.fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: 28) { cards() }
        }
    }

    private func header(_ summary: WorkSummary, now: Date) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(span == .today ? "Hari ini" : "7 hari terakhir")
                    .font(.system(size: 28, weight: .bold))
                    .tracking(-0.03)
                Text(sentence(summary, now: now))
                    .font(.nail(14))
                    .foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 16)
            KitSegmented(selection: $span, options: [KitOption("hari", "Hari ini"), KitOption("minggu", "7 hari")],
                         label: "Rentang")
                .fixedSize()
        }
    }

    private func sentence(_ summary: WorkSummary, now: Date) -> String {
        let work = summary.worked > 0 ? "Agent bekerja \(Clock.duration(summary.worked)) untuk Anda" : "Belum ada agent yang bekerja"
        return span == .today ? "\(Clock.date(now)). \(work)" : work
    }
}

private extension View {
    /// Kartu setinggi pasangannya.
    func dashboardCard(_ label: String) -> some View {
        padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .surface(RoundedRectangle(cornerRadius: Theme.sectionRadius, style: .continuous))
            .meltCard(Theme.sectionRadius)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(label)
    }
}

// MARK: - Ke mana waktunya

/// Satu tetes per pekerjaan; luasnya sebanding dengan waktu kerja agent.
private struct WorkDropsCard: View {
    let model: AppModel
    let span: DashboardScreen.Span
    let jobs: [JobTime]

    /// Lebih dari ini tetesnya terlalu kecil untuk dibaca.
    private static let limit = 5

    var body: some View {
        let shown = jobs.prefix(Self.limit).map { WorkDrop(id: $0.jobID, title: model.jobTitle($0.jobID), worked: $0.worked) }
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Text("Ke mana waktunya").font(.nail(16, .bold))
                Spacer(minLength: 12)
                if !shown.isEmpty {
                    Text(jobs.count > Self.limit ? "\(Self.limit) terlama dari \(jobs.count) pekerjaan"
                         : "Makin besar tetesnya, makin lama dikerjakan")
                        .font(.nail(13))
                        .foregroundStyle(Theme.secondary)
                }
            }
            if shown.isEmpty {
                EmptyState(title: "Belum ada yang dikerjakan",
                           detail: "Setiap pekerjaan muncul di sini sebagai tetes saat agent mulai bekerja.", mascot: Tetes(.idle, size: 112))
                    .frame(maxHeight: .infinity)
            } else {
                WorkDrops(span: span, drops: shown) { model.select(.job($0)) }
                    .frame(minHeight: 340, maxHeight: .infinity)
                    .surface(RoundedRectangle(cornerRadius: 24, style: .continuous), .sunken, amount: 1.2)
            }
        }
        .dashboardCard("Ke mana waktunya")
    }
}

private struct WorkDrop: Identifiable {
    let id: UUID
    let title: String
    let worked: TimeInterval
}

/// Cairannya. Kelas biasa, supaya tiap langkahnya tidak menggambar ulang layar.
private final class DropBox {
    var pool = DropPool()
    var pointer: Drop?
    /// Cairan baru keluar setelah layarnya terlihat.
    var isOpen = false
    /// Jam cairan sendiri: berhenti selama dijeda, supaya riaknya tidak melompat saat lanjut.
    private(set) var time = 0.0
    private var last: Date?

    func step(to now: Date, toward targets: [UUID: Drop]) {
        defer { last = now }
        guard isOpen, let last else { return }
        let passed = min(max(now.timeIntervalSince(last), 0), 0.1)
        time += passed
        pool.step(passed, toward: targets, pointer: pointer)
    }
}

private struct WorkDrops: View {
    let span: DashboardScreen.Span
    let drops: [WorkDrop]
    let open: (UUID) -> Void

    /// Tetes yang lebih kecil dari ini ditulisi di luarnya.
    private static let roomy = 58.0
    /// Lama satu putaran butiran, dan bagiannya saat butirannya di luar tetes (detik).
    private static let beadCycle = 6.0
    private static let beadFlight = 2.8

    @State private var size = CGSize.zero
    @State private var box = DropBox()
    @State private var written = 0.0
    /// Sedang mengalir atau disentuh kursor; selebihnya cukup 30 gambar per detik.
    @State private var isLively = true
    @State private var isHovered = false
    @State private var run = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Environment(\.appearsActive) private var appearsActive

    private var isStill: Bool { reduceMotion || Capture.isOffscreen }
    /// Riak saat diam hanya berjalan selama Nail dipakai, supaya tidak memakan baterai di belakang.
    private var isPaused: Bool { isStill || !(appearsActive || isLively) }

    var body: some View {
        let spots = place(drops)
        let targets = Dictionary(uniqueKeysWithValues: zip(drops.map(\.id), spots))
        let angles = beadAngles(spots, width: size.width, height: size.height, roomy: Self.roomy)
        ZStack(alignment: .topLeading) {
            TimelineView(.animation(minimumInterval: isLively || isHovered ? nil : 1.0 / 30, paused: isPaused)) { context in
                let shapes = isStill ? spots : liquid(at: context.date, targets, angles)
                Canvas { context, _ in
                    Drops.draw(shapes.map(circle), goo: 12, lift: 0.5, fill: Theme.coral, domed: true, in: context)
                }
            }
            .accessibilityHidden(true)
            ForEach(Array(zip(drops, spots).enumerated()), id: \.element.0.id) { index, item in
                label(item.0, item.1, DropLabel(item.1, index: index, roomy: Self.roomy))
            }
            .opacity(isStill ? 1 : written)
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .onContinuousHover { phase in
            if case .active(let at) = phase { box.pointer = Drop(x: at.x, y: at.y, radius: 0) } else { box.pointer = nil }
            if isHovered != (box.pointer != nil) { isHovered.toggle() }
        }
        .task {
            // Layarnya sendiri baru terlihat setelah lelehan atau splash selesai.
            try? await Task.sleep(for: .seconds(0.42))
            while Date() < Splash.reveal, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(30)) }
            box.isOpen = true
            flow()
        }
        .onChange(of: span) { flow() }
    }

    /// Tulisannya menunggu sampai cairannya sampai di tempat baru.
    private func flow() {
        run += 1
        let mine = run
        isLively = true
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) { written = 0 }
        Task { @MainActor in
            withAnimation(.easeOut(duration: 0.35).delay(0.35)) { written = 1 }
            try? await Task.sleep(for: .seconds(2.5))
            if mine == run { isLively = false }
        }
    }

    /// Menyisakan tempat di atas dan bawah untuk tulisan tetes kecil.
    private func place(_ drops: [WorkDrop]) -> [Drop] {
        let above = DropLabel.height + DropLabel.gap
        return labeledDrops(drops.map(\.worked), width: size.width - 72, height: size.height - above * 2,
                            largest: 118, roomy: Self.roomy)
            .map { Drop(x: $0.x + 36, y: $0.y + above, radius: max(6, $0.radius)) }
    }

    private func liquid(at now: Date, _ targets: [UUID: Drop], _ angles: [Double?]) -> [Drop] {
        box.step(to: now, toward: targets)
        let time = box.time
        var shapes = box.pool.blobs.keys.flatMap { box.pool.parts(of: $0, at: time) }
        for (index, (drop, angle)) in zip(drops, angles).enumerated() {
            guard let angle, let blob = box.pool.blobs[drop.id], blob.radius > 12 else { continue }
            let phase = (time + Double(index) * 1.9).truncatingRemainder(dividingBy: Self.beadCycle) / Self.beadFlight
            if phase < 1 { shapes.append(Bead.at(phase, of: Drop(x: blob.x, y: blob.y, radius: blob.radius), angle: angle)) }
        }
        return shapes
    }

    private func circle(_ drop: Drop) -> MeltCard {
        MeltCard(rect: CGRect(x: drop.x - drop.radius, y: drop.y - drop.radius, width: drop.radius * 2, height: drop.radius * 2),
                 radius: drop.radius)
    }

    private func label(_ drop: WorkDrop, _ spot: Drop, _ text: DropLabel) -> some View {
        let inside = text.isInside
        let side = max(44, spot.radius * 2)
        return Button { open(drop.id) } label: {
            Color.clear
                .frame(width: side, height: side)
                .contentShape(Circle())
                .overlay {
                    VStack(spacing: 2) {
                        Text(Clock.duration(drop.worked))
                            .font(.system(size: inside ? min(26, spot.radius * 0.28) : 14, weight: .bold))
                        Text(drop.title).font(.nail(13)).foregroundStyle(inside ? Theme.onCoral : Theme.secondary)
                    }
                    .foregroundStyle(inside ? Theme.onCoral : Theme.text)
                    .lineLimit(1)
                    .frame(width: inside ? spot.radius * 1.7 : DropLabel.width)
                    .offset(y: text.y - spot.y)
                }
        }
        .buttonStyle(.plain)
        .position(x: spot.x, y: spot.y)
        .help("Buka \(drop.title), dikerjakan \(Clock.duration(drop.worked))")
        .accessibilityLabel("\(drop.title), dikerjakan \(Clock.duration(drop.worked))")
    }
}

// MARK: - Hasilnya

private struct ResultsCard: View {
    let summary: WorkSummary
    let merged: Int
    let wide: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("Hasilnya").font(.nail(16, .bold))
            if wide {
                numbers
                Spacer(minLength: 0)
                waited
            } else {
                HStack(alignment: .center, spacing: 28) {
                    numbers
                    Spacer(minLength: 0)
                    waited.frame(width: 230)
                }
            }
        }
        .dashboardCard("Hasilnya")
    }

    @ViewBuilder
    private var numbers: some View {
        number(summary.finished, "tahap selesai")
        number(merged, "ticket digabung")
        number(summary.failed, "tes atau review gagal")
    }

    private func number(_ value: Int, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(value)").font(.system(size: 34, weight: .bold)).tracking(-0.6)
            Text(text).font(.nail(13)).foregroundStyle(Theme.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var waited: some View {
        let waiting = summary.waited > 0
        return VStack(alignment: .leading, spacing: 2) {
            Text(waiting ? Clock.duration(summary.waited) : "0 mnt")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(waiting ? Theme.coralText : Theme.text)
            Text("agent berhenti menunggu Anda")
                .font(.nail(13))
                .foregroundStyle(Theme.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(RoundedRectangle(cornerRadius: 22, style: .continuous), .sunken, amount: 1.1)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Per hari

private struct WeekCard: View {
    let days: [WorkDay]

    private static let height: CGFloat = 156
    private static let width: CGFloat = 34

    var body: some View {
        let longest = days.map { $0.worked + $0.waited }.max() ?? 0
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 18) {
                Text("Per hari").font(.nail(16, .bold))
                Spacer(minLength: 12)
                legend("Bekerja", Theme.knob, .small(0.6))
                legend("Menunggu Anda", Theme.coral, .flat)
            }
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                    column(day, longest: longest, isToday: index == days.count - 1).frame(maxWidth: .infinity)
                }
            }
        }
        .dashboardCard("Waktu kerja per hari")
    }

    private func legend(_ text: String, _ color: Color, _ depth: Depth) -> some View {
        HStack(spacing: 8) {
            Well(shape: Capsule(), width: 20, height: 12, depth: depth, fill: color)
            Text(text).font(.nail(13)).foregroundStyle(Theme.secondary)
        }
    }

    private func column(_ day: WorkDay, longest: TimeInterval, isToday: Bool) -> some View {
        let total = day.worked + day.waited
        let room = Self.height - 10
        // Hari yang berisi selalu terlihat, sependek apa pun.
        let filled = total > 0 ? max(Self.width - 10, room * total / max(longest, 1)) : 0
        let waited = day.waited > 0 ? max(4, filled * day.waited / total) : 0
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return VStack(spacing: 8) {
            ZStack(alignment: .bottom) {
                Well(shape: Capsule(), width: Self.width, height: Self.height)
                if total > 0 {
                    ZStack(alignment: .bottom) {
                        Theme.knob
                        Theme.coral.frame(height: waited)
                    }
                    .frame(width: Self.width - 10, height: filled)
                    .clipShape(shape)
                    .surface(shape, .small(0.8), fill: Theme.knob)
                    .padding(.bottom, 5)
                }
            }
            VStack(spacing: 1) {
                Text(isToday ? "Hari ini" : Clock.day(day.day)).font(.nail(13, isToday ? .bold : .medium))
                Text(day.worked > 0 ? Clock.duration(day.worked) : "–")
                    .font(.nail(12).monospacedDigit())
                    .foregroundStyle(Theme.secondary)
            }
            .lineLimit(1)
            .fixedSize()
        }
        .help(help(day))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(help(day))
    }

    private func help(_ day: WorkDay) -> String {
        guard day.worked + day.waited > 0 else { return "\(Clock.date(day.day)), tidak ada yang berjalan" }
        let waited = day.waited > 0 ? ", menunggu Anda \(Clock.duration(day.waited))" : ""
        return "\(Clock.date(day.day)), bekerja \(Clock.duration(day.worked))\(waited)"
    }
}

// MARK: - Butuh Anda

private struct WaitingCard: View {
    let model: AppModel
    /// Satu layar satu Tetes: kalau kartu waktunya juga kosong, Tetes ada di sana.
    let hasMascot: Bool
    private static let limit = 3

    var body: some View {
        let items = model.attention
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Text("Butuh Anda sekarang").font(.nail(16, .bold))
                Spacer(minLength: 12)
                if items.count > Self.limit {
                    KitButton("Lihat semua \(items.count)", role: .ghost, compact: true) { model.showAttention() }
                }
            }
            if items.isEmpty {
                EmptyState(title: "Tidak ada yang menunggu", detail: "Keputusan baru dari agent muncul di sini.", symbol: "checkmark",
                           mascot: hasMascot ? Tetes(.done, size: 112) : nil)
                    .frame(maxHeight: .infinity)
            }
            ForEach(items.prefix(Self.limit)) { row($0) }
        }
        .dashboardCard("Butuh Anda sekarang")
    }

    private func row(_ item: Attention) -> some View {
        HStack(spacing: 14) {
            KitAvatar(initials: "", symbol: "bell").accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.nail(14, .bold)).lineLimit(1)
                Text("\(model.jobTitle(item.jobID)) · \(item.detail)")
                    .font(.nail(13))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
            }
            .help(item.detail)
            Spacer(minLength: 8)
            KitButton("Jawab", compact: true) { model.open(item) }
                .accessibilityLabel("Jawab \(item.title)")
        }
    }
}
