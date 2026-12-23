import SwiftUI

/// Halaman galeri. Satu halaman per halaman desain di docs/design.
enum KitPage: String, CaseIterable, Identifiable {
    case dasar, menu, data, agent

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dasar: "Dasar dan isian"
        case .menu: "Menu dan navigasi"
        case .data: "Jadwal, data, dan kabar"
        case .agent: "Bekerja dengan agent"
        }
    }

    var subtitle: String {
        switch self {
        case .dasar: "Tombol, tanda, dan isian"
        case .menu: "Menu, lapisan yang muncul, dan cara berpindah"
        case .data: "Memilih waktu, warna, label, dan melihat kemajuan"
        case .agent: "Semua yang muncul saat agent bekerja, ditambah empat efek gerak"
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
///
/// Susunannya tiga kolom, sama seperti halaman kit di docs/design.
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
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Tiga kolom kelompok komponen.
struct KitColumns<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            content
        }
    }
}

/// Satu kolom di dalam `KitColumns`.
struct KitColumn<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 36) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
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

struct DasarPage: View {
    @State private var name = "Perbaikan tombol login"
    @State private var note = "Tulis yang terasa kurang"
    @State private var notify = true
    @State private var autoContinue = false
    @State private var columns: Set<String> = ["status", "project"]
    @State private var segment = "semua"
    @State private var limit = 3
    @State private var rating = 4
    @State private var checked = true

    var body: some View {
        KitColumns {
            KitColumn {
                KitSection(title: "Button") {
                    KitFlow {
                        KitSample(caption: "Utama") { KitButton("Simpan", role: .primary) {} }
                        KitSample(caption: "Biasa") { KitButton("Simpan") {} }
                        KitSample(caption: "Tenang") { KitButton("Simpan", role: .ghost) {} }
                        KitSample(caption: "Hapus") { KitButton("Hapus", role: .destructive, symbol: "trash") {} }
                        KitSample(caption: "Fokus") { KitButton("Simpan") {}.kitFocusRing(true, Capsule(), force: true) }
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
                                .kitFocusRing(true, Circle(), force: true)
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

                KitSection(title: "Avatar") {
                    KitFlow(spacing: 18, rowSpacing: 18) {
                        KitAvatar(initials: "AN", status: Theme.success)
                        KitAvatar(initials: "na", shape: .rounded)
                        KitAvatar(initials: "", symbol: "asterisk", status: Theme.coral)
                        KitAvatarStack(initials: ["AN", "na"], extra: 3)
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
                    VStack(alignment: .leading, spacing: 26) {
                        KitSeparator()
                        KitSeparator("Kemarin")
                    }
                }

                KitSection(title: "Switch") {
                    VStack(alignment: .leading) {
                        KitSwitch("Beri tahu lewat notifikasi", detail: "Saat agent butuh Anda", isOn: $notify)
                        KitSwitch("Lanjut otomatis", detail: "Tanpa menunggu persetujuan", isOn: $autoContinue)
                    }
                }
            }

            KitColumn {
                KitSection(title: "Checkbox") {
                    VStack(alignment: .leading) {
                        KitCheckbox(title: "Setujui rencana ticket", detail: "12 ticket, 3 tahap", isOn: $checked)
                        KitCheckbox(title: "Perbaiki dokumen", detail: "2 bagian", isOn: .constant(false))
                        KitCheckbox(title: "Sebagian terpilih", detail: nil, isOn: .constant(false), mixed: true)
                    }
                }

                KitSection(title: "Toggle Group") {
                    KitToggleGroup(options: [
                        KitOption("status", "Status"),
                        KitOption("project", "Project"),
                        KitOption("agent", "Agent"),
                    ], selection: $columns, label: "Kolom")
                }

                KitSection(title: "Segmented Control") {
                    KitSegmented(selection: $segment, options: [
                        KitOption("semua", "Semua"),
                        KitOption("berjalan", "Berjalan"),
                        KitOption("selesai", "Selesai"),
                    ], label: "Status")
                }

                KitSection(title: "Number Input") {
                    KitNumberInput(label: "Paling banyak bersamaan", value: $limit, range: 1...8, suffix: "agent")
                }

                KitSection(title: "Rating") {
                    KitRating(value: $rating, label: "Nilai hasil ticket")
                }

                KitSection(title: "Dial") {
                    HStack(spacing: 20) {
                        KitDial(progress: 0.6) {
                            Image(systemName: "chevron.left.forwardslash.chevron.right")
                                .font(.system(size: 22, weight: .semibold))
                        }
                        KitDial {
                            Image(systemName: "asterisk").font(.system(size: 22, weight: .semibold))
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

                KitSection(title: "Skeleton") {
                    HStack(spacing: 14) {
                        KitSkeleton(width: 44, height: 44, radius: 22)
                        VStack(alignment: .leading, spacing: 10) {
                            KitSkeleton(width: 180)
                            KitSkeleton()
                        }
                    }
                }
            }

            KitColumn {
                KitSection(title: "Text Field") {
                    KitTextField("Nama alur", text: $name, limit: 24)
                }

                KitSection(title: "Text Field, salah") {
                    KitTextField("Nama alur", text: .constant(""), placeholder: "Nama alur",
                                 message: "Nama alur tidak boleh kosong", isInvalid: true)
                }

                KitSection(title: "Text Area") {
                    KitTextArea("Catatan", text: $note, placeholder: "Tulis yang terasa kurang", limit: 200)
                }

                KitSection(title: "Form Field") {
                    KitFormField("Folder project", detail: "Wajib", help: "Folder tempat agent bekerja.") {
                        KitTextField("", text: .constant("/Users/pemilik/toko"))
                    }
                    KitFormField("Model", detail: "Nama tidak dikenal",
                                 help: "Kosong berarti model bawaan agent.", isInvalid: true) {
                        Text("Ketik nama model lagi").font(.nail(13)).foregroundStyle(Theme.coralText)
                    }
                }

                KitSection(title: "Warna") {
                    ColorSwatches()
                }
            }
        }
    }
}
