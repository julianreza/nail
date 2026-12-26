import Foundation
import NailCloud
import NailCore

/// Salinan pekerjaan nyata di Supabase. SQLite selalu disimpan lebih dulu, dan tidak ada yang menunggu jaringan.
extension AppModel {
    /// Ditulis `scripts/make-app.sh` dari `supabase.env`. Nil kalau build ini tidak memilikinya.
    static var bundledCloudConfig: CloudConfig? {
        func value(_ key: String) -> String { Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "" }
        return CloudConfig(url: value("NailSupabaseURL"), key: value("NailSupabaseKey"))
    }

    /// Dipanggil setelah `restore()`, dan hanya dari app yang dibuka pemilik atau dengan `--data`.
    func startCloud(_ config: CloudConfig?, sessions: any SessionStore,
                    transport: @escaping CloudClient.Transport = CloudClient.network,
                    pause: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        guard cloud == nil, let config, let store else { return }
        // Lewat stream, supaya laporan dan perubahan tiba menurut urutannya.
        let reports = AsyncStream.makeStream(of: (CloudStatus, CloudUser?).self)
        let changes = AsyncStream.makeStream(of: [Workflow]?.self)
        let cloud = CloudSync(database: store, client: CloudClient(config: config, sessions: sessions, transport: transport),
                              project: config.url, workflows: workflows, pause: pause) { status, user in
            reports.continuation.yield((status, user))
        }
        self.cloud = cloud
        cloudChanges = changes.continuation
        Task { [weak self] in
            for await (status, user) in reports.stream {
                self?.show(status, user)
                let isSaved = await cloud.isSessionSaved
                self?.isCloudSessionSaved = isSaved
            }
        }
        Task {
            await cloud.start()
            for await workflows in changes.stream { await cloud.changed(workflows: workflows) }
        }
    }

    private func show(_ status: CloudStatus, _ user: CloudUser?) {
        cloudStatus = status
        cloudUser = user
        // Hanya dilaporkan sekali per login, jadi tidak berulang.
        if status == .signedOut(expired: true) {
            toast("Login Supabase habis. Masuk lagi di Setting.", symbol: "exclamationmark.triangle")
        }
    }

    /// Alasan kegagalannya ada di `cloudLoginProblem`. Diabaikan selama login lain masih berjalan.
    func signInToCloud(email: String, password: String) async {
        guard let cloud, !isSigningInToCloud else { return }
        isSigningInToCloud = true
        cloudLoginProblem = nil
        do throws(CloudError) {
            try await cloud.signIn(email: email, password: password)
        } catch {
            cloudLoginProblem = switch error {
            case .wrongLogin: "Email atau sandi salah."
            case .offline: "Tidak ada internet. Coba lagi setelah tersambung."
            case .busy: "Supabase belum bisa dihubungi. Coba lagi sebentar lagi."
            case .rejected(let message): "Supabase menolak login: \(message)"
            // Pemilik keluar selama login berjalan.
            case .signedOut: nil
            }
        }
        isSigningInToCloud = false
    }

    /// Statusnya langsung berubah; permintaan keluar ke server menyusul.
    func signOutOfCloud() {
        Task { [cloud] in await cloud?.signOut() }
    }

    func uploadEverything() {
        Task { [cloud] in await cloud?.uploadEverything() }
    }
}
