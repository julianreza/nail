import Foundation

public struct ProcessResult: Sendable, Equatable {
    public let status: Int32
    /// stdout dan stderr digabung, paling banyak 200 KB terakhir.
    public let output: String
    public let timedOut: Bool
    public var succeeded: Bool { status == 0 && !timedOut }
}

/// Pengenal proses yang bisa disimpan. Nomor proses dipakai ulang oleh sistem, jadi waktu mulainya ikut dicatat.
public struct ProcessMark: Codable, Sendable, Hashable {
    public let pid: Int32
    public let startedAt: Date
    /// Isi `NAIL_TURN` di lingkungan proses itu dan semua keturunannya. Nil di catatan tanpa penanda.
    public var marker: String?

    static let variable = "NAIL_TURN"

    public init(pid: Int32, startedAt: Date, marker: String? = nil) {
        (self.pid, self.startedAt, self.marker) = (pid, startedAt, marker)
    }
}

/// Satu proses beserta anaknya. Bisa dihentikan dari thread mana pun, juga sebelum sempat mulai.
public final class ManagedProcess: @unchecked Sendable {
    private enum Phase { case waiting, running, ended(ProcessResult) }

    private let executable: URL
    private let arguments: [String]
    private let directory: URL
    private let environment: [String: String]
    private let marker = UUID().uuidString

    /// `stop()` bisa dipanggil dari `onCancel`, selagi Swift memegang kunci Task-nya. Melanjutkan continuation butuh kunci
    /// yang sama, jadi itu dan kode luar lain tidak pernah dijalankan dengan `lock` dipegang.
    private let lock = NSLock()
    // Semua di bawah ini dijaga `lock`.
    private var phase = Phase.waiting
    private var mark: ProcessMark?
    private var isStopped = false
    private var isExpired = false
    /// Isi grupnya saat proses utamanya selesai, beserta waktu mulainya.
    private var leftBehind: [Int32: Date] = [:]
    private var input: Int32?
    private var waiters: [CheckedContinuation<ProcessResult, Never>] = []

    /// Menulis ke pipe bisa menunggu pembacanya, jadi tidak dilakukan di thread pemanggil.
    private let writer = DispatchQueue(label: "nail.process.input")

    public init(_ executable: URL, _ arguments: [String], in directory: URL, environment: [String: String]) {
        self.executable = executable
        self.arguments = arguments
        self.directory = directory
        self.environment = environment.merging([ProcessMark.variable: marker]) { $1 }
    }

    // MARK: Menjalankan

    /// Kembali setelah proses berjalan. `onLine` menerima baris tanpa akhirannya, berurutan, dan selesai sebelum `wait()` kembali.
    /// Baris stderr ikut ke `onLine`, kecuali `onErrorLine` diisi.
    /// Melempar `CancellationError` kalau sudah dihentikan lebih dulu.
    public func start(onLine: @escaping @Sendable (Data) -> Void,
                      onErrorLine: (@Sendable (Data) -> Void)? = nil) throws -> ProcessMark {
        var afterUnlock = {}
        defer { afterUnlock() }
        lock.lock(); defer { lock.unlock() }
        guard !isStopped else { throw CancellationError() }
        guard case .waiting = phase else { throw POSIXError(.EALREADY) }
        let child: Spawned
        do {
            child = try Spawned(executable, arguments, in: directory, environment: environment,
                                separateErrors: onErrorLine != nil)
        } catch {
            afterUnlock = end(ProcessResult(status: 127, output: "", timedOut: false))
            throw error
        }
        // Prosesnya belum diambil hasilnya, jadi nomornya pasti masih miliknya walaupun sudah selesai.
        let started = ProcessTable.read()[child.pid]?.startedAt ?? Date()
        let mark = ProcessMark(pid: child.pid, startedAt: started, marker: marker)
        self.mark = mark
        input = child.input
        phase = .running
        var streams = [LineStream(child.output, onLine)]
        if let errors = child.errors, let onErrorLine { streams.append(LineStream(errors, onErrorLine)) }
        afterUnlock = { [streams] in Thread.detachNewThread { self.follow(mark.pid, streams) } }
        return mark
    }

    /// Mengirim ke stdin apa adanya; akhiran baris ditambahkan pemanggil. Aman kalau prosesnya sudah mati.
    public func write(_ line: Data) {
        writer.async { [self] in
            guard let input = lock.withLock({ input }) else { return }
            line.withUnsafeBytes { bytes in
                var sent = 0
                while sent < bytes.count, isRunning {
                    let count = systemWrite(input, bytes.baseAddress! + sent, bytes.count - sent)
                    if count >= 0 { sent += count; continue }
                    if errno == EINTR { continue }
                    guard errno == EAGAIN else { return }
                    var waiting = pollfd(fd: input, events: Int16(POLLOUT), revents: 0)
                    poll(&waiting, 1, 200)
                }
            }
        }
    }

    public func closeInput() {
        writer.async { [self] in
            let open = lock.withLock { defer { input = nil }; return input }
            if let open { close(open) }
        }
    }

    /// Menunggu proses utamanya selesai. Anak yang ditinggalkannya tidak ditunggu.
    public func wait() async -> ProcessResult {
        await withCheckedContinuation { continuation in
            let ended: ProcessResult? = lock.withLock {
                if case .ended(let result) = phase { return result }
                waiters.append(continuation)
                return nil
            }
            if let ended { continuation.resume(returning: ended) }
        }
    }

    /// Seperti `wait()`, tetapi menghentikan prosesnya kalau melewati batas.
    func wait(timeout: Duration?) async -> ProcessResult {
        guard let timeout else { return await wait() }
        let timer = Task {
            try await Task.sleep(for: timeout)
            lock.withLock { if case .running = phase, !isStopped { isExpired = true } }
            stop()
        }
        defer { timer.cancel() }
        return await wait()
    }

    /// Menjalankan sampai selesai tanpa masukan. Membatalkan Task-nya menghentikan prosesnya.
    public static func run(_ executable: URL, _ arguments: [String], in directory: URL,
                           environment: [String: String], timeout: Duration?) async -> ProcessResult {
        let process = ManagedProcess(executable, arguments, in: directory, environment: environment)
        return await withTaskCancellationHandler {
            // Yang gagal mulai sudah tercatat sebagai hasilnya.
            _ = try? process.start { _ in }
            process.closeInput()
            return await process.wait(timeout: timeout)
        } onCancel: {
            process.stop()
        }
    }

    // MARK: Menghentikan

    /// Menghentikan proses dan semua keturunannya. Boleh dipanggil berkali-kali, juga sebelum mulai
    /// atau setelah proses utamanya selesai: yang ditinggalkannya ikut dihentikan.
    ///
    /// Anak yang sudah lepas dari induk dan grupnya, seperti `server &` dari shell yang sudah selesai, dikenali dari
    /// penandanya. macOS menyembunyikan lingkungan program bawaannya (`/bin`, `/usr/bin`), jadi untuk itu tidak berlaku.
    public func stop() {
        var afterUnlock = {}
        defer { afterUnlock() }
        lock.lock(); defer { lock.unlock() }
        guard !isStopped else { return }
        isStopped = true
        guard let mark else {
            if case .waiting = phase { afterUnlock = end(ProcessResult(status: 128 + SIGTERM, output: "", timedOut: false)) }
            return
        }
        // Dicatat sebelum sinyal pertama: setelah induknya mati, anak di grup lain tidak bisa ditelusuri lagi.
        var known = leftBehind
        if isRunningLocked { known[mark.pid] = mark.startedAt }
        let family = ProcessTable.read().family(known: known, group: isRunningLocked ? mark.pid : nil, marker: mark.marker)
        signalGroup(SIGTERM)
        for pid in family.keys { kill(pid, SIGTERM) }
        Self.enforcer.asyncAfter(deadline: .now() + Self.patience) { [self] in
            lock.lock(); defer { lock.unlock() }
            let rest = ProcessTable.read().family(known: family, group: isRunningLocked ? mark.pid : nil, marker: mark.marker)
            signalGroup(SIGKILL)
            for pid in rest.keys { kill(pid, SIGKILL) }
        }
    }

    /// Menghentikan yang tertinggal setelah Nail mati: proses utamanya kalau waktu mulainya masih cocok,
    /// semua yang membawa penandanya, dan keturunan mereka.
    public static func stopLeftover(_ mark: ProcessMark) {
        let table = ProcessTable.read()
        let family = table.family(known: [mark.pid: mark.startedAt], group: table.isRunning(mark) ? mark.pid : nil,
                                  marker: mark.marker)
        guard !family.isEmpty else { return }
        for pid in family.keys { kill(pid, SIGTERM) }
        enforcer.asyncAfter(deadline: .now() + patience) {
            for pid in ProcessTable.read().family(known: family, group: nil, marker: mark.marker).keys { kill(pid, SIGKILL) }
        }
    }

    /// Yang mengabaikan permintaan berhenti dimatikan paksa setelah ini.
    private static let patience: DispatchTimeInterval = .seconds(3)
    /// Antrean sendiri: antrean umum bisa tersendat saat Mac sibuk, dan penghentian paksa tidak boleh ikut menunggu.
    private static let enforcer = DispatchQueue(label: "nail.process.enforcer", qos: .userInitiated)

    /// Hanya selama proses utamanya belum diambil hasilnya; setelah itu nomor grupnya bisa menjadi milik orang lain.
    private func signalGroup(_ signal: Int32) {
        if isRunningLocked, let mark { kill(-mark.pid, signal) }
    }

    // MARK: Mengikuti sampai selesai

    private var isRunning: Bool { lock.withLock { isRunningLocked } }

    /// Dibaca dengan `lock` dipegang.
    private var isRunningLocked: Bool { if case .running = phase { true } else { false } }

    /// Membaca semua keluaran, lalu mengambil hasilnya. Berjalan di thread sendiri selama prosesnya hidup.
    private func follow(_ pid: Int32, _ streams: [LineStream]) {
        var tail = OutputTail()
        var open = streams
        var lastCheck = ContinuousClock.now
        var exitedAt: ContinuousClock.Instant?
        while !open.isEmpty {
            var waiting = open.map { pollfd(fd: $0.descriptor, events: Int16(POLLIN), revents: 0) }
            let ready = poll(&waiting, nfds_t(waiting.count), exitedAt == nil ? 500 : 0)
            if ready > 0 {
                for (stream, state) in zip(open, waiting) where state.revents != 0 {
                    if let data = stream.read() { tail.append(data) } else { stream.finish() }
                }
                open.removeAll(where: \.isFinished)
            }
            // Anak yang ditinggalkan bisa menahan pipe tetap terbuka, jadi akhir proses utamanya diperiksa sendiri.
            let now = ContinuousClock.now
            if let exitedAt {
                if ready == 0 || now - exitedAt > .seconds(1) { break }
            } else if now - lastCheck >= .milliseconds(500) {
                lastCheck = now
                if hasExited(pid, waiting: false) { exitedAt = now }
            }
        }
        for stream in open { stream.finish() }
        _ = hasExited(pid, waiting: true)

        var afterUnlock = {}
        defer { closeInput(); afterUnlock() }
        lock.lock(); defer { lock.unlock() }
        // Selama hasilnya belum diambil, nomor grupnya pasti masih miliknya.
        if !isStopped, kill(-pid, 0) == 0 {
            leftBehind = ProcessTable.read().family(known: [:], group: pid, marker: nil)
        }
        var status: Int32 = 0
        while waitpid(pid, &status, 0) == -1, errno == EINTR {}
        let signal = status & 0x7f
        afterUnlock = end(ProcessResult(status: signal == 0 ? (status >> 8) & 0xff : 128 + signal, output: tail.text, timedOut: isExpired))
    }

    /// Memeriksa tanpa mengambil hasilnya, supaya nomor prosesnya tidak dipakai ulang sebelum `lock` dipegang.
    private func hasExited(_ pid: Int32, waiting: Bool) -> Bool {
        var info = siginfo_t()
        let options = WEXITED | WNOWAIT | (waiting ? 0 : WNOHANG)
        while waitid(P_PID, id_t(pid), &info, options) == -1 {
            if errno != EINTR { return true }
        }
        return info.si_signo == SIGCHLD
    }

    /// Dipanggil dengan `lock` dipegang. Yang dikembalikan melanjutkan semua penunggunya, dan dijalankan setelah `lock` dilepas.
    private func end(_ result: ProcessResult) -> () -> Void {
        phase = .ended(result)
        defer { waiters = [] }
        return { [waiters] in for waiter in waiters { waiter.resume(returning: result) } }
    }
}

private func systemWrite(_ descriptor: Int32, _ bytes: UnsafeRawPointer, _ count: Int) -> Int {
    write(descriptor, bytes, count)
}

// MARK: - Keluaran

/// Memecah satu pipe menjadi baris. Hanya dipakai thread pembaca.
private final class LineStream: @unchecked Sendable {
    let descriptor: Int32
    private(set) var isFinished = false
    private var rest = Data()
    private let onLine: @Sendable (Data) -> Void

    init(_ descriptor: Int32, _ onLine: @escaping @Sendable (Data) -> Void) {
        self.descriptor = descriptor
        self.onLine = onLine
    }

    /// Nil di akhir pipe.
    func read() -> Data? {
        guard let data = readChunk(descriptor) else { return nil }
        var pieces = data.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
        let last = pieces.removeLast()
        for piece in pieces {
            onLine(rest + piece)
            rest = Data()
        }
        rest += last
        return data
    }

    func finish() {
        isFinished = true
        close(descriptor)
        if !rest.isEmpty { onLine(rest) }
    }
}

/// Bagian akhir keluaran, supaya log panjang tidak memenuhi memori.
private struct OutputTail {
    private static let limit = 200_000
    private var data = Data()

    mutating func append(_ more: Data) {
        data += more
        if data.count > 2 * Self.limit { data = Data(data.suffix(Self.limit)) }
    }

    var text: String {
        // Potongannya tidak boleh dimulai di tengah huruf.
        func cut(_ bytes: some Collection<UInt8>) -> String {
            String(decoding: bytes.drop { $0 & 0xC0 == 0x80 }, as: UTF8.self)
        }
        let text = cut(data.suffix(Self.limit))
        // Byte yang bukan UTF-8 menjadi lebih panjang setelah diterjemahkan.
        return text.utf8.count <= Self.limit ? text : cut(Array(text.utf8).suffix(Self.limit))
    }
}

/// Memblokir sampai ada data. Nil di akhir pipe.
private func readChunk(_ descriptor: Int32) -> Data? {
    var buffer = [UInt8](repeating: 0, count: 65_536)
    var count = read(descriptor, &buffer, buffer.count)
    while count == -1, errno == EINTR { count = read(descriptor, &buffer, buffer.count) }
    return count > 0 ? Data(buffer[..<count]) : nil
}

// MARK: - Daftar proses

/// Semua proses di komputer ini pada satu saat. `stop()` bisa dipanggil dari main thread, jadi di macOS dibaca langsung
/// dari kernel, bukan dengan menjalankan `ps`.
private struct ProcessTable {
    struct Row { let parent, group: Int32; let startedAt: Date }
    private var rows: [Int32: Row] = [:]

    subscript(pid: Int32) -> Row? { rows[pid] }

    #if canImport(Darwin)
    /// Kosong kalau gagal dibaca. Grup prosesnya tetap bisa dihentikan tanpa daftar ini.
    static func read() -> ProcessTable {
        var table = ProcessTable()
        var name = [CTL_KERN, KERN_PROC, KERN_PROC_ALL]
        let stride = MemoryLayout<kinfo_proc>.stride
        var size = 0
        // Jumlahnya bisa bertambah di antara dua panggilan, jadi diberi ruang lebih dan diulang.
        for _ in 0..<5 {
            guard sysctl(&name, 3, nil, &size, nil, 0) == 0 else { return table }
            var list = [kinfo_proc](repeating: kinfo_proc(), count: size / stride + 64)
            size = list.count * stride
            guard sysctl(&name, 3, &list, &size, nil, 0) == 0 else {
                if errno == ENOMEM { continue }
                return table
            }
            for item in list.prefix(size / stride) {
                let start = item.kp_proc.p_un.__p_starttime
                table.rows[item.kp_proc.p_pid] = Row(
                    parent: item.kp_eproc.e_ppid, group: item.kp_eproc.e_pgid,
                    startedAt: Date(timeIntervalSince1970: Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000))
            }
            return table
        }
        return table
    }
    #else
    /// Kosong kalau `ps` tidak ada. Grup prosesnya tetap bisa dihentikan tanpa daftar ini.
    static func read() -> ProcessTable {
        var table = ProcessTable()
        // Waktu dicetak dalam UTC supaya tetap cocok setelah zona waktu Mac berganti.
        guard let child = try? Spawned(URL(fileURLWithPath: "/bin/ps"), ["-axo", "pid=,ppid=,pgid=,lstart="],
                                       in: URL(fileURLWithPath: "/"), environment: ["LC_ALL": "C", "TZ": "UTC0"],
                                       separateErrors: false) else { return table }
        close(child.input)
        var output = Data()
        while let data = readChunk(child.output) { output += data }
        close(child.output)
        while waitpid(child.pid, nil, 0) == -1, errno == EINTR {}
        for line in String(decoding: output, as: UTF8.self).split(separator: "\n") {
            let fields = line.split(separator: " ")
            guard fields.count == 8, let pid = Int32(fields[0]), let parent = Int32(fields[1]), let group = Int32(fields[2]),
                  let startedAt = date(fields[3...]) else { continue }
            table.rows[pid] = Row(parent: parent, group: group, startedAt: startedAt)
        }
        return table
    }

    /// Bentuknya selalu "Mon Dec 28 21:50:40 2026" dengan `LC_ALL=C`.
    private static func date(_ fields: ArraySlice<Substring>) -> Date? {
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let parts = Array(fields), clock = parts[3].split(separator: ":").compactMap { Int32($0) }
        guard let month = months.firstIndex(of: String(parts[1])), let day = Int32(parts[2]),
              clock.count == 3, let year = Int32(parts[4]) else { return nil }
        var time = tm()
        time.tm_year = year - 1900
        time.tm_mon = Int32(month)
        time.tm_mday = day
        (time.tm_hour, time.tm_min, time.tm_sec) = (clock[0], clock[1], clock[2])
        return Date(timeIntervalSince1970: TimeInterval(timegm(&time)))
    }
    #endif

    /// `ps` di Linux menghitung waktu mulai dari jam nyala, jadi bisa bergeser satu detik.
    private func matches(_ pid: Int32, _ startedAt: Date) -> Bool {
        rows[pid].map { abs($0.startedAt.timeIntervalSince(startedAt)) <= 1 } ?? false
    }

    func isRunning(_ mark: ProcessMark) -> Bool { matches(mark.pid, mark.startedAt) }

    /// Yang masih hidup dari `known`, seisi `group`, yang membawa `marker`, dan semua keturunan mereka.
    /// `group` hanya boleh diisi selama proses utamanya masih ada, supaya bukan grup lain dengan nomor yang sama.
    func family(known: [Int32: Date], group: Int32?, marker: String?) -> [Int32: Date] {
        let marked = marker.map { Self.pids(rows.keys, carrying: "\(ProcessMark.variable)=\($0)") } ?? []
        var children: [Int32: [Int32]] = [:]
        for (pid, row) in rows { children[row.parent, default: []].append(pid) }
        var family: [Int32: Date] = [:]
        var next = rows.filter { pid, row in
            row.group == group || marked.contains(pid) || known[pid].map { matches(pid, $0) } == true
        }.map(\.key)
        while let pid = next.popLast() {
            guard family[pid] == nil, let row = rows[pid] else { continue }
            family[pid] = row.startedAt
            next += children[pid] ?? []
        }
        return family
    }

    /// Proses yang lingkungannya berisi `entry` persis. Lingkungan bisa berisi rahasia, jadi tidak pernah disimpan atau dicatat.
    private static func pids(_ pids: some Sequence<Int32>, carrying entry: String) -> Set<Int32> {
        let entry = Array(entry.utf8)
        #if canImport(Darwin)
        var limit: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.argmax", &limit, &size, nil, 0) == 0 else { return [] }
        var buffer = [UInt8](repeating: 0, count: Int(limit))
        return Set(pids.filter { pid in
            var name = [CTL_KERN, KERN_PROCARGS2, pid]
            var count = buffer.count
            // Gagal untuk proses pengguna lain dan yang sudah selesai.
            guard sysctl(&name, 3, &buffer, &count, nil, 0) == 0 else { return false }
            // Hampir semua proses tidak memuatnya sama sekali, jadi hanya yang memuatnya yang diurai.
            guard memmem(buffer, count, entry, entry.count) != nil else { return false }
            return environment(in: buffer[..<count]).contains { $0.elementsEqual(entry) }
        })
        #else
        return Set(pids.filter { pid in
            guard let data = FileManager.default.contents(atPath: "/proc/\(pid)/environ") else { return false }
            return data.split(separator: 0).contains { $0.elementsEqual(entry) }
        })
        #endif
    }

    #if canImport(Darwin)
    /// Susunan KERN_PROCARGS2: jumlah argumen, path program, byte nol, semua argumen, lalu lingkungan.
    /// Argumennya dilewati menurut jumlahnya, supaya teks di sana tidak dikira lingkungan.
    private static func environment(in bytes: ArraySlice<UInt8>) -> [ArraySlice<UInt8>] {
        let header = MemoryLayout<Int32>.size
        guard bytes.count > header else { return [] }
        let arguments = bytes.withUnsafeBytes { Int($0.loadUnaligned(as: Int32.self)) }
        let rest = bytes.dropFirst(header).drop { $0 != 0 }.drop { $0 == 0 }
        return Array(rest.split(separator: 0, omittingEmptySubsequences: false).dropFirst(max(0, arguments)))
    }
    #endif
}

// MARK: - posix_spawn

/// Proses yang baru dibuat, di grupnya sendiri, beserta ujung pipe milik kita.
private struct Spawned {
    let pid: Int32
    let input, output: Int32
    /// Nil kalau stderr digabung ke `output`.
    let errors: Int32?

    /// Tanpa ini, proses yang dibuat bersamaan bisa mewarisi pipe satu sama lain sebelum ditandai CLOEXEC.
    private static let lock = NSLock()

    init(_ executable: URL, _ arguments: [String], in directory: URL, environment: [String: String],
         separateErrors: Bool) throws {
        Self.lock.lock(); defer { Self.lock.unlock() }
        var opened: [Int32] = []
        func pair() throws -> (read: Int32, write: Int32) {
            var ends: [Int32] = [-1, -1]
            guard pipe(&ends) == 0 else { throw Self.failure(errno) }
            opened += ends
            for end in ends { _ = fcntl(end, F_SETFD, FD_CLOEXEC) }
            return (ends[0], ends[1])
        }
        do {
            let input = try pair(), output = try pair(), errors = separateErrors ? try pair() : nil
            // Menulis ke proses yang sudah mati tidak boleh mematikan app (SIGPIPE).
            #if canImport(Darwin)
            _ = fcntl(input.write, F_SETNOSIGPIPE, 1)
            #else
            signal(SIGPIPE, SIG_IGN)
            #endif
            _ = fcntl(input.write, F_SETFL, fcntl(input.write, F_GETFL) | O_NONBLOCK)
            pid = try Self.spawn(executable.path, arguments, directory.path, environment,
                                 [input.read, output.write, errors?.write ?? output.write])
            for end in [input.read, output.write, errors?.write].compactMap(\.self) { close(end) }
            (self.input, self.output, self.errors) = (input.write, output.read, errors?.read)
        } catch {
            for end in opened { close(end) }
            throw error
        }
    }

    private static func spawn(_ path: String, _ arguments: [String], _ directory: String, _ environment: [String: String],
                              _ standard: [Int32]) throws -> Int32 {
        #if canImport(Darwin)
        var actions: posix_spawn_file_actions_t?
        var attributes: posix_spawnattr_t?
        // Berkas lain yang sedang dibuka app tidak ikut terbawa.
        let extra = POSIX_SPAWN_CLOEXEC_DEFAULT
        #else
        var actions = posix_spawn_file_actions_t()
        var attributes = posix_spawnattr_t()
        let extra: Int32 = 0
        #endif
        posix_spawn_file_actions_init(&actions); defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawnattr_init(&attributes); defer { posix_spawnattr_destroy(&attributes) }
        for (target, source) in standard.enumerated() { posix_spawn_file_actions_adddup2(&actions, source, Int32(target)) }
        #if canImport(Darwin)
        posix_spawn_file_actions_addchdir(&actions, directory)
        #else
        posix_spawn_file_actions_addchdir_np(&actions, directory)
        #endif

        // Sinyal yang diabaikan atau ditahan app tidak ikut diwarisi.
        var none = sigset_t(), restored = sigset_t()
        sigemptyset(&none)
        sigemptyset(&restored)
        for signal in [SIGPIPE, SIGTERM, SIGINT, SIGHUP] { sigaddset(&restored, signal) }
        posix_spawnattr_setsigmask(&attributes, &none)
        posix_spawnattr_setsigdefault(&attributes, &restored)
        posix_spawnattr_setpgroup(&attributes, 0)
        let flags = Int32(POSIX_SPAWN_SETPGROUP) | Int32(POSIX_SPAWN_SETSIGMASK) | Int32(POSIX_SPAWN_SETSIGDEF) | Int32(extra)
        posix_spawnattr_setflags(&attributes, Int16(truncatingIfNeeded: flags))

        var argv = ([path] + arguments).map { strdup($0) } + [nil]
        var envp = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer { for text in argv + envp { free(text) } }
        var pid: pid_t = 0
        let code = posix_spawn(&pid, path, &actions, &attributes, &argv, &envp)
        guard code == 0 else { throw failure(code) }
        return pid
    }

    private static func failure(_ code: Int32) -> POSIXError { POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO) }
}
