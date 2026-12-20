import AppKit
import SwiftUI

/// What the card of a code keeps while it is up (F-019, M11.3): whether all of a long content is
/// shown, and whether Copy was just pressed. A new card, for another code, starts as a card
/// starts: folded, with nothing copied.
@MainActor
final class QRCardModel: ObservableObject {
    /// How long "Copied" stays on the button.
    static let copiedDuration: TimeInterval = 1.6

    /// Whether all of the content is shown, in a part of the card that scrolls if it is long.
    @Published var isExpanded = false
    /// Whether Copy was pressed a moment ago.
    @Published private(set) var didCopy = false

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
/// The words are set apart as an address is read: the host, which is where the link goes, is
/// dark and heavy, and the rest of it is gray. A content that is long shows its start (and, for an
/// address, its end, with the host whole) in at most four lines; "Show All" opens all of it in a
/// part that scrolls, which can be selected. The buttons are at the side, in one row, so that the
/// card is as high as the words and no higher.
///
/// The card is glass on macOS 26 and later, the material of the notice before it, with a hairline
/// on its edge, as the cards of the app are.
struct QRCodeCardView: View {
    let payload: QRPayload
    /// Which of the codes this is when the picture has several: from 1.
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

    /// What the card says of which code it is, as it is read: "2 / 3".
    static func numbers(of position: Position) -> String {
        "\(position.index) / \(position.count)"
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

    /// The narrowest and the widest the card is: a short content makes a small card, and a long
    /// one wraps.
    static let minWidth: CGFloat = 200
    static let maxWidth: CGFloat = 360
    /// The most room the whole content takes in the card before it scrolls.
    static let maxContentHeight: CGFloat = 220
    static let cornerRadius: CGFloat = 14

    @Environment(\.locale) private var locale

    private var words: QRCardText? { QRCardText(payload) }

    var body: some View {
        HuggingWidth(minWidth: Self.minWidth, maxWidth: Self.maxWidth) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    caption
                    content
                    if let words, words.isShortened { toggle }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if hasActions {
                    Divider().padding(.vertical, 2)
                    actions
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, hasActions ? 8 : 14)
            .padding(.vertical, 10)
            .fixedSize(horizontal: false, vertical: true)
        }
        .background { QRCardBackground(cornerRadius: Self.cornerRadius) }
        .overlay {
            // A hairline that is dark on a light picture and light on a dark one.
            RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
        }
        .accessibilityElement(children: .contain)
    }

    // MARK: The words

    /// What kind of thing the code holds, small and gray over the words, with which code it is
    /// when there are several. A code that holds nothing that can be read has none.
    @ViewBuilder
    private var caption: some View {
        if let kind = QRCodeText.kind(of: payload, locale: locale) {
            HStack(spacing: 5) {
                Image(systemName: payload.url == nil ? "text.alignleft" : "link")
                    .font(.system(size: 10, weight: .semibold))
                Text(verbatim: kind)
                    .font(.system(size: 11, weight: .semibold))
                if let position {
                    Spacer(minLength: 8)
                    Text(verbatim: Self.numbers(of: position))
                        .font(.system(size: 11).monospacedDigit())
                }
            }
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: captionLabel(kind)))
        }
    }

    private func captionLabel(_ kind: String) -> String {
        guard let position else { return kind }
        return QRCodeText.badgeLabel(index: position.index, of: position.count, locale: locale)
            + ", " + kind
    }

    @ViewBuilder
    private var content: some View {
        if let words {
            if model.isExpanded {
                // All of it, in a part that is as high as the words are, up to a limit, and that
                // scrolls past it.
                ScrollView(.vertical) {
                    text(words.full)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: Self.maxContentHeight)
                .textSelection(.enabled)
                .accessibilityLabel(Text(verbatim: words.string))
            } else {
                text(words.collapsed)
                    .lineLimit(QRCardText.collapsedLines)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(Text(verbatim: words.string))
            }
        } else {
            Label {
                Text(verbatim: QRCodeText.unreadable(locale: locale))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// The pieces of an address or a text as one `Text`, each in its own weight and color.
    private func text(_ pieces: [QRCardText.Piece]) -> Text {
        pieces.reduce(Text(verbatim: "")) { whole, piece in
            switch piece.role {
            case .host:
                whole
                    + Text(verbatim: piece.text).font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.primary)
            case .scheme, .rest:
                whole
                    + Text(verbatim: piece.text).font(.system(size: 13))
                    .foregroundStyle(Color.secondary)
            case .plain:
                whole
                    + Text(verbatim: piece.text).font(.system(size: 13))
                    .foregroundStyle(Color.primary)
            }
        }
    }

    private var toggle: some View {
        Button {
            model.toggleExpanded()
        } label: {
            Text(
                verbatim: model.isExpanded
                    ? QRCodeText.collapse(locale: locale) : QRCodeText.expand(locale: locale)
            )
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(QRCodePalette.line)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isButton)
    }

    // MARK: The buttons

    private var hasActions: Bool { !Self.actions(for: payload).isEmpty }

    private var actions: some View {
        HStack(spacing: 2) {
            ForEach(Self.actions(for: payload), id: \.self) { action in
                switch action {
                case .copy:
                    cardButton(
                        symbol: model.didCopy ? "checkmark" : "doc.on.doc",
                        title: model.didCopy
                            ? QRCodeText.copied(locale: locale) : QRCodeText.copy(locale: locale),
                        tint: model.didCopy ? .green : nil, action: onCopy)
                case .open:
                    cardButton(
                        symbol: "arrow.up.right.square", title: QRCodeText.open(locale: locale),
                        tint: nil, action: onOpen)
                }
            }
        }
    }

    private func cardButton(
        symbol: String, title: String, tint: Color?, action: @escaping () -> Void
    )
        -> some View
    {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(tint ?? Color.primary)
                .frame(width: 28, height: 24)
        }
        .buttonStyle(BarButtonStyle(isSelected: false))
        .help(Text(verbatim: title))
        .accessibilityLabel(Text(verbatim: title))
    }
}

/// A layout of one view that is as wide as the view wants to be, no narrower than `minWidth` and
/// no wider than `maxWidth`, and as high as the view is at that width: a short content makes a
/// small card, and a long one wraps. The width of text that has not been given one is the width
/// of its line, which is why a frame with a minimum and a maximum is not enough: it would clamp
/// the width after the text was measured, and the height would be that of one line.
private struct HuggingWidth: Layout {
    let minWidth: CGFloat
    let maxWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let view = subviews.first else { return .zero }
        let width = chosenWidth(proposal, view)
        let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
        return CGSize(width: width, height: size.height)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        guard let view = subviews.first else { return }
        view.place(
            at: bounds.origin, anchor: .topLeading,
            proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }

    private func chosenWidth(_ proposal: ProposedViewSize, _ view: LayoutSubview) -> CGFloat {
        let natural = view.sizeThatFits(.unspecified).width
        let wanted = min(proposal.width ?? natural, natural)
        return min(max(wanted, minWidth), maxWidth)
    }
}

/// The sheet behind the card: glass on macOS 26 and later, the material of the notice before.
private struct QRCardBackground: View {
    let cornerRadius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                Color.clear.glassEffect(.regular, in: shape)
            } else {
                shape.fill(.regularMaterial)
            }
        #else
            shape.fill(.regularMaterial)
        #endif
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

/// A picture for the card to lie on, so that the glass and the material have something to take
/// their color from.
private struct CardGround<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(40)
            .background(
                LinearGradient(
                    colors: [Color(red: 0.36, green: 0.52, blue: 0.78), Color(white: 0.92)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
    }
}

@MainActor
private func card(
    _ text: String, position: QRCodeCardView.Position? = nil, expanded: Bool = false
) -> some View {
    let model = QRCardModel()
    model.isExpanded = expanded
    return CardGround {
        QRCodeCardView(payload: QRPayload(decoded: text), position: position, model: model)
    }
}

@MainActor
private func copiedCard() -> some View {
    let model = QRCardModel()
    model.copied()
    return CardGround {
        QRCodeCardView(
            payload: QRPayload(decoded: "https://example.com"), model: model)
    }
}

private let longLink =
    "https://example.com/products/category/subcategory/item-with-a-very-long-name"
    + "/reviews?sort=recent&page=2&utm_source=newsletter&utm_medium=email&utm_campaign=launch-2026"
    + "&session=0123456789abcdef0123456789abcdef#details"

private let longText = String(
    repeating: "SnapFlare finds the QR codes in a screenshot and lets you read them. ", count: 12)

#Preview("QR card: a short link") {
    card("https://example.com")
}

#Preview("QR card: a short text") {
    card("Hello, SnapFlare!")
}

#Preview("QR card: a link that was just copied") {
    copiedCard()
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

#Preview("QR card: one of three codes") {
    card("https://example.com/second", position: .init(index: 2, count: 3))
}

#Preview("QR card: a text of several lines") {
    card("WIFI:T:WPA;S:Home;\nP:secret;\nH:false;;\nSecond line\nThird line\nFourth line\nFifth")
}

#Preview("QR card: nothing that can be read") {
    card("")
}

#Preview("QR card: a link, dark") {
    card("https://example.com/path?x=1")
        .preferredColorScheme(.dark)
}

#Preview("QR card: a long link, dark") {
    card(longLink, position: .init(index: 1, count: 2))
        .preferredColorScheme(.dark)
}

#Preview("QR card: a link, Simplified Chinese") {
    card("https://example.com/path?x=1", position: .init(index: 2, count: 3))
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("QR card: a long Chinese text, Simplified Chinese, dark") {
    card(String(repeating: "二维码里的内容很长，卡片只显示开头。", count: 14))
        .environment(\.locale, Locale(identifier: "zh-Hans"))
        .preferredColorScheme(.dark)
}
