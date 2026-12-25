import Foundation

/// Satu layar hasil tahap Desain UI: HTML yang berdiri sendiri.
public struct DesignScreen: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let html: String
    /// Dirancang untuk layar desktop.
    public let isWide: Bool

    public init(id: String, name: String, html: String, isWide: Bool = false) {
        self.id = id
        self.name = name
        self.html = html
        self.isWide = isWide
    }
}

/// Komentar pemilik pada satu elemen di layar desain.
public struct DesignComment: Identifiable, Codable, Hashable, Sendable {
    /// `screenID` untuk permintaan yang berlaku di semua layar; komentarnya tidak memiliki pin.
    public static let everyScreen = ""

    public let id: UUID
    public let screenID: String
    /// Selector CSS elemennya, untuk menaruh pin dan menunjukkannya ke agent.
    public let path: String
    /// Sebutan elemen untuk pemilik, mis. "Tombol: Cek status".
    public let label: String
    public let text: String
    /// Sudah dikirim dan desainnya sudah direvisi.
    public var resolved: Bool

    public init(id: UUID = UUID(), screenID: String, path: String, label: String, text: String,
                resolved: Bool = false) {
        self.id = id
        self.screenID = screenID
        self.path = path
        self.label = label
        self.text = text
        self.resolved = resolved
    }
}

extension DesignComment {
    func isFor(_ screen: DesignScreen) -> Bool { screenID == screen.id || screenID == Self.everyScreen }
}

/// Pesan revisi untuk agent, dikelompokkan per elemen. Nil kalau tidak ada komentar terbuka.
public func revisionMessage(for comments: [DesignComment], screens: [DesignScreen]) -> String? {
    revisionMessage(for: comments.map { comment in
        if comment.screenID == DesignComment.everyScreen {
            return DocComment(section: comment.label, text: comment.text, resolved: comment.resolved)
        }
        let screen = screens.first { $0.id == comment.screenID }?.name ?? comment.screenID
        return DocComment(section: "\(screen), \(comment.label) (\(comment.path))",
                          text: comment.text, resolved: comment.resolved)
    })
}
