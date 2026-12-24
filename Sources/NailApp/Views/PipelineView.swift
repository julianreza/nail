import NailCore
import SwiftUI

/// Rel alur: satu garis cekung menerus, tahap aktif menyala dengan dial timbul berbusur
/// coral, dan setiap ticket menjadi titik di tahapnya.
///
/// Titik ticket yang pindah tahap bergeser dengan animasi 450 ms; dengan Reduce Motion
/// titiknya langsung pindah. Rel yang lebih lebar dari jendela bisa digeser, dan tahap
/// aktif selalu ditampilkan lebih dulu.
struct PipelineView: View {
    let items: [PipelineItem]
    /// Tahap alurnya, untuk memilih simbol tiap tahap.
    let stages: [Stage]

    /// Tinggi tetap: dial 96, nama tahap, dan deretan titik ticket.
    static let height: CGFloat = 158
    /// Jalur yang dipakai titik ticket untuk bergeser.
    @Namespace private var rail
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let barInset: CGFloat = 12
    /// Kolom paling sempit: 10 tahap masih muat di jendela 1440, lebih dari itu relnya
    /// digeser mendatar.
    private static let columnMin: CGFloat = 106
    private static let columnGap: CGFloat = 6
    /// Lebar satu titik ticket beserta jaraknya, untuk menghitung berapa yang muat.
    private static let dotPitch: CGFloat = 44

    var body: some View {
        GeometryReader { geometry in
            let count = CGFloat(max(1, items.count))
            let width = max(geometry.size.width, Self.columnMin * count + Self.barInset * 2)
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(items) { item in
                            column(item, width: (width - Self.barInset * 2) / count)
                                .id(item.id)
                        }
                    }
                    .padding(.horizontal, Self.barInset)
                    .frame(width: width)
                    .background(alignment: .top) { bar }
                    .animation(Theme.travel(reduceMotion), value: items)
                }
                .scrollIndicators(.hidden)
                // Tahap aktif digeser ke tengah setelah tata letak pertama, dan setiap
                // kali tahap aktifnya berpindah.
                .task(id: focusID) {
                    await Task.yield()
                    proxy.scrollTo(focusID, anchor: .center)
                }
            }
        }
        .frame(height: Self.height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Rel alur")
    }

    /// Garis cekung tempat dial dan titik ticket duduk.
    private var bar: some View {
        Color.clear
            .frame(height: 60)
            .surface(Capsule(), .sunken, amount: 1.1)
            .padding(.top, 20)
    }

    // MARK: - Satu tahap

    private func column(_ item: PipelineItem, width: CGFloat) -> some View {
        let isActive = item.id == activeID
        return VStack(spacing: Self.columnGap) {
            dial(item, active: isActive)
                .frame(height: 100)
            Text(item.name)
                .font(.nail(13, weight(item, active: isActive)))
                .foregroundStyle(item.status == .notStarted ? Theme.secondary : Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .help(item.name)
            dots(item, width: width)
        }
        .frame(width: width)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.name), \(item.agent.name), \(item.status.label)")
        .accessibilityValue(dotsLabel(item))
    }

    @ViewBuilder
    private func dial(_ item: PipelineItem, active: Bool) -> some View {
        if active {
            KitDial(progress: Self.activeArc, size: 96) {
                Image(systemName: symbol(item))
                    .font(.system(size: 26, weight: .medium))
            }
            .accessibilityHidden(true)
        } else {
            switch item.status {
            case .done, .skipped, .needsReview:
                raised(item.status == .needsReview ? "pencil" : mark(item.status),
                       item.status == .needsReview ? Theme.coralText : Theme.text)
            case .running, .waitingOwner:
                raised(symbol(item), Theme.text)
            case .waitingQuota:
                quietMark(item, "hourglass")
            case .failed:
                quietMark(item, "exclamationmark")
            case .notStarted:
                quietMark(item, symbol(item))
            }
        }
    }

    /// Tahap yang sedang berjalan: yang paling kiri yang ticketnya ada di situ.
    /// Kalau tidak ada ticket di tahap mana pun, tahap pertama yang berjalan.
    private var activeID: String? {
        let busy = items.first { !$0.dots.isEmpty }
        let working = busy ?? items.first { item in
            switch item.status {
            case .running, .waitingOwner: true
            default: false
            }
        }
        return working?.id
    }

    private func raised(_ mark: String, _ color: Color) -> some View {
        Well(shape: Circle(), width: 40, depth: .raised, amount: 0.9)
            .overlay {
                Image(systemName: mark)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(color)
            }
    }

    private func mark(_ status: StageStatus) -> String {
        status == .skipped ? "forward" : "checkmark"
    }

    /// Cincin cekung kecil untuk tahap yang belum mulai atau sedang bermasalah.
    private func quietMark(_ item: PipelineItem, _ mark: String) -> some View {
        Well(shape: Circle(), width: 40, amount: 0.9)
            .overlay {
                Image(systemName: mark)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(item.status == .notStarted ? Theme.secondary : Theme.coralText)
            }
    }

    /// Titik ticket di bawah tahapnya. Yang tidak muat di kolomnya dilipat menjadi satu
    /// pil jumlah, supaya tulisan chip tidak terpotong dan tidak menabrak kolom sebelah.
    private func dots(_ item: PipelineItem, width: CGFloat) -> some View {
        let fits = max(1, Int((width + Self.columnGap) / Self.dotPitch))
        let total = item.dots.count + item.overflow
        // Kalau ada yang tidak muat, satu tempat disisakan untuk pil jumlahnya.
        let shown = total <= fits ? item.dots.count : max(0, fits - 1)
        let visible = item.dots.prefix(shown)
        let hidden = total - shown
        return HStack(spacing: Self.columnGap) {
            ForEach(visible) { dot in
                TicketTag(id: dot.id, needsOwner: dot.needsOwner, place: .rail)
                    .matchedGeometryEffect(id: dot.id, in: rail)
                    .help(dot.needsOwner
                          ? "\(dot.id) \(dot.agent.name), butuh Anda"
                          : "\(dot.id) \(dot.agent.name)")
            }
            if hidden > 0 {
                Text("+\(hidden)")
                    .font(.nail(12, .bold))
                    .foregroundStyle(Theme.secondary)
                    .frame(minWidth: 36)
                    .help("\(hidden) ticket lagi di tahap ini")
            }
        }
        .frame(minHeight: 26)
    }

    /// Busur coral menandai tahap yang sedang aktif; angkanya dari desain.
    private static let activeArc = 0.32

    private func weight(_ item: PipelineItem, active: Bool) -> Font.Weight {
        if active { return .bold }
        switch item.status {
        case .waitingQuota, .failed: return .semibold
        default: return .medium
        }
    }

    private func dotsLabel(_ item: PipelineItem) -> String {
        var parts = item.dots.map { $0.needsOwner ? "\($0.id) butuh Anda" : $0.id }
        if item.overflow > 0 { parts.append("dan \(item.overflow) lagi") }
        return parts.isEmpty ? "tidak ada ticket" : parts.joined(separator: ", ")
    }

    /// Tahap yang ditampilkan lebih dulu: yang sedang dikerjakan, kalau tidak ada yang terakhir dilewati.
    private var focusID: String {
        let active = items.first { item in
            switch item.status {
            case .running, .waitingOwner, .waitingQuota, .failed: true
            default: false
            }
        }
        return active?.id ?? items.last?.id ?? ""
    }

    /// Simbol tahap. Alur bawaan memakai simbol dari desain; tahap lain memakai simbol
    /// jenis tahapnya.
    private func symbol(_ item: PipelineItem) -> String {
        switch item.id {
        case "brainstorm", "grill": "bubble.left.and.bubble.right"
        case "spec", "desain-ui", "cari-penyebab", "catat": "doc.text"
        case "ticket": "list.bullet.rectangle"
        case "develop": "chevron.left.forwardslash.chevron.right"
        case "test": "flask"
        case "review": "eye"
        case "coba": "play"
        default: kindSymbol(stages.first { $0.id == item.id }?.kind)
        }
    }

    private func kindSymbol(_ kind: StageKind?) -> String {
        switch kind {
        case .conversation: "bubble.left.and.bubble.right"
        case .document: "doc.text"
        case .ticketSplit: "list.bullet.rectangle"
        case .work: "chevron.left.forwardslash.chevron.right"
        case .check: "flask"
        case .tryOut, nil: "play"
        }
    }
}
