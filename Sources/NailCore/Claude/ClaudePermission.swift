import Foundation

/// Permintaan izin dari `claude --permission-prompt-tool stdio`. Bentuknya tidak ada di dokumentasi,
/// jadi contohnya disimpan di `izin-claude.jsonl` dan `ClaudeProbe` memeriksanya saat versi Claude berganti.
enum ClaudePermission {
    static let siteTool = "SandboxNetworkAccess"

    struct Request: Sendable, Equatable {
        let id: String
        /// Kosong untuk jenis permintaan yang tidak dikenal, yang selalu ditolak supaya Claude tidak menunggu selamanya.
        let tool: String
        /// JSON masukan alatnya, dikirim kembali apa adanya saat diizinkan.
        let input: Data
        let host: String?
    }

    enum Reply: Equatable { case ask(PermissionAsk), allow, deny(String) }

    static func parse(_ line: Data) -> Request? {
        guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              object["type"] as? String == "control_request", let id = object["request_id"] as? String else { return nil }
        let request = object["request"] as? [String: Any] ?? [:]
        let input = request["input"] as? [String: Any] ?? [:]
        let isTool = request["subtype"] as? String == "can_use_tool"
        return Request(id: id, tool: isTool ? request["tool_name"] as? String ?? "" : "",
                       input: (try? JSONSerialization.data(withJSONObject: input, options: .sortedKeys)) ?? Data("{}".utf8),
                       host: input["host"] as? String)
    }

    /// Hanya situs baru yang sampai ke pemilik. Claude juga bertanya untuk perintah yang tidak bisa ia nilai sebelum berjalan,
    /// misalnya perulangan. Perintah itu tetap berjalan di sandbox walau diizinkan, jadi tidak perlu ditolak.
    /// Perubahan file yang masih meminta izin berarti berada di luar batas.
    static func reply(to request: Request, sites: [String]) -> Reply {
        if request.tool == "Bash" {
            let input = (try? JSONSerialization.jsonObject(with: request.input)) as? [String: Any] ?? [:]
            let leaves = input["dangerouslyDisableSandbox"]
            return leaves == nil || leaves as? Bool == false ? .allow : .deny("Perintah selalu berjalan di sandbox. Ulangi tanpa mematikannya.")
        }
        // Aturan nama situs sama dengan yang dipakai profil.
        var profile = ProjectProfile()
        profile.sites = []
        guard request.tool == siteTool, let host = request.host, profile.allow(site: host), let site = profile.sites.first else {
            return .deny("Di luar batas ticket ini.")
        }
        return sites.contains { $0.lowercased() == site } ? .allow : .ask(.site(site))
    }

    /// Satu baris untuk stdin Claude, termasuk akhirannya.
    static func response(_ request: Request, allow: Bool, message: String) -> Data {
        let input = (try? JSONSerialization.jsonObject(with: request.input)) ?? [String: Any]()
        let answer: [String: Any] = allow ? ["behavior": "allow", "updatedInput": input] : ["behavior": "deny", "message": message]
        return jsonLine(["type": "control_response",
                         "response": ["subtype": "success", "request_id": request.id, "response": answer]])
    }

    /// Pesan pertama untuk `--input-format stream-json`.
    static func userMessage(_ text: String) -> Data {
        jsonLine(["type": "user", "message": ["role": "user", "content": text]])
    }

    private static func jsonLine(_ object: [String: Any]) -> Data {
        // Isinya selalu berasal dari JSON atau teks, jadi tidak bisa gagal.
        try! JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes]) + Data("\n".utf8)
    }
}

/// Izin satu giliran: yang masih menunggu pemilik, dan yang sudah dijawab. Situs yang sudah dijawab tidak ditanyakan lagi
/// sampai gilirannya selesai, karena satu `npm install` bisa membuka situs yang sama berkali-kali.
final class ClaudeAsks: @unchecked Sendable {
    private let lock = NSLock()
    private let sites: [String]
    private let write: @Sendable (Data) -> Void
    private var waiting: [UUID: (site: String, requests: [ClaudePermission.Request])] = [:]
    private var answers: [String: Bool] = [:]

    init(sites: [String], write: @escaping @Sendable (Data) -> Void) {
        self.sites = sites
        self.write = write
    }

    var isWaiting: Bool { lock.withLock { !waiting.isEmpty } }

    /// Yang perlu ditanyakan ke pemilik, atau nil kalau sudah dijawab sendiri.
    func receive(_ request: ClaudePermission.Request) -> (id: UUID, ask: PermissionAsk)? {
        lock.withLock {
            switch ClaudePermission.reply(to: request, sites: sites) {
            case .allow:
                write(ClaudePermission.response(request, allow: true, message: ""))
            case .deny(let message):
                write(ClaudePermission.response(request, allow: false, message: message))
            case .ask(let ask):
                if let answer = answers[ask.text] {
                    write(ClaudePermission.response(request, allow: answer, message: "Ditolak pemilik."))
                } else if let id = waiting.first(where: { $0.value.site == ask.text })?.key {
                    waiting[id]?.requests.append(request)
                } else {
                    let id = UUID()
                    waiting[id] = (ask.text, [request])
                    return (id, ask)
                }
            }
            return nil
        }
    }

    /// False kalau izin ini bukan milik giliran ini.
    func answer(_ id: UUID, allow: Bool) -> Bool {
        lock.withLock {
            guard let item = waiting.removeValue(forKey: id) else { return false }
            answers[item.site] = allow
            for request in item.requests { write(ClaudePermission.response(request, allow: allow, message: "Ditolak pemilik.")) }
            return true
        }
    }
}

/// Giliran yang sedang berjalan di satu adapter, untuk mengantar jawaban izin dan menghentikan prosesnya.
final class ClaudeTurns: @unchecked Sendable {
    private let lock = NSLock()
    private var turns: [UUID: (process: ManagedProcess, asks: ClaudeAsks?)] = [:]
    /// Dihentikan sebelum prosesnya sempat dibuat.
    private var stopped: Set<UUID> = []

    /// Proses yang sudah dihentikan lebih dulu tidak akan pernah mulai.
    func add(_ id: UUID, _ process: ManagedProcess, _ asks: ClaudeAsks?) {
        let isStopped = lock.withLock {
            turns[id] = (process, asks)
            return stopped.remove(id) != nil
        }
        if isStopped { process.stop() }
    }

    func remove(_ id: UUID) { lock.withLock { turns[id] = nil } }

    func stop(_ id: UUID) {
        let process = lock.withLock {
            if turns[id] == nil { stopped.insert(id) }
            return turns[id]?.process
        }
        process?.stop()
    }

    func answer(_ id: UUID, allow: Bool) {
        let all = lock.withLock { turns.values.compactMap(\.asks) }
        _ = all.first { $0.answer(id, allow: allow) }
    }
}
