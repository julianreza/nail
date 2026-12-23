import SwiftUI

/// Satu baris perubahan: ikon, nama, dan besar perubahannya.
struct ChangeRow: Identifiable {
    let id: String
    let label: String
    let change: String
    var isGood = true
    var symbol: String

    init(_ id: String, _ label: String, _ change: String, good: Bool = true, symbol: String = "arrow.up") {
        self.id = id
        self.label = label
        self.change = change
        isGood = good
        self.symbol = symbol
    }
}

/// Ringkasan apa yang berubah sejak terakhir dilihat.
struct ChangeSummary: View {
    let title: String
    var period: String?
    let rows: [ChangeRow]

    init(title: String, period: String? = nil, rows: [ChangeRow]) {
        self.title = title
        self.period = period
        self.rows = rows
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title).font(.nail(14, .bold))
                Spacer(minLength: 12)
                if let period { Text(period).font(.nail(13)).foregroundStyle(Theme.secondary) }
            }
            .padding(.bottom, 4)
            ForEach(rows) { row in
                HStack(spacing: 12) {
                    ZStack {
                        Circle().fill(Theme.base).frame(width: 28, height: 28)
                        Image(systemName: row.symbol)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(row.isGood ? Theme.success : Theme.coralText)
                    }
                    .surface(Circle(), .sunken, amount: 0.6)
                    Text(row.label).font(.nail(14))
                    Spacer(minLength: 12)
                    Text(row.change)
                        .font(.nail(14, .bold))
                        .foregroundStyle(row.isGood ? Theme.success : Theme.coralText)
                }
                .frame(minHeight: 46)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }
}
