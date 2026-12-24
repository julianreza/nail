import SwiftUI

/// Tanda status ticket. Selalu ada teks atau ikon, tidak hanya bayangan (spec bagian 10).
struct Badge: View {
    enum Tone {
        case neutral, running, waiting, success, danger
    }

    let text: String
    var tone: Tone = .neutral
    var symbol: String?

    init(_ text: String, tone: Tone = .neutral, symbol: String? = nil) {
        self.text = text
        self.tone = tone
        self.symbol = symbol
    }

    var body: some View {
        HStack(spacing: 6) {
            switch tone {
            case .running:
                Circle().fill(Theme.coral).frame(width: 8, height: 8)
            default:
                if let mark = symbol ?? defaultSymbol {
                    Image(systemName: mark).font(.system(size: 11, weight: .semibold))
                }
            }
            Text(text)
        }
        .font(.nail(12, .semibold))
        .foregroundStyle(foreground)
        .padding(.horizontal, 12)
        .frame(height: 28)
        .surface(Capsule(), tone == .waiting ? .flat : .sunken, amount: 0.6,
                 fill: tone == .waiting ? Theme.coral : .clear)
    }

    private var defaultSymbol: String? {
        switch tone {
        case .neutral: "clock"
        case .running: nil
        case .waiting: "bell.fill"
        case .success: "checkmark"
        case .danger: "exclamationmark"
        }
    }

    private var foreground: Color {
        switch tone {
        case .neutral: Theme.secondary
        case .running: Theme.coralText
        case .danger: Theme.danger
        case .waiting: Theme.onCoral
        case .success: Theme.success
        }
    }
}

/// Jumlah kecil di pil coral; dipakai untuk "Butuh Anda" dan jumlah ticket per tahap.
struct CountBadge: View {
    let count: Int
    var raised = true
    /// Lebih kecil, untuk menempel di sudut ikon.
    var small = false

    var body: some View {
        let height: CGFloat = small ? 18 : 24
        Text("\(count)")
            .font(.nail(small ? 10 : 12, .bold))
            .foregroundStyle(Theme.onCoral)
            .padding(.horizontal, small ? 5 : 7)
            .frame(minWidth: height, minHeight: height)
            .surface(RoundedRectangle(cornerRadius: height / 2, style: .continuous), .small(0.8),
                     fill: Theme.coral)
            .accessibilityLabel("\(count)")
    }
}

/// Pil id ticket, mis. T03. Coral kalau ticket itu yang butuh pemilik.
struct TicketTag: View {
    /// Tempat pilnya dipakai: pil biasa timbul, titik di rel alur duduk cekung di garisnya.
    enum Place {
        case pill, rail
    }

    let id: String
    var needsOwner = false
    var place: Place = .pill

    var body: some View {
        Text(id)
            .font(.nail(12, .bold))
            .foregroundStyle(needsOwner ? Theme.onCoral : (place == .rail ? Theme.secondary : Theme.text))
            .padding(.horizontal, 7)
            .frame(minWidth: place == .rail ? 36 : nil, minHeight: 24)
            .surface(RoundedRectangle(cornerRadius: 12, style: .continuous), depth, amount: 0.8,
                     fill: needsOwner ? Theme.coral : Theme.base)
    }

    private var depth: Depth {
        // Pil di galeri dan layar lain timbul kecil seperti komponen aslinya; titik di
        // rel alur duduk cekung, kecuali yang butuh pemilik: pil coral yang menonjol.
        if place == .pill { return .small(0.8) }
        return needsOwner ? .small(1.1) : .sunken
    }
}
