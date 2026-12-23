import SwiftUI

enum KitPage: String, CaseIterable, Identifiable {
    case dasar
    var id: String { rawValue }
    var height: CGFloat { 700 }
}

struct KitGallery: View {
    var body: some View { ScrollView { KitPageView(page: .dasar) }.background(Theme.base) }
}

struct KitPageView: View {
    let page: KitPage

    var body: some View {
        HStack(spacing: 40) {
            Text("Timbul").frame(width: 200, height: 120).surface(RoundedRectangle(cornerRadius: 28, style: .continuous))
            Text("Cekung").frame(width: 200, height: 120).surface(RoundedRectangle(cornerRadius: 28, style: .continuous), .sunken)
            Text("Coral").foregroundStyle(Theme.onCoral).frame(width: 120, height: 44).surface(Capsule(), amount: 0.8, fill: Theme.coral)
        }
        .font(.nail()).foregroundStyle(Theme.text)
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.base)
    }
}
