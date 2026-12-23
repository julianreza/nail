import SwiftUI

/// Halaman "Menu dan navigasi" pada galeri.
struct MenuPage: View {
    @State private var selectValue = "claude"
    @State private var page = 2
    @State private var filterSelection: Set<String> = ["nail", "berjalan"]

    private static let agents = [
        KitOption("claude", "Claude", detail: "Opus 4.5", symbol: "asterisk"),
        KitOption("codex", "Codex", detail: "GPT-5", symbol: "hexagon"),
        KitOption("hermes", "Hermes", detail: "Menyusul", symbol: "bird"),
    ]

    private static let menuItems: [KitMenuItem] = [
        KitMenuItem("duplikat", "Gandakan", symbol: "doc.on.doc", shortcut: "⌘D"),
        KitMenuItem("agent", "Ganti agent", symbol: "person.crop.circle",
                    submenu: [KitMenuItem("claude", "Claude", symbol: "asterisk"),
                              KitMenuItem("hermes", "Hermes", symbol: "bird")]),
        KitMenuItem("label", "Beri label", symbol: "tag"),
        KitMenuItem("hapus", "Hapus ticket", symbol: "trash", shortcut: "⌫", destructive: true, separatorBefore: true),
    ]

    var body: some View {
        KitColumns {
            KitColumn {
                KitSection(title: "Select") {
                    KitSelect(selection: $selectValue, options: Self.agents, label: "Agent")
                }

                KitSection(title: "Dropdown Menu") {
                    KitDropdownMenu.panel {
                        menuRows(Self.menuItems)
                    }
                }

                KitSection(title: "Context Menu") {
                    KitContextMenu(items: [
                        KitMenuItem("buka", "Buka", symbol: "doc.text"),
                        KitMenuItem("nama", "Ganti nama", symbol: "pencil"),
                        KitMenuItem("finder", "Tampilkan di Finder", symbol: "folder"),
                    ]) {
                        Text("Klik kanan di area ini, atau tekan teks ini")
                            .font(.nail(14))
                            .foregroundStyle(Theme.secondary)
                    }
                    .frame(height: 236)
                }

                KitSection(title: "Pagination") {
                    VStack(alignment: .leading, spacing: 20) {
                        KitPagination(page: $page, pageCount: 5, rangeLabel: "11-20 dari 42")
                        KitPagination(page: .constant(1), pageCount: 1, rangeLabel: "1-4 dari 4")
                    }
                }

                KitSection(title: "Scroll Area") {
                    KitScrollArea(height: 150, label: "Riwayat perintah") {
                        ForEach(["git status", "npm test", "npm run build", "git diff --stat",
                                 "npm test checkout", "git add src/bayar", "git commit", "npm run lint"], id: \.self) { command in
                            Text(command).font(.nailMono(13)).frame(minHeight: 30, alignment: .leading)
                        }
                    }
                }
            }

            KitColumn {
                KitSection(title: "Filter Menu") {
                    KitFilterMenu(
                        groups: [
                            KitFilterGroup(id: "project", name: "Project", options: [
                                KitOption("nail", "nail", detail: "6"),
                                KitOption("toko", "toko", detail: "2"),
                            ]),
                            KitFilterGroup(id: "status", name: "Status", options: [
                                KitOption("berjalan", "Berjalan", detail: "3"),
                                KitOption("butuh", "Butuh Anda", detail: "1"),
                                KitOption("selesai", "Selesai", detail: "4"),
                            ]),
                        ],
                        selection: $filterSelection,
                        active: filterSelection.sorted().map { ($0, $0.capitalized) },
                        onRemove: { filterSelection.remove($0) })
                }

                KitSection(title: "Popover") {
                    KitPopover(label: "Batas percobaan", symbol: "slider.horizontal.3",
                               title: "Kalau tes gagal",
                               detail: "Agent mencoba lagi sebelum memanggil Anda.") {
                        KitNumberInput(label: "Coba ulang", value: .constant(3), range: 0...5, suffix: "kali")
                    }
                }

                KitSection(title: "Tooltip") {
                    HStack(spacing: 18) {
                        KitTooltip(text: "Cari", forceShown: true) {
                            IconButton(systemImage: "magnifyingglass", help: "Cari", look: .raised, size: 48) {}
                        }
                        KitTooltip(text: "Tambah pekerjaan") {
                            IconButton(systemImage: "plus", help: "Tambah pekerjaan", look: .raised, size: 48) {}
                        }
                        KitTooltip(text: "Menu") {
                            IconButton(systemImage: "ellipsis", help: "Menu", look: .raised, size: 48) {}
                        }
                    }
                    .padding(.top, 44)
                }

                KitSection(title: "Breadcrumb") {
                    VStack(alignment: .leading, spacing: 12) {
                        KitBreadcrumb(items: ["nail", "Pembayaran QRIS", "Dokumen", "03 Spec"])
                        KitBreadcrumb(items: ["nail", "Pembayaran QRIS", "Dokumen", "03 Spec"], collapsed: true)
                    }
                }
            }

            KitColumn {
                KitSection(title: "Profile Menu") {
                    KitProfileMenu(name: "Anda", detail: "Claude, paket langganan", initials: "AN",
                                   status: Theme.success,
                                   rows: [
                                       KitMenuItem("akun", "Akun agent", symbol: "person.crop.circle"),
                                       KitMenuItem("atur", "Pengaturan", symbol: "gearshape", shortcut: "⌘,"),
                                   ],
                                   progress: (label: "Penyiapan Nail", value: "2 dari 4", fraction: 0.5))
                }

                KitSection(title: "Dialog") {
                    KitDialog(title: "Batalkan pekerjaan ini?",
                              detail: "Agent berhenti. Dokumen dan kode yang sudah jadi tetap disimpan.",
                              primary: "Batalkan", secondary: "Kembali", isPresented: true)
                        .frame(height: 270)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.sectionRadius, style: .continuous))
                }

                KitSection(title: "Hover Card") {
                    KitHoverCard(link: "Codex", preamble: "Dikerjakan sejak 10.06 oleh", forceShown: true) {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(spacing: 14) {
                                KitAvatar(initials: "", size: 46, symbol: "hexagon", status: Theme.coral)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Codex").font(.nail(14, .bold))
                                    Text("Mengerjakan T02 Bayar").font(.nail(13)).foregroundStyle(Theme.secondary)
                                }
                            }
                            HStack {
                                Text("Nilai Anda 4 dari 5").font(.nail(13)).foregroundStyle(Theme.secondary)
                                Spacer(minLength: 12)
                                Text("12 ticket selesai").font(.nail(13)).foregroundStyle(Theme.secondary)
                            }
                        }
                    }
                }

                KitSection(title: "Resizable") {
                    ResizableSample()
                }
            }
        }
    }

    /// Semua baris menu, termasuk submenu yang terbuka. Memakai `AnyView` karena submenu
    /// memanggil fungsi ini lagi.
    private func menuRows(_ items: [KitMenuItem]) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 0) {
            ForEach(items) { item in
                if item.separatorBefore {
                    Color.clear
                        .frame(height: 3)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 6)
                        .surface(Capsule(), .sunken, amount: 0.6)
                }
                menuRow(item)
                if let submenu = item.submenu {
                    KitDropdownMenu.panel {
                        menuRows(submenu)
                    }
                    .padding(.leading, 16)
                    .padding(.bottom, 4)
                }
            }
        })
    }

    private func menuRow(_ item: KitMenuItem) -> some View {
        HStack(spacing: 12) {
            if let symbol = item.symbol {
                Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).frame(width: 18)
            }
            Text(item.title).font(.nail(14))
            Spacer(minLength: 12)
            if let shortcut = item.shortcut { Kbd(shortcut) }
            if item.submenu != nil {
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
            }
        }
        .foregroundStyle(item.destructive ? Theme.coralText : Theme.text)
        .padding(.horizontal, 14)
        .frame(minHeight: 44, alignment: .leading)
    }

    private struct ResizableSample: View {
        @State private var width: CGFloat = 200

        var body: some View {
            KitResizable(leftWidth: $width, minWidth: 140, maxWidth: 320) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Percakapan").font(.nail(14, .bold))
                    Text("Claude sedang bekerja").font(.nail(13)).foregroundStyle(Theme.secondary)
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
            } right: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Draf").font(.nail(14, .bold))
                    Text("02-grill.md").font(.nail(13)).foregroundStyle(Theme.secondary)
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 150)
        }
    }
}
