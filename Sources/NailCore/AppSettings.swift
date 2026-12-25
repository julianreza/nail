import Foundation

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

    public init(agentLimit: Int = 3, keepsAwake: Bool = true, usesStitch: Bool = false) {
        self.agentLimit = Self.clamp(agentLimit)
        self.keepsAwake = keepsAwake
        self.usesStitch = usesStitch
    }

    public init(from defaults: UserDefaults) {
        let start = AppSettings()
        self.init(agentLimit: defaults.object(forKey: Key.agentLimit) as? Int ?? start.agentLimit,
                  keepsAwake: defaults.object(forKey: Key.keepsAwake) as? Bool ?? start.keepsAwake,
                  usesStitch: defaults.object(forKey: Key.usesStitch) as? Bool ?? start.usesStitch)
    }

    public func save(to defaults: UserDefaults) {
        defaults.set(agentLimit, forKey: Key.agentLimit)
        defaults.set(keepsAwake, forKey: Key.keepsAwake)
        defaults.set(usesStitch, forKey: Key.usesStitch)
    }

    private enum Key {
        static let agentLimit = "agentLimit"
        static let keepsAwake = "keepsAwake"
        static let usesStitch = "usesStitch"
    }

    private static func clamp(_ n: Int) -> Int {
        Swift.min(Swift.max(n, AgentSlots.range.lowerBound), AgentSlots.range.upperBound)
    }
}
