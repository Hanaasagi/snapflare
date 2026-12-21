import AppKit
import SwiftUI

/// The blue of the QR code tool (F-019, M11.3): the badge over a code, and the accent of its card.
/// It is the same in the light and the dark appearance and whatever the accent color of the system
/// is: the badges lie on a screenshot, not on the chrome of the window, and are one thing to look
/// for there.
enum QRCodePalette {
    /// The blue of a line: the badge, the outline round a code (parked), the buttons of the card
    /// that ask to be pressed.
    static let line = Color(red: 0.08, green: 0.48, blue: 1.0)

    /// The same blue for AppKit, with `alpha`.
    static func line(alpha: CGFloat) -> NSColor {
        NSColor(srgbRed: 0.08, green: 0.48, blue: 1.0, alpha: alpha)
    }
}

/// How a badge looks, drawn: a round marker of one flat blue, the QR picture of the button of the
/// bars on it in white, a white ring that parts it from the modules of the code it is on, and a
/// shadow that lifts it off the picture. With the pointer on it, it is a little larger and
/// lighter.
///
/// It was a rounded square with a gradient, which read as the icon of an application laid on the
/// code; a circle is what a mark on a picture is, and says "there is something here" and no more.
///
/// The shadow and the larger size are outside the circle, so the view that draws it is larger
/// than the badge by `bleed` on every side, and is not the badge's: the badge is the circle's
/// square.
struct QRBadgeFace: View {
    var side: CGFloat = QRCodeGeometry.badgeSide
    var isHovered = false

    /// How far past the square the shadow and the growth of a hovered badge reach.
    static let bleed: CGFloat = 12
    /// How thick the white ring is.
    static let ringWidth: CGFloat = 2

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().fill(QRCodePalette.line)
            if isHovered { Circle().fill(Color.white.opacity(0.16)) }
            Circle().strokeBorder(Color.white, lineWidth: Self.ringWidth)
            EditorIconView(icon: .qrCode, size: (side * 0.58).rounded())
                .foregroundStyle(.white)
        }
        .frame(width: side, height: side)
        .shadow(
            color: .black.opacity(isHovered ? 0.36 : 0.28), radius: isHovered ? 7 : 4, x: 0, y: 2
        )
        .scaleEffect(isHovered ? 1.1 : 1)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
        .frame(width: side + 2 * Self.bleed, height: side + 2 * Self.bleed)
    }
}

/// The badge on a code, as a view of the overlay: the square is where it is, what tells the mouse
/// where it is, and VoiceOver's button. It draws nothing itself; `QRBadgeFace` is drawn in a
/// hosting view that is larger than the square, for the shadow.
@MainActor
final class QRBadgeView: NSView {
    /// The pointer came onto the badge or went off it.
    var onHover: ((Bool) -> Void)?
    /// A press on the badge, with the mouse or by VoiceOver.
    var onPress: (() -> Void)?

    private let host: NSHostingView<QRBadgeFace>
    private var area: NSTrackingArea?
    private var side: CGFloat
    private(set) var isHovered = false

    init(side: CGFloat) {
        self.side = side
        host = NSHostingView(rootView: QRBadgeFace(side: side))
        super.init(frame: CGRect(x: 0, y: 0, width: side, height: side))
        host.sizingOptions = []
        host.safeAreaRegions = []
        addSubview(host)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// The badge is as large as its code allows (`QRCodeGeometry.badgeSide(forCode:)`): the face
    /// is drawn again for another side.
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        guard newSize.width != side else { return }
        side = newSize.width
        redraw()
    }

    func setHovered(_ hovered: Bool) {
        guard isHovered != hovered else { return }
        isHovered = hovered
        redraw()
    }

    private func redraw() {
        host.rootView = QRBadgeFace(side: side, isHovered: isHovered)
    }

    func setNames(label: String, hint: String) {
        setAccessibilityLabel(label)
        setAccessibilityHelp(hint)
    }

    override func layout() {
        super.layout()
        host.frame = bounds.insetBy(dx: -QRBadgeFace.bleed, dy: -QRBadgeFace.bleed)
    }

    override var isFlipped: Bool { true }

    // MARK: The mouse

    /// The badge is the square, not the larger view that holds its shadow.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = superview.map { convert(point, from: $0) } ?? point
        return bounds.contains(local) ? self : nil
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

    override func mouseDown(with event: NSEvent) {
        // The press is a click: it is made when the button is let go of, on the badge.
    }

    override func mouseUp(with event: NSEvent) {
        let spot = convert(event.locationInWindow, from: nil)
        if bounds.contains(spot) { onPress?() }
    }

    override func accessibilityPerformPress() -> Bool {
        onPress?()
        return onPress != nil
    }
}

// MARK: Previews

/// The badge on a code: a code of a screenshot is a white square with a dark pattern, here a
/// stand-in for one, so that the white ring and the shadow of the badge are seen where they matter.
struct CodeStandIn: View {
    var side: CGFloat = 120

    var body: some View {
        Canvas { context, size in
            let cells = 11
            let cell = size.width / CGFloat(cells)
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white))
            for row in 0..<cells {
                for column in 0..<cells where (row * 7 + column * 13 + row * column) % 3 != 0 {
                    context.fill(
                        Path(
                            CGRect(
                                x: CGFloat(column) * cell, y: CGFloat(row) * cell, width: cell,
                                height: cell)),
                        with: .color(Color(white: 0.1)))
                }
            }
        }
        .frame(width: side, height: side)
    }
}

private struct BadgeGallery: View {
    var body: some View {
        HStack(spacing: 24) {
            ForEach([false, true], id: \.self) { hovered in
                ZStack {
                    CodeStandIn()
                    QRBadgeFace(isHovered: hovered)
                }
            }
            ZStack {
                CodeStandIn(side: 52)
                QRBadgeFace(side: QRCodeGeometry.badgeSide(forCode: CGSize(width: 52, height: 52)))
            }
            QRBadgeFace(side: 20)
        }
        .padding(24)
        .background(Color(white: 0.9))
    }
}

#Preview("QR badge: at rest, hovered, on a small code, the smallest") {
    BadgeGallery()
}

#Preview("QR badge: at rest, hovered, on a small code, the smallest, dark") {
    BadgeGallery()
        .preferredColorScheme(.dark)
}
