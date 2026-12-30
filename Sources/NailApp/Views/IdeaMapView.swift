import NailCore
import SwiftUI

/// Papan Brainstorm dan draf Grill me sebagai peta: idenya di tengah, yang sudah pasti bercabang ke kiri
/// dengan garis penuh, dan yang masih perlu diperiksa ke kanan dengan garis putus-putus.
struct IdeaMapView: View {
    let board: IdeaBoard
    let center: Center
    /// Baris atas selama tahapnya berjalan dan tidak ada pertanyaan.
    var status: AgentStatus?
    var reply: String?
    /// Tombol percakapan di tahap selesai, yang tidak punya kotak pesan.
    var chat: Chat?
    /// Nil selama asumsinya tidak bisa dikoreksi.
    var correction: Correction?
    /// Pohon keputusan di atasnya sudah memakai latar yang bergerak.
    var isStill = false

    struct Center: Equatable {
        let label: String
        let title: String
        var detail: String?
    }

    struct Chat {
        let count: Int
        let open: () -> Void
    }

    struct Correction {
        /// Penjelasan di bawah isian, misalnya bahwa jawaban yang sudah dipilih ikut terkirim.
        var hint: String?
        /// Teks yang belum dikirim, per asumsi.
        let draft: (String) -> Binding<String>
        /// Mengembalikan false kalau koreksinya ditolak.
        let send: (String) -> Bool
    }

    @State var correcting: String?
    @State var opened: String?
    @State private var showsAllDecisions = false
    @State private var width: CGFloat = 1072
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let padding: CGFloat = 26
    /// Keputusan sudah pasti, jadi boleh dilipat. Sisi kanan selalu tampil semua.
    private static let foldedCount = 6

    private var isWide: Bool { width >= DecisionTreeView.wideWidth }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            panel
            below
            ForEach(Array(board.others.enumerated()), id: \.offset) { _, section in
                card(section.title.isEmpty ? "Pengantar" : section.title) { MarkdownText(section.text) }
            }
        }
        // `minWidth` menjaga ukurannya tetap dari luar, seperti di pohon keputusan.
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Peta ide")
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 22) {
            if status != nil || chat != nil { topRow }
            map
        }
        .padding(isWide ? Self.padding : 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            LagoonBackground(isPaused: isStill).clipShape(RoundedRectangle(cornerRadius: DecisionTreeView.radius, style: .continuous))
        }
        .surface(RoundedRectangle(cornerRadius: DecisionTreeView.radius, style: .continuous))
        .meltCard(DecisionTreeView.radius)
    }

    @ViewBuilder
    private var topRow: some View {
        let answer = reply.flatMap { $0.isEmpty ? nil : ReplyCard(text: $0).id($0) }
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 16) {
                if let status { StatusPill(status: status) }
                if isWide { answer }
                Spacer(minLength: 0)
                if let chat {
                    Button(action: chat.open) {
                        Label("Lihat percakapan", systemImage: "bubble.left.and.bubble.right")
                            .font(.nail(13, .semibold)).foregroundStyle(Theme.text)
                            .padding(.horizontal, 16).frame(minHeight: 40).contentShape(Capsule())
                    }
                    .buttonStyle(FloatingPress(shape: Capsule()))
                    .accessibilityLabel("Lihat percakapan, \(chat.count) pesan")
                }
            }
            if !isWide { answer }
        }
    }

    // MARK: - Isi

    private enum Kind: String {
        case decisions, assumptions, risks, open

        var isSure: Bool { self == .decisions }
        var symbol: String? {
            switch self {
            case .risks: "exclamationmark.triangle"
            case .open: "questionmark.circle"
            case .decisions, .assumptions: nil
            }
        }
    }

    private struct Group: Identifiable {
        let kind: Kind
        let title: String
        let points: [IdeaBoard.Point]
        var id: Kind { kind }

        func node(_ index: Int) -> String { "\(kind.rawValue)-\(index)" }
    }

    private func group(_ kind: Kind, _ title: String, _ items: [String]) -> [Group] {
        items.isEmpty ? [] : [Group(kind: kind, title: title, points: items.map(IdeaBoard.Point.init))]
    }

    private var sure: [Group] {
        group(.decisions, board.risks.isEmpty ? "Keputusan Anda" : "Keputusan dari pengujian", board.decisions)
    }
    private var unsure: [Group] {
        group(.assumptions, "Asumsi agent", board.assumptions) + group(.risks, "Risiko", board.risks)
            + group(.open, "Masih terbuka", board.open)
    }

    /// Lipatan yang hanya menyembunyikan satu kartu tidak menghemat apa pun.
    private func shown(_ group: Group) -> Int {
        let count = group.points.count
        return group.kind == .decisions && !showsAllDecisions && count > Self.foldedCount + 1 ? Self.foldedCount : count
    }

    /// Cabang menurut urutan tampilnya, untuk menggambar garisnya.
    private func nodes(_ groups: [Group]) -> [(id: String, isSure: Bool)] {
        groups.flatMap { group in
            (0..<shown(group)).map { (group.node($0), group.kind.isSure) }
                + (shown(group) < group.points.count ? [("lainnya", true)] : [])
        }
    }

    // MARK: - Peta

    private var map: some View {
        let hasBoth = !sure.isEmpty && !unsure.isEmpty, room = width - Self.padding * 2
        return SwiftUI.Group {
            if !isWide {
                VStack(alignment: .leading, spacing: 16) {
                    centerCard
                    VStack(alignment: .leading, spacing: 20) { side(sure + unsure) }.padding(.leading, 44)
                }
            } else if hasBoth {
                HStack(spacing: room * 0.065) {
                    VStack(alignment: .leading, spacing: 20) { side(sure) }.accessibilitySortPriority(2)
                    centerCard.frame(width: room * 0.23).accessibilitySortPriority(3)
                    VStack(alignment: .leading, spacing: 20) { side(unsure) }.accessibilitySortPriority(1)
                }
            } else {
                HStack(spacing: room * 0.08) {
                    centerCard.frame(width: sure.isEmpty && unsure.isEmpty ? nil : room * 0.34)
                    if !(sure + unsure).isEmpty { VStack(alignment: .leading, spacing: 20) { side(sure + unsure) } }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .backgroundPreferenceValue(MapNodesKey.self) { anchors in
            GeometryReader { area in
                if let middle = anchors[Self.centerID].map({ area[$0] }) {
                    if isWide {
                        lines(sure, toLeft: hasBoth, from: middle, anchors, area)
                        lines(unsure, toLeft: false, from: middle, anchors, area)
                    } else {
                        trunk(from: middle, anchors, area)
                    }
                }
            }
            .accessibilityHidden(true)
        }
    }

    private static let centerID = "tengah"

    private func lines(_ groups: [Group], toLeft: Bool, from middle: CGRect, _ anchors: [String: Anchor<CGRect>],
                       _ area: GeometryProxy) -> some View {
        ForEach(nodes(groups), id: \.id) { node in
            if let card = anchors[node.id].map({ area[$0] }) {
                Branch(start: CGPoint(x: toLeft ? middle.minX : middle.maxX, y: middle.midY),
                       end: CGPoint(x: toLeft ? card.maxX : card.minX, y: card.midY),
                       isUpright: false, isOn: node.isSure, dashesFlow: true)
            }
        }
    }

    /// Peta tegak: garis putus-putus dimulai dari cabang di atasnya, supaya titiknya tidak menumpuk.
    private func trunk(from middle: CGRect, _ anchors: [String: Anchor<CGRect>], _ area: GeometryProxy) -> some View {
        let all = nodes(sure + unsure)
        return ForEach(Array(all.enumerated()), id: \.element.id) { index, node in
            if let card = anchors[node.id].map({ area[$0] }) {
                let above = index > 0 && !node.isSure ? anchors[all[index - 1].id].map { area[$0].midY - Branch.bend } : nil
                Branch(start: CGPoint(x: middle.minX + Branch.inset, y: above ?? middle.maxY),
                       end: CGPoint(x: card.minX, y: card.midY), isUpright: true, isOn: node.isSure, dashesFlow: true)
            }
        }
    }

    private var centerCard: some View {
        CenterCard(center: center, isEmpty: (sure + unsure).isEmpty).id(center.title).mapNode(Self.centerID)
    }

    private func side(_ groups: [Group]) -> some View {
        ForEach(groups) { group in
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 7) {
                    Text("\(group.points.count)").monospacedDigit().foregroundStyle(Theme.coralText)
                    Text(group.title)
                }
                .font(.nail(13, .bold))
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .floating(Capsule())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(group.title), \(group.points.count) butir")
                .accessibilityAddTraits(.isHeader)
                ForEach(0..<shown(group), id: \.self) { index in
                    point(group.points[index], group: group, node: group.node(index))
                }
                if shown(group) < group.points.count {
                    Button {
                        withAnimation(Theme.ease(reduceMotion)) { showsAllDecisions = true }
                    } label: {
                        Text("\(group.points.count - shown(group)) lainnya")
                            .font(.nail(14, .semibold)).foregroundStyle(Theme.coralText)
                            .padding(.horizontal, 16).padding(.vertical, 11)
                            .frame(maxWidth: .infinity, alignment: .leading).contentShape(pointShape)
                    }
                    .buttonStyle(FloatingPress(shape: pointShape))
                    .mapNode("lainnya")
                    .accessibilityLabel("Tampilkan \(group.points.count - shown(group)) keputusan lainnya")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
        }
    }

    private func point(_ point: IdeaBoard.Point, group: Group, node: String) -> some View {
        let canCorrect = group.kind == .assumptions && correction != nil, isCorrecting = canCorrect && correcting == point.text
        return PointCard(point: point, symbol: group.kind.symbol, isSure: group.kind.isSure, isOpen: opened == node || isCorrecting) {
            withAnimation(Theme.ease(reduceMotion)) {
                opened = opened == node || isCorrecting ? nil : node
                correcting = nil
            }
        } correct: {
            if canCorrect, !isCorrecting {
                IconButton(systemImage: "pencil", help: "Koreksi: tulis yang benar, lalu agent memperbarui petanya", size: 30) {
                    withAnimation(Theme.ease(reduceMotion)) {
                        opened = node
                        correcting = point.text
                    }
                }
                .accessibilityLabel("Koreksi asumsi: \(point.title)")
            }
        } editor: {
            if isCorrecting, let correction { editor(point.text, correction) }
        }
        .mapNode(node)
    }

    // MARK: - Koreksi

    private func editor(_ text: String, _ correction: Correction) -> some View {
        let draft = correction.draft(text)
        return VStack(alignment: .leading, spacing: 12) {
            KitTextArea("Yang benar", text: draft, placeholder: "Misalnya: dua toko sejak awal", compact: true,
                        autofocus: true) { send(text, correction) }
            if let hint = correction.hint {
                Text(hint).font(.nail(12)).foregroundStyle(Theme.secondary)
            }
            HStack(spacing: 12) {
                KitButton("Kirim koreksi", symbol: "arrow.up", compact: true) { send(text, correction) }
                    .disabled(draft.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                KitButton("Batal", compact: true) {
                    draft.wrappedValue = ""
                    close()
                }
            }
        }
    }

    private func send(_ text: String, _ correction: Correction) {
        if correction.send(text) { close() }
    }

    private func close() {
        withAnimation(Theme.ease(reduceMotion)) {
            correcting = nil
            opened = nil
        }
    }

    // MARK: - Di bawah peta

    @ViewBuilder
    private var below: some View {
        if isWide {
            HStack(alignment: .top, spacing: 22) {
                flowCard
                excludedCard
            }
        } else {
            flowCard
            excludedCard
        }
    }

    @ViewBuilder
    private var flowCard: some View {
        if !board.flow.isEmpty { card("Alur pemakai") { FlowSteps(text: board.flow) } }
    }

    @ViewBuilder
    private var excludedCard: some View {
        if !board.excluded.isEmpty {
            card("Tidak termasuk") {
                KitFlow(spacing: 8) {
                    ForEach(Array(board.excluded.map(IdeaBoard.Point.init).enumerated()), id: \.offset) { _, point in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(MarkdownText.attributed(point.title)).font(.nail(13, .semibold))
                            if let detail = point.detail {
                                Text(MarkdownText.preview(detail)).font(.nail(12)).foregroundStyle(Theme.secondary)
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Theme.branchDim, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private func card(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.nail(16, .bold)).accessibilityAddTraits(.isHeader)
            content()
        }
        .fixedSize(horizontal: false, vertical: true)
        .kitCard(padding: 22, radius: Theme.sectionRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

extension IdeaMapView.Center {
    /// Idenya, lalu masalahnya, lalu judul pekerjaan: yang pertama ada.
    init(board: IdeaBoard?, jobTitle: String, label: String? = nil) {
        let problem = board.flatMap { $0.problem.isEmpty ? nil : $0.problem }
        if let idea = board?.idea {
            self.init(label: label ?? "Yang dibangun", title: idea, detail: label == nil ? problem : nil)
        } else if let problem {
            let point = IdeaBoard.Point(problem)
            self.init(label: label ?? "Masalah dan pemakai", title: point.title, detail: label == nil ? point.detail : nil)
        } else {
            self.init(label: label ?? "Pekerjaan ini", title: jobTitle)
        }
    }
}

// MARK: - Kartu

private struct CenterCard: View {
    let center: IdeaMapView.Center
    let isEmpty: Bool

    @State private var isOpen = false
    @State private var isCut = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(center.label)
                .font(.nail(12, .semibold))
                .foregroundStyle(Theme.coralText)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Theme.highlight, in: Capsule())
            Text(MarkdownText.attributed(center.title)).font(.nail(20, .bold)).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            if let detail = center.detail {
                if isOpen {
                    MarkdownText(detail)
                } else {
                    ClampedText(text: Text(MarkdownText.preview(detail)).font(.nail(13)), lines: 3, isCut: $isCut)
                        .foregroundStyle(Theme.secondary)
                }
                if isOpen || isCut {
                    Button(isOpen ? "Ringkas" : "Selengkapnya") { withAnimation(Theme.ease(reduceMotion)) { isOpen.toggle() } }
                        .buttonStyle(.plain)
                        .font(.nail(13, .semibold))
                        .foregroundStyle(Theme.coralText)
                }
            }
            if isEmpty { Text("Belum ada yang dicatat").font(.nail(13)).foregroundStyle(Theme.secondary) }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .floating(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

/// Lengkungnya bukan `continuous`: di kartu satu baris bingkainya meninggalkan goresan di kedua ujung.
private let pointShape = RoundedRectangle(cornerRadius: 18, style: .circular)

/// Judulnya selalu terlihat; penjelasannya dibuka di tempat.
private struct PointCard<Correct: View, Editor: View>: View {
    let point: IdeaBoard.Point
    let symbol: String?
    let isSure: Bool
    let isOpen: Bool
    let toggle: () -> Void
    @ViewBuilder let correct: Correct
    @ViewBuilder let editor: Editor

    @State private var isCut = false
    @FocusState private var focused: Bool

    private var canOpen: Bool { point.detail != nil || isCut }
    /// Penjelasan setelah "Judul:" sering diawali huruf kecil.
    private var detail: String? { point.detail.map { $0.prefix(1).uppercased() + $0.dropFirst() } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 8) {
                Button(action: toggle) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            if let symbol {
                                Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.coralText)
                            }
                            ClampedText(text: Text(MarkdownText.attributed(point.title)).font(.nail(14, .semibold)),
                                        lines: isOpen ? nil : 2, isCut: $isCut)
                            if canOpen {
                                Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.secondary)
                                    .rotationEffect(.degrees(isOpen ? 180 : 0))
                            }
                        }
                        if isOpen, let detail { MarkdownText(detail) }
                    }
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(Theme.text)
                    .padding(.vertical, 11)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // Bukan `disabled`, karena itu memudarkan judulnya.
                .allowsHitTesting(canOpen)
                .focusable(canOpen, interactions: .activate)
                .focused($focused)
                .focusEffectDisabled()
                .accessibilityLabel(point.title)
                .accessibilityValue(isOpen ? detail ?? "" : "")
                .accessibilityHint(canOpen && !isOpen ? "Buka penjelasannya" : "")
                correct.padding(.vertical, 5)
            }
            editor.padding(.bottom, 14)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .floating(pointShape, fill: isSure || isOpen ? Theme.base : Theme.branchDim)
        .overlay {
            if isSure { pointShape.strokeBorder(Theme.coralText, lineWidth: 2) }
            pointShape.strokeBorder(Theme.coralText, lineWidth: 2).padding(-5).opacity(focused && !Capture.isOffscreen ? 1 : 0)
        }
    }
}

/// Alur pemakai: langkah bernomor, dengan judul alur dan butir di bawahnya.
private struct FlowSteps: View {
    let text: String

    private enum Line { case step(Int, String), other(String, isUnderStep: Bool) }

    private var lines: [Line] {
        var isUnderStep = false
        return text.split(separator: "\n").map { line in
            if let match = line.firstMatch(of: /^(\d{1,3})[.)]\s+(.+)$/), let number = Int(match.1) {
                isUnderStep = true
                return .step(number, String(match.2))
            }
            let isBullet = line.hasPrefix("- ") || line.hasPrefix("* ")
            if !isBullet { isUnderStep = false }
            return .other(String(line), isUnderStep: isBullet && isUnderStep)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                switch line {
                case .step(let number, let text):
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        NumberBadge(number: number, isPicked: true)
                        Text(MarkdownText.attributed(text)).font(.nail(14)).textSelection(.enabled)
                    }
                    .accessibilityElement(children: .combine)
                case .other(let text, let isUnderStep):
                    MarkdownText(text).padding(.leading, isUnderStep ? 36 : 0)
                }
            }
        }
    }
}

// MARK: - Letak

private nonisolated struct MapNodesKey: PreferenceKey {
    static let defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

private extension View {
    func mapNode(_ id: String) -> some View { anchorPreference(key: MapNodesKey.self, value: .bounds) { [id: $0] } }
}
