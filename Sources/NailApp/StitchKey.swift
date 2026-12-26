/// Kunci API Stitch di Keychain pemilik, bernama `nail-stitch`.
nonisolated enum StitchKey {
    private static let item = KeychainItem(service: "nail-stitch", lengths: 20...200)

    static func read() async -> String? { await item.read() }

    static func save(_ key: String) async -> Bool { await item.save(key) }

    static func isValid(_ key: String) -> Bool { item.isValid(key) }
}
