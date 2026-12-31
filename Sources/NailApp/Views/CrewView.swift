import NailCore
import SwiftUI

/// Kru satu pekerjaan: kartu induk di atas, ticket berdampingan di bawahnya, dan ticket yang
/// menunggu menempel di bawah yang ditunggunya. Saat satu ticket digabung, tetes mengalir di
/// garisnya ke ticket yang baru terbuka.
///
/// Semua kartu satu daftar datar yang ditempatkan `CrewLayout`, jadi kartu tetap kartu yang sama
/// saat jumlah kolomnya berubah.
struct CrewView: View {
    let job: Job
    /// Kegiatan agent per ticket, yang terbaru di akhir.
    let activity: [String: [String]]
    let open: (String) -> Void
    let retry: (String) -> Void

    /// Lama tetes mengalir di garisnya.
    private static let flight = 0.75

    /// Ticket yang tetesnya masih di jalan; kartunya menunggu sampai tetesnya tiba.
    @State private var flying: Set<String> = []
    @State private var landings: [String: Int] = [:]
    @State private var showsFinished: Bool?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let crew = crew(of: job.tickets)
        CrewLayout(chains: crew.chains) {
            lead.crewPlace(CrewPlace.lead)
            ForEach(flat(crew.chains)) { ticket in
                CrewCard(job: job, ticket: ticket, activity: activity[ticket.id]?.last,
                         isHeld: flying.contains(ticket.id), landings: landings[ticket.id] ?? 0,
                         open: { open(ticket.id) }, retry: { retry(ticket.id) })
                    .crewPlace(ticket.id)
                    .transition(.opacity)
            }
            if !crew.finished.isEmpty {
                finished(crew.finished, isOpen: showsFinished ?? crew.chains.isEmpty)
                    .crewPlace(CrewPlace.rest)
                    .transition(.opacity)
            }
        }
        .backgroundPreferenceValue(CrewPlace.self) { places in
            GeometryReader { area in
                ZStack {
                    ForEach(wires(crew.chains, places, area)) { wire in
                        WireShape(points: wire.points)
                            .stroke(Theme.gutter, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    }
                }
                // Garis yang berimpit tidak boleh tampak lebih gelap.
                .compositingGroup()
                .opacity(0.55)
            }
            .accessibilityHidden(true)
        }
        .overlayPreferenceValue(CrewPlace.self) { places in
            GeometryReader { area in
                ForEach(wires(crew.chains, places, area).filter { flying.contains($0.id) }) { wire in
                    FlyingDrop(points: wire.points, duration: Self.flight)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .animation(Theme.ease(reduceMotion), value: job.tickets)
        .animation(Theme.ease(reduceMotion), value: flying)
        .animation(Theme.ease(reduceMotion), value: showsFinished)
        .onChange(of: job.tickets) { old, new in handOff(crewHandoffs(from: old, to: new)) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Kru \(job.title), \(crewSummary(job.tickets))")
    }

    private func handOff(_ ids: [String]) {
        guard !reduceMotion, !Capture.isOffscreen, !ids.isEmpty else { return }
        flying.formUnion(ids)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(Self.flight))
            flying.subtract(ids)
            for id in ids { landings[id, default: 0] += 1 }
        }
    }

    private func flat(_ nodes: [CrewNode]) -> [Ticket] {
        nodes.flatMap { [$0.ticket] + flat($0.children) }
    }

    // MARK: - Kartu induk dan kartu ringkas

    private var lead: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Kru \(job.title)").font(.nail(16, .bold)).lineLimit(1).help(job.title)
                // Angka dan katanya tidak boleh terpisah baris.
                Text(crewSummary(job.tickets).replacing(" ", with: "\u{A0}").replacing(",\u{A0}", with: ", "))
                    .font(.nail(13))
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Text("\(job.tickets.count) ticket").font(.nail(13)).foregroundStyle(Theme.secondary).fixedSize()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .surface(RoundedRectangle(cornerRadius: CrewCard.radius, style: .continuous))
        .meltCard(CrewCard.radius)
        .accessibilityElement(children: .combine)
    }

    private func finished(_ tickets: [Ticket], isOpen: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text(finishedTitle(tickets)).font(.nail(14, .semibold))
                Spacer(minLength: 8)
                KitButton(isOpen ? "Sembunyikan" : "Lihat", compact: true) { showsFinished = !isOpen }
                    .accessibilityLabel(isOpen ? "Sembunyikan ticket yang selesai" : "Lihat ticket yang selesai")
            }
            if isOpen {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 16)], alignment: .leading, spacing: 2) {
                    ForEach(tickets) { ticket in
                        FinishedRow(ticket: ticket, status: ticket.statusLabel(in: job.workflow),
                                    retry: job.canRetry(ticket) ? { retry(ticket.id) } : nil) { open(ticket.id) }
                    }
                }
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .surface(RoundedRectangle(cornerRadius: CrewCard.radius, style: .continuous))
        .meltCard(CrewCard.radius)
    }

    private func finishedTitle(_ tickets: [Ticket]) -> String {
        let merged = tickets.count { $0.status == .merged }, cancelled = tickets.count - merged
        if cancelled == 0 { return "\(merged) ticket sudah digabung" }
        if merged == 0 { return "\(cancelled) ticket dibatalkan" }
        return "\(merged) ticket sudah digabung, \(cancelled) dibatalkan"
    }

    // MARK: - Garis

    private struct WireLine: Identifiable {
        /// Ticket yang dituju.
        let id: String
        let points: [CGPoint]
    }

    private func wires(_ chains: [CrewNode], _ places: [String: Anchor<CGRect>], _ area: GeometryProxy) -> [WireLine] {
        let frames = places.mapValues { area[$0] }
        guard let lead = frames[CrewPlace.lead] else { return [] }
        let columns = crewColumns(width: area.size.width)
        var lines: [WireLine] = []

        /// Turun di kiri kartu, lalu masuk dari sisinya.
        func side(_ from: CGRect, _ to: CGRect) -> [CGPoint] {
            let x = (from.minX + to.minX) / 2
            return [CGPoint(x: x, y: from.maxY), CGPoint(x: x, y: to.midY), CGPoint(x: to.minX, y: to.midY)]
        }
        func below(_ node: CrewNode) {
            guard let from = frames[node.id] else { return }
            for child in node.children {
                guard let to = frames[child.id] else { continue }
                lines.append(WireLine(id: child.id, points: node.children.count > 1 ? side(from, to)
                                      : [CGPoint(x: from.midX, y: from.maxY), CGPoint(x: to.midX, y: to.minY)]))
                below(child)
            }
        }

        // Baris kedua dan seterusnya disambung lewat sela di kanan kolom pertama.
        let first = chains.first.flatMap { frames[$0.id] } ?? .zero
        for (index, chain) in chains.enumerated() {
            guard let to = frames[chain.id] else { continue }
            if columns == 1 {
                lines.append(WireLine(id: chain.id, points: side(lead, to)))
            } else {
                let bus = to.minY - CrewLayout.rowGap / 2
                let from = index < columns ? CGPoint(x: lead.midX, y: lead.maxY)
                    : CGPoint(x: first.maxX + crewGap / 2, y: first.minY - CrewLayout.rowGap / 2)
                lines.append(WireLine(id: chain.id, points: [
                    from, CGPoint(x: from.x, y: bus), CGPoint(x: to.midX, y: bus), CGPoint(x: to.midX, y: to.minY),
                ]))
            }
            below(chain)
        }
        return lines
    }
}

// MARK: - Tata letak

/// Batas setiap kartu, untuk menggambar garisnya.
private nonisolated struct CrewPlace: PreferenceKey {
    static let lead = "induk", rest = "selesai"
    static let defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

private nonisolated struct CrewID: LayoutValueKey { static let defaultValue = "" }

private extension View {
    func crewPlace(_ id: String) -> some View {
        anchorPreference(key: CrewPlace.self, value: .bounds) { [id: $0] }.layoutValue(key: CrewID.self, value: id)
    }
}

private nonisolated struct CrewLayout: Layout {
    /// Jarak antar baris; garis mendatarnya di tengahnya.
    static let rowGap: CGFloat = 48
    private static let indent: CGFloat = 28
    private static let stackGap: CGFloat = 16

    let chains: [CrewNode]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let offered = proposal.width ?? 900, width = offered.isFinite ? offered : 900
        return CGSize(width: width, height: arrange(width, subviews).values.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = arrange(bounds.width, subviews)
        for view in subviews {
            guard let frame = frames[view[CrewID.self]] else { continue }
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                       proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> [String: CGRect] {
        let views = Dictionary(subviews.map { ($0[CrewID.self], $0) }, uniquingKeysWith: { first, _ in first })
        var frames: [String: CGRect] = [:]

        /// Mengembalikan tepi bawahnya.
        func put(_ id: String, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat) -> CGFloat {
            guard let view = views[id] else { return y }
            let height = view.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
            frames[id] = CGRect(x: x, y: y, width: width, height: height)
            return y + height
        }
        func chain(_ node: CrewNode, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat) -> CGFloat {
            var bottom = put(node.id, x, y, width)
            if node.children.count == 1 { return chain(node.children[0], x, bottom + Self.indent, width) }
            // Cabang di dalam cabang tidak boleh menyempitkan kartunya sampai tidak terbaca.
            let inset = min(Self.indent, max(12, width - 204))
            for child in node.children { bottom = chain(child, x + inset, bottom + Self.stackGap, width - inset) }
            return bottom
        }

        let columns = crewColumns(width: width)
        var y: CGFloat
        if columns == 1 {
            y = put(CrewPlace.lead, 0, 0, width)
            for node in chains { y = chain(node, Self.indent, y + Self.stackGap, width - Self.indent) }
        } else {
            let head = min(440, width)
            y = put(CrewPlace.lead, (width - head) / 2, 0, head)
            let column = (width - crewGap * CGFloat(columns - 1)) / CGFloat(columns)
            for start in stride(from: 0, to: chains.count, by: columns) {
                let top = y + Self.rowGap
                for (place, node) in chains[start..<min(start + columns, chains.count)].enumerated() {
                    y = max(y, chain(node, CGFloat(place) * (column + crewGap), top, column))
                }
            }
        }
        _ = put(CrewPlace.rest, 0, y + (chains.isEmpty ? Self.stackGap : 36), width)
        return frames
    }
}

/// Garis bersudut tumpul lewat paling banyak empat titik, yang bisa dianimasikan.
private nonisolated struct WireShape: Shape {
    typealias Point = CGPoint.AnimatableData
    typealias Half = AnimatablePair<Point, Point>

    private var spots: [CGPoint]

    init(points: [CGPoint]) {
        spots = points + Array(repeating: points.last ?? .zero, count: max(0, 4 - points.count))
    }

    var animatableData: AnimatablePair<Half, Half> {
        get {
            AnimatablePair(Half(spots[0].animatableData, spots[1].animatableData),
                           Half(spots[2].animatableData, spots[3].animatableData))
        }
        set {
            spots[0].animatableData = newValue.first.first
            spots[1].animatableData = newValue.first.second
            spots[2].animatableData = newValue.second.first
            spots[3].animatableData = newValue.second.second
        }
    }

    func path(in _: CGRect) -> Path {
        var points: [CGPoint] = []
        for spot in spots where points.last.map({ hypot($0.x - spot.x, $0.y - spot.y) > 0.5 }) ?? true { points.append(spot) }
        var path = Path()
        guard points.count > 1 else { return path }
        path.move(to: points[0])
        for i in points.indices.dropFirst().dropLast() {
            let before = hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y)
            let after = hypot(points[i + 1].x - points[i].x, points[i + 1].y - points[i].y)
            path.addArc(tangent1End: points[i], tangent2End: points[i + 1], radius: min(14, before / 2, after / 2))
        }
        path.addLine(to: points[points.count - 1])
        return path
    }
}

// MARK: - Serah terima

/// Tetes yang mengalir di garis, dengan ekor yang mengejarnya.
private struct FlyingDrop: View {
    let points: [CGPoint]
    let duration: Double
    @State private var progress = 0.0

    var body: some View {
        DropTrail(wire: WireShape(points: points), progress: progress)
            .fill(Theme.coral)
            .onAppear { withAnimation(.timingCurve(0.45, 0, 0.4, 1, duration: duration)) { progress = 1 } }
    }
}

private nonisolated struct DropTrail: Shape {
    var wire: WireShape
    var progress: Double
    var animatableData: AnimatablePair<WireShape.AnimatableData, Double> {
        get { AnimatablePair(wire.animatableData, progress) }
        set { (wire.animatableData, progress) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        let line = wire.path(in: rect)
        var path = Path()
        for step in 0..<7 {
            let lag = Double(step)
            // Ekornya menyusul, jadi menyatu lagi dengan tetesnya saat tiba.
            let at = max(0.001, progress - lag * 0.03 * (1 - progress * progress))
            guard let spot = line.trimmedPath(from: 0, to: at).currentPoint else { continue }
            let radius = 7 - lag * 0.8
            path.addEllipse(in: CGRect(x: spot.x - radius, y: spot.y - radius, width: radius * 2, height: radius * 2))
        }
        return path
    }
}

// MARK: - Kartu ticket

private struct CrewCard: View {
    static let radius: CGFloat = 24

    let job: Job
    let ticket: Ticket
    let activity: String?
    /// Tetesnya belum tiba, jadi kartunya masih tampak antre.
    let isHeld: Bool
    let landings: Int
    let open: () -> Void
    let retry: () -> Void

    @FocusState private var focused: Bool

    private struct Landing { var x = 1.0, y = 1.0, ripple = 1.0 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
        let ring = Theme.coral
        Button(action: open) {
            content
                .padding(.horizontal, 18)
                .padding(.vertical, isFull ? 14 : 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .focusable(interactions: .activate)
        .focused($focused)
        .kitFocusRing(focused, shape)
        .accessibilityLabel(spoken)
        .accessibilityHint("Buka rincian ticket")
        .overlay(alignment: .bottomTrailing) {
            if canRetry {
                KitButton(ticket.git == nil ? "Ulangi" : "Lanjutkan", compact: true, action: retry)
                    .help("Lanjutkan ticket ini dari hasil terakhirnya")
                    .accessibilityLabel("Lanjutkan \(ticket.id) \(ticket.title)")
                    .padding(.trailing, 16)
                    .padding(.bottom, 10)
            }
        }
        .surface(shape)
        .meltCard(Self.radius)
        .keyframeAnimator(initialValue: Landing(), trigger: landings) { card, landing in
            card
                .scaleEffect(x: landing.x, y: landing.y)
                .overlay {
                    shape.stroke(ring, lineWidth: 2)
                        .padding(-16 * landing.ripple)
                        .opacity(1 - landing.ripple)
                        .allowsHitTesting(false)
                }
        } keyframes: { _ in
            KeyframeTrack(\.x) {
                CubicKeyframe(1.03, duration: 0.12)
                SpringKeyframe(1, duration: 0.6, spring: Spring(response: 0.36, dampingRatio: 0.4))
            }
            KeyframeTrack(\.y) {
                CubicKeyframe(0.93, duration: 0.12)
                SpringKeyframe(1, duration: 0.6, spring: Spring(response: 0.36, dampingRatio: 0.4))
            }
            KeyframeTrack(\.ripple) {
                MoveKeyframe(0)
                CubicKeyframe(1, duration: 0.8)
            }
        }
    }

    private var isFull: Bool { ticket.status != .merged && ticket.hasBegun && !isHeld }
    private var canRetry: Bool { isFull && job.canRetry(ticket) }
    private var stage: Stage? { job.stage(forTicket: ticket.id) }

    @ViewBuilder
    private var content: some View {
        if isFull {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    agentMark
                    VStack(alignment: .leading, spacing: 1) {
                        title
                        Text(stage?.worker ?? "Agent").font(.nail(12)).foregroundStyle(Theme.secondary).lineLimit(1)
                    }
                }
                Text(line)
                    .font(.nail(13))
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2, reservesSpace: true)
                    .help(line)
                HStack(spacing: 12) {
                    badge
                    Spacer(minLength: 0)
                    if !canRetry { StageSteps(count: stageCount, passed: passed, isRunning: isRunning) }
                }
                .frame(height: 30)
            }
            .transition(.opacity)
        } else {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    title
                    if ticket.status != .merged {
                        Text(ticket.queueNote(in: job.tickets))
                            .font(.nail(12))
                            .foregroundStyle(Theme.secondary)
                            .lineLimit(1)
                            .help(ticket.queueNote(in: job.tickets))
                    }
                }
                Spacer(minLength: 0)
                badge
            }
            .transition(.opacity)
        }
    }

    private var title: some View {
        HStack(spacing: 6) {
            Text(ticket.id).font(.nail(14, .bold)).fixedSize()
            Text(ticket.title).font(.nail(14, .semibold))
        }
        .lineLimit(1)
        .help(ticket.title)
    }

    private var badge: some View {
        Badge(isHeld ? "Antre" : ticket.statusLabel(in: job.workflow), tone: isHeld ? .neutral : ticket.tone,
              symbol: isHeld ? nil : ticket.symbol)
            .lineLimit(1)
            .layoutPriority(1)
            // Selain Butuh Anda pilnya tidak berwarna, jadi tulisannya yang rata dengan tepi kartu.
            .padding(.horizontal, !isHeld && ticket.tone == .waiting ? 0 : -10)
    }

    private var agentMark: some View {
        ZStack {
            Well(shape: Circle(), width: 36, depth: .raised, amount: 0.7)
            Image(systemName: stage?.workerSymbol ?? "questionmark")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.text)
        }
        .accessibilityHidden(true)
    }

    private var stageCount: Int { job.workflow.stages.count { $0.kind.isPerTicket } }
    private var passed: Int { ticket.stagesPassed(in: job.workflow) }
    private var isRunning: Bool { if case .running = ticket.status { true } else { false } }

    /// Alasan menunggu, kegiatan terakhir, atau yang ditunggu.
    private var line: String {
        switch ticket.status {
        case .needsOwner(let reason): reason.message
        case .waitingQuota: "Lanjut setelah kuotanya tersedia."
        case .cancelled: "Ticket ini dibatalkan."
        case .queued, .merged: ticket.queueNote(in: job.tickets)
        case .running: activity ?? "Mulai bekerja"
        }
    }

    private var spoken: String {
        var parts = ["\(ticket.id) \(ticket.title)", stage?.worker ?? "Agent", ticket.statusLabel(in: job.workflow)]
        if isFull {
            if passed < stageCount { parts.append("tahap \(passed + 1) dari \(stageCount)") }
            parts.append(line)
        } else if ticket.status != .merged {
            parts.append(ticket.queueNote(in: job.tickets))
        }
        return parts.joined(separator: ", ")
    }
}

/// Satu ruas per tahap; yang sedang dikerjakan berdenyut selama Nail dipakai.
private struct StageSteps: View {
    let count: Int
    let passed: Int
    let isRunning: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appearsActive) private var appearsActive

    var body: some View {
        let still = !isRunning || reduceMotion || !appearsActive || Capture.isOffscreen
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: still)) { context in
            let breath = still ? 1 : 0.72 + 0.28 * cos(context.date.timeIntervalSinceReferenceDate * 3.5)
            HStack(spacing: 5) {
                ForEach(0..<count, id: \.self) { index in
                    let isFilled = index < passed || (index == passed && isRunning)
                    Color.clear
                        .frame(minWidth: 6, maxWidth: 26)
                        .frame(height: 9)
                        .surface(Capsule(), .sunken, amount: 0.5)
                        .overlay {
                            if isFilled { Capsule().fill(Theme.coral).opacity(index == passed ? breath : 1) }
                        }
                }
            }
        }
        .frame(maxWidth: CGFloat(count) * 31)
        .accessibilityHidden(true)
    }
}

/// Satu ticket di kartu ringkas.
private struct FinishedRow: View {
    let ticket: Ticket
    let status: String
    let retry: (() -> Void)?
    let open: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Button(action: open) {
                HStack(spacing: 8) {
                    Image(systemName: ticket.status == .merged ? "checkmark" : "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(ticket.status == .merged ? Theme.success : Theme.secondary)
                        .frame(width: 16)
                    Text(ticket.id).font(.nail(13, .bold)).fixedSize()
                    Text(ticket.title).font(.nail(13)).foregroundStyle(Theme.secondary)
                    Spacer(minLength: 0)
                }
                .lineLimit(1)
                .frame(height: 36)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusable(interactions: .activate)
            .focused($focused)
            .kitFocusRing(focused, RoundedRectangle(cornerRadius: 12, style: .continuous))
            .help(ticket.title)
            .accessibilityLabel("\(ticket.id) \(ticket.title), \(status)")
            .accessibilityHint("Buka rincian ticket")
            if let retry {
                KitButton("Ulangi", compact: true, action: retry).accessibilityLabel("Ulangi \(ticket.id) \(ticket.title)")
                    .padding(.trailing, 16)
            }
        }
    }
}

private extension Job {
    /// Ticket yang menunggu izin sudah punya kartunya sendiri, jadi tidak ditawari Ulangi.
    func canRetry(_ ticket: Ticket) -> Bool {
        switch ticket.status {
        case .needsOwner(let reason) where reason.isPermission: false
        case .needsOwner, .waitingQuota: true
        case .cancelled: combinedTests == nil
        default: false
        }
    }
}

extension Ticket {
    var tone: Badge.Tone {
        switch status {
        case .queued, .waitingQuota, .cancelled: .neutral
        case .running: .running
        case .needsOwner: .waiting
        case .merged: .success
        }
    }

    var symbol: String? {
        switch status {
        case .running: "play"
        case .waitingQuota: "hourglass"
        case .cancelled: "xmark"
        default: nil
        }
    }
}
