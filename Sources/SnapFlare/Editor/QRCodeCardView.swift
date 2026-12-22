import AppKit
import SwiftUI

/// What the card of a code keeps while it is up (F-019, M11.3): whether all of a long content is
/// shown, whether Copy was just pressed, and how much room the card has. A new card, for another
/// code, starts as a card starts: folded, with nothing copied.
@MainActor
final class QRCardModel: ObservableObject {
    /// How long the check mark stays on the button of Copy.
    static let copiedDuration: TimeInterval = 1.6

    /// Whether all of the content is shown, in a part of the card that scrolls if it is long.
    @Published var isExpanded = false
    /// Whether Copy was pressed a moment ago.
    @Published private(set) var didCopy = false
    /// How high the card can be, in points: the room there is on the side of its badge that it is
    /// on. The part of a card that shows all of a long content is no higher than leaves the card
    /// within it, and scrolls past that. Nothing says until the overlay has put the card.
    @Published var availableHeight: CGFloat = .infinity

    private let scheduler: any Scheduler
    private var resetting: ScheduledWork?

    init(scheduler: any Scheduler = MainScheduler()) {
        self.scheduler = scheduler
    }

    func toggleExpanded() {
        isExpanded.toggle()
    }

    /// Copy was pressed: the button says so for a moment, and goes back.
    func copied() {
        didCopy = true
        resetting?.cancel()
        resetting = scheduler.schedule(after: Self.copiedDuration) { [weak self] in
            self?.didCopy = false
            self?.resetting = nil
        }
    }
}

/// The card of a QR code (F-019, M11.3): what the code says, and what can be done with it. A link
/// can be copied and opened in the browser; a text can be copied, and that is all. It comes up
/// when the pointer is on the badge of the code.
///
/// It is a row: the words at the left, and at the right the buttons, after a thin line. Every card
/// is as wide as the others, and a short content makes a card of one row. A content that is more
/// than a row is folded: an address to one line and a text to two, with an ellipsis where the line
/// ends, and a chevron before the line that unfolds it. Unfolded, the words can be selected, and
/// are in a part that scrolls if they are more than the card has room for: the scroller of that
/// part is at the end of the card, where the edge of a card is, and the buttons are in the first
/// row, before it, where they were. The card is a single sheet with a single border, whatever it
/// says: a folded text has nothing under it.
///
/// The card is an opaque sheet, as the bars and the card of the attributes are, with the same
/// hairline: white in the light appearance, and the color of a window in the dark one. It was glass
/// at first, and the words on it could not be read over a picture that was not quiet.
struct QRCodeCardView: View {
    let payload: QRPayload
    /// Which of the codes this is when the picture has several: from 1. The card does not show it:
    /// it is under the badge of the code it is of. VoiceOver says it.
    var position: Position?
    @ObservedObject var model: QRCardModel
    var onCopy: () -> Void = {}
    var onOpen: () -> Void = {}

    struct Position: Equatable {
        let index: Int
        let count: Int
    }

    /// Which of the codes the code at `index`, counting from 0, is, for the card to say: nil when
    /// the picture has only that one.
    static func position(ofCode index: Int, in count: Int) -> Position? {
        count > 1 ? Position(index: index + 1, count: count) : nil
    }

    /// What can be done with what a code says: a link is copied and opened, a text is copied,
    /// and nothing is done with a code that says nothing that can be read.
    enum Action: Hashable {
        case copy
        case open
    }

    static func actions(for payload: QRPayload) -> [Action] {
        var actions: [Action] = []
        if payload.copyText != nil { actions.append(.copy) }
        if payload.url != nil { actions.append(.open) }
        return actions
    }

    // MARK: Measures

    /// How wide a card is: the same for every content, so that the cards of a picture are one
    /// shape, and wide enough for a line of an address.
    static let width: CGFloat = 300
    static let cornerRadius: CGFloat = 12
    /// The size of the words, and the height of a line of them, which the folding counts by.
    static let fontSize: CGFloat = 13
    static let lineHeight: CGFloat = 16
    /// The side of a button, as large as a button of the bars is high, and of its picture.
    static let buttonSide: CGFloat = 28
    static let iconSize: CGFloat = 16
    static let chevronSize: CGFloat = 14
    /// The room that the line between the words and the buttons takes: the line, a point, and
    /// four points at each side of it.
    static let dividerSpace: CGFloat = 9
    /// The room above and below a row, and at its sides.
    static let rowInset: CGFloat = 5
    static let leading: CGFloat = 12
    static let trailing: CGFloat = 6
    /// The room round the words so that a line of them is as high as a button: the first line
    /// is in the middle of the first button.
    static var textInset: CGFloat { (buttonSide - lineHeight) / 2 }
    /// What a card is higher than the words in it: the room round them.
    static var chrome: CGFloat { 2 * rowInset + 2 * textInset }
    /// How high the part that shows all of the words is at most, before it scrolls.
    static let maxContentHeight: CGFloat = 220
    /// The room that a card that scrolls leaves at the end of its row for the scroller, with the
    /// room at the end that every card has: together they hold a scroller of the kind that takes
    /// room, the one of a mouse (17 points), so that no scroller covers the last button.
    static let scrollerGutter: CGFloat = 11

    /// How high the part that shows all of the words is when the card has `room`: no more than
    /// `maxContentHeight`, less where there is less room, and never less than two lines, which is
    /// what is worth a part that scrolls.
    static func contentLimit(room: CGFloat) -> CGFloat {
        min(maxContentHeight, max(2 * lineHeight, room - chrome))
    }

    /// How high a card is that shows `lines` lines of words folded: a content is shown as it is
    /// when it is not higher than that, and is folded when it is.
    static func foldedHeight(lines: Int) -> CGFloat {
        let words = max(buttonSide, CGFloat(lines) * lineHeight + 2 * textInset)
        return words + 2 * rowInset
    }

    // MARK: The card

    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme

    private var words: QRCardText? { QRCardText(payload) }

    /// How the words and the buttons are set. The words are shown as they are when they are no
    /// more than a folded card is high, and the card has no chevron then.
    private enum Layout {
        case whole
        case folded
        /// All of the words, as high as they are.
        case unfolded
        /// All of the words, in a part that scrolls: the card has no room for them as they are.
        case scrolled

        var isShownAll: Bool { self == .unfolded || self == .scrolled }
    }

    var body: some View {
        content
            .frame(width: Self.width)
            // As high as it is, whatever it is offered: the part that scrolls takes the room that
            // it is given, and a card in a room that is taller than it is would be as tall.
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(
                Text(verbatim: Self.label(for: payload, position: position, locale: locale)))
    }

    @ViewBuilder
    private var content: some View {
        if let words {
            if model.isExpanded {
                // As high as the words are, if the card has room for that, and else in a part
                // that scrolls: the layout says, as for the folding. The buttons are where they
                // were while the words fit, and make room for the scroller when they do not.
                ViewThatFits(in: .vertical) {
                    card(words, layout: .unfolded)
                    card(words, layout: .scrolled)
                }
                .frame(maxHeight: Self.contentLimit(room: model.availableHeight) + Self.chrome)
            } else {
                // Folded is when the words do not fit in a folded card: the layout says, at the
                // width that the card has, and not a count of letters.
                ViewThatFits(in: .vertical) {
                    card(words, layout: .whole)
                    card(words, layout: .folded)
                }
                .frame(maxHeight: Self.foldedHeight(lines: words.foldedLines))
            }
        } else {
            unreadable
        }
    }

    private func card(_ words: QRCardText, layout: Layout) -> some View {
        row(words, layout: layout)
            .background { surface }
    }

    @ViewBuilder
    private func row(_ words: QRCardText, layout: Layout) -> some View {
        if layout == .scrolled {
            scrolledRow(words)
        } else {
            HStack(alignment: .top, spacing: 0) {
                wordsView(words, layout: layout)
                    .accessibilityLabel(Text(verbatim: words.string))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, Self.textInset)
                controls(layout: layout)
            }
            .padding(.vertical, Self.rowInset)
            .padding(.leading, Self.leading)
            .padding(.trailing, Self.trailing)
        }
    }

    /// How wide the buttons are with the line before them: the chevron, the line, and a button
    /// for each thing that can be done with the code.
    private var controlsWidth: CGFloat {
        Self.buttonSide * CGFloat(1 + Self.actions(for: payload).count) + Self.dividerSpace
    }

    /// The row of words that are more than the card has room for. The part that scrolls runs from
    /// where the words begin to the end of the card, so that its scroller is at the end of the
    /// card, as the scroller of a card is looked for, with as much room above and below as the
    /// words have, and clear of the round corners. The buttons are over it in the first row and
    /// stay there while the words scroll, a gutter before the end for the scroller; the words
    /// stop before them.
    private func scrolledRow(_ words: QRCardText) -> some View {
        ZStack(alignment: .topTrailing) {
            ScrollView(.vertical) {
                styled(words.full)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.trailing, controlsWidth + Self.trailing + Self.scrollerGutter)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: Self.contentLimit(room: model.availableHeight))
            .textSelection(.enabled)
            .accessibilityLabel(Text(verbatim: words.string))
            .padding(.vertical, Self.textInset)
            .padding(.leading, Self.leading)

            controls(layout: .scrolled)
                .padding(.trailing, Self.trailing + Self.scrollerGutter)
        }
        .padding(.vertical, Self.rowInset)
    }

    // MARK: The words

    @ViewBuilder
    private func wordsView(_ words: QRCardText, layout: Layout) -> some View {
        let text = styled(words.full)
        switch layout {
        case .whole:
            text.fixedSize(horizontal: false, vertical: true)
        case .folded:
            text.lineLimit(words.foldedLines)
                .truncationMode(.tail)
                .fixedSize(horizontal: false, vertical: true)
        case .unfolded, .scrolled:
            // All of it, as high as it is, and with words that can be selected. (The card that
            // has not room for that has them in a part that scrolls: `scrolledRow`.)
            text.fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
    }

    /// The pieces of an address or a text as one `Text`, each in its own weight and color: the
    /// host of an address is heavy, where it goes is what is read first.
    private func styled(_ pieces: [QRCardText.Piece]) -> Text {
        pieces.reduce(Text(verbatim: "")) { whole, piece in
            let font = Font.system(
                size: Self.fontSize, weight: piece.role == .host ? .semibold : .regular)
            let color: Color =
                switch piece.role {
                case .host, .plain: Color.primary
                case .scheme, .rest: Color.primary.opacity(0.7)
                }
            return whole + Text(verbatim: piece.text).font(font).foregroundStyle(color)
        }
    }

    private var unreadable: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(.secondary)
            Text(verbatim: QRCodeText.unreadable(locale: locale))
                .font(.system(size: Self.fontSize))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Self.leading)
        .padding(.vertical, Self.rowInset + Self.textInset)
        .background { surface }
    }

    // MARK: The buttons

    private func controls(layout: Layout) -> some View {
        HStack(spacing: 0) {
            if layout != .whole { chevron(unfolded: layout.isShownAll) }
            divider
            ForEach(Self.actions(for: payload), id: \.self) { action in
                switch action {
                case .copy:
                    button(
                        icon: model.didCopy ? .confirm : .copy,
                        title: model.didCopy
                            ? QRCodeText.copied(locale: locale) : QRCodeText.copy(locale: locale),
                        tint: model.didCopy ? .green : nil, action: onCopy)
                case .open:
                    button(
                        icon: .openLink, title: QRCodeText.open(locale: locale), tint: nil,
                        action: onOpen)
                }
            }
        }
    }

    /// What the chevron says, in its help and to VoiceOver: what pressing it does.
    static func chevronTitle(unfolded: Bool, locale: Locale) -> String {
        unfolded ? QRCodeText.collapse(locale: locale) : QRCodeText.expand(locale: locale)
    }

    /// The chevron that folds and unfolds a long content: it points down where there is more, and
    /// up where all of it is shown.
    private func chevron(unfolded: Bool) -> some View {
        let title = Self.chevronTitle(unfolded: unfolded, locale: locale)
        return Button {
            model.toggleExpanded()
        } label: {
            EditorIconView(icon: .chevronDown, size: Self.chevronSize)
                .rotationEffect(.degrees(unfolded ? 180 : 0))
                .foregroundStyle(Color.primary)
                .frame(width: Self.buttonSide, height: Self.buttonSide)
        }
        .buttonStyle(BarButtonStyle(isSelected: false))
        .help(Text(verbatim: title))
        .accessibilityLabel(Text(verbatim: title))
    }

    /// A button of the card: one size for all of them, with the picture of its own centered in it.
    private func button(
        icon: EditorIcon, title: String, tint: Color?, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            EditorIconView(icon: icon, size: Self.iconSize)
                .foregroundStyle(tint ?? Color.primary)
                .frame(width: Self.buttonSide, height: Self.buttonSide)
        }
        .buttonStyle(BarButtonStyle(isSelected: false))
        .help(Text(verbatim: title))
        .accessibilityLabel(Text(verbatim: title))
    }

    /// The thin line between the words and the buttons.
    private var divider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.14))
            .frame(width: 1, height: 18)
            .frame(height: Self.buttonSide)
            .padding(.horizontal, (Self.dividerSpace - 1) / 2)
            .accessibilityHidden(true)
    }

    // MARK: The surface

    /// White in the light appearance. In the dark one the color of the window, which is lighter
    /// than the color that controls and content have there, so that the card is raised above what
    /// is under it, as the bars and the card of the attributes are.
    private var fill: Color {
        Color(nsColor: colorScheme == .dark ? .windowBackgroundColor : .controlBackgroundColor)
    }

    private var surface: some View {
        RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
            .fill(fill)
            .overlay {
                RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.18), lineWidth: 1)
            }
    }

    // MARK: What VoiceOver says

    /// What the card is, for VoiceOver: which of the codes it is when there are several, and what
    /// kind of thing the code holds.
    static func label(for payload: QRPayload, position: Position?, locale: Locale) -> String {
        let kind =
            QRCodeText.kind(of: payload, locale: locale) ?? QRCodeText.unreadable(locale: locale)
        guard let position else { return kind }
        return QRCodeText.badgeLabel(index: position.index, of: position.count, locale: locale)
            + ", " + kind
    }
}

/// A hosting view that tells when it wants another size, takes the first click, and tells when the
/// pointer is on it or off it: the card is a view of the overlay, which can be in a window that is
/// not the key one.
@MainActor
final class QRCardHostingView<Content: View>: NSHostingView<Content> {
    var onSizeChange: (() -> Void)?
    var onHover: ((Bool) -> Void)?
    private var area: NSTrackingArea?

    override func invalidateIntrinsicContentSize() {
        super.invalidateIntrinsicContentSize()
        onSizeChange?()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override var mouseDownCanMoveWindow: Bool { false }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area { removeTrackingArea(area) }
        let made = NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self, userInfo: nil)
        addTrackingArea(made)
        area = made
    }

    override func mouseEntered(with event: NSEvent) {
        onHover?(true)
    }

    override func mouseExited(with event: NSEvent) {
        onHover?(false)
    }
}

// MARK: Previews

/// A picture for the card to lie on, as the card lies on a screenshot: a page that is light, or
/// one that is dark, with the shadow that the overlay gives the card.
private struct CardGround<Content: View>: View {
    var dark = false
    @ViewBuilder let content: Content

    var body: some View {
        content
            .shadow(color: .black.opacity(0.28), radius: 8, y: 2)
            .padding(40)
            .background(Color(white: dark ? 0.1 : 0.97))
    }
}

@MainActor
private func card(
    _ text: String?, position: QRCodeCardView.Position? = nil, expanded: Bool = false,
    dark: Bool = false
) -> some View {
    let model = QRCardModel()
    model.isExpanded = expanded
    return CardGround(dark: dark) {
        QRCodeCardView(payload: QRPayload(decoded: text), position: position, model: model)
    }
    .preferredColorScheme(dark ? .dark : .light)
}

@MainActor
private func copiedCard(dark: Bool = false) -> some View {
    let model = QRCardModel()
    model.copied()
    return CardGround(dark: dark) {
        QRCodeCardView(payload: QRPayload(decoded: "https://example.com"), model: model)
    }
    .preferredColorScheme(dark ? .dark : .light)
}

private let longLink =
    "https://example.com/products/category/subcategory/item-with-a-very-long-name"
    + "/reviews?sort=recent&page=2&utm_source=newsletter&utm_medium=email&utm_campaign=launch-2026"
    + "&session=0123456789abcdef0123456789abcdef#details"

private let longText = String(
    repeating: "SnapFlare finds the QR codes in a screenshot and lets you read them. ", count: 12)

/// The states of the card side by side, as a link and as a text: short, folded and shown all.
private struct States: View {
    var dark = false

    var body: some View {
        let link = "https://example.com/products/category/subcategory/item-with-a-long-name?x=1"
        let text = "WIFI:T:WPA;S:Home;P:secret-password;H:false;\nSecond line\nThird line"
        Grid(alignment: .topLeading, horizontalSpacing: 28, verticalSpacing: 28) {
            GridRow {
                card("https://example.com", dark: dark)
                card("Hello, SnapFlare!", dark: dark)
            }
            GridRow {
                card(link, dark: dark)
                card(text, dark: dark)
            }
            GridRow {
                card(link, expanded: true, dark: dark)
                card(text, expanded: true, dark: dark)
            }
        }
    }
}

#Preview("QR card: short, folded and shown all, a link and a text") {
    States()
}

#Preview("QR card: short, folded and shown all, a link and a text, dark") {
    States(dark: true)
}

#Preview("QR card: a short link") {
    card("https://example.com")
}

#Preview("QR card: a short link with a path, the host heavy") {
    card("https://example.com/path/to/a/page?with=query")
}

#Preview("QR card: a short text") {
    card("Hello, SnapFlare!")
}

#Preview("QR card: a link that was just copied") {
    copiedCard()
}

#Preview("QR card: a link that was just copied, dark") {
    copiedCard(dark: true)
}

#Preview("QR card: a long link, folded") {
    card(longLink)
}

#Preview("QR card: a long link, shown all") {
    card(longLink, expanded: true)
}

#Preview("QR card: a long text, folded") {
    card(longText)
}

#Preview("QR card: a long text, shown all, scrolls") {
    card(longText, expanded: true)
}

#Preview("QR card: a long text, shown all, scrolls, dark") {
    card(longText, expanded: true, dark: true)
}

#Preview("QR card: a text of twelve lines, shown all, does not scroll") {
    card((1...12).map { "Line \($0) of the text" }.joined(separator: "\n"), expanded: true)
}

#Preview("QR card: a long text, folded, dark") {
    card(longText, dark: true)
}

#Preview("QR card: one of three codes") {
    card("https://example.com/second", position: .init(index: 2, count: 3))
}

#Preview("QR card: a text of several lines") {
    card("WIFI:T:WPA;S:Home;\nP:secret;\nH:false;;\nSecond line\nThird line\nFourth line\nFifth")
}

#Preview("QR card: nothing that can be read") {
    card(nil)
}

#Preview("QR card: nothing that can be read, dark") {
    card(nil, dark: true)
}

#Preview("QR card: a link, dark") {
    card("https://example.com/path?x=1", dark: true)
}

#Preview("QR card: a long link, dark") {
    card(longLink, position: .init(index: 1, count: 2), dark: true)
}

#Preview("QR card: a link, Simplified Chinese") {
    card("https://example.com/path?x=1", position: .init(index: 2, count: 3))
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("QR card: a long Chinese text, Simplified Chinese, dark") {
    card(String(repeating: "二维码里的内容很长，卡片只显示开头。", count: 14), dark: true)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
