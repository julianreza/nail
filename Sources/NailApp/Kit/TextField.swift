import SwiftUI

/// Isian teks satu baris: label, sisa karakter, tombol kosongkan, dan pesan di bawahnya.
struct KitTextField: View {
    let label: String
    @Binding var text: String
    var placeholder: String = ""
    var limit: Int?
    var message: String?
    var isInvalid = false
    /// Isinya disembunyikan, mis. kunci API.
    var isSecret = false

    @FocusState private var focused: Bool

    init(_ label: String, text: Binding<String>, placeholder: String = "", limit: Int? = nil,
         message: String? = nil, isInvalid: Bool = false, isSecret: Bool = false) {
        self.label = label
        self._text = text
        self.placeholder = placeholder
        self.limit = limit
        self.message = message
        self.isInvalid = isInvalid
        self.isSecret = isSecret
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !label.isEmpty {
                HStack(spacing: 8) {
                    Text(label).font(.nail(13)).foregroundStyle(Theme.secondary)
                    Spacer(minLength: 8)
                    if let limit {
                        Text("\(text.count)/\(limit)").font(.nail(12)).foregroundStyle(Theme.secondary)
                    }
                    if !text.isEmpty {
                        IconButton(systemImage: "xmark.circle.fill", help: "Kosongkan", size: 24) { text = "" }
                            // Tidak menambah tinggi baris label, supaya isian bersebelahan tetap sejajar.
                            .padding(.vertical, -4)
                    }
                }
            }
            Group {
                if isSecret { SecureField(placeholder, text: $text) } else { TextField(placeholder, text: $text) }
            }
                .textFieldStyle(.plain)
                .font(.nail(14))
                .foregroundStyle(Theme.text)
                .focused($focused)
                .padding(.horizontal, 18)
                .frame(height: Theme.fieldHeight)
                .surface(Capsule(), .sunken, amount: 1)
                .kitFocusRing(focused, Capsule())
            if let message {
                Text(message)
                    .font(.nail(13))
                    .foregroundStyle(isInvalid ? Theme.danger : Theme.secondary)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// Isian catatan. Kotaknya ikut membesar sampai enam baris.
struct KitTextArea: View {
    let label: String
    @Binding var text: String
    var placeholder: String = ""
    var limit: Int?
    var compact = false
    /// Tinggi paling sedikit dan paling banyak; selebihnya digulir di dalam kotaknya.
    var lines = 1...6
    /// Langsung siap diketik saat muncul, mis. isian yang dibuka oleh klik pemilik.
    var autofocus = false
    var onSubmit: (() -> Void)?

    @FocusState private var focused: Bool

    init(_ label: String, text: Binding<String>, placeholder: String = "", limit: Int? = nil,
         compact: Bool = false, lines: ClosedRange<Int> = 1...6, autofocus: Bool = false, onSubmit: (() -> Void)? = nil) {
        self.label = label
        self._text = text
        self.placeholder = placeholder
        self.limit = limit
        self.compact = compact
        self.lines = lines
        self.autofocus = autofocus
        self.onSubmit = onSubmit
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !label.isEmpty {
                HStack(spacing: 8) {
                    Text(label).font(.nail(13)).foregroundStyle(Theme.secondary)
                    Spacer(minLength: 8)
                    if let limit {
                        Text("\(text.count)/\(limit)").font(.nail(12)).foregroundStyle(Theme.secondary)
                    }
                }
            }
            TextField(placeholder, text: $text, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(lines)
                .font(.nail(14))
                .foregroundStyle(Theme.text)
                .focused($focused)
                .onSubmit { onSubmit?() }
                .onAppear { if autofocus { focused = true } }
                .padding(.horizontal, 18)
                .padding(.vertical, compact ? 10 : 14)
                .frame(minHeight: Theme.fieldHeight, alignment: .topLeading)
                .surface(RoundedRectangle(cornerRadius: 24, style: .continuous), .sunken, amount: 1)
                .kitFocusRing(focused, RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// Isian dengan judul, penanda wajib, dan penjelasan satu baris.
struct KitFormField<Content: View>: View {
    let label: String
    var detail: String?
    var help: String?
    var isInvalid = false
    @ViewBuilder var content: Content

    init(_ label: String, detail: String? = nil, help: String? = nil, isInvalid: Bool = false,
         @ViewBuilder content: () -> Content) {
        self.label = label
        self.detail = detail
        self.help = help
        self.isInvalid = isInvalid
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(label).font(.nail(14, .semibold))
                Spacer(minLength: 8)
                if let detail { Text(detail).font(.nail(12)).foregroundStyle(Theme.secondary) }
            }
            if let help {
                Text(help).font(.nail(13)).foregroundStyle(isInvalid ? Theme.danger : Theme.secondary)
            }
            content
        }
    }
}
