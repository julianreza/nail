import Foundation

/// Tampilan terang atau gelap; `system` mengikuti pengaturan macOS.
public enum AppAppearance: String, CaseIterable, Sendable {
    case system, light, dark
}

/// Setelan app yang tersimpan. Nilai rusak atau di luar batas diganti nilai sah.
public struct AppSettings: Equatable, Sendable {
    /// Agen yang boleh bekerja bersamaan, dijepit ke `AgentSlots.range`.
    public var agentLimit: Int {
        didSet { agentLimit = Self.clamp(agentLimit) }
    }
    /// Cegah Mac tidur.
    public var keepsAwake: Bool

    /// Tahap Desain UI di pekerjaan baru dikerjakan Google Stitch.
    public var usesStitch: Bool

    public var appearance: AppAppearance

    public init(agentLimit: Int = 3, keepsAwake: Bool = true, usesStitch: Bool = false,
                appearance: AppAppearance = .system) {
        self.agentLimit = Self.clamp(agentLimit)
        self.keepsAwake = keepsAwake
        self.usesStitch = usesStitch
        self.appearance = appearance
    }

    public init(from defaults: UserDefaults) {
        let start = AppSettings()
        self.init(agentLimit: defaults.object(forKey: Key.agentLimit) as? Int ?? start.agentLimit,
                  keepsAwake: defaults.object(forKey: Key.keepsAwake) as? Bool ?? start.keepsAwake,
                  usesStitch: defaults.object(forKey: Key.usesStitch) as? Bool ?? start.usesStitch,
                  appearance: defaults.string(forKey: Key.appearance).flatMap(AppAppearance.init) ?? start.appearance)
    }

    public func save(to defaults: UserDefaults) {
        defaults.set(agentLimit, forKey: Key.agentLimit)
        defaults.set(keepsAwake, forKey: Key.keepsAwake)
        defaults.set(usesStitch, forKey: Key.usesStitch)
        defaults.set(appearance.rawValue, forKey: Key.appearance)
    }

    private enum Key {
        static let agentLimit = "agentLimit"
        static let keepsAwake = "keepsAwake"
        static let usesStitch = "usesStitch"
        static let appearance = "appearance"
    }

    private static func clamp(_ n: Int) -> Int {
        Swift.min(Swift.max(n, AgentSlots.range.lowerBound), AgentSlots.range.upperBound)
    }
}
