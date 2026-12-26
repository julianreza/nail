import CryptoKit
import Foundation
import NailCloud

/// Satu rahasia di Keychain pemilik, dikenali dari nama `service`.
///
/// Dibaca lewat `/usr/bin/security`, yang juga menyimpannya. Tanda tangan app berubah di setiap
/// build, jadi membaca langsung akan memunculkan izin Keychain setiap kali app dibangun ulang.
nonisolated struct KeychainItem: SessionStore {
    /// Refresh token Supabase milik app yang dibuka biasa.
    static let supabase = KeychainItem(service: "nail-supabase")

    /// Untuk `--data`, satu item per folder. Login yang dipakai bersama membuat database kedua
    /// menandai semua baris milik database pertama sebagai terhapus.
    static func supabaseTrial(for folder: URL) -> KeychainItem {
        let hash = SHA256.hash(data: Data(folder.standardizedFileURL.path.utf8))
        return KeychainItem(service: "nail-supabase-uji-" + hash.prefix(8).map { String(format: "%02x", $0) }.joined())
    }

    let service: String
    var lengths = 8...1000

    func read() async -> String? {
        let output = await Self.security(["find-generic-password", "-s", service, "-w"])
        return output.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// Nilainya dikirim lewat masukan `security -i`, supaya tidak terlihat di daftar proses.
    func save(_ value: String) async -> Bool {
        guard isValid(value) else { return false }
        _ = await Self.security(["-i"], input: "add-generic-password -U -a \"\(NSUserName())\" -s \(service) -w \(value)\n")
        return await read() == value
    }

    func delete() async {
        _ = await Self.security(["delete-generic-password", "-s", service])
    }

    /// Hanya huruf, angka, dan tanda yang dipakai kunci dan token, jadi aman sebagai satu argumen.
    func isValid(_ value: String) -> Bool {
        lengths.contains(value.count) && value.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "-_.".contains($0)) }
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
