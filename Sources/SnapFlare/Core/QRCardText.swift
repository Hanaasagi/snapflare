import Foundation

/// What the card of a QR code shows of what the code says (F-019, M11.3): all of it, in pieces
/// that are each set in their own weight and color.
///
/// A code can say a great deal: a link with a long query, a page of text, the settings of a
/// network. The card is for a look, so it folds a long content to a line for an address and to two
/// for a text (`foldedLines`), with an ellipsis where the line ends, and has a control that shows
/// the rest. Where the fold falls is for the layout of the card to say, at the width the card has,
/// and not a count of letters made here: a count was too few for some texts and too many for
/// others, and cut a text where its end would still have shown. What Copy copies and Open opens
/// is never the folded text: it is always all of what the code says.
struct QRCardText: Equatable, Sendable {
    /// What a piece of the text is, so that the view can set it as it should be: the host of a
    /// link in bold, so that the part that says who is asking for a click is the part that is
    /// read, and the rest of it a little lighter.
    enum Role: Equatable, Sendable {
        /// `https://`.
        case scheme
        /// The host, with its port: the part of an address that says where it goes. What is before
        /// an `@` is not it (`https://example.com@elsewhere.net` goes to elsewhere.net).
        case host
        /// The rest of an address, and what is before the host.
        case rest
        /// Text that is not an address, and an address that is no more than its host.
        case plain
    }

    struct Piece: Equatable, Sendable {
        let text: String
        let role: Role
    }

    /// How many lines of an address a card shows while it is folded: one. It is read for where it
    /// goes, which is at its start, and its end is read by opening it.
    static let foldedLinesOfALink = 1
    /// How many lines of a text a card shows while it is folded.
    static let foldedLinesOfAText = 2

    /// All of it.
    let full: [Piece]
    /// How many lines of it the card shows while it is folded.
    let foldedLines: Int

    /// The text of the card for `payload`; nil for a code that could not be read: it has no text.
    init?(_ payload: QRPayload) {
        switch payload {
        case .unreadable:
            return nil
        case .text(let text):
            full = [Piece(text: Self.withoutTrailingBlanks(text), role: .plain)]
            foldedLines = Self.foldedLinesOfAText
        case .link(let text, _):
            foldedLines = Self.foldedLinesOfALink
            // An address with a path has its host set apart, since the path is what hides it. One
            // that is no more than a host has nothing to be told apart from.
            guard let address = Self.split(address: text),
                !address.rest.isEmpty || !address.user.isEmpty
            else {
                full = [Piece(text: text, role: .plain)]
                return
            }
            full = [
                Piece(text: address.scheme, role: .scheme),
                Piece(text: address.user, role: .rest),
                Piece(text: address.host, role: .host),
                Piece(text: address.rest, role: .rest),
            ].filter { !$0.text.isEmpty }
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

    // MARK: Text

    /// `text` without the blanks and the line breaks at its end, which are not worth a line.
    private static func withoutTrailingBlanks(_ text: String) -> String {
        var shown = Substring(text)
        while let last = shown.last, last.isWhitespace || last.isNewline { shown.removeLast() }
        return String(shown)
    }
}
