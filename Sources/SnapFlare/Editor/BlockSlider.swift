import AppKit
import SwiftUI

// The slider of the attribute card (F-005, M10.8, ADR-046): for the dim of a spotlight and the
// strength of a mosaic, which were three words to choose from and are now a percentage to drag.
// It is a block, lower than the buttons beside it, whose filled part is as wide as the number
// in it says; it has no handle and no track line, so it is as light as the rest of the card.
//
// Three pieces, so that each can be tried alone: `BlockSliderFace` draws it, and has no mouse,
// so that the Previews can show the states that a mouse makes; `BlockSliderMouseView` is the
// mouse, in AppKit, for the reason that `PressArea` is; and `BlockSlider` puts them together and
// tells VoiceOver what it is.

/// A block slider as it is drawn: the track, the filled part, the number, and for the dim the
/// picture in front of the number.
struct BlockSliderFace: View {
    /// The value in the scale's unit: the number in the block, and how much of it is filled.
    let value: Int
    /// What the block stands for: a percent (dim, strength, opacity) or points (a step marker).
    /// Required, with no default: a face must be told its scale, so a slider cannot silently
    /// draw one scale's number while its mouse maps another (M12.3).
    let scale: BlockSliderScale
    var width: CGFloat = BlockSlider.strengthWidth
    /// A picture at the left end, which says what the block is for.
    var icon: EditorIcon?
    /// Whether the mouse is over it, and whether it is being dragged: the filled part is a little
    /// stronger for each.
    var isHovering = false
    var isDragging = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    /// The opacity of the accent color in the filled part: a little more in the dark, where the
    /// same share of the color shows less, and more again for hover and for a drag.
    private var fillOpacity: Double {
        let rest = colorScheme == .dark ? 0.30 : 0.22
        return rest + (isDragging ? 0.14 : isHovering ? 0.06 : 0)
    }

    var body: some View {
        ZStack(alignment: .leading) {
            Color.primary.opacity(0.07)
            Color.accentColor.opacity(fillOpacity)
                .frame(width: scale.fillWidth(for: value, width: width))
            // The number is in the middle of the whole block, so that it does not move when the
            // picture is there or not, and its digits are as wide as each other, so that it does
            // not tremble while the block is dragged.
            Text(verbatim: scale.label(for: value))
                .font(.system(size: 12, weight: .medium))
                .monospacedDigit()
                .lineLimit(1)
                .frame(width: width)
            // The picture only says what the block is for, so it is gray: the number is what is
            // read, and it is in the color of the text.
            if let icon {
                EditorIconView(icon: icon, size: 12)
                    .foregroundStyle(Color.secondary)
                    .padding(.leading, 7)
            }
        }
        .frame(width: width, height: BlockSlider.height)
        .clipShape(RoundedRectangle(cornerRadius: BlockSlider.cornerRadius, style: .continuous))
        .opacity(isEnabled ? 1 : 0.35)
    }
}

/// The block slider of the attribute card: what it looks like, what the mouse does to it, and
/// what VoiceOver says of it.
///
/// A press anywhere in the block takes its value from the point, and the drag that follows takes
/// it from the point where the mouse is, also beyond the block, where it stays at the end of the
/// range. `onBegin` is called at the press, `onChange` with each value, and `onEnd` at the
/// release, so that the owner can make one step of what is a drag.
struct BlockSlider: View {
    /// The height of the block: lower than the buttons beside it, which are 24 points, so that it
    /// is a light block between them and not a bar that outweighs them, as 28 points was.
    static let height: CGFloat = 20
    static let cornerRadius: CGFloat = 6
    /// The width of the block for the strength of a mosaic, and for the dim of a spotlight, which
    /// has the picture of the dim in it as well.
    static let strengthWidth: CGFloat = 112
    static let dimWidth: CGFloat = 132

    let value: Int
    /// What the block stands for: its domain, range, unit and VoiceOver step.
    let scale: BlockSliderScale
    /// What it is called, as a key of the catalog: the tooltip and what VoiceOver says.
    let name: String
    var width: CGFloat = strengthWidth
    var icon: EditorIcon?
    let onBegin: () -> Void
    let onChange: (Int) -> Void
    let onEnd: () -> Void

    @Environment(\.locale) private var locale
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false
    @State private var isDragging = false

    var body: some View {
        BlockSliderFace(
            value: value, scale: scale, width: width, icon: icon, isHovering: isHovering,
            isDragging: isDragging
        )
        .overlay {
            BlockSliderMouse(
                scale: scale, tooltip: RecentsText.string(name, locale: locale), onBegin: onBegin,
                onChange: onChange, onEnd: onEnd, onHover: { isHovering = $0 },
                onDrag: { isDragging = $0 }
            )
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(LocalizedStringKey(name), bundle: .snapflare))
        .accessibilityValue(Text(verbatim: scale.label(for: value)))
        .accessibilityAdjustableAction { direction in
            Self.adjust(
                direction, value: value, scale: scale, isEnabled: isEnabled, onBegin: onBegin,
                onChange: onChange, onEnd: onEnd)
        }
    }

    /// What one step of VoiceOver does: a drag of its own that goes one step of the scale up or
    /// down, so the owner makes one step of it as of any drag. A block that is switched off does
    /// nothing, and neither does one that is at the end of its range in the direction it is asked.
    static func adjust(
        _ direction: AccessibilityAdjustmentDirection, value: Int, scale: BlockSliderScale,
        isEnabled: Bool, onBegin: () -> Void, onChange: (Int) -> Void, onEnd: () -> Void
    ) {
        guard isEnabled else { return }
        let step = scale.accessibilityStep
        let next = scale.stepped(value, by: direction == .increment ? step : -step)
        guard next != value else { return }
        onBegin()
        onChange(next)
        onEnd()
    }
}

/// The mouse of a `BlockSlider`, laid over its face.
struct BlockSliderMouse: NSViewRepresentable {
    let scale: BlockSliderScale
    /// What the tooltip says, in the language of the window.
    let tooltip: String
    let onBegin: () -> Void
    let onChange: (Int) -> Void
    let onEnd: () -> Void
    let onHover: (Bool) -> Void
    let onDrag: (Bool) -> Void

    func makeNSView(context: Context) -> BlockSliderMouseView {
        BlockSliderMouseView()
    }

    func updateNSView(_ view: BlockSliderMouseView, context: Context) {
        view.scale = scale
        view.isEnabled = context.environment.isEnabled
        // The same words are not put on again: SwiftUI updates the view with each step of a drag.
        if view.toolTip != tooltip { view.toolTip = tooltip }
        view.onBegin = onBegin
        view.onChange = onChange
        view.onEnd = onEnd
        view.onHover = onHover
        view.onDrag = onDrag
    }
}

/// The view of a `BlockSliderMouse`: it follows the mouse from the press to the release and says
/// which value the mouse is at.
///
/// The mouse belongs to AppKit here, as it does for `PressArea`, because that is the part that
/// reliably arrives in the panel of the card, which is never the key window, and does not depend
/// on what the views of SwiftUI around it are doing with the same press. It draws nothing, and it
/// is not what VoiceOver finds: the `BlockSlider` under it is.
///
/// The cursor is the left and right arrow over the block. Who sets it depends on where the block
/// is. In the card of the editor, a panel of its own, the block holds the cursor itself. In the
/// card of the quick edit, which is in the panel of the picture, a view above (the
/// `CursorArbiter`) holds the cursor of the whole panel, and the block only tells it what
/// happens to it (ADR-048): a keeper in each undid the other's cursor with every tick.
final class BlockSliderMouseView: NSView, CursorClaimant {
    var scale = BlockSliderScale.percent(range: 0...100)
    /// Whether a press does anything. A disabled block still takes the press, so that it does not
    /// fall through to what is under it. A drag that is on when the block is switched off (Copy
    /// or Save began under it) ends there: what the mouse does after that is not for it.
    var isEnabled = true {
        didSet {
            guard isEnabled != oldValue else { return }
            window?.invalidateCursorRects(for: self)
            if !isEnabled {
                if isDragging { finish() }
                onHover(false)
            }
            // A block that is off has no cursor, and one that is on again has its own. Told after
            // the drag is over, for what the view that decides asks about it.
            giveUpCursor(for: nil)
        }
    }
    var onBegin: () -> Void = {}
    var onChange: (Int) -> Void = { _ in }
    var onEnd: () -> Void = {}
    var onHover: (Bool) -> Void = { _ in }
    var onDrag: (Bool) -> Void = { _ in }

    /// Whether a drag is on: the press has begun it and the release has not ended it.
    private(set) var isDragging = false

    var claimedCursor: EditorCursor? { isEnabled ? .resizeHorizontal : nil }

    var claimsCursorEverywhere: Bool { isDragging }

    /// What puts the cursor on and holds it for a moment, because it may be taken back late. Used
    /// where no view above decides the cursor.
    private let cursorKeeper: CursorKeeper

    /// - Parameter cursorKeeper: What sets the cursor. A test passes one with a timer of its own,
    ///   for a real cursor needs the screen.
    init(frame: NSRect = .zero, cursorKeeper: CursorKeeper = CursorKeeper()) {
        self.cursorKeeper = cursorKeeper
        super.init(frame: frame)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var mouseDownCanMoveWindow: Bool { false }

    /// A press on it is for it, also when the window was not the one in front: the same as a
    /// button of a toolbar, and the card is never the front window.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: The cursor and the hover

    /// The two areas of the view. The mouse is heard whatever the app is doing, because the window
    /// of the card is never the key one. The cursor update is asked for in an area of its own:
    /// the SDK says that `.activeAlways` is not supported for `.cursorUpdate` (ADR-031), so the
    /// two never share an area, and the update is only for an app that is active, as the system
    /// lets no other app change the cursor.
    private lazy var ownAreas: [NSTrackingArea] = [
        NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self, userInfo: nil),
        NSTrackingArea(
            rect: .zero, options: [.cursorUpdate, .activeInActiveApp, .inVisibleRect],
            owner: self, userInfo: nil),
    ]

    /// The areas follow the visible rect by themselves, so they are put on once and left. An area
    /// that is made again with the pointer already in the block is entered again, and the areas
    /// of others, the tooltip's among them, are not this view's to take away.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in ownAreas where !trackingAreas.contains(where: { $0 === area }) {
            addTrackingArea(area)
        }
    }

    override func resetCursorRects() {
        if isEnabled { addCursorRect(bounds, cursor: .resizeLeftRight) }
    }

    /// The system says that the cursor may have changed: the pointer came into the block.
    override func cursorUpdate(with event: NSEvent) {
        if isEnabled || cursorArbiter != nil {
            claimCursor(for: event)
        } else {
            super.cursorUpdate(with: event)
        }
    }

    override func mouseEntered(with event: NSEvent) {
        claimCursor(for: event)
        if isEnabled { onHover(true) }
    }

    /// A pointer that moves in the block asks for the cursor again: that is what puts it back
    /// when something took it back after the hold was over, with nothing else to say so.
    override func mouseMoved(with event: NSEvent) {
        claimCursor(for: event)
    }

    override func mouseExited(with event: NSEvent) {
        giveUpCursor(for: event)
        onHover(false)
    }

    /// The cursor is the block's now, or may be: the pointer is in it, or a press or a drag began
    /// in it. A view above that decides the cursor of the panel is told, and works it out. With
    /// none, a block that is on holds the left and right arrow itself, for a moment
    /// (`CursorKeeper`): the system may set the cursor back after it was set, and nothing says
    /// when that is over (ADR-017, ADR-031). The first version set it once, in an area that the
    /// SDK does not support, and on a real mouse it flashed to the left and right arrow and back
    /// to the arrow (M10.8, L4).
    private func claimCursor(for event: NSEvent) {
        if let arbiter = cursorArbiter {
            arbiter.cursorMayHaveChanged(for: self, event: event)
        } else if isEnabled {
            cursorKeeper.hold(.resizeLeftRight)
        }
    }

    /// The cursor is not the block's, or may not be any more: the pointer went out of it, a drag
    /// was let go of, or the block was switched off or on. A view above that decides is told, and
    /// works out the cursor of the place where the pointer is; with none, the block lets go.
    private func giveUpCursor(for event: NSEvent?) {
        if let arbiter = cursorArbiter {
            arbiter.cursorMayHaveChanged(for: self, event: event)
        } else {
            cursorKeeper.release()
        }
    }

    // MARK: The press, the drag and the release

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        // A release that never came, as when the view was taken out of its window: end it first.
        if isDragging { finish() }
        isDragging = true
        claimCursor(for: event)
        onDrag(true)
        onBegin()
        change(to: event)
    }

    /// The cursor stays the left and right arrow for the whole drag, also where the pointer is
    /// out of the block.
    override func mouseDragged(with event: NSEvent) {
        guard isDragging else { return }
        claimCursor(for: event)
        change(to: event)
    }

    override func mouseUp(with event: NSEvent) {
        guard isDragging else { return }
        change(to: event)
        finish()
        // The mouse may have been let go outside the block, where nothing told it that it left.
        // The view that decides the cursor is told in either case: the drag was the block's
        // wherever the pointer was, and now the cursor is that of the place where it is.
        let isInside = bounds.contains(convert(event.locationInWindow, from: nil))
        if cursorArbiter != nil || !isInside { giveUpCursor(for: event) }
        onHover(isInside)
    }

    /// A drag does not end by itself when the view goes out of its window or is hidden, since
    /// the release is then not for it: the owner is told, so that what it holds open is closed.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            cursorKeeper.release()
            if isDragging { finish() }
        }
    }

    override func viewDidHide() {
        super.viewDidHide()
        cursorKeeper.release()
        if isDragging { finish() }
    }

    private func change(to event: NSEvent) {
        let x = convert(event.locationInWindow, from: nil).x
        onChange(scale.value(at: x, width: bounds.width))
    }

    private func finish() {
        isDragging = false
        onDrag(false)
        onEnd()
    }
}

// MARK: Previews

/// The block as a user drags it, in a Preview that can be dragged.
private struct LiveBlockSlider: View {
    let scale: BlockSliderScale
    let name: String
    let width: CGFloat
    let icon: EditorIcon?
    @State var value: Int

    var body: some View {
        BlockSlider(
            value: value, scale: scale, name: name, width: width, icon: icon, onBegin: {},
            onChange: { value = $0 }, onEnd: {})
    }
}

/// The states of the block that the mouse makes, for both of its widths.
private struct BlockSliderStates: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(
                [("rest", false, false), ("hover", true, false), ("drag", true, true)],
                id: \.0
            ) { state in
                HStack(spacing: 12) {
                    Text(verbatim: state.0).frame(width: 40, alignment: .leading)
                    BlockSliderFace(
                        value: 50, scale: .percent(range: 0...100), isHovering: state.1,
                        isDragging: state.2)
                    BlockSliderFace(
                        value: 55, scale: .percent(range: 0...100), width: BlockSlider.dimWidth,
                        icon: .dim, isHovering: state.1, isDragging: state.2)
                }
            }
            HStack(spacing: 12) {
                Text(verbatim: "off").frame(width: 40, alignment: .leading)
                BlockSliderFace(value: 50, scale: .percent(range: 0...100)).disabled(true)
                BlockSliderFace(
                    value: 55, scale: .percent(range: 0...100), width: BlockSlider.dimWidth,
                    icon: .dim
                ).disabled(true)
            }
            HStack(spacing: 12) {
                Text(verbatim: "values").frame(width: 40, alignment: .leading)
                ForEach([10, 25, 80, 100], id: \.self) {
                    BlockSliderFace(value: $0, scale: .percent(range: 0...100), width: 72)
                }
            }
        }
        .font(.caption)
        .padding(16)
        .background(.bar)
    }
}

#Preview("BlockSlider: rest, hover, drag, off, and some values (light)") {
    BlockSliderStates()
}

#Preview("BlockSlider: rest, hover, drag, off, and some values (dark)") {
    BlockSliderStates()
        .preferredColorScheme(.dark)
}

#Preview("BlockSlider: the one that can be dragged (strength, then dim)") {
    HStack(spacing: 12) {
        LiveBlockSlider(
            scale: .percent(range: 25...100), name: "editor.attr.strength",
            width: BlockSlider.strengthWidth,
            icon: nil, value: 50)
        LiveBlockSlider(
            scale: .percent(range: 10...90), name: "editor.attr.dim", width: BlockSlider.dimWidth,
            icon: .dim,
            value: 55)
    }
    .padding(16)
    .background(.bar)
}

#Preview("BlockSlider: points (a step marker's diameter, M12.3)") {
    HStack(spacing: 12) {
        LiveBlockSlider(
            scale: .points(range: 16...96), name: "editor.attr.stepSize",
            width: BlockSlider.strengthWidth, icon: nil, value: 28)
        BlockSliderFace(value: 16, scale: .points(range: 16...96))
        BlockSliderFace(value: 96, scale: .points(range: 16...96))
    }
    .padding(16)
    .background(.bar)
}
