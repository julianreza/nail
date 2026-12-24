/// Keterangan satu skill, untuk dipilih pemilik saat menyusun alur.
public struct SkillInfo: Identifiable, Hashable, Sendable {
    public let id, name, summary: String
    /// Jenis tahap yang cocok memakai skill ini.
    public let kinds: [StageKind]

    public init(id: String, name: String, summary: String, kinds: [StageKind]) {
        self.id = id
        self.name = name
        self.summary = summary
        self.kinds = kinds
    }

    public static let builtIns: [SkillInfo] = [
        SkillInfo(id: "brainstorm", name: "Brainstorm",
                  summary: "Menggali ide lewat tanya jawab sampai maksudnya jelas.", kinds: [.conversation]),
        SkillInfo(id: "grill", name: "Grill me",
                  summary: "Menguji rencana dengan pertanyaan tajam untuk mencari celahnya.", kinds: [.conversation]),
        SkillInfo(id: "spec", name: "Spec",
                  summary: "Menulis kebutuhan dan kriteria selesai dalam satu dokumen.", kinds: [.document]),
        SkillInfo(id: "desain-ui", name: "Desain UI",
                  summary: "Menjabarkan layar, alur, dan teks tampilan sebelum dibangun.", kinds: [.document]),
        SkillInfo(id: "cari-penyebab", name: "Cari penyebab",
                  summary: "Mereproduksi bug dan mencari akar masalahnya sebelum diperbaiki.", kinds: [.document]),
        SkillInfo(id: "riset", name: "Riset",
                  summary: "Mengumpulkan dan membandingkan pilihan sebelum diputuskan.", kinds: [.document]),
        SkillInfo(id: "ticket", name: "Ticket",
                  summary: "Memecah spec menjadi ticket kecil beserta ketergantungannya.", kinds: [.ticketSplit]),
        SkillInfo(id: "develop", name: "Develop",
                  summary: "Mengerjakan satu ticket di worktree-nya sendiri.", kinds: [.work]),
        SkillInfo(id: "test", name: "Test",
                  summary: "Menulis dan menjalankan tes untuk hasil ticket.", kinds: [.check]),
        SkillInfo(id: "review", name: "Review",
                  summary: "Membaca perubahan dan melaporkan temuan tanpa mengubah kode.", kinds: [.check]),
        SkillInfo(id: "keamanan", name: "Cek keamanan",
                  summary: "Mencari celah keamanan pada perubahan.", kinds: [.check]),
        SkillInfo(id: "performa", name: "Cek performa",
                  summary: "Mencari bagian yang lambat atau boros pada perubahan.", kinds: [.check]),
        SkillInfo(id: "catat", name: "Catat",
                  summary: "Merangkum keputusan dan hasil pekerjaan untuk dibaca lagi nanti.", kinds: [.document]),
    ]
}
