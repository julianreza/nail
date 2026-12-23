import SwiftUI

/// Halaman "Bekerja dengan agent" pada galeri.
struct AgentPage: View {
    @State private var decisions: [Decision] = [
        Decision(id: "d1", title: "Setujui spec?", detail: "03-spec.md, 12 bagian",
                 primary: "Setujui", secondary: "Tinjau"),
        Decision(id: "d2", title: "T03 minta izin menjalankan perintah",
                 detail: "npm install chart-lib", primary: "Izinkan sekali", secondary: "Tolak"),
    ]
    @State private var answered: String?
    @State private var accepted = false
    @State private var reaction: String?
    @State private var ticker = 128
    @State private var comment = ""
    @State private var release = "Kabar rilis 1.4: pembayaran QRIS kini menampilkan kode yang berubah setelah dibayar."
    @State private var document: String? = "03-spec.md"

    private static let code = """
    const qr = await buatQR(pesanan)
    if (qr.sisa < 30) {
      await perbarui(qr)
    }
    return tampilkan(qr)
    """

    var body: some View {
        KitColumns {
            KitColumn {
                KitSection(title: "Tool Call Card") {
                    ToolCallGroup(label: "Memakai 3 alat · 2,4 dtk") {
                        ToolCallCard(name: "Read", summary: "Membaca spec/03-spec.md", state: .done, note: "12 ms")
                        ToolCallCard(name: "Edit", summary: "Mengubah 3 file: bayar.ts, qr.ts, uji.ts",
                                     state: .done, note: "0,8 dtk",
                                     output: "$ npm test\n12 tes lulus")
                        ToolCallCard(name: "Bash", summary: "Tes gagal: tombol tidak mengirim pesanan",
                                     state: .failed, note: "gagal",
                                     output: "AssertionError: tombol tidak mengirim pesanan\n  di bayar.test.ts:42")
                    }
                }

                KitSection(title: "Thinking Loader") {
                    VStack(alignment: .leading, spacing: 14) {
                        ThinkingLoader(phase: "Menulis spec")
                        ThinkingLoader(phase: "Spec selesai", done: true)
                    }
                }

                KitSection(title: "Message Actions") {
                    VStack(alignment: .leading, spacing: 24) {
                        HStack(alignment: .top, spacing: 14) {
                            KitAvatar(initials: "", size: 40, symbol: "asterisk")
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Kode QR tampil dan berubah setelah dibayar. Sisa kuota dicek tiap 30 detik.")
                                    .font(.nail(14))
                                    .frame(minHeight: 66, alignment: .top)
                                MessageActions(copied: false, version: (2, 3), rating: nil)
                            }
                        }
                        HStack(alignment: .top, spacing: 14) {
                            KitAvatar(initials: "", size: 40, symbol: "asterisk")
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Balasan ini dinilai kurang, jadi alasan yang bisa dipilih muncul di bawahnya.")
                                    .font(.nail(14))
                                MessageActions(copied: true, version: nil, rating: -1, speaking: true)
                            }
                        }
                    }
                }

                KitSection(title: "Code Block") {
                    CodeBlock(Self.code, filename: "checkout.ts", highlighted: [2, 3])
                }

                KitSection(title: "Number Ticker") {
                    KitNumberTicker(value: ticker, caption: "baris ditulis hari ini") { ticker += 7 }
                }

                KitSection(title: "Shimmer Loader") {
                    KitShimmerLoader()
                }
            }

            KitColumn {
                KitSection(title: "Decision Inbox") {
                    VStack(alignment: .leading, spacing: 28) {
                        DecisionInbox(decisions: decisions, lastAnswered: answered) { decision, _ in
                            decisions.removeAll { $0.id == decision.id }
                            answered = "\(decision.primary) untuk \(decision.title)"
                        } onUndo: {
                            answered = nil
                        }
                        DecisionInbox(decisions: [])
                    }
                }

                KitSection(title: "Smart Recommendation") {
                    VStack(alignment: .leading, spacing: 28) {
                        Recommendation(title: "Codex", caption: "Saran agent untuk Develop",
                                       reason: "Codex menyelesaikan 12 ticket develop tanpa tes gagal di project ini.",
                                       alternatives: [
                                           KitOption("claude", "Claude", detail: "9 ticket, 1 gagal"),
                                           KitOption("hermes", "Hermes", detail: "belum dinilai"),
                                       ],
                                       onAccept: { _ in accepted = true },
                                       accepted: accepted,
                                       onUndo: { accepted = false })
                        Recommendation(title: "Claude", caption: "Saran agent untuk Review",
                                       reason: "Claude menemukan 4 dari 5 masalah pada percobaan pertama.",
                                       accepted: true)
                    }
                }

                KitSection(title: "Reaction Bar") {
                    KitReactionBar(reactions: [
                        ("hand.thumbsup", 4, reaction == "hand.thumbsup"),
                        ("checkmark.circle", 2, reaction == "checkmark.circle"),
                        ("bolt", 1, reaction == "bolt"),
                    ]) { symbol in
                        reaction = reaction == symbol ? nil : symbol
                    }
                }

                KitSection(title: "Text Reveal") {
                    KitTextReveal(text: "Rel alur menunjukkan setiap ticket pindah tahap.",
                                  badge: "Efek gerak")
                }

                KitSection(title: "Grid Background") {
                    KitGridBackground {
                        Text("Papan alur kosong").font(.nail(14, .bold))
                    }
                }

                KitSection(title: "Tree View") {
                    DocTree(nodes: [
                        DocNode("d", "docs/ai", children: [
                            DocNode("spec", "03-spec.md"),
                            DocNode("tickets", "tickets", children: [
                                DocNode("t01", "T01-login.md"),
                                DocNode("t02", "T02-bayar.md"),
                            ]),
                            DocNode("review", "review"),
                        ]),
                    ], selection: $document)
                }
            }

            KitColumn {
                KitSection(title: "Comment Thread") {
                    KitCommentThread(title: "Komentar di bagian 3",
                                     subtitle: "2 terbuka",
                                     comments: [
                                         KitComment(id: "c1", author: "Anda", initials: "AN", when: "10.02",
                                                    text: "Bagian ini belum menyebut apa yang terjadi kalau kode kedaluwarsa.",
                                                    isOwner: true),
                                         KitComment(id: "c2", author: "Claude", initials: "", when: "10.04",
                                                    text: "Sudah ditambahkan: kode diperbarui tiap 30 detik."),
                                     ],
                                     working: "Claude mengubah spec",
                                     draft: $comment)
                }

                KitSection(title: "Email Draft") {
                    KitEmailDraft(title: "Kabar rilis 1.4",
                                  detail: "Dari 6 ticket yang selesai",
                                  to: "Pengguna toko",
                                  body_: $release,
                                  attachment: "rilis.md",
                                  tags: ["ringkas", "bahasa Indonesia"])
                }

                KitSection(title: "Permission Banner") {
                    PermissionBanner(command: "npm install chart-lib",
                                     detail: "T03 Laporan, Claude",
                                     onDecide: { _ in })
                }
            }
        }
    }
}
