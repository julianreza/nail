import NailCore
import SwiftUI

/// Pencarian cepat (⌘K): satu isian untuk membuka pekerjaan, ticket, dokumen, alur,
/// dan perintah. Panah memilih, Return membuka, Esc menutup.
struct CommandPalette: View {
    let entries: [PaletteEntry]
    let onClose: () -> Void

    @State private var query: String
    @State private var selectedID: String?
    @FocusState private var focused: Bool

    init(entries: [PaletteEntry], query: String = "", onClose: @escaping () -> Void) {
        self.entries = entries
        self.onClose = onClose
        _query = State(initialValue: query)
    }

    private var results: [PaletteEntry] {
        let byID = Dictionary(entries.map { ($0.id, $0) }) { first, _ in first }
        return searchPalette(query, in: entries.map(\.item)).compactMap { byID[$0.id] }
    }

    /// Yang ditandai: pilihan pemilik, atau hasil teratas.
    private func current(in results: [PaletteEntry]) -> PaletteEntry? {
        results.first { $0.id == selectedID } ?? results.first
    }

    var body: some View {
        let results = results
        let current = current(in: results)
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.secondary)
                TextField("Cari pekerjaan, ticket, dokumen, atau perintah", text: $query)
                    .textFieldStyle(.plain)
                    .font(.nail(16))
                    .focused($focused)
                    // Dibaca saat tombol ditekan: TextField menyimpan closure lama, jadi
                    // `current` dari body bisa tertinggal satu pilihan.
                    .onSubmit { run(self.current(in: self.results)) }
                    .onKeyPress(.downArrow) { move(1) }
                    .onKeyPress(.upArrow) { move(-1) }
                    .onExitCommand(perform: onClose)
                    .accessibilityLabel("Pencarian cepat")
            }
            .padding(.horizontal, 18)
            .frame(height: 52)
            .surface(Capsule(), .sunken)
            .padding(16)

            if results.isEmpty {
                Text("Tidak ada yang cocok dengan \"\(query)\".")
                    .font(.nail(14))
                    .foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(results) { entry in
                                row(entry, selected: entry.id == current?.id).id(entry.id)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 2)
                    }
                    .frame(height: min(CGFloat(results.count) * 54 + 4, 382))
                    .onChange(of: selectedID) { _, id in
                        if let id { proxy.scrollTo(id) }
                    }
                }
            }

            HStack(spacing: 8) {
                Kbd("↑")
                Kbd("↓")
                Text("pilih")
                Kbd("↩").padding(.leading, 10)
                Text("buka")
                Kbd("esc").padding(.leading, 10)
                Text("tutup")
                Spacer(minLength: 0)
                Text("\(results.count) hasil")
            }
            .font(.nail(12))
            .foregroundStyle(Theme.secondary)
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .frame(width: 640)
        // Bayangan hanya untuk panelnya; pada tumpukan ini ia ikut jatuh dari setiap baris.
        .background {
            RoundedRectangle(cornerRadius: Theme.sectionRadius, style: .continuous)
                .fill(Theme.base)
                .shadow(color: .black.opacity(0.28), radius: 22, y: Capture.flip(9))
        }
        .onAppear { focused = true }
        .onChange(of: query) { _, _ in selectedID = nil }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    private func row(_ entry: PaletteEntry, selected: Bool) -> some View {
        Button { run(entry) } label: {
            HStack(spacing: 14) {
                Image(systemName: entry.symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.secondary)
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.item.title).font(.nail(14, .semibold)).lineLimit(1)
                    Text(entry.item.subtitle).font(.nail(12)).foregroundStyle(Theme.secondary).lineLimit(1)
                }
                Spacer(minLength: 12)
                Text(entry.kind)
                    .font(.nail(12))
                    .foregroundStyle(entry.kind == "Butuh Anda" ? Theme.coralText : Theme.secondary)
            }
            .padding(.horizontal, 14)
            .frame(height: 52)
            .surface(RoundedRectangle(cornerRadius: Theme.rowRadius, style: .continuous),
                     selected ? .sunken : .flat, amount: 0.8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(entry.kind): \(entry.item.title), \(entry.item.subtitle)")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func move(_ step: Int) -> KeyPress.Result {
        let results = results
        guard !results.isEmpty else { return .handled }
        let index = results.firstIndex { $0.id == current(in: results)?.id } ?? 0
        selectedID = results[(index + step + results.count) % results.count].id
        return .handled
    }

    private func run(_ entry: PaletteEntry?) {
        guard let entry else { return }
        onClose()
        entry.run()
    }
}

/// Isi satu dokumen, dibuka dari pencarian cepat.
struct DocumentSheet: View {
    let document: OpenDocument
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(document.title).font(.system(size: 22, weight: .bold))
                    Text(document.subtitle).font(.nail(13)).foregroundStyle(Theme.secondary)
                }
                Spacer(minLength: 16)
                KitButton("Tutup", action: onClose).keyboardShortcut(.cancelAction)
            }
            ScrollView {
                MarkdownText(document.text)
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .surface(RoundedRectangle(cornerRadius: 20, style: .continuous), .flat, fill: Theme.reading)
        }
        .padding(28)
        .frame(width: 640, height: 560)
        .background(Theme.base)
        .foregroundStyle(Theme.text)
    }
}
