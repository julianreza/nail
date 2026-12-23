import SwiftUI

/// Menu pemilik: identitas, beberapa aksi, dan satu baris kemajuan penyiapan.
struct KitProfileMenu: View {
    let name: String
    var detail: String?
    var initials: String
    var status: Color?
    let rows: [KitMenuItem]
    var progress: (label: String, value: String, fraction: Double)?
    var onSelect: (KitMenuItem) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                KitAvatar(initials: initials, size: 48, status: status)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.nail(14, .bold))
                    if let detail {
                        Text(detail).font(.nail(13)).foregroundStyle(Theme.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 14)

            ForEach(rows) { row in
                Button {
                    onSelect(row)
                } label: {
                    HStack(spacing: 12) {
                        if let symbol = row.symbol {
                            Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).frame(width: 18)
                        }
                        Text(row.title).font(.nail(14))
                        Spacer(minLength: 12)
                        if let shortcut = row.shortcut { Kbd(shortcut) }
                    }
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            if let progress {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(progress.label).font(.nail(13)).foregroundStyle(Theme.secondary)
                        Spacer(minLength: 8)
                        Text(progress.value).font(.nail(13)).foregroundStyle(Theme.secondary)
                    }
                    Color.clear
                        .frame(height: 14)
                        .surface(Capsule(), .sunken, amount: 0.6)
                        .overlay(alignment: .leading) {
                            GeometryReader { geometry in
                                Capsule().fill(Theme.coral)
                                    .frame(width: max(0, geometry.size.width * progress.fraction))
                            }
                            .padding(4)
                        }
                }
                .padding(.horizontal, 12)
                .padding(.top, 14)
                .padding(.bottom, 8)
            }
        }
        .padding(10)
        .frame(maxWidth: 300, alignment: .leading)
        .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }
}

/// Satu kelompok saringan dengan beberapa pilihan.
struct KitFilterGroup: Identifiable, Equatable {
    let id: String
    let name: String
    var options: [KitOption]
    var isOpen = true
}

/// Menu saringan: pil saringan aktif, lalu kelompok pilihannya.
struct KitFilterMenu: View {
    let groups: [KitFilterGroup]
    @Binding var selection: Set<String>
    /// Nama pilihan yang sedang aktif, ditampilkan sebagai pil.
    var active: [(id: String, name: String)] = []
    var onRemove: (String) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                if active.isEmpty {
                    Text("Belum ada saringan")
                        .font(.nail(13))
                        .foregroundStyle(Theme.secondary)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 4)
                } else {
                    KitFlow(spacing: 10, rowSpacing: 10) {
                        ForEach(active, id: \.id) { item in
                            HStack(spacing: 8) {
                                Text(item.name).font(.nail(13, .semibold))
                                Button {
                                    onRemove(item.id)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(Theme.secondary)
                                        .padding(4)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Lepas saringan \(item.name)")
                            }
                            .padding(.horizontal, 14)
                            .frame(minHeight: 36)
                            .surface(Capsule(), .raised, amount: 0.6)
                        }
                    }
                }
            }
            .padding(.horizontal, 4)
            .padding(.top, 2)
            .padding(.bottom, 12)

            ForEach(groups) { group in
                HStack(spacing: 12) {
                    Text(group.name).font(.nail(14, .medium))
                    Spacer(minLength: 8)
                    Text("\(group.options.filter { selection.contains($0.id) }.count) dari \(group.options.count)")
                        .font(.nail(12))
                        .foregroundStyle(Theme.secondary)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.secondary)
                }
                .padding(.horizontal, 8)
                .frame(minHeight: 44)

                if group.isOpen {
                    ForEach(group.options) { option in
                        let on = selection.contains(option.id)
                        Button {
                            if on { selection.remove(option.id) } else { selection.insert(option.id) }
                        } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    Well(shape: RoundedRectangle(cornerRadius: 9, style: .continuous), width: 26,
                                         depth: on ? .raised : .sunken, amount: 0.7,
                                         fill: on ? Theme.coral : Theme.base)
                                    if on {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(Theme.onCoral)
                                    }
                                }
                                Text(option.name).font(.nail(14, on ? .semibold : .medium))
                                Spacer(minLength: 8)
                                if let detail = option.detail {
                                    Text(detail).font(.nail(12)).foregroundStyle(Theme.secondary)
                                }
                            }
                            .foregroundStyle(Theme.text)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(on ? "dipilih" : "tidak dipilih")
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: 360, alignment: .leading)
        .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }
}
