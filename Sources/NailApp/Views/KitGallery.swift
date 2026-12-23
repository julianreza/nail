import SwiftUI

/// Halaman galeri. Satu halaman per halaman desain di docs/design.
enum KitPage: String, CaseIterable, Identifiable {
    case dasar, menu, data, agent, efek

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dasar: "Dasar dan isian"
        case .menu: "Menu dan navigasi"
        case .data: "Jadwal, data, dan kabar"
        case .agent: "Bekerja dengan agent"
        case .efek: "Empat efek gerak"
        }
    }

    var subtitle: String {
        switch self {
        case .dasar: "Tombol, tanda, dan isian"
        case .menu: "Menu, lapisan yang muncul, dan cara berpindah"
        case .data: "Memilih waktu, warna, label, dan melihat kemajuan"
        case .agent: "Semua yang muncul saat agent bekerja"
        case .efek: "Number Ticker, Shimmer, Text Reveal, dan Grid Background"
        }
    }
}

/// Galeri semua komponen dalam semua statusnya. Dipakai pemilik untuk menilai tampilan
/// dan dipakai Snapshots untuk foto layar.
struct KitGallery: View {
    @State private var page: KitPage = .dasar

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            header
            ScrollView {
                KitPageView(page: page)
                    .padding(.vertical, 4)
                    .padding(.trailing, 8)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.base)
        .foregroundStyle(Theme.text)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Komponen Nail")
                    .font(.system(size: 28, weight: .bold))
                    .tracking(-0.03)
                Text("Timbul bisa ditekan, cekung adalah wadah, coral untuk yang aktif atau butuh Anda")
                    .font(.nail(14)).foregroundStyle(Theme.secondary)
            }
            KitSegmented(selection: $page, options: KitPage.allCases.map { KitOption($0.rawValue, $0.title) }, label: "Halaman")
                .frame(maxWidth: 720)
        }
    }
}

/// Isi satu halaman galeri, tanpa gulir supaya foto layar memuat semuanya.
struct KitPageView: View {
    let page: KitPage
    var showsHeader = false

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            if showsHeader {
                VStack(alignment: .leading, spacing: 2) {
                    Text(page.title).font(.system(size: 28, weight: .bold)).tracking(-0.03)
                    Text(page.subtitle).font(.nail(14)).foregroundStyle(Theme.secondary)
                }
                .padding(.bottom, 4)
            }
            switch page {
            case .dasar: DasarPage()
            case .menu: MenuPage()
            case .data: DataPage()
            case .agent: AgentPage()
            case .efek: EfekPage()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Satu kelompok komponen: judul kecil abu-abu di atas deretan komponennya.
struct KitSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.nail(13, .semibold)).foregroundStyle(Theme.secondary)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Komponen dengan namanya di bawah, supaya statusnya bisa dinilai di galeri.
struct KitSample<Content: View>: View {
    let caption: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 10) {
            content
            Text(caption).font(.nail(12)).foregroundStyle(Theme.secondary)
        }
    }
}

// MARK: - Halaman dasar

private struct DasarPage: View {
    @State private var name = "Perbaikan tombol login"
    @State private var note = "Tulis yang terasa kurang"
    @State private var notify = true
    @State private var autoContinue = false

    var body: some View {
        KitSection(title: "Button") {
            KitFlow {
                KitSample(caption: "Utama") { KitButton("Simpan", role: .primary) {} }
                KitSample(caption: "Biasa") { KitButton("Simpan") {} }
                KitSample(caption: "Tenang") { KitButton("Simpan", role: .ghost) {} }
                KitSample(caption: "Hapus") { KitButton("Hapus", role: .destructive, symbol: "trash") {} }
                KitSample(caption: "Fokus") {
                    KitButton("Simpan") {}.kitFocusRing(true, Capsule())
                }
                KitSample(caption: "Memuat") { KitButton("Menyimpan", loading: true) {} }
                KitSample(caption: "Nonaktif") { KitButton("Simpan") {}.disabled(true) }
            }
        }

        KitSection(title: "Icon Button") {
            KitFlow {
                KitSample(caption: "Datar") { IconButton(systemImage: "pencil", help: "Ubah") {} }
                KitSample(caption: "Timbul") { IconButton(systemImage: "doc.on.doc", help: "Salin", look: .raised) {} }
                KitSample(caption: "Tetap tertekan") {
                    IconButton(systemImage: "hand.thumbsup", help: "Sukai", look: .raised, isOn: true) {}
                }
                KitSample(caption: "Fokus") {
                    IconButton(systemImage: "ellipsis", help: "Menu", look: .raised) {}
                        .kitFocusRing(true, Circle())
                }
            }
        }

        KitSection(title: "Badge") {
            KitFlow {
                Badge("Antre")
                Badge("Develop", tone: .running)
                Badge("Butuh Anda", tone: .waiting)
                Badge("Selesai", tone: .success)
                Badge("Gagal", tone: .danger)
                CountBadge(count: 3)
                TicketTag(id: "T01")
                TicketTag(id: "T03", needsOwner: true)
            }
        }

        KitSection(title: "Kbd") {
            KitFlow {
                Kbd("⌘K")
                Kbd("Esc")
                Kbd("⇧")
                Kbd("↵")
                Kbd("⌥←")
            }
        }

        KitSection(title: "Separator") {
            VStack(alignment: .leading, spacing: 64) {
                KitSeparator().frame(width: 320)
                KitSeparator("Kemarin").frame(width: 320)
            }
        }

        KitSection(title: "Switch") {
            VStack(alignment: .leading) {
                KitSwitch("Beri tahu lewat notifikasi", detail: "Saat agent butuh Anda", isOn: $notify)
                KitSwitch("Lanjut otomatis", detail: "Tanpa menunggu persetujuan", isOn: $autoContinue)
            }
        }

        KitSection(title: "Text Field") {
            KitTextField("Nama alur", text: $name, limit: 24).frame(width: 360)
        }

        KitSection(title: "Text Area") {
            KitTextArea("Catatan", text: $note, placeholder: "Tulis yang terasa kurang", limit: 200).frame(width: 460)
        }

        KitSection(title: "Form Field") {
            VStack(alignment: .leading, spacing: 8) {
                KitFormField("Folder project", detail: "Wajib", help: "Folder tempat agent bekerja.") {
                    KitTextField("", text: .constant("/Users/pemilik/toko")).frame(width: 360)
                }
            }
        }

        KitSection(title: "Skeleton") {
            HStack(spacing: 14) {
                KitSkeleton(width: 44, height: 44, radius: 22)
                VStack(alignment: .leading, spacing: 10) {
                    KitSkeleton(width: 220)
                    KitSkeleton(width: 300)
                }
            }
        }

        KitSection(title: "Spinner") {
            HStack(spacing: 20) {
                Spinner(size: 16)
                Spinner(size: 22)
                Spinner(size: 28)
                Text("Menghubungkan ke Codex").font(.nail(13)).foregroundStyle(Theme.secondary)
            }
        }
    }
}

private struct MenuPage: View { var body: some View { Text("Menyusul").foregroundStyle(Theme.secondary) } }
private struct DataPage: View { var body: some View { Text("Menyusul").foregroundStyle(Theme.secondary) } }
private struct AgentPage: View { var body: some View { Text("Menyusul").foregroundStyle(Theme.secondary) } }
private struct EfekPage: View { var body: some View { Text("Menyusul").foregroundStyle(Theme.secondary) } }
