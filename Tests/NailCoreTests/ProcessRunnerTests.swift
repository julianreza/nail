import Foundation
import Testing
@testable import NailCore

@Suite struct ProcessRunnerTests {
    private let sh = URL(fileURLWithPath: "/bin/sh")
    private let tmp = FileManager.default.temporaryDirectory
    /// Longgar untuk mesin yang sibuk, tetapi di bawah umur `sleep 30` supaya yang selesai sendiri tidak dianggap dihentikan.
    private let patience = Duration.seconds(15)

    private func shell(_ script: String) -> ManagedProcess {
        ManagedProcess(sh, ["-c", script], in: tmp, environment: [:])
    }

    private func isAlive(_ pid: Int32) -> Bool { kill(pid, 0) == 0 }

    /// Menyalakan skrip yang mencetak sejumlah pid, lalu menunggu semuanya tercetak.
    private func start(_ process: ManagedProcess, printing count: Int) async throws -> [Int32] {
        let lines = Lines()
        _ = try process.start { lines.append($0) }
        // Hanya persiapan, dan bisa lambat saat Mac sedang sibuk.
        try #require(await eventually(within: .seconds(20)) { lines.all.count == count })
        let pids = lines.all.compactMap { Int32($0) }
        try #require(pids.count == count && pids.allSatisfy(isAlive))
        return pids
    }

    // MARK: Menghentikan

    @Test func stoppingAlsoStopsChildren() async throws {
        // Anak kedua berada di grup lain karena `set -m`.
        let process = shell("sleep 30 & echo $!; set -m; sleep 30 & echo $!; wait")
        let pids = try await start(process, printing: 2)
        #expect(getpgid(pids[0]) != getpgid(pids[1]))
        process.stop()
        #expect(await eventually(within: patience) { !pids.contains(where: isAlive) })
        #expect(await !process.wait().succeeded)
    }

    @Test func childrenIgnoringTheRequestAreKilled() async throws {
        let process = shell("trap '' TERM; set -m; sleep 30 & echo $!; echo $$; while :; do sleep 1; done")
        let pids = try await start(process, printing: 2)
        process.stop()
        process.stop()
        #expect(pids.contains(where: isAlive))
        #expect(await eventually(within: patience) { !pids.contains(where: isAlive) })
    }

    @Test func stoppingBeforeStartPreventsIt() async {
        let process = shell("echo jalan")
        process.stop()
        #expect(throws: CancellationError.self) { try process.start { _ in } }
        #expect(await !process.wait().succeeded)
    }

    /// Yang ditinggalkan proses utama masih bisa dihentikan, dan tidak menahan `wait()`.
    @Test func stoppingAfterExitStopsWhatIsLeftBehind() async throws {
        let process = shell("sleep 30 & echo $!")
        let pids = try await start(process, printing: 1)
        let clock = ContinuousClock.now
        #expect(await process.wait().succeeded)
        #expect(ContinuousClock.now - clock < .seconds(5))
        #expect(pids.allSatisfy(isAlive))
        process.stop()
        #expect(await eventually(within: patience) { !pids.contains(where: isAlive) })
    }

    @Test func cancellingRunStopsTheProcess() async {
        let task = Task { await ManagedProcess.run(sh, ["-c", "sleep 30"], in: tmp, environment: [:], timeout: nil) }
        try? await Task.sleep(for: .milliseconds(100))
        let clock = ContinuousClock.now
        task.cancel()
        let result = await task.value
        #expect(!result.succeeded && !result.timedOut)
        #expect(ContinuousClock.now - clock < .seconds(5))
    }

    /// Membatalkan tepat saat prosesnya selesai pernah membuat dua thread saling menunggu selamanya.
    @Test func cancellingAsTheProcessEndsNeverHangs() async {
        let rounds = 200
        let done = Lines()
        // Di Task sendiri, supaya macetnya menjadi tes yang gagal, bukan tes yang tidak pernah selesai.
        Task.detached { [sh, tmp] in
            // Anak yang ditinggalkan membuat akhir prosesnya lebih lama diurus, jadi pembatalannya lebih sering tepat di sana.
            let script = "sleep 1 > /dev/null 2>&1 & exit 0"
            for _ in 0..<rounds {
                let task = Task { await ManagedProcess.run(sh, ["-c", script], in: tmp, environment: [:], timeout: nil) }
                try? await Task.sleep(for: .microseconds(Int.random(in: 2_000...14_000)))
                task.cancel()
                _ = await task.value
                done.append(Data())
            }
        }
        #expect(await eventually(within: .seconds(20)) { done.all.count == rounds }, "berhenti di putaran \(done.all.count)")
    }

    // MARK: Hasil

    @Test func timeoutReportsItself() async {
        let result = await ManagedProcess.run(sh, ["-c", "sleep 30"], in: tmp, environment: [:], timeout: .milliseconds(200))
        #expect(result.timedOut && !result.succeeded)
    }

    @Test func resultCarriesStatusAndBothOutputs() async {
        let result = await ManagedProcess.run(sh, ["-c", "echo satu; echo dua >&2; echo tiga; exit 3"], in: tmp,
                                              environment: [:], timeout: .seconds(10))
        #expect(result == ProcessResult(status: 3, output: "satu\ndua\ntiga\n", timedOut: false))
    }

    @Test func missingProgramOrFolderIsAFailure() async {
        let program = URL(fileURLWithPath: "/tidak/ada")
        #expect(throws: POSIXError.self) { try ManagedProcess(program, [], in: tmp, environment: [:]).start { _ in } }
        #expect(throws: POSIXError.self) { try ManagedProcess(sh, [], in: program, environment: [:]).start { _ in } }
        #expect(await !ManagedProcess.run(program, [], in: tmp, environment: [:], timeout: nil).succeeded)
    }

    @Test func longOutputKeepsTheEnd() async {
        let result = await ManagedProcess.run(sh, ["-c", "yes awal | head -n 100000; echo AKHIR"], in: tmp, environment: [:], timeout: nil)
        #expect(result.output.hasSuffix("AKHIR\n") && result.output.utf8.count <= 200_000)
        #expect(result.output.utf8.count > 199_000)
        // Terpotong di tengah huruf multibyte tidak menambah panjangnya.
        let wide = await ManagedProcess.run(sh, ["-c", "yes ééé | head -n 100000; echo x"], in: tmp, environment: [:], timeout: nil)
        #expect(wide.output.utf8.count <= 200_000 && !wide.output.contains("\u{FFFD}"))
    }

    @Test func linesArriveWholeAndErrorsCanBeSeparated() async throws {
        let process = shell("printf 'sa'; sleep 0.1; printf 'tu\\n\\nakhir'; echo salah >&2")
        let lines = Lines(), errors = Lines()
        _ = try process.start(onLine: { lines.append($0) }, onErrorLine: { errors.append($0) })
        _ = await process.wait()
        #expect(lines.all == ["satu", "", "akhir"] && errors.all == ["salah"])
    }

    // MARK: Masukan

    @Test func inputStaysOpenUntilClosed() async throws {
        let process = ManagedProcess(URL(fileURLWithPath: "/bin/cat"), [], in: tmp, environment: [:])
        let lines = Lines()
        _ = try process.start { lines.append($0) }
        process.write(Data("satu\n".utf8))
        #expect(await eventually(within: patience) { lines.all == ["satu"] })
        // Lebih besar dari isi pipe, dan tidak boleh menahan pemanggilnya.
        process.write(Data(String(repeating: "x", count: 1_000_000).utf8))
        process.closeInput()
        #expect(await process.wait().succeeded)
        #expect(lines.all.last?.count == 1_000_000)
    }

    @Test func writingToADeadProcessIsHarmless() async throws {
        let process = shell("exit 0")
        _ = try process.start { _ in }
        #expect(await process.wait().succeeded)
        process.write(Data("x".utf8))
        process.closeInput()
        process.stop()
        #expect(await process.wait().succeeded)
        // Mati selagi masukannya masih ditulis.
        let early = shell("exec <&-; sleep 0.2")
        _ = try early.start { _ in }
        early.write(Data(count: 1_000_000))
        #expect(await early.wait().succeeded)
    }

    @Test func descriptorsAreClosed() async throws {
        func open() -> Int { (0..<4096).count { fcntl($0, F_GETFD) != -1 } }
        let before = open()
        for _ in 0..<60 { _ = await ManagedProcess.run(sh, ["-c", ":"], in: tmp, environment: [:], timeout: nil) }
        // Tes lain berjalan bersamaan, jadi yang dilihat hanya kebocoran di setiap proses.
        #expect(await eventually(within: patience) { open() < before + 50 })
    }

    // MARK: Yang tertinggal

    @Test func leftoverWithAnotherStartTimeIsLeftAlone() async throws {
        let sleeper = shell("sleep 30 & echo $!; wait")
        let lines = Lines()
        let mark = try sleeper.start { lines.append($0) }
        defer { sleeper.stop() }
        try #require(await eventually(within: patience) { lines.all.count == 1 })
        let child = try #require(lines.all.first.flatMap { Int32($0) })
        #expect(abs(mark.startedAt.timeIntervalSinceNow) < 10)

        ManagedProcess.stopLeftover(ProcessMark(pid: mark.pid, startedAt: mark.startedAt.addingTimeInterval(-60)))
        try await Task.sleep(for: .milliseconds(200))
        #expect(isAlive(mark.pid) && isAlive(child))

        ManagedProcess.stopLeftover(mark)
        #expect(await eventually(within: patience) { !isAlive(mark.pid) && !isAlive(child) })
    }

    // MARK: Yang lepas dari induk dan grupnya

    @Test func detachedServerStopsWithTheProcess() async throws {
        let server = try await Server(); defer { server.remove() }
        let process = shell("\(server.detached); sleep 30")
        let pids = try await start(process, printing: 1)
        try await requireDetached(pids[0], from: process)
        process.stop()
        #expect(await eventually(within: patience) { !pids.contains(where: isAlive) })
    }

    @Test func detachedServerIgnoringTheRequestIsKilledAfterTheProcessEnded() async throws {
        let server = try await Server(); defer { server.remove() }
        let process = shell("trap '' TERM; \(server.detached)")
        let pids = try await start(process, printing: 1)
        #expect(await process.wait().succeeded)
        try await requireDetached(pids[0], from: process)
        process.stop()
        #expect(isAlive(pids[0]))
        #expect(await eventually(within: patience) { !pids.contains(where: isAlive) })
    }

    @Test func leftoverIsFoundByItsMarkerAfterTheMainProcessDied() async throws {
        let server = try await Server(); defer { server.remove() }
        let lines = Lines()
        let process = shell(server.detached)
        defer { process.stop() }
        let mark = try process.start { lines.append($0) }
        #expect(await process.wait().succeeded)
        let pid = try #require(lines.all.first.flatMap { Int32($0) })
        #expect(!isAlive(mark.pid) && isAlive(pid))

        // Catatan tanpa penanda hanya boleh memakai waktu mulai.
        let old = try JSONDecoder().decode(ProcessMark.self, from: Data(#"{"pid":\#(mark.pid),"startedAt":0}"#.utf8))
        #expect(old.marker == nil)
        ManagedProcess.stopLeftover(old)
        try await Task.sleep(for: .milliseconds(200))
        #expect(isAlive(pid))

        ManagedProcess.stopLeftover(try JSONDecoder().decode(ProcessMark.self, from: JSONEncoder().encode(mark)))
        #expect(await eventually(within: patience) { !isAlive(pid) })
    }

    @Test func markerInArgumentsAndOtherProcessesAreLeftAlone() async throws {
        let server = try await Server(); defer { server.remove() }
        let process = shell("\(server.detached); sleep 30")
        let lines = Lines()
        let mark = try process.start { lines.append($0) }
        try #require(await eventually(within: patience) { lines.all.count == 1 })
        let text = "NAIL_TURN=\(try #require(mark.marker))"
        let mentions = shell("'\(server.path)' '\(text)' & echo $!; wait")
        let other = shell("\(server.detached); sleep 30")
        defer { mentions.stop(); other.stop() }
        let bystanders = try await start(mentions, printing: 1) + start(other, printing: 1)

        process.stop()
        #expect(await eventually(within: patience) { !isAlive(mark.pid) })
        // Lewat dari batas SIGKILL, karena pencariannya diulang di sana.
        try await Task.sleep(for: .milliseconds(3500))
        #expect(bystanders.allSatisfy(isAlive))
    }

    private func requireDetached(_ pid: Int32, from process: ManagedProcess) async throws {
        let row = await ManagedProcess.run(URL(fileURLWithPath: "/bin/ps"), ["-o", "ppid=,pgid=", "-p", "\(pid)"], in: tmp,
                                           environment: [:], timeout: .seconds(5))
        let fields = row.output.split(whereSeparator: \.isWhitespace).compactMap { Int32($0) }
        try #require(fields == [1, pid])
    }
}

/// Pengganti server yang dinyalakan agent. Dibangun sendiri, karena macOS menyembunyikan lingkungan program bawaannya.
private struct Server {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("nail-tes-\(UUID().uuidString)")
    var path: String { folder.appendingPathComponent("server").path }
    /// Menyalakannya dari shell yang langsung selesai, di grupnya sendiri, lalu mencetak pid-nya.
    var detached: String { "(set -m; '\(path)' > /dev/null 2>&1 & echo $!)" }

    init() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let source = folder.appendingPathComponent("server.c")
        try Data("#include <unistd.h>\nint main(void) { sleep(30); return 0; }\n".utf8).write(to: source)
        let built = await ManagedProcess.run(URL(fileURLWithPath: "/usr/bin/clang"), ["-o", path, source.path], in: folder,
                                             environment: ProcessInfo.processInfo.environment, timeout: .seconds(60))
        try #require(built.succeeded)
    }

    func remove() { try? FileManager.default.removeItem(at: folder) }
}

/// Baris yang dikumpulkan dari thread pembaca.
private final class Lines: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []

    var all: [String] { lock.withLock { lines } }
    func append(_ line: Data) { lock.withLock { lines.append(String(decoding: line, as: UTF8.self)) } }
}

private func eventually(within limit: Duration, _ condition: () -> Bool) async -> Bool {
    let end = ContinuousClock.now + limit
    while ContinuousClock.now < end {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(20))
    }
    return condition()
}
