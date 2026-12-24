import Foundation

/// Penulisan waktu yang sama di Dashboard, Linimasa, Jadwal, dan log aktivitas.
enum Clock {
    private static let locale = Locale(identifier: "id_ID")

    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateFormat = format
        return formatter
    }

    private static let hour = formatter("HH.mm")
    private static let weekday = formatter("EEE d")
    private static let long = formatter("EEEE d MMMM")
    private static let full = formatter("EEEE d MMMM, HH.mm")

    static func time(_ date: Date) -> String { hour.string(from: date) }
    static func day(_ date: Date) -> String { weekday.string(from: date) }
    static func date(_ date: Date) -> String { long.string(from: date) }
    static func dayAndTime(_ date: Date) -> String { full.string(from: date) }

    /// "8 dtk", "12 mnt", "1 j 5 mnt".
    static func duration(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds).rounded())
        if total < 1 { return "< 1 dtk" }
        if total < 60 { return "\(total) dtk" }
        let minutes = total / 60
        if minutes < 60 { return "\(minutes) mnt" }
        return minutes % 60 == 0 ? "\(minutes / 60) j" : "\(minutes / 60) j \(minutes % 60) mnt"
    }
}
