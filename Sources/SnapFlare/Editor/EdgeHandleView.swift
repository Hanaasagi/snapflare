import AppKit
import SwiftUI

/// What the handle looks like (F-005, M10.3): the lens of `EdgeHandleGeometry` in the accent
/// color, a light rim along its curve, and a white chevron in the middle that points into the
/// window. It only draws; the mouse is `EdgeHandleView`'s.
///
/// PARKED (handle beside the open panel): the handle was up on the left of the panel while the
/// panel was out, and the chevron turned round to point at the edge. The editor does not show the
/// handle then, so that turn is not seen; the drawing keeps it (`isPanelOut`) for the day that the
/// handle is there again.
///
/// The lens is the accent color and nothing translucent, as the buttons that are made to be seen
/// over a picture are (Copy, and the two of the crop): a material takes the color of what is
/// behind it, which is the gray of the canvas or a picture of the user's, and a handle in that
/// color is one that nobody sees. The accent color is the system's, in the light appearance and
/// in the dark, and the white of the chevron and of the rim is on it in both.
///
/// A handle that is down is not drawn. It comes up out of the edge: the lens grows from its
/// straight side while it fades in, and goes back the same way. The numbers that decide what is
/// under the pointer are the geometry's and not the drawing's, so a drawing that is half way up
/// does not move them.
struct EdgeHandleArt: View {
    /// Whether the handle is up: there to see, and for the mouse.
    let isShown: Bool
    /// Whether the panel is out, which the chevron answers by turning round.
    let isPanelOut: Bool
    /// Whether the pointer is on the lens.
    let isHovered: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How long the lens takes to come up and go down.
    static let growDuration: TimeInterval = 0.16
    /// How long the chevron takes to turn round: about as long as the panel takes to come out.
    static let turnDuration: TimeInterval = 0.2
    /// How much white the pointer lays over the lens.
    static let hoverVeil: Double = 0.18
    /// How much of white the rim along the curve is.
    static let rimOpacity: Double = 0.6

    var body: some View {
        ZStack {
            Lens().fill(Color.accentColor)
            // The pointer on it: a veil of white that lightens the lens, which says that it is
            // pressable and not that the color is another one.
            Lens().fill(Color.white.opacity(isHovered ? Self.hoverVeil : 0))
            // The rim is on the curve alone: its straight side is where the window begins. It is
            // what keeps the lens apart from a picture that is of its color, and from a canvas
            // that is dark.
            Curve().stroke(Color.white.opacity(Self.rimOpacity), lineWidth: 1)
            Image(systemName: "chevron.left")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Color.white)
                .rotationEffect(.degrees(isPanelOut ? 180 : 0))
                .animation(
                    reduceMotion ? nil : .easeInOut(duration: Self.turnDuration),
                    value: isPanelOut)
        }
        .scaleEffect(x: isShown ? 1 : 0.2, y: 1, anchor: .trailing)
        .opacity(isShown ? 1 : 0)
        .animation(
            reduceMotion ? nil : .easeOut(duration: Self.growDuration), value: isShown
        )
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
        .accessibilityHidden(true)
    }

    /// The lens, to be filled.
    private struct Lens: Shape {
        func path(in rect: CGRect) -> Path {
            Path(EdgeHandleGeometry(frame: rect).lens())
        }
    }

    /// The curved side of the lens, to be stroked.
    private struct Curve: Shape {
        func path(in rect: CGRect) -> Path {
            Path(EdgeHandleGeometry(frame: rect).curve())
        }
    }
}

/// The handle at the right edge of the window (F-005, M10.3): the view that takes the mouse,
/// VoiceOver and the tooltip for it, and holds the drawing of `EdgeHandleArt`.
///
/// While the panel is out the handle is down, and only VoiceOver has it: the panel is a rectangle
/// that is put away by the pointer leaving it, and a lens on its left would be a second edge. The
/// view still knows that the panel is out, for what VoiceOver says of it and for a press, which
/// then puts the panel away.
///
/// Only the lens is the handle's. A point of the view that is outside it is nobody's, and falls
/// through to the canvas under it, so that the handle takes nothing that it does not show. A
/// handle that is down takes nothing at all, and is still there for VoiceOver, which can press it
/// with no pointer at the edge.
///
/// A press acts when the button goes down, as the press areas of the panel do: the press is what
/// counts, wherever the button is let go.
final class EdgeHandleView: NSView, NSViewToolTipOwner {
    /// What a press on the lens does.
    var onPress: () -> Void = {}

    /// Whether the handle is up.
    var isShown = false {
        didSet { if isShown != oldValue { redraw() } }
    }

    /// Whether the panel is out: the chevron points at the edge, and a press puts the panel away.
    /// A handle that is down is not drawn, so what this changes is what VoiceOver says of it.
    var isPanelOut = false {
        didSet { if isPanelOut != oldValue { redraw() } }
    }

    /// Whether the pointer is on the lens. Whoever follows the pointer says so.
    var isHovered = false {
        didSet { if isHovered != oldValue { redraw() } }
    }

    /// What draws it, which a test looks into.
    let host: NSHostingView<EdgeHandleArt>
    private let locale: Locale
    private var toolTipTag: NSView.ToolTipTag?

    /// - Parameter locale: The language of what the tooltip and VoiceOver say.
    init(locale: Locale = .current) {
        self.locale = locale
        host = NSHostingView(
            rootView: EdgeHandleArt(isShown: false, isPanelOut: false, isHovered: false))
        super.init(frame: .zero)
        host.sizingOptions = []
        host.translatesAutoresizingMaskIntoConstraints = false
        addSubview(host)
        NSLayoutConstraint.activate([
            host.topAnchor.constraint(equalTo: topAnchor),
            host.bottomAnchor.constraint(equalTo: bottomAnchor),
            host.leadingAnchor.constraint(equalTo: leadingAnchor),
            host.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    private func redraw() {
        host.rootView = EdgeHandleArt(
            isShown: isShown, isPanelOut: isPanelOut, isHovered: isHovered)
    }

    // MARK: Where the handle is

    /// The lens, in the coordinates of this view.
    var lens: EdgeHandleGeometry { EdgeHandleGeometry(frame: bounds) }

    /// Whether `point`, in the coordinates of the window, is on the lens of a handle that is up.
    func covers(windowPoint point: CGPoint) -> Bool {
        isShown && !isHidden && lens.contains(convert(point, from: nil))
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard isShown, !isHidden, lens.contains(convert(point, from: superview)) else {
            return nil
        }
        return self
    }

    // MARK: The mouse

    override var mouseDownCanMoveWindow: Bool { false }

    /// A press on it is for it, also when the window was not the one in front.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        onPress()
    }

    // The press is done at the mouse-down; the rest of it is not for the views behind this one.
    override func mouseDragged(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {}

    // MARK: What it says

    private var help: String {
        RecentsText.string(
            isPanelOut ? "editor.action.decorate.hide.help" : "editor.action.decorate.help",
            locale: locale)
    }

    /// The tooltip is the lens's, and not the rectangle that the lens is in.
    func view(
        _ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint,
        userData data: UnsafeMutableRawPointer?
    ) -> String {
        isShown && lens.contains(point) ? help : ""
    }

    override func layout() {
        super.layout()
        if let toolTipTag { removeToolTip(toolTipTag) }
        toolTipTag = addToolTip(bounds, owner: self, userData: nil)
    }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }

    override func accessibilityLabel() -> String? {
        RecentsText.string("editor.action.decorate", locale: locale)
    }

    override func accessibilityHelp() -> String? { help }
    override func isAccessibilitySelected() -> Bool { isPanelOut }

    override func accessibilityPerformPress() -> Bool {
        onPress()
        return true
    }
}
