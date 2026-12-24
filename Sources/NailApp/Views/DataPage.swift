import SwiftUI

/// Halaman "Jadwal, data, dan kabar" pada galeri.
struct DataPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var date = Date()
    @State private var code = "1234"
    @State private var time = "07.00"
    @State private var color: UInt32 = 0x2FB3A8
    @State private var notice: KitNotice? = KitNotice(id: "n1", title: "T03 butuh izin Anda",
                                                      detail: "Pembayaran QRIS, Claude", action: "Jawab")
    @State private var tags = ["toko", "penting"]

    var body: some View {
        KitColumns {
            KitColumn {
                KitSection(title: "Date Picker") {
                    KitDatePicker(selection: $date)
                }

                KitSection(title: "Tag Input") {
                    KitTagInput(label: "Label", tags: $tags, hint: "Tekan Return untuk menambah")
                }

                KitSection(title: "OTP Input") {
                    VStack(alignment: .leading, spacing: 24) {
                        KitOTPInput(label: "Kode dari perangkat lain, contoh 123456", code: $code)
                        KitOTPInput(label: "Kode yang salah", code: .constant("123456"),
                                    message: "Kode tidak cocok, coba lagi", isInvalid: true)
                    }
                }
            }

            KitColumn {
                KitSection(title: "Card") {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("T02 Bayar").font(.nail(14, .bold))
                                Text("Codex, dari spec bagian 3").font(.nail(13)).foregroundStyle(Theme.secondary)
                            }
                            Spacer(minLength: 8)
                            IconButton(systemImage: "ellipsis", help: "Menu T02", size: 40) {}
                        }
                        Text("Kode QR tampil dan berubah setelah dibayar.")
                            .font(.nail(14))
                            .padding(.top, 12)
                        HStack {
                            Badge("Develop", tone: .running)
                            Spacer(minLength: 12)
                            Button("Buka ruang agent") {}
                                .buttonStyle(.plain)
                                .font(.nail(14, .semibold))
                                .foregroundStyle(Theme.coralText)
                        }
                        .padding(.top, 16)
                    }
                    .kitCard()
                }

                KitSection(title: "Time Picker") {
                    KitTimePicker(label: "Jam mulai", selection: $time, options: [
                        KitOption("06.00", "06.00", detail: "pagi"),
                        KitOption("07.00", "07.00", detail: "pagi"),
                        KitOption("12.00", "12.00", detail: "siang"),
                        KitOption("20.00", "20.00", detail: "malam"),
                    ])
                }

                KitSection(title: "Color Picker") {
                    KitColorPicker(selection: $color)
                }
            }

            KitColumn {
                KitSection(title: "Notification Stack") {
                    VStack(alignment: .leading, spacing: 28) {
                        KitNotificationStack(notices: [notice].compactMap { $0 }) { _ in
                            withAnimation(Theme.ease(reduceMotion)) { notice = nil }
                        }
                        KitNotificationStack(notices: [])
                    }
                }

                KitSection(title: "Progress Tracker") {
                    VStack(alignment: .leading, spacing: 24) {
                        ProgressTracker(title: "Penyiapan Nail", steps: [
                            TrackerStep("1", "Pilih folder project", .done),
                            TrackerStep("2", "Pasang Claude", .done),
                            TrackerStep("3", "Susun satu alur", .running),
                            TrackerStep("4", "Coba pekerjaan pertama", .notStarted),
                        ])
                        ProgressTracker(title: "T02 Bayar", steps: [
                            TrackerStep("dev", "Develop", .waiting),
                            TrackerStep("test", "Test", .notStarted),
                            TrackerStep("review", "Review", .notStarted),
                        ])
                    }
                }

                KitSection(title: "Change Summary") {
                    ChangeSummary(title: "Dibanding minggu lalu", period: "7 hari", rows: [
                        ChangeRow("selesai", "Ticket selesai", "naik 5", symbol: "checkmark"),
                        ChangeRow("tunggu", "Waktu menunggu Anda", "turun 40 menit", symbol: "clock"),
                        ChangeRow("gagal", "Tes gagal", "naik 2", good: false, symbol: "exclamationmark"),
                    ])
                }

                KitSection(title: "Tips Panel") {
                    KitTipsPanel(tips: [
                        KitTip(id: "t1", title: "Matikan tahap Desain UI",
                               detail: "Kalau tampilannya belum berubah.", action: "Ubah alur"),
                        KitTip(id: "t2", title: "Pakai Return untuk Lanjut",
                               detail: "Di percakapan, Shift-Return untuk baris baru.", action: "Buka"),
                    ])
                }

                KitSection(title: "Empty State") {
                    EmptyState(title: "Belum ada pekerjaan",
                               detail: "Pekerjaan yang Anda mulai muncul di sini.",
                               symbol: "tray",
                               action: (title: "Mulai yang pertama", run: {}))
                }
            }
        }
    }
}
