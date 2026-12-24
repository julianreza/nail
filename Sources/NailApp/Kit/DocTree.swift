import SwiftUI

/// Daftar dokumen dan folder. Folder bisa dibuka-tutup, satu baris bisa dipilih.
struct DocTree: View {
    let nodes: [DocNode]
    @Binding var selection: String?
    /// Id dokumen yang sudah selesai, ditandai centang di kanannya.
    var done: Set<String> = []

    @State private var collapsed: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rows, id: \.node.id) { row in
                self.row(row.node, depth: row.depth)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Dokumen")
    }

    private struct Row {
        let node: DocNode
        let depth: Int
    }

    /// Semua baris yang terlihat; anak folder yang ditutup tidak ikut.
    private var rows: [Row] {
        func walk(_ list: [DocNode], _ depth: Int) -> [Row] {
            list.flatMap { node -> [Row] in
                let head = [Row(node: node, depth: depth)]
                guard let children = node.children, !collapsed.contains(node.id) else { return head }
                return head + walk(children, depth + 1)
            }
        }
        return walk(nodes, 0)
    }

    private func row(_ node: DocNode, depth: Int) -> some View {
        let isFolder = node.children != nil
        let isOpen = !collapsed.contains(node.id)
        let selected = selection == node.id
        return Button {
            if isFolder {
                if isOpen { collapsed.insert(node.id) } else { collapsed.remove(node.id) }
            } else {
                selection = node.id
            }
        } label: {
            HStack(spacing: 8) {
                Group {
                    if isFolder {
                        Image(systemName: isOpen ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Theme.secondary)
                    }
                }
                .frame(width: 16)
                Image(systemName: isFolder ? "folder" : "doc.text")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(isFolder ? Theme.secondary : Theme.secondary)
                Text(node.name).font(.nail(14, selected ? .semibold : .medium))
                Spacer(minLength: 8)
                if let children = node.children, !children.isEmpty {
                    Text("\(children.count)").font(.nail(13)).foregroundStyle(Theme.secondary)
                } else if done.contains(node.id) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.secondary)
                }
            }
            .foregroundStyle(Theme.text)
            .padding(.leading, CGFloat(depth) * 16 + 14)
            .padding(.trailing, 14)
            .frame(minHeight: 40, alignment: .leading)
            .surface(RoundedRectangle(cornerRadius: Theme.rowRadius, style: .continuous),
                     selected ? .sunken : .flat,
                     amount: 0.9,
                     fill: selected ? Theme.base : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}
