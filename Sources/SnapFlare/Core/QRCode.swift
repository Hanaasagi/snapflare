import CoreGraphics
import Foundation

/// What a QR code says (F-019, M11.3), in the three ways the card under its badge has to treat it.
enum QRPayload: Equatable, Sendable {
    /// An address on the web: `http` or `https`, with a host. It is copied, or opened in the
    /// browser. `text` is what the code says, as it says it; `url` is the same as an address.
    case link(text: String, url: URL)
    /// Anything else it says, which is only copied: words, a number, a `mailto:` or `tel:` address,
    /// the settings of a Wi-Fi network, the link of another app. Nothing is guessed from it, and
    /// nothing is opened that the user did not read first.
    case text(String)
    /// The code was found and nothing could be read from it: what it holds is not text (the system
    /// gives no string for it), or it is empty. The code is there, so it has its badge.
    case unreadable

    /// The payload for what the detector read, which is nil when it read no text.
    init(decoded: String?) {
        guard let decoded else {
            self = .unreadable
            return
        }
        let trimmed = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            self = .unreadable
            return
        }
        if let url = Self.webAddress(trimmed) {
            self = .link(text: trimmed, url: url)
        } else {
            self = .text(decoded)
        }
    }

    /// `text` as an address that the browser opens, or nil when it is not one. Only `http` and
    /// `https` are: the others (`mailto:`, `tel:`, `ftp:`, `javascript:`, the links of other apps)
    /// are copied and read by the user. An address has a host and no blank in it: `https://` alone,
    /// and two words with a colon between them, are text.
    static func webAddress(_ text: String) -> URL? {
        guard !text.contains(where: { $0.isWhitespace || $0.isNewline }),
            let url = URL(string: text),
            let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
            let host = url.host(percentEncoded: false), !host.isEmpty
        else { return nil }
        return url
    }

    /// What Copy puts on the pasteboard: all of it, as the code says it. Nil when nothing was read.
    var copyText: String? {
        switch self {
        case .link(let text, _): text
        case .text(let text): text
        case .unreadable: nil
        }
    }

    /// What Open opens; nil for everything that is not a link.
    var url: URL? {
        if case .link(_, let url) = self { url } else { nil }
    }
}

/// A QR code found in a picture (F-019, M11.3): what it says and where it is.
struct QRCode: Equatable, Sendable {
    let payload: QRPayload
    /// Where it is, in the points of the picture with the origin at its top left, as the
    /// annotations are: the box of the code, without the quiet border round it.
    let rect: CGRect
}

extension QRCode {
    /// Two boxes that overlap by more than this much of the smaller one are one code that was seen
    /// twice.
    private static let sameCodeOverlap: CGFloat = 0.5

    /// What the detector found, as a user reads it: the same code seen twice only once, and from
    /// the top row to the bottom one and from left to right in a row. Codes whose centers are less
    /// than half the taller one apart in height are in the same row, so that two codes side by
    /// side, one drawn a few points higher, are read left to right and not top to bottom.
    static func arranged(_ codes: [QRCode]) -> [QRCode] {
        var unique: [QRCode] = []
        for code in codes
        where !unique.contains(where: {
            $0.payload == code.payload && overlap(of: $0.rect, and: code.rect) > sameCodeOverlap
        }) {
            unique.append(code)
        }
        var rows: [[QRCode]] = []
        for code in unique.sorted(by: { $0.rect.midY < $1.rect.midY }) {
            if let first = rows.last?.first,
                abs(code.rect.midY - first.rect.midY)
                    <= max(code.rect.height, first.rect.height) / 2
            {
                rows[rows.count - 1].append(code)
            } else {
                rows.append([code])
            }
        }
        return rows.flatMap { $0.sorted { $0.rect.minX < $1.rect.minX } }
    }

    /// How much of the smaller of two boxes the part that they share is.
    private static func overlap(of first: CGRect, and second: CGRect) -> CGFloat {
        let shared = first.intersection(second)
        let smaller = min(first.width * first.height, second.width * second.height)
        return smaller > 0 ? shared.width * shared.height / smaller : 0
    }
}
