import Foundation

/// What the card of a QR code shows of what the code says (F-019, M11.3): all of it, and the
/// shorter form that a card of a few lines can hold, with the part that says whose address it is
/// kept whole.
///
/// A code can say a great deal: a link with a long query, a page of text, the settings of a
/// network. The card is for a look, so it shows the start and the end of an address, and the start
/// of a text, and has a control that shows the rest (`isShortened`). What Copy copies and Open
/// opens is never this text: it is always all of what the code says.
struct QRCardText: Equatable, Sendable {
    /// What a piece of the text is, so that the view can set it as it should be: the host of a
    /// link in bold and the rest of it in the secondary color, so that the part that says who is
    /// asking for a click is the part that is read.
    enum Role: Equatable, Sendable {
        /// `https://`.
        case scheme
        /// The host, with its port: the part of an address that says where it goes. What is before
        /// an `@` is not it (`https://example.com@elsewhere.net` goes to elsewhere.net).
        case host
        /// The rest of an address, and what is before the host.
        case rest
        /// Text that is not an address.
        case plain
    }

    struct Piece: Equatable, Sendable {
        let text: String
        let role: Role
    }

    /// What the card shows while it is folded.
    let collapsed: [Piece]
    /// All of it.
    let full: [Piece]

    /// Whether the folded text leaves something out, which is when the card has the control that
    /// shows all of it.
    var isShortened: Bool { collapsed != full }

    /// How many lines of a text are shown while it is folded.
    static let collapsedLines = 4
    /// How many columns a line of a folded card is counted to hold: a letter or a digit is one, a
    /// character that is as wide as two of them (Chinese, Japanese, Korean, most emoji) is two. A
    /// card at its widest holds some 38 in a line; the count is well under that, since a word that
    /// does not fit goes to the next line and leaves the end of this one empty, and a text that
    /// asks for a fifth line would be cut by the card with no control to show the rest.
    static let lineColumns = 26
    /// How much a folded card holds, in columns, for an address, which is read as one line.
    static let collapsedColumns = lineColumns * collapsedLines
    /// The least that the path of an address keeps while it is folded, whatever its host takes.
    private static let leastRest = 24

    /// The text of the card for `payload`; nil for a code that could not be read: it has no text.
    init?(_ payload: QRPayload) {
        switch payload {
        case .unreadable:
            return nil
        case .text(let text):
            let shown = Self.withoutTrailingBlanks(text)
            full = [Piece(text: shown, role: .plain)]
            collapsed = [Piece(text: Self.folded(shown), role: .plain)]
        case .link(let text, _):
            guard let address = Self.split(address: text) else {
                full = [Piece(text: text, role: .plain)]
                collapsed = [
                    Piece(
                        text: Self.middleShortened(text, columns: Self.collapsedColumns),
                        role: .plain)
                ]
                return
            }
            let fixed = [address.scheme, address.user, address.host].map(Self.columns).reduce(0, +)
            let budget = Self.collapsedColumns - fixed
            full = Self.pieces(address, rest: address.rest)
            // A host so long that the path would have next to nothing: the whole is shortened and
            // is set as plain text, as the line that cannot be told apart from its host.
            if budget < Self.leastRest {
                collapsed = [
                    Piece(
                        text: Self.middleShortened(text, columns: Self.collapsedColumns),
                        role: .plain)
                ]
            } else {
                collapsed = Self.pieces(
                    address, rest: Self.middleShortened(address.rest, columns: budget))
            }
        }
    }

    /// All of the text as one string, as Copy copies it for a link or a text.
    var string: String { full.map(\.text).joined() }

    // MARK: Addresses

    private struct Address {
        let scheme: String
        let user: String
        let host: String
        let rest: String
    }

    private static func pieces(_ address: Address, rest: String) -> [Piece] {
        [
            Piece(text: address.scheme, role: .scheme),
            Piece(text: address.user, role: .rest),
            Piece(text: address.host, role: .host),
            Piece(text: rest, role: .rest),
        ].filter { !$0.text.isEmpty }
    }

    /// An address cut into the scheme with its `://`, what is before an `@` in the part that says
    /// where it goes, the host with its port, and the rest.
    private static func split(address text: String) -> Address? {
        guard let marker = text.range(of: "://") else { return nil }
        let scheme = String(text[..<marker.upperBound])
        let afterScheme = text[marker.upperBound...]
        let end = afterScheme.firstIndex(where: { "/?#".contains($0) }) ?? afterScheme.endIndex
        let authority = afterScheme[..<end]
        let user: String
        let host: String
        if let at = authority.lastIndex(of: "@") {
            user = String(authority[...at])
            host = String(authority[authority.index(after: at)...])
        } else {
            user = ""
            host = String(authority)
        }
        return Address(scheme: scheme, user: user, host: host, rest: String(afterScheme[end...]))
    }

    // MARK: Cutting

    /// `text` without the blanks and the line breaks at its end, which are not worth a line.
    private static func withoutTrailingBlanks(_ text: String) -> String {
        var shown = Substring(text)
        while let last = shown.last, last.isWhitespace || last.isNewline { shown.removeLast() }
        return String(shown)
    }

    /// The start of a text, as far as `collapsedLines` lines of a folded card go, with an ellipsis
    /// when something is left out. A line ends where the text breaks it, and where it is full:
    /// a long line takes as many lines as it needs.
    private static func folded(_ text: String) -> String {
        var shown = ""
        var lines = 1
        var used = 0
        for character in text {
            if character.isNewline {
                if lines == collapsedLines { return withoutTrailingBlanks(shown) + "…" }
                lines += 1
                used = 0
            } else {
                let width = columns(of: character)
                if used + width > lineColumns {
                    if lines == collapsedLines { return withoutTrailingBlanks(shown) + "…" }
                    lines += 1
                    used = 0
                }
                used += width
            }
            shown.append(character)
        }
        return shown
    }

    /// `text` as it is when it fits in `columns`, and else its start and its end with an ellipsis
    /// between them, two parts of the room for the start and one for the end: the start of an
    /// address says where it goes, and the end of it what it asks for.
    static func middleShortened(_ text: String, columns room: Int) -> String {
        guard columns(of: text) > room else { return text }
        let kept = max(room - 1, 0)
        let head = kept * 2 / 3
        return prefix(of: text, columns: head) + "…" + suffix(of: text, columns: kept - head)
    }

    private static func prefix(of text: String, columns room: Int) -> String {
        var shown = ""
        var used = 0
        for character in text {
            let width = columns(of: character)
            if used + width > room { break }
            used += width
            shown.append(character)
        }
        return shown
    }

    private static func suffix(of text: String, columns room: Int) -> String {
        var shown: [Character] = []
        var used = 0
        for character in text.reversed() {
            let width = columns(of: character)
            if used + width > room { break }
            used += width
            shown.append(character)
        }
        return String(shown.reversed())
    }

    // MARK: Columns

    /// How many columns `text` takes.
    static func columns(of text: String) -> Int {
        text.reduce(0) { $0 + columns(of: $1) }
    }

    private static func columns(of character: Character) -> Int {
        guard let scalar = character.unicodeScalars.first else { return 0 }
        return isWide(scalar) ? 2 : 1
    }

    /// Whether a character is as wide as two letters: the blocks of Chinese, Japanese and Korean
    /// writing, the full-width forms, and the emoji.
    private static func isWide(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x1100...0x115F, 0x2E80...0x303E, 0x3041...0xA4CF, 0xAC00...0xD7A3, 0xF900...0xFAFF,
            0xFE30...0xFE6F, 0xFF00...0xFF60, 0xFFE0...0xFFE6, 0x1F300...0x1F64F,
            0x1F900...0x1F9FF, 0x20000...0x3FFFD:
            true
        default:
            false
        }
    }
}
