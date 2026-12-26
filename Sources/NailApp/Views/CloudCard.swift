import NailCloud
import SwiftUI

/// Salinan ke Supabase: login, status kiriman, dan keluar.
struct CloudCard: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Supabase").font(.nail(16, .bold))
            switch model.cloudStatus {
            case nil: CloudNote(waitingText)
            case .signedOut(let expired): CloudLogin(model: model, expired: expired)
            case let status?: account(status)
            }
        }
        .kitCard(padding: 22, radius: Theme.sectionRadius)
    }

    private var waitingText: String {
        if model.cloud != nil { return "Memeriksa login…" }
        if model.store == nil, model.storeProblem != nil { return "Data Nail tidak bisa dibuka, jadi tidak disalin ke Supabase." }
        return "Build ini belum dihubungkan ke Supabase."
    }

    @ViewBuilder private func account(_ status: CloudStatus) -> some View {
        // Belum diketahui kalau Nail dibuka tanpa internet.
        if let email = model.cloudUser?.email, !email.isEmpty { Text(email).font(.nail(14, .bold)) }
        CloudNote(text(status), isProblem: isProblem(status))
        if !model.isCloudSessionSaved {
            CloudNote("Login tidak bisa disimpan di Keychain. Anda perlu masuk lagi setelah Nail ditutup.", isProblem: true)
        }
        // Keduanya mengirim ulang semuanya, jadi cukup satu tombol.
        KitButton(isProblem(status) ? "Coba lagi" : "Unggah ulang semua", symbol: "arrow.clockwise") { model.uploadEverything() }
        KitSeparator()
        HStack(spacing: 14) {
            CloudNote("Salinan di Supabase tidak dihapus.")
            Spacer(minLength: 8)
            KitButton("Keluar", role: .ghost) { model.signOutOfCloud() }
        }
    }

    private func isProblem(_ status: CloudStatus) -> Bool {
        switch status {
        case .failed, .unreadable: true
        case .signedOut, .uploading, .upToDate, .waiting: false
        }
    }

    private func text(_ status: CloudStatus) -> String {
        switch status {
        case .signedOut: ""
        case .uploading: "Mengirim perubahan…"
        case .upToDate(let date): "Semua perubahan terkirim. Terakhir pukul \(Clock.time(date))."
        case .waiting(.offline): "Menunggu internet. Perubahan dikirim setelah tersambung."
        case .waiting: "Supabase belum bisa dihubungi. Dicoba lagi otomatis."
        case .failed(let message): "Supabase menolak data: \(message)"
        case .unreadable(let message): message
        }
    }
}

/// Hilang setelah login, jadi email dan sandinya tidak bertahan.
private struct CloudLogin: View {
    let model: AppModel
    let expired: Bool

    @State private var email = ""
    @State private var password = ""

    var body: some View {
        CloudNote(expired ? "Login habis. Masuk lagi untuk melanjutkan. Data di Mac tetap aman."
            : "Percakapan, dokumen, ticket, dan komentar pekerjaan nyata akan disalin ke project Supabase Anda. Kode project tidak ikut.")
        KitTextField("Email", text: $email).onSubmit(signIn)
        KitTextField("Sandi", text: $password, isSecret: true).onSubmit(signIn)
        if let problem = model.cloudLoginProblem { CloudNote(problem, isProblem: true) }
        KitButton("Masuk", symbol: "person", loading: model.isSigningInToCloud, action: signIn)
            .disabled(!canSignIn)
    }

    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSignIn: Bool { !trimmedEmail.isEmpty && !password.isEmpty && !model.isSigningInToCloud }

    private func signIn() {
        guard canSignIn else { return }
        let (address, secret) = (trimmedEmail, password)
        password = ""
        Task { await model.signInToCloud(email: address, password: secret) }
    }
}

private struct CloudNote: View {
    let text: String
    let isProblem: Bool

    init(_ text: String, isProblem: Bool = false) {
        self.text = text
        self.isProblem = isProblem
    }

    var body: some View {
        Text(text).font(.nail(13)).foregroundStyle(isProblem ? Theme.danger : Theme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
