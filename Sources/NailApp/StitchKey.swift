import Foundation

/// Kunci API Stitch di Keychain pemilik, bernama `nail-stitch`.
///
/// Dibaca lewat `/usr/bin/security`, yang juga menyimpannya. Tanda tangan app berubah di setiap
/// build, jadi membaca langsung akan memunculkan izin Keychain setiap kali app dibangun ulang.
nonisolated enum StitchKey {
    private static let service = "nail-stitch"

    static func read() async -> String? {
        let output = await security(["find-generic-password", "-s", service, "-w"])
        return output.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// Kunci dikirim lewat masukan `security -i`, supaya tidak terlihat di daftar proses.
    static func save(_ key: String) async -> Bool {
        guard isValid(key) else { return false }
        _ = await security(["-i"], input: "add-generic-password -U -a \"\(NSUserName())\" -s \(service) -w \(key)\n")
        return await read() == key
    }

    /// Hanya huruf, angka, dan tanda yang dipakai kunci Google, jadi aman sebagai satu argumen.
    static func isValid(_ key: String) -> Bool {
        (20...200).contains(key.count) && key.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "-_.".contains($0)) }
    }

    @concurrent private static func security(_ arguments: [String], input: String? = nil) async -> String? {
        let process = Process(), output = Pipe(), stdin = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/security")
        process.arguments = arguments
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.standardInput = stdin
        guard (try? process.run()) != nil else { return nil }
        if let input { try? stdin.fileHandleForWriting.write(contentsOf: Data(input.utf8)) }
        try? stdin.fileHandleForWriting.close()
        let data = (try? output.fileHandleForReading.readToEnd()) ?? Data()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
