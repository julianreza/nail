import SwiftUI

/// Sakelar: kenop timbul yang bergeser di jalur cekung, dengan tanda centang saat menyala.
struct KitSwitch: View {
    let title: String
    var detail: String?
    @Binding var isOn: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ title: String, detail: String? = nil, isOn: Binding<Bool>) {
        self.title = title
        self.detail = detail
        self._isOn = isOn
    }

    var body: some View {
        Button {
            withAnimation(Theme.ease(reduceMotion)) { isOn.toggle() }
        } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.nail(14, .semibold))
                    if let detail { Text(detail).font(.nail(13)).foregroundStyle(Theme.secondary) }
                }
                Spacer(minLength: 12)
                track
            }
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isOn ? "nyala" : "mati")
    }

    private var track: some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            Well(shape: Capsule(), width: 72, height: 40, amount: 0.9)
            LiquidMarker(target: .init(id: isOn, rect: CGRect(x: isOn ? 37 : 5, y: 5, width: 30, height: 30)), axis: .horizontal, radius: 15) {
                Surface(shape: $0, depth: .raised, amount: 0.8, fill: Theme.knob)
            }
            .frame(width: 72, height: 40)
            ZStack {
                Color.clear.frame(width: 30, height: 30)
                if isOn {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.coralText)
                }
            }
            .padding(5)
        }
        .frame(width: 72, height: 40)
    }
}

/// Beberapa pilihan yang bisa menyala bersama; dipakai untuk kolom dan saringan.
struct KitToggleGroup: View {
    let options: [KitOption]
    @Binding var selection: Set<String>
    var label: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 12) {
            ForEach(options) { option in
                let on = selection.contains(option.id)
                Button {
                    if on { selection.remove(option.id) } else { selection.insert(option.id) }
                } label: {
                    HStack(spacing: 8) {
                        if on { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)) }
                        Text(option.name)
                    }
                    .font(.nail(13, .medium))
                    .foregroundStyle(on ? Theme.text : Theme.secondary)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 40)
                    .surface(Capsule(), on ? .sunken : .flat, amount: 0.9, fill: on ? Theme.base : .clear)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.name)
                .accessibilityValue(on ? "nyala" : "mati")
            }
        }
        .animation(Theme.ease(reduceMotion), value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label ?? "Pilihan")
    }
}
