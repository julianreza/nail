import SwiftUI

/// Satu baris di menu: judul, simbol, pintasan, submenu, atau aksi yang menghapus.
struct KitMenuItem: Identifiable, Equatable {
    let id: String
    let title: String
    var symbol: String?
    var shortcut: String?
    var submenu: [KitMenuItem]?
    var destructive = false
    var separatorBefore = false

    init(_ id: String, _ title: String, symbol: String? = nil, shortcut: String? = nil,
         submenu: [KitMenuItem]? = nil, destructive: Bool = false, separatorBefore: Bool = false) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.shortcut = shortcut
        self.submenu = submenu
        self.destructive = destructive
        self.separatorBefore = separatorBefore
    }
}

/// Menu turun dari satu tombol.
struct KitDropdownMenu: View {
    let label: String
    var symbol: String?
    let items: [KitMenuItem]
    var onSelect: (KitMenuItem) -> Void = { _ in }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            KitButton(label, symbol: symbol) {
                withAnimation(Theme.ease(reduceMotion)) { open.toggle() }
            }
            if open {
                panel(items)
            }
        }
    }

    /// Panel menu; dipakai juga oleh menu lain supaya bentuknya sama.
    static func panel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .padding(8)
            .frame(minWidth: 240, alignment: .leading)
            .surface(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    private func panel(_ items: [KitMenuItem]) -> some View {
        Self.panel {
            ForEach(items) { item in
                if item.separatorBefore {
                    Color.clear
                        .frame(height: 3)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 6)
                        .surface(Capsule(), .sunken, amount: 0.6)
                }
                Button {
                    onSelect(item)
                    withAnimation(Theme.ease(reduceMotion)) { open = false }
                } label: {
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
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if let submenu = item.submenu {
                    Self.panel {
                        ForEach(submenu) { child in
                            Button {
                                onSelect(child)
                            } label: {
                                HStack(spacing: 12) {
                                    if let symbol = child.symbol {
                                        Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).frame(width: 18)
                                    }
                                    Text(child.title).font(.nail(14))
                                    Spacer(minLength: 12)
                                }
                                .foregroundStyle(Theme.text)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.leading, 16)
                    .padding(.bottom, 4)
                }
            }
        }
    }
}
