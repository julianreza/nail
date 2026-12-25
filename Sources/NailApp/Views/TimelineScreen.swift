import NailCore
import SwiftUI

/// Linimasa: kapan setiap agent bekerja, dan kapan ia berhenti menunggu pemilik.
struct TimelineScreen: View {
    let model: AppModel

    enum Span: String { case today = "hari", week = "minggu" }
    @State private var span: Span

    init(model: AppModel, span: Span = .today) {
        self.model = model
        _span = State(initialValue: span)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                if model.away != nil { AwayCard(model: model) }
                // Jalan yang masih berlangsung memanjang seiring waktu.
                TimelineView(.periodic(from: .now, by: 10)) { context in
                    TimelineChart(model: model, span: span, now: context.date)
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
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(span == .today ? "Linimasa hari ini" : "Linimasa minggu ini")
                    .font(.system(size: 28, weight: .bold))
                    .tracking(-0.03)
                Text("Kapan setiap agent bekerja, dan kapan menunggu Anda")
                    .font(.nail(14))
                    .foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 16)
            KitSegmented(selection: $span, options: [KitOption("hari", "Hari ini"), KitOption("minggu", "Minggu ini")],
                         label: "Rentang")
                .fixedSize()
        }
    }
}

/// Ringkasan yang terjadi selama pemilik tidak melihat app; "Mengerti" menutupnya.
struct AwayCard: View {
    let model: AppModel
    private static let limit = 6

    var body: some View {
        let items = model.awayItems
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Selama Anda pergi").font(.nail(16, .bold))
                    if let away = model.away {
                        Text("\(Clock.duration(away.duration)), sampai \(Clock.time(away.end))")
                            .font(.nail(13))
                            .foregroundStyle(Theme.secondary)
                    }
                }
                Spacer(minLength: 12)
                KitButton("Mengerti", role: .ghost, compact: true) { model.away = nil }
            }
            if items.isEmpty {
                Text("Semuanya sudah Anda tangani.").font(.nail(13)).foregroundStyle(Theme.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 420), spacing: 36)], alignment: .leading, spacing: 20) {
                ForEach(items.prefix(Self.limit)) { row($0) }
            }
            if items.count > Self.limit {
                Text("dan \(items.count - Self.limit) lainnya").font(.nail(13)).foregroundStyle(Theme.secondary)
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Selama Anda pergi")
    }

    private func row(_ item: AwayItem) -> some View {
        HStack(spacing: 14) {
            KitAvatar(initials: "", symbol: item.symbol).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.nail(14, .bold)).lineLimit(1)
                Text(item.detail).font(.nail(13)).foregroundStyle(Theme.secondary).lineLimit(1)
            }
            .help(item.detail)
            Spacer(minLength: 8)
            KitButton(item.button, compact: true) { model.select(item.target) }
        }
    }
}

/// Satu lajur per agent dengan jam di atasnya.
private struct TimelineChart: View {
    let model: AppModel
    let span: TimelineScreen.Span
    let now: Date

    private static let labelWidth: CGFloat = 150
    private static let rowHeight: CGFloat = 52
    /// Balok terpendek, supaya id ticketnya tetap terbaca dan bisa ditekan.
    private static let shortest: CGFloat = 52
    /// Di tampilan minggu satu balok adalah satu pekerjaan, jadi namanya harus muat.
    private static let shortestJob: CGFloat = 132

    @State private var width: CGFloat = 900

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        return calendar
    }

    private var range: DateInterval {
        let today = calendar.startOfDay(for: now)
        if span == .week {
            let monday = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? today
            return DateInterval(start: monday, end: calendar.date(byAdding: .day, value: 7, to: monday) ?? now)
        }
        // Mulai dari jam pertama yang berisi, supaya pagi yang kosong tidak memakan tempat.
        var first = now.addingTimeInterval(-3600)
        for record in model.records {
            if (record.end ?? now) > today, record.start < first { first = record.start }
        }
        if first < today { first = today }
        let start = calendar.dateInterval(of: .hour, for: first)?.start ?? first
        let end = calendar.dateInterval(of: .hour, for: now)?.end ?? now
        return DateInterval(start: start, end: end)
    }

    /// Paling banyak delapan label.
    private func ticks(_ range: DateInterval) -> [Date] {
        let unit: Calendar.Component = span == .week ? .day : .hour
        let count = span == .week ? 7 : Int((range.duration / 3600).rounded())
        let step = max(1, Int((Double(count) / 8).rounded(.up)))
        return stride(from: 0, to: count, by: step).compactMap {
            calendar.date(byAdding: unit, value: $0, to: range.start)
        }
    }

    var body: some View {
        let range = range
        let perPoint = range.duration / max(width, 1)
        let lanes = timelineLanes(model.records, openWaits: model.openWaits, in: range, now: now,
                                  byJob: span == .week, mergeGap: span == .week ? 6 * 3600 : 5 * 60,
                                  minimumLength: (span == .week ? Self.shortestJob : Self.shortest) * perPoint)
        VStack(alignment: .leading, spacing: 22) {
            if lanes.isEmpty {
                EmptyState(title: "Belum ada yang berjalan",
                           detail: "Setiap kali agent bekerja, waktunya muncul di sini.", mascot: Tetes(.idle, size: 112))
            } else {
                axis(range)
                ForEach(lanes) { lane($0, range: range) }
                legend(lanes)
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
    }

    private func x(_ date: Date, _ range: DateInterval) -> CGFloat {
        CGFloat(date.timeIntervalSince(range.start) / range.duration) * width
    }

    private func axis(_ range: DateInterval) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear.frame(height: 18)
            ForEach(ticks(range), id: \.self) { tick in
                Text(span == .week ? Clock.day(tick) : Clock.time(tick))
                    .font(.nail(13).monospacedDigit())
                    .foregroundStyle(Theme.secondary)
                    .fixedSize()
                    .offset(x: x(tick, range))
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .padding(.leading, Self.labelWidth + 20)
        .accessibilityHidden(true)
    }

    private func lane(_ lane: TimelineLane, range: DateInterval) -> some View {
        HStack(alignment: .center, spacing: 20) {
            HStack(spacing: 12) {
                KitAvatar(initials: "", symbol: lane.agent.symbol).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(lane.agent.name).font(.nail(14, .bold))
                    Text(laneDetail(lane)).font(.nail(12)).foregroundStyle(Theme.secondary)
                }
            }
            .frame(width: Self.labelWidth, alignment: .leading)

            ZStack(alignment: .topLeading) {
                ForEach(lane.blocks) { block in
                    blockView(block, range: range)
                        .offset(x: x(block.drawn.start, range), y: 8 + CGFloat(block.row) * Self.rowHeight)
                }
                if range.contains(now) {
                    Capsule()
                        .fill(Theme.secondary)
                        .frame(width: 2)
                        .padding(.vertical, 6)
                        .offset(x: x(now, range))
                        .help("Sekarang, \(Clock.time(now))")
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(height: CGFloat(lane.rows) * Self.rowHeight + 8, alignment: .topLeading)
            .surface(RoundedRectangle(cornerRadius: 30, style: .continuous), .sunken, amount: 1.2)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(lane.agent.name)
    }

    private func laneDetail(_ lane: TimelineLane) -> String {
        let waiting = lane.blocks.count { $0.isWaiting }
        if waiting > 0 { return "\(waiting) menunggu" }
        let running = lane.blocks.count { $0.isRunning }
        return running > 0 ? "\(running) sedang jalan" : "\(lane.blocks.count) pekerjaan"
    }

    private func blockView(_ block: TimelineBlock, range: DateInterval) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        let blockWidth = max(CGFloat(block.drawn.duration / range.duration) * width - 4, 8)
        return Button {
            model.select(block.ticketID.map { .ticket(job: block.jobID, id: $0) } ?? .job(block.jobID))
        } label: {
            ZStack(alignment: .leading) {
                // Garis di dasar balok, supaya tulisannya tetap di atas warna yang sama.
                if !block.isWaiting {
                    ForEach(Array(block.waits.enumerated()), id: \.offset) { _, wait in
                        Theme.coral
                            .frame(width: max(CGFloat(wait.duration / range.duration) * width, 3), height: 6)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                            .offset(x: x(wait.start, range) - x(block.drawn.start, range))
                    }
                }
                label(block, short: blockWidth < 90)
                    .font(.nail(13, .semibold))
                    .foregroundStyle(block.isWaiting ? Theme.onCoral : Theme.text)
                    .lineLimit(1)
                    .padding(.horizontal, blockWidth < 90 ? 8 : 14)
                    .frame(width: blockWidth, alignment: blockWidth < 90 ? .center : .leading)
            }
            .frame(width: blockWidth, height: 40, alignment: .leading)
            .clipShape(shape)
            .surface(shape, .small(1.2), fill: block.isWaiting ? Theme.coral : Theme.knob)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .help(help(block))
        .accessibilityLabel(help(block))
    }

    private func job(_ block: TimelineBlock) -> Job? { model.runners.first { $0.id == block.jobID }?.job }

    private func title(_ block: TimelineBlock) -> String {
        if span == .week { return job(block)?.title ?? "" }
        guard let id = block.ticketID else { return "\(block.stageNames[0]) · \(job(block)?.title ?? "")" }
        if block.isWaiting { return "\(id) menunggu Anda" }
        return "\(id) \(job(block)?.tickets.first { $0.id == id }?.title ?? "")"
    }

    /// Balok sempit memakai id ticket atau simbol tahapnya; nama yang terpotong tidak terbaca.
    @ViewBuilder
    private func label(_ block: TimelineBlock, short: Bool) -> some View {
        if short, block.ticketID == nil, let stage = job(block)?.stage(block.stageID) {
            Image(systemName: stage.symbol)
        } else {
            Text(short ? block.ticketID ?? block.stageNames[0] : title(block))
        }
    }

    private func help(_ block: TimelineBlock) -> String {
        var parts = [title(block), span == .week ? "" : job(block)?.title ?? "", block.stageNames.joined(separator: " → "),
                     "\(Clock.time(block.start)) sampai \(block.isRunning ? "sekarang" : Clock.time(block.end))"]
        let waited = block.waits.reduce(0) { $0 + $1.duration }
        if waited > 0 { parts.append("menunggu Anda \(Clock.duration(waited))") }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private func legend(_ lanes: [TimelineLane]) -> some View {
        let waited = lanes.flatMap(\.blocks).flatMap(\.waits).reduce(0) { $0 + $1.duration }
        return HStack(spacing: 24) {
            legendItem("Bekerja") { Well(shape: Capsule(), width: 28, height: 16, depth: .small(0.8), fill: Theme.knob) }
            legendItem("Menunggu Anda") { Well(shape: Capsule(), width: 28, height: 16, depth: .flat, fill: Theme.coral) }
            Spacer(minLength: 12)
            if waited > 0 {
                Text("Agent menunggu izin Anda selama \(Clock.duration(waited))")
            }
        }
        .font(.nail(13))
        .foregroundStyle(Theme.secondary)
    }

    private func legendItem(_ text: String, @ViewBuilder mark: () -> some View) -> some View {
        HStack(spacing: 10) {
            mark()
            Text(text)
        }
    }
}
