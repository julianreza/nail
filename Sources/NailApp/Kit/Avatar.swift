import SwiftUI

/// Lingkaran inisial. Dipakai untuk pemilik, project, dan agent.
struct KitAvatar: View {
    enum Shape { case circle, rounded }

    let initials: String
    var size: CGFloat = 44
    var shape: Shape = .circle
    var symbol: String?
    /// Warna titik status di sudut kanan bawah.
    var status: Color?

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            plate
            if let status {
                Circle()
                    .fill(status)
                    .frame(width: 11, height: 11)
                    .overlay { Circle().strokeBorder(Theme.base, lineWidth: 2) }
                    .offset(x: -1, y: -1)
            }
        }
    }

    @ViewBuilder
    private var plate: some View {
        let face = ZStack {
            if let symbol {
                Image(systemName: symbol).font(.system(size: size * 0.34, weight: .semibold))
            } else {
                Text(initials).font(.nail(size * 0.34, .bold))
            }
        }
        .foregroundStyle(Theme.text)
        .frame(width: size, height: size)

        switch shape {
        case .circle:
            face.surface(Circle(), .raised, amount: size >= 40 ? 0.7 : 0.5)
        case .rounded:
            face.surface(RoundedRectangle(cornerRadius: size * 0.32, style: .continuous), .raised, amount: size >= 40 ? 0.7 : 0.5)
        }
    }
}

/// Beberapa avatar yang saling menumpuk, dengan sisa jumlahnya di ujung.
struct KitAvatarStack: View {
    let initials: [String]
    var size: CGFloat = 40
    var extra: Int?

    var body: some View {
        HStack(spacing: -size * 0.25) {
            ForEach(Array(initials.enumerated()), id: \.offset) { _, text in
                KitAvatar(initials: text, size: size)
                    .overlay { Circle().strokeBorder(Theme.base, lineWidth: 2) }
            }
            if let extra {
                Text("+\(extra)")
                    .font(.nail(size * 0.32, .bold))
                    .foregroundStyle(Theme.secondary)
                    .frame(width: size, height: size)
                    .surface(Circle(), .raised, amount: 0.5)
                    .overlay { Circle().strokeBorder(Theme.base, lineWidth: 2) }
            }
        }
    }
}
