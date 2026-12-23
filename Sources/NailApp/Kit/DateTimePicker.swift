import SwiftUI

/// Pemilih tanggal: satu bulan penuh, hari ini ditandai titik coral.
struct KitDatePicker: View {
    @Binding var selection: Date
    var calendar = Calendar(identifier: .gregorian)

    @State private var month: Date

    init(selection: Binding<Date>, calendar: Calendar = Calendar(identifier: .gregorian)) {
        self._selection = selection
        self.calendar = calendar
        self._month = State(initialValue: selection.wrappedValue)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text(monthTitle).font(.nail(15, .bold))
                Spacer(minLength: 8)
                IconButton(systemImage: "chevron.left", help: "Bulan sebelumnya", look: .raised, size: 40) {
                    shift(-1)
                }
                IconButton(systemImage: "chevron.right", help: "Bulan berikutnya", look: .raised, size: 40) {
                    shift(1)
                }
            }
            weekdayRow
            grid
            Text("Dipilih \(selectedTitle)")
                .font(.nail(13))
                .foregroundStyle(Theme.secondary)
                .padding(.top, 12)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    private var weekdayRow: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
            ForEach(weekdays, id: \.self) { name in
                Text(name).font(.nail(12)).foregroundStyle(Theme.secondary)
            }
        }
        .padding(.top, 12)
        .padding(.bottom, 4)
    }

    private var grid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 4) {
            ForEach(days, id: \.self) { day in
                dayCell(day)
            }
        }
    }

    private func dayCell(_ day: Date) -> some View {
        let selected = calendar.isDate(day, inSameDayAs: selection)
        let today = calendar.isDateInToday(day)
        let inMonth = calendar.isDate(day, equalTo: month, toGranularity: .month)
        return Button {
            selection = day
        } label: {
            Text("\(calendar.component(.day, from: day))")
                .font(.nail(14, .medium))
                .foregroundStyle(inMonth ? Theme.text : Theme.secondary)
                .frame(width: 38, height: 38)
                .surface(Circle(), selected ? .raised : .flat, amount: 0.6,
                         fill: selected ? Theme.knob : .clear)
                .overlay(alignment: .bottom) {
                    if today {
                        Circle().fill(Theme.coralText).frame(width: 5, height: 5).padding(.bottom, 2)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(dayTitle(day))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func shift(_ months: Int) {
        month = calendar.date(byAdding: .month, value: months, to: month) ?? month
    }

    private var monthTitle: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "id_ID")
        formatter.dateFormat = "LLLL yyyy"
        return formatter.string(from: month).capitalized(with: Locale(identifier: "id_ID"))
    }

    private var selectedTitle: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "id_ID")
        formatter.dateFormat = "d MMMM"
        return formatter.string(from: selection)
    }

    private func dayTitle(_ day: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "id_ID")
        formatter.dateFormat = "d MMMM yyyy"
        return formatter.string(from: day)
    }

    private var weekdays: [String] { ["Sen", "Sel", "Rab", "Kam", "Jum", "Sab", "Min"] }

    /// Enam minggu penuh, mulai Senin, termasuk hari dari bulan sebelah.
    private var days: [Date] {
        var calendar = self.calendar
        calendar.firstWeekday = 2
        guard let interval = calendar.dateInterval(of: .month, for: month),
              let firstWeek = calendar.dateInterval(of: .weekOfMonth, for: interval.start) else { return [] }
        return (0..<42).compactMap { calendar.date(byAdding: .day, value: $0, to: firstWeek.start) }
    }
}

/// Pemilih jam: daftar waktu yang bisa digeser, dengan satu waktu terpilih.
struct KitTimePicker: View {
    let label: String
    @Binding var selection: String
    let options: [KitOption]
    var symbol = "clock"

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(.nail(13)).foregroundStyle(Theme.secondary)
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.secondary)
                Text(selection).font(.nail(14, .semibold))
            }
            .padding(.bottom, 4)
            KitScrollArea(height: 204, label: label) {
                ForEach(options) { option in
                    Button {
                        selection = option.name
                    } label: {
                        HStack(spacing: 12) {
                            Text(option.name).font(.nail(14, option.name == selection ? .semibold : .regular))
                            Spacer(minLength: 12)
                            if let detail = option.detail {
                                Text(detail).font(.nail(12)).foregroundStyle(Theme.secondary)
                            }
                        }
                        .foregroundStyle(Theme.text)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 40, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: 240)
        }
    }
}
