import NailCore
import SwiftUI

/// Rel alur berpola estafet: setiap tahap adalah ubin berikon yang tersambung garis,
/// dengan nama tahap, nama agent, dan ticket di bawahnya. Garisnya terisi setelah
/// tahapnya lewat, dan hanya tahap aktif yang coral.
///
/// Ubin tahap yang sudah selesai timbul karena bisa ditekan untuk membuka layarnya lagi,
/// dan cekung selama layarnya terbuka. Ubin lain datar (spec bagian 10).
///
/// Titik ticket yang pindah tahap bergeser dengan animasi 450 ms. Di dalam waktu yang sama
/// garisnya terisi dan warna coral mengalir dari tahap lama ke tahap berikutnya. Dengan Reduce Motion
/// semuanya langsung pindah. Rel yang lebih lebar dari jendela bisa digeser, dan tahap
/// aktif selalu ditampilkan lebih dulu.
struct PipelineView: View {
    let items: [PipelineItem]
    /// Tahap alurnya, untuk memilih simbol tiap tahap dan mengenali tahap tanpa agent.
    let stages: [Stage]
    /// Tahap selesai yang layarnya sedang dibuka lagi.
    var openedID: String?
    var onOpen: (String) -> Void = { _ in }
    /// Menutup layar tahap lama; dipanggil saat ubin tahap aktif ditekan.
    var onClose: () -> Void = {}

    /// Tinggi tetap: ubin, nama tahap, nama agent, dan deretan titik ticket beserta
    /// ruang untuk bayangan pilnya.
    static let height: CGFloat = 138
    /// Jalur yang dipakai titik ticket untuk bergeser.
    @Namespace private var rail
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Tata letak pertama langsung melompat ke tahap aktif; perpindahan sesudahnya digeser.
    @State private var settled = false
    @FocusState private var focused: String?

    private static let barInset: CGFloat = 12
    /// Ruang di atas ubin untuk cahaya ubin yang timbul.
    private static let topInset: CGFloat = 8
    /// Kolom paling sempit: 10 tahap masih muat di jendela 1440, lebih dari itu relnya
    /// digeser mendatar.
    private static let columnMin: CGFloat = 106
    private static let dotGap: CGFloat = 6
    private static let tileSize: CGFloat = 44
    private static let tileShape = RoundedRectangle(cornerRadius: 13, style: .continuous)
    /// Jarak garis penghubung dari tepi ubin; cukup untuk tanda di sudut ubin.
    private static let lineGap: CGFloat = 10
    /// Lebar satu titik ticket beserta jaraknya, untuk menghitung berapa yang muat.
    private static let dotPitch: CGFloat = 44
    /// Jeda sebelum tahap berikutnya menyala.
    private static let handoff = 0.18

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
                    .liquidMarker(.horizontal) { $0.fill(Theme.coral) }
                    // Di belakang coral, supaya garisnya tertutup saat coral mengalir.
                    .background(alignment: .topLeading) { lines(column: (width - Self.barInset * 2) / count) }
                    .padding(.horizontal, Self.barInset)
                    .frame(width: width)
                    .animation(Theme.travel(reduceMotion), value: items)
                }
                .scrollIndicators(.hidden)
                // Tahap aktif digeser ke tengah setelah tata letak pertama, dan setiap
                // kali tahap aktifnya berpindah. Tahap yang dibuka lagi cukup terlihat utuh.
                .task(id: openedID ?? focusID) {
                    await Task.yield()
                    withAnimation(settled ? Theme.travel(reduceMotion) : nil) {
                        proxy.scrollTo(openedID ?? focusID, anchor: openedID == nil ? .center : nil)
                    }
                    settled = true
                }
            }
        }
        .frame(height: Self.height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Rel alur")
    }

    // MARK: - Satu tahap

    private func column(_ item: PipelineItem, width: CGFloat) -> some View {
        let isActive = item.id == activeID
        return VStack(spacing: 8) {
            tileButton(item, active: isActive)
                // Tahap berikutnya baru menyala setelah garisnya hampir penuh.
                .animation(Theme.relay(reduceMotion, after: isActive ? Self.handoff : 0), value: isActive)
            VStack(spacing: 2) {
                Text(item.name)
                    .font(.nail(13, weight(item, active: isActive)))
                    .foregroundStyle(nameColor(item, active: isActive))
                    .minimumScaleFactor(0.8)
                    .help(item.name)
                Text(worker(item))
                    .font(.nail(12))
                    .foregroundStyle(Theme.secondary)
            }
            .lineLimit(1)
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
            .onTapGesture { press(item, active: isActive) }
            dots(item, width: width)
        }
        .padding(.top, Self.topInset)
        // Area geser memotong isinya, jadi bayangan pil ticket diberi ruang di sini.
        .padding(.bottom, 8)
        .frame(width: width)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.name), \(worker(item)), \(item.status.label)")
        .accessibilityValue(dotsLabel(item))
        .accessibilityAddTraits(canPress(item, active: isActive) ? .isButton : [])
        .accessibilityAddTraits(item.id == openedID ? .isSelected : [])
        .accessibilityAction { press(item, active: isActive) }
    }

    private func canPress(_ item: PipelineItem, active: Bool) -> Bool {
        active ? openedID != nil : item.canReopen
    }

    private func press(_ item: PipelineItem, active: Bool) {
        guard canPress(item, active: active) else { return }
        if active { onClose() } else { onOpen(item.id) }
    }

    /// Selalu tombol, juga saat tidak bisa ditekan, supaya ubinnya tetap view yang sama
    /// ketika tahap aktif berubah menjadi selesai dan warnanya mengalir.
    private func tileButton(_ item: PipelineItem, active: Bool) -> some View {
        let reopens = item.canReopen && !active
        return Button { press(item, active: active) } label: { tile(item, active: active) }
            .buttonStyle(KitPressStyle(
                shape: Self.tileShape,
                depth: reopens ? (item.id == openedID ? .sunken : .raised) : .flat,
                amount: 0.5,
                fill: reopens ? Theme.knob : .clear))
            .disabled(!canPress(item, active: active))
            .focusable(canPress(item, active: active), interactions: .activate)
            .focused($focused, equals: item.id)
            .kitFocusRing(focused == item.id, Self.tileShape)
            .help(reopens ? "Buka lagi tahap \(item.name)" : "")
    }

    private func tile(_ item: PipelineItem, active: Bool) -> some View {
        let waiting = item.status == .notStarted && !active
        return Image(systemName: symbol(item))
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(active ? Theme.onCoral : (waiting ? Theme.secondary : Theme.text))
            .frame(width: Self.tileSize, height: Self.tileSize)
            .markerSpot(item.id, active, radius: 13)
            .background(active || item.canReopen ? Color.clear : (waiting ? Theme.base : Theme.knob), in: Self.tileShape)
            .overlay {
                if !active, !item.canReopen {
                    Self.tileShape.strokeBorder(
                        Theme.gutter.opacity(waiting ? 0.7 : 0.45),
                        style: StrokeStyle(lineWidth: 1, dash: waiting ? [4, 3] : []))
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if let mark = mark(item.status) {
                    corner(mark, fill: cornerColor(item))
                        .offset(x: 6, y: 6)
                }
            }
    }

    private func lines(column width: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(items.dropLast()) { item in
                line(filled: isPassed(item), length: width - Self.tileSize - Self.lineGap * 2)
                    .frame(width: width, height: Self.tileSize)
                    .offset(x: width / 2)
            }
        }
        .padding(.top, Self.topInset)
    }

    /// Garis ke tahap berikutnya; terisi dari kiri saat tahapnya lewat.
    private func line(filled: Bool, length: CGFloat) -> some View {
        Capsule()
            .fill(Theme.skeleton)
            .overlay {
                Capsule().fill(Theme.secondary)
                    .scaleEffect(x: filled ? 1 : 0, anchor: .leading)
                    .animation(Theme.relay(reduceMotion), value: filled)
            }
            .frame(width: max(0, length), height: 2)
    }

    /// Tanda status di sudut ubin, dengan tepi sewarna latar supaya terpisah dari ubinnya.
    private func corner(_ symbol: String, fill: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 8, weight: .bold))
            .foregroundStyle(Theme.base)
            .frame(width: 18, height: 18)
            .background(fill, in: Circle())
            .padding(2)
            .background(Theme.base, in: Circle())
    }

    private func cornerColor(_ item: PipelineItem) -> Color {
        if case .failed = item.status { return Theme.danger }
        return !isPassed(item) || item.status == .needsReview ? Theme.coralText : Theme.secondary
    }

    private func mark(_ status: StageStatus) -> String? {
        switch status {
        case .done: "checkmark"
        case .skipped: "forward.end.fill"
        case .needsReview: "pencil"
        case .waitingQuota: "hourglass"
        case .failed: "exclamationmark"
        case .notStarted, .running, .waitingOwner: nil
        }
    }

    private func isPassed(_ item: PipelineItem) -> Bool {
        switch item.status {
        case .done, .skipped, .needsReview: true
        default: false
        }
    }

    /// Yang mengerjakan tahapnya. Coba dikerjakan pemilik, bukan agent.
    private func worker(_ item: PipelineItem) -> String {
        stages.first { $0.id == item.id }?.kind == .tryOut ? "Anda" : item.agent.name
    }

    private func nameColor(_ item: PipelineItem, active: Bool) -> Color {
        if active { return Theme.coralText }
        return item.status == .notStarted ? Theme.secondary : Theme.text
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

    /// Titik ticket di bawah tahapnya. Yang tidak muat di kolomnya dilipat menjadi satu
    /// pil jumlah, supaya tulisan chip tidak terpotong dan tidak menabrak kolom sebelah.
    private func dots(_ item: PipelineItem, width: CGFloat) -> some View {
        let fits = max(1, Int((width + Self.dotGap) / Self.dotPitch))
        let total = item.dots.count + item.overflow
        // Kalau ada yang tidak muat, satu tempat disisakan untuk pil jumlahnya.
        let shown = total <= fits ? item.dots.count : max(0, fits - 1)
        let visible = item.dots.prefix(shown)
        let hidden = total - shown
        return HStack(spacing: Self.dotGap) {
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

    private func weight(_ item: PipelineItem, active: Bool) -> Font.Weight {
        if active || item.id == openedID { return .bold }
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

    private func symbol(_ item: PipelineItem) -> String {
        stages.first { $0.id == item.id }?.symbol ?? "play"
    }
}

extension Stage {
    /// Alur bawaan memakai simbol dari desain; tahap lain memakai simbol jenisnya.
    var symbol: String {
        switch id {
        case "brainstorm", "grill": "bubble.left.and.bubble.right"
        case "spec", "desain-ui", "cari-penyebab", "catat": "doc.text"
        case "ticket": "list.bullet.rectangle"
        case "develop": "chevron.left.forwardslash.chevron.right"
        case "test": "flask"
        case "review": "eye"
        case "coba": "play"
        default:
            switch kind {
            case .conversation: "bubble.left.and.bubble.right"
            case .document: "doc.text"
            case .ticketSplit: "list.bullet.rectangle"
            case .work: "chevron.left.forwardslash.chevron.right"
            case .check: "flask"
            case .tryOut: "play"
            }
        }
    }
}
