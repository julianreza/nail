import NailCore
import SwiftUI

/// Pemilih skill untuk satu tahap: hanya skill yang cocok dengan jenis tahapnya,
/// bisa dicari, dan menjelaskan satu kalimat.
struct SkillPicker: View {
    @Binding var skill: String
    let kind: StageKind

    @State private var query = ""
    @State private var isOpen = false

    private var options: [SkillInfo] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return SkillInfo.builtIns.filter { info in
            guard info.kinds.contains(kind) else { return false }
            guard !needle.isEmpty else { return true }
            return info.name.localizedCaseInsensitiveContains(needle)
                || info.summary.localizedCaseInsensitiveContains(needle)
        }
    }

    private var current: SkillInfo? {
        SkillInfo.builtIns.first { $0.id == skill }
    }

    var body: some View {
        Button {
            isOpen.toggle()
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Skill").font(.nail(13)).foregroundStyle(Theme.secondary)
                    Text(current?.name ?? (skill.isEmpty ? "Pilih skill" : skill))
                        .font(.nail(14, .semibold))
                        .foregroundStyle(Theme.text)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.secondary)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: Theme.fieldHeight)
            .surface(Capsule(), .raised, amount: 0.9)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusable(interactions: .activate)
        .accessibilityLabel("Skill tahap: \(current?.name ?? skill)")
        .accessibilityHint("Buka daftar skill yang cocok untuk jenis tahap ini")
        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
            panel
        }
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 12) {
            KitTextField("Cari skill", text: $query, placeholder: "Nama atau kegunaan")
            ScrollView {
                VStack(spacing: 4) {
                    if options.isEmpty {
                        Text("Tidak ada skill yang cocok untuk jenis tahap ini.")
                            .font(.nail(13))
                            .foregroundStyle(Theme.secondary)
                            .padding(.vertical, 12)
                    }
                    ForEach(options) { info in
                        row(info)
                    }
                }
            }
            .frame(maxHeight: 280)
        }
        .padding(16)
        .frame(width: 340, alignment: .leading)
        .background(Theme.base)
        .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    private func row(_ info: SkillInfo) -> some View {
        let selected = info.id == skill
        return Button {
            skill = info.id
            isOpen = false
        } label: {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(info.name).font(.nail(14, .semibold))
                    Text(info.summary)
                        .font(.nail(12))
                        .foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.text)
                }
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surface(RoundedRectangle(cornerRadius: Theme.rowRadius, style: .continuous),
                     selected ? .sunken : .flat, amount: 0.8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(info.name). \(info.summary)")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}
