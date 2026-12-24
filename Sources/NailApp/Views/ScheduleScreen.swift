import NailCore
import SwiftUI

/// Jadwal: memilih pekerjaan, hari, dan jam mulainya.
struct ScheduleScreen: View {
    let model: AppModel

    @State private var day: Date
    @State private var time: String

    init(model: AppModel, now: Date = Date()) {
        self.model = model
        // Setelah 23.30 hari ini tidak punya jam lagi, jadi mulai dari besok.
        let calendar = Calendar(identifier: .gregorian)
        let today = Self.slots(on: now, now: now)
        let day = today.isEmpty ? calendar.date(byAdding: .day, value: 1, to: now) ?? now : now
        _day = State(initialValue: day)
        _time = State(initialValue: today.first ?? "00.00")
    }

    /// Jam setiap 30 menit; untuk hari ini hanya yang belum lewat.
    private static func slots(on day: Date, now: Date) -> [String] {
        let all = (0..<48).map { String(format: "%02d.%02d", $0 / 2, $0 % 2 * 30) }
        return all.filter { (date(day, $0) ?? now) > now }
    }

    private static func date(_ day: Date, _ time: String) -> Date? {
        let parts = time.split(separator: ".").compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        return Calendar(identifier: .gregorian).date(bySettingHour: parts[0], minute: parts[1], second: 0, of: day)
    }

    private var picked: [Schedulable] {
        model.schedulables.filter { model.schedulePicks.contains($0.id) }
    }

    /// Alasan Jadwalkan masih mati.
    private var blocker: String? {
        if model.schedulables.isEmpty { return "Belum ada pekerjaan yang bisa dijadwalkan." }
        if picked.isEmpty { return "Pilih pekerjaannya dulu." }
        guard let date = Self.date(day, time), date > Date() else { return "Waktu itu sudah lewat." }
        return nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                HStack(alignment: .top, spacing: 28) {
                    when.frame(width: 320)
                    VStack(alignment: .leading, spacing: 26) {
                        chooser
                        upcoming
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
            .padding(.top, 24)
            .padding(.leading, 20)
            .padding(.trailing, 32)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onChange(of: day) { _, day in
            let slots = Self.slots(on: day, now: Date())
            if !slots.contains(time), let first = slots.first { time = first }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Jadwal").font(.system(size: 28, weight: .bold)).tracking(-0.03)
                Text("Biarkan agent bekerja saat Anda istirahat").font(.nail(14)).foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 16)
            HStack(spacing: 14) {
                if let blocker {
                    Text(blocker).font(.nail(13)).foregroundStyle(Theme.secondary)
                }
                KitButton("Jadwalkan", role: .primary, symbol: "calendar.badge.plus") {
                    guard blocker == nil, let date = Self.date(day, time) else { return }
                    model.schedule(picked, at: date)
                }
                .disabled(blocker != nil)
            }
        }
    }

    private var when: some View {
        VStack(alignment: .leading, spacing: 24) {
            KitDatePicker(selection: $day)
            KitTimePicker(label: "Jam mulai", selection: $time,
                          options: Self.slots(on: day, now: Date()).map { KitOption($0, $0) })
        }
    }

    private var chooser: some View {
        let items = model.schedulables
        return VStack(alignment: .leading, spacing: 8) {
            Text("Pekerjaan yang dijadwalkan").font(.nail(16, .bold))
            if items.isEmpty {
                Text("Yang bisa dijadwalkan: pekerjaan yang belum dimulai, dan ticket yang menunggu kuota. Buat pekerjaan baru lalu pilih Jadwalkan.")
                    .font(.nail(13))
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                KitButton("Pekerjaan baru", symbol: "plus") { model.beginNewJob() }.padding(.top, 8)
            }
            ForEach(items) { item in
                KitCheckbox(title: item.title, detail: item.detail, isOn: Binding(
                    get: { model.schedulePicks.contains(item.id) },
                    set: { on in
                        if on { model.schedulePicks.insert(item.id) } else { model.schedulePicks.remove(item.id) }
                    }))
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
    }

    private var upcoming: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Terjadwal").font(.nail(16, .bold))
            if model.scheduled.isEmpty {
                Text("Belum ada jadwal.").font(.nail(13)).foregroundStyle(Theme.secondary)
            }
            ForEach(model.scheduled) { start in
                HStack(spacing: 14) {
                    KitAvatar(initials: "", size: 40, symbol: "clock").accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title(start)).font(.nail(14, .bold)).lineLimit(1)
                        Text(Clock.dayAndTime(start.at)).font(.nail(13)).foregroundStyle(Theme.secondary)
                    }
                    Spacer(minLength: 8)
                    IconButton(systemImage: "xmark", help: "Batalkan jadwal \(title(start))", size: 40) {
                        model.cancelSchedule(start)
                    }
                }
                .frame(minHeight: 56)
            }
            KitSeparator()
            KitSwitch("Cegah Mac tidur", detail: "Sampai pekerjaan terjadwal selesai", isOn: Binding(
                get: { model.keepsAwake },
                set: { model.keepsAwake = $0; model.updateSleep() }))
            Text("Jadwal berlaku selama Nail terbuka.").font(.nail(12)).foregroundStyle(Theme.secondary)
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
    }

    private func title(_ start: ScheduledStart) -> String {
        guard let job = model.runners.first(where: { $0.id == start.jobID })?.job else { return "Pekerjaan" }
        guard let id = start.ticketID else { return job.title }
        return "\(id) \(job.tickets.first { $0.id == id }?.title ?? "")"
    }
}
