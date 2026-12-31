import NailCore
import SwiftUI

/// Tim: daftar peran di kiri dan rinciannya di kanan. Tahap dibagi di layar Alur; di sini hanya terlihat.
struct TeamScreen: View {
    let model: AppModel

    @State private var selectedID: String?
    @State private var width: CGFloat = 1000
    /// Fokusnya satu untuk seluruh daftar, dan panah memindahkan pilihannya.
    @FocusState private var listFocused: Bool
    /// Klik memberi fokus tanpa garis fokus papan ketik.
    @State private var wasClicked = false

    static let listWidth: CGFloat = 236
    /// Di bawah lebar ini daftar pindah ke atas rinciannya.
    static let wide: CGFloat = 760

    init(model: AppModel, selecting id: String? = nil) {
        self.model = model
        _selectedID = State(initialValue: id ?? model.team.first?.id)
    }

    private var selected: Role? { model.team.first { $0.id == selectedID } ?? model.team.first }

    var body: some View {
        ShadowScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                if let selected {
                    let layout = width < Self.wide
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 28)) : AnyLayout(HStackLayout(alignment: .top, spacing: 30))
                    layout {
                        list(selected)
                        RoleDetail(model: model, role: selected) { delete(selected) }
                            .id(selected.id)
                            .frame(maxWidth: 760, alignment: .leading)
                    }
                } else {
                    EmptyState(title: "Belum ada peran", detail: "Semua tahap dikerjakan atas nama agent-nya.", symbol: "person.2",
                               action: ("Pulihkan tim bawaan", restore))
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .padding(.top, 24)
            .padding(.leading, 20)
            .padding(.trailing, 32)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Tim").font(.system(size: 28, weight: .bold)).tracking(-0.03)
                Text("\(model.team.count) peran, berlaku untuk semua alur").font(.nail(14)).foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 16)
            if !model.team.isEmpty, !model.missingRoles.isEmpty {
                KitButton("Pulihkan peran bawaan", symbol: "arrow.uturn.backward", action: restore)
                    .help("Mengembalikan \(model.missingRoles.map(\.name).joined(separator: ", "))")
            }
            KitButton("Tambah peran", symbol: "plus") { selectedID = model.addRole().id }
        }
    }

    private func list(_ selected: Role) -> some View {
        let isWide = width >= Self.wide
        return VStack(alignment: .leading, spacing: 6) {
            ForEach(model.team) { role in
                RoleRow(role: role, stages: stageNames(role), isSelected: role.id == selected.id) {
                    wasClicked = true
                    listFocused = true
                    selectedID = role.id
                }
                    .kitFocusRing(listFocused && !wasClicked && role.id == selected.id, RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
        }
        // Ruang di atas dan bawah untuk mulut lekukannya.
        .padding(.vertical, isWide ? 44 : 6)
        .padding(.leading, 6)
        .padding(.trailing, isWide ? 0 : 6)
        .frame(width: isWide ? Self.listWidth : nil, alignment: .leading)
        .frame(maxWidth: isWide ? nil : .infinity, alignment: .leading)
        .liquidMarker(.vertical) { span in
            if isWide { Surface(shape: OpenCapsule(span: span)) } else { Surface(shape: span, depth: .sunken) }
        }
        .background { if !isWide { Surface(shape: RoundedRectangle(cornerRadius: OpenCapsule.corner)) } }
        .meltCard(OpenCapsule.corner)
        .focusable()
        .focused($listFocused)
        .focusEffectDisabled()
        .onChange(of: listFocused) { if !listFocused { wasClicked = false } }
        .onKeyPress(keys: [.upArrow, .downArrow]) { press in
            guard let index = model.team.firstIndex(where: { $0.id == selected.id }) else { return .ignored }
            let next = index + (press.key == .upArrow ? -1 : 1)
            wasClicked = false
            if model.team.indices.contains(next) { selectedID = model.team[next].id }
            return .handled
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Daftar peran")
    }

    /// Nama tahapnya tanpa pengulangan, urut kemunculannya di alur.
    private func stageNames(_ role: Role) -> [String] {
        model.heldStages(role.id).flatMap(\.stages).map(\.name).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    private func restore() {
        model.restoreBuiltInRoles()
        selectedID = selectedID ?? model.team.first?.id
    }

    private func delete(_ role: Role) {
        let index = model.team.firstIndex { $0.id == role.id } ?? 0
        model.deleteRole(role.id)
        selectedID = model.team.isEmpty ? nil : model.team[min(index, model.team.count - 1)].id
    }
}

private struct RoleRow: View {
    let role: Role
    let stages: [String]
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        let detail = stages.isEmpty ? "Belum memegang tahap" : stages.joined(separator: ", ")
        Button(action: select) {
            HStack(spacing: 12) {
                Image(systemName: role.symbol).font(.system(size: 15, weight: .semibold)).frame(width: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(role.name).font(.nail(14, isSelected ? .bold : .medium))
                    Text(detail).font(.nail(12)).foregroundStyle(Theme.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 4)
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 16)
            .frame(height: 58)
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
        .markerSpot(role.id, isSelected, radius: 24)
        .focusable(false)
        .help(detail)
        .accessibilityLabel("\(role.name), \(detail)")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

/// Isi satu peran. Perubahan langsung diteruskan ke tim, yang menyimpannya sendiri.
private struct RoleDetail: View {
    let model: AppModel
    let role: Role
    let onDelete: () -> Void

    /// Bisa berisi nama yang belum sah; yang tersimpan tetap nama terakhir yang sah.
    @State private var name: String
    /// Nama sebelum isiannya mulai diketik, dipakai lagi kalau ketikannya ditolak.
    @State private var keptName: String
    @FocusState private var editsName: Bool
    @State private var typesModel: Bool
    @State private var picksSymbol = false
    @State private var confirmsDelete = false

    private static let otherModel = "lain"
    private static let symbols = [
        ("safari", "Kompas"), ("paintbrush", "Kuas"), ("point.3.connected.trianglepath.dotted", "Susunan"),
        ("chevron.left.forwardslash.chevron.right", "Kode"), ("checkmark.shield", "Perisai"), ("magnifyingglass", "Kaca pembesar"),
        ("lock.shield", "Gembok"), ("gauge.with.needle", "Pengukur"), ("text.book.closed", "Buku"), ("lightbulb", "Lampu"),
        ("chart.bar", "Grafik"), ("person", "Orang"),
    ]

    init(model: AppModel, role: Role, onDelete: @escaping () -> Void) {
        self.model = model
        self.role = role
        self.onDelete = onDelete
        _name = State(initialValue: role.name)
        _keptName = State(initialValue: role.name)
        _typesModel = State(initialValue: role.model.map { model in !Role.models.contains { $0.0 == model } } ?? false)
    }

    private var original: Role? { Role.builtIns.first { $0.id == role.id } }

    var body: some View {
        let held = model.heldStages(role.id)
        let issue = Role.nameIssue(name, for: role.id, in: model.team)
        VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .top, spacing: 16) {
                symbolButton
                KitTextField("Nama", text: Binding { name } set: { new in
                    name = new
                    change { $0.name = Role.nameIssue(new, for: role.id, in: model.team) == nil ? new : keptName }
                }, placeholder: "Nama peran", message: issue, isInvalid: issue != nil)
                    .focused($editsName)
                    .onChange(of: editsName) { if editsName { keptName = role.name } }
            }
            KitTextArea("Cara kerja", text: Binding { role.way } set: { way in change { $0.way = way } },
                        placeholder: "Tulis bagaimana peran ini harus bekerja, mis. \"Tanyakan dulu sebelum mengubah data.\"", lines: 5...14)
            modelFields
            stages(held)
            footer(held)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Rincian peran \(role.name)")
        .confirmationDialog("Hapus peran \(role.name)?", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("Hapus peran", role: .destructive, action: onDelete)
            Button("Batal", role: .cancel) {}
        } message: {
            Text(Self.warning(held))
        }
    }

    static func warning(_ held: [(workflow: Workflow, stages: [Stage])]) -> String {
        let kept = "Pekerjaan yang sudah ada tidak berubah."
        guard !held.isEmpty else { return kept }
        let parts = held.map { "\($0.stages.map(\.name).formatted(.list(type: .and).locale(Locale(identifier: "id")))) di \($0.workflow.name)" }
        return "\(parts.joined(separator: "; ")) menjadi tanpa peran. \(kept)"
    }

    private func change(_ edit: (inout Role) -> Void) {
        guard var new = model.team.first(where: { $0.id == role.id }) else { return }
        edit(&new)
        model.updateRole(new)
    }

    private var symbolButton: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Simbol").font(.nail(13)).foregroundStyle(Theme.secondary)
            IconButton(systemImage: role.symbol, help: "Ganti simbol", look: .raised) { picksSymbol.toggle() }
                .popover(isPresented: $picksSymbol, arrowEdge: .bottom) {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(44), spacing: 8), count: 4), spacing: 8) {
                        ForEach(Self.symbols, id: \.0) { symbol, name in
                            IconButton(systemImage: symbol, help: name, isOn: symbol == role.symbol) {
                                change { $0.symbol = symbol }
                                picksSymbol = false
                            }
                        }
                    }
                    .padding(16)
                    .background(Theme.base)
                }
        }
    }

    private var modelFields: some View {
        HStack(alignment: .top, spacing: 18) {
            KitSelect(selection: Binding {
                typesModel ? Self.otherModel : role.model ?? ""
            } set: { choice in
                typesModel = choice == Self.otherModel
                change { $0.model = choice.isEmpty || choice == Self.otherModel ? nil : choice }
            }, options: [KitOption("", "Bawaan Claude", detail: "Mengikuti pilihan di Claude Code")]
                + Role.models.map { KitOption($0.0, $0.1) }
                + [KitOption(Self.otherModel, "Nama lain…", detail: "Ketik nama modelnya")], label: "Model")
                .frame(maxWidth: 280)
            if typesModel {
                KitTextField("Nama model", text: Binding { role.model ?? "" } set: { text in
                    let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    change { $0.model = text.isEmpty ? nil : text }
                }, placeholder: "Kosong berarti bawaan Claude")
            }
        }
    }

    private func stages(_ held: [(workflow: Workflow, stages: [Stage])]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Tahap yang dipegang").font(.nail(13)).foregroundStyle(Theme.secondary)
            if held.isEmpty {
                HStack(spacing: 16) {
                    Text("Belum memegang tahap. Berikan tahapnya di layar Alur.").font(.nail(14))
                    KitButton("Buka Alur", compact: true) { model.select(.workflows) }
                }
            }
            ForEach(held, id: \.workflow.id) { workflow, stages in
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    Text(workflow.name).font(.nail(14)).frame(width: 150, alignment: .leading)
                    KitFlow(spacing: 10, rowSpacing: 10) {
                        ForEach(stages) { stage in
                            KitButton(stage.name, compact: true) { model.openStage(stage.id, in: workflow.id) }
                                .help("Buka tahap ini di layar Alur")
                                .accessibilityLabel("\(stage.name) di \(workflow.name), buka di layar Alur")
                        }
                    }
                }
            }
        }
    }

    private func footer(_ held: [(workflow: Workflow, stages: [Stage])]) -> some View {
        HStack(spacing: 14) {
            KitButton("Hapus peran", role: .destructive, symbol: "trash") { confirmsDelete = true }
            if let original, original != role {
                KitButton("Kembalikan bawaan", symbol: "arrow.uturn.backward") {
                    model.resetRole(role.id)
                    name = model.team.first { $0.id == role.id }?.name ?? original.name
                    keptName = name
                    typesModel = false
                }
                .help("Mengembalikan nama, cara kerja, dan model bawaan")
            }
            Spacer(minLength: 12)
            Text("Berlaku untuk pekerjaan baru").font(.nail(13)).foregroundStyle(Theme.secondary)
        }
    }
}
