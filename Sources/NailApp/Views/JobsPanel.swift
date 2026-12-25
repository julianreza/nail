import NailCore
import SwiftUI

/// Sidebar di dalam layar Pekerjaan: pilih project di atas, lalu pekerjaannya di bawah. Isi
/// pekerjaan yang dipilih tampil di kanannya.
struct JobsPanel: View {
    let model: AppModel

    static let width: CGFloat = 212

    @State private var shown = Capture.isOffscreen ? 1.0 : 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let projects = model.projects
        let name = model.selected?.job.project ?? projects.first?.name ?? ""
        let project = projects.first { $0.name == name }
        GeometryReader { area in
            // Yang digulir seluruh kapsulnya, supaya lekukannya tidak lepas dari barisnya.
            ShadowScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if project != nil {
                        KitSelect(selection: Binding(get: { name }, set: { model.showProject($0) }),
                                  options: projects.map { KitOption($0.name, $0.name, detail: "\($0.jobs.count) pekerjaan", symbol: "folder") })
                            .accessibilityLabel("Project \(name)")
                            .padding(.horizontal, 6)
                            .padding(.top, 6)
                            .padding(.bottom, 18)
                    }
                    ForEach(project?.jobs ?? []) { runner in
                        JobRow(job: runner.job, isWaiting: model.attention.contains { $0.jobID == runner.id },
                               isSelected: runner.id == model.selected?.id) { model.select(.job(runner.id)) }
                    }
                    Spacer(minLength: 28)
                    KitButton("Pekerjaan baru", symbol: "plus") { model.beginNewJob(project: project?.name) }
                        .help("Buat pekerjaan baru (⌘N)")
                        .frame(maxWidth: .infinity)
                }
                .padding([.horizontal, .top], 6)
                .padding(.bottom, 20)
                .frame(width: Self.width, alignment: .leading)
                .frame(minHeight: area.size.height, alignment: .top)
                .liquidMarker(.vertical) { Surface(shape: OpenCapsule(span: $0)) }
                .background {
                    if model.selected == nil { Surface(shape: RoundedRectangle(cornerRadius: OpenCapsule.corner)) }
                }
                .meltCard(OpenCapsule.corner)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(width: Self.width)
        .padding(.leading, 8)
        .padding(.trailing, 8)
        .padding(.top, 36)
        .padding(.bottom, 24)
        .opacity(reduceMotion ? 1 : shown)
        .onAppear { withAnimation(.easeOut(duration: 0.3).delay(0.2)) { shown = 1 } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Daftar pekerjaan")
    }
}

/// Satu pekerjaan: judul, tahap yang sedang berjalan, dan titik kalau menunggu pemilik.
private struct JobRow: View {
    let job: Job
    let isWaiting: Bool
    let isSelected: Bool
    let select: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        Button(action: select) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(job.title).font(.nail(14, isSelected ? .bold : .medium))
                    Text(job.statusLine)
                        .font(.nail(12))
                        .foregroundStyle(isWaiting ? Theme.coralText : Theme.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 4)
                if isWaiting { Circle().fill(Theme.coral).frame(width: 8, height: 8) }
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 16)
            .frame(height: 54)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .markerSpot(job.id, isSelected, radius: 24)
        .focusable(interactions: .activate)
        .focused($focused)
        .kitFocusRing(focused, shape)
        .help(job.title)
        .accessibilityLabel("\(job.title), \(job.statusLine)" + (isWaiting ? ", menunggu Anda" : ""))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}
