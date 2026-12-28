import Foundation
import Testing
@testable import NailCore

/// Tempat simpan sementara; dihapus setelah tes.
private func withDefaults(_ body: (UserDefaults) -> Void) {
    // Nama berupa path: berkasnya jatuh di folder sementara, bukan di ~/Library/Preferences.
    let name = FileManager.default.temporaryDirectory.appending(path: "nail-tes-\(UUID().uuidString)").path
    let defaults = UserDefaults(suiteName: name)!
    defer {
        defaults.removePersistentDomain(forName: name)
        try? FileManager.default.removeItem(atPath: name + ".plist")
    }
    body(defaults)
}

@Test func emptyDefaultsGiveTheStartingSettings() {
    withDefaults { #expect(AppSettings(from: $0) == AppSettings(agentLimit: 3, keepsAwake: true)) }
}

@Test func savedSettingsComeBack() {
    withDefaults {
        AppSettings(agentLimit: 6, keepsAwake: false).save(to: $0)
        #expect(AppSettings(from: $0) == AppSettings(agentLimit: 6, keepsAwake: false))
    }
}

@Test func brokenOrOutOfRangeValuesBecomeValid() {
    withDefaults {
        $0.set("banyak", forKey: "agentLimit")
        $0.set("mungkin", forKey: "keepsAwake")
        #expect(AppSettings(from: $0) == AppSettings())
        $0.set(99, forKey: "agentLimit")
        #expect(AppSettings(from: $0).agentLimit == 8)
        $0.set(-4, forKey: "agentLimit")
        #expect(AppSettings(from: $0).agentLimit == 1)
    }
}

@Test func changingTheLimitStaysInRange() {
    var settings = AppSettings()
    settings.agentLimit = 12
    #expect(settings.agentLimit == 8)
}

@Test func appearanceFollowsTheSystemUntilChosen() {
    withDefaults {
        #expect(AppSettings(from: $0).appearance == .system)
        AppSettings(appearance: .dark).save(to: $0)
        #expect(AppSettings(from: $0).appearance == .dark)
        $0.set("ungu", forKey: "appearance")
        #expect(AppSettings(from: $0).appearance == .system)
    }
}
