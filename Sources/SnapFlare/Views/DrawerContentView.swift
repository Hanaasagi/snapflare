import AppKit
import SwiftUI

/// What the drawer's window holds: what it is made of, and on that either the strip of tiles or,
/// when there is no screenshot, the empty card. See F-013 and ADR-047.
///
/// On macOS 26 and later it is made of glass (`DrawerGlass`): Clear glass under the strip, and
/// Regular glass under the card, which is words. Before that it is the popover material, cut to
/// the same shape and given a one point border.
///
/// The view has no logic of its own. It follows `DrawerController` through `onChange`, which it
/// takes over, and shows what the controller says there is to show.
@MainActor
final class DrawerContentView: NSView {
    /// The corner radius of the drawer. It is concentric with the corner of a picture at the top,
    /// where the room between the two is least: `pictureRadius` and the 16 points of
    /// `topInset + rowInset`.
    static let cornerRadius: CGFloat = 26

    let strip: DrawerStripView
    /// Whether the drawer is made of glass.
    let usesGlass: Bool
    private let controller: DrawerController
    private let shortcut: @MainActor () -> String?
    private let background: NSView
    /// The glass under the strip and the card, when the drawer is made of glass.
    private let glassSheet: (any DrawerGlassSheet)?
    private let border = BorderView()
    private let emptyCard: NSHostingView<LanguageRoot<DrawerEmptyCard>>

    /// - Parameters:
    ///   - shortcut: How the shortcut that starts a capture is written, asked each time the
    ///     drawer shows its empty card, because the user may change it.
    ///   - glass: Whether to make the drawer of glass. It is made of the popover material where
    ///     there is no glass, whatever is asked; a test asks for the material to look at it.
    init(
        controller: DrawerController, thumbnails: RecentThumbnails,
        shortcut: @escaping @MainActor () -> String?, locale: Locale = .current,
        now: @escaping @MainActor () -> Date = { Date() },
        glass: Bool = DrawerGlass.isAvailable
    ) {
        self.controller = controller
        self.shortcut = shortcut
        strip = DrawerStripView(
            controller: controller, thumbnails: thumbnails, locale: locale, now: now)
        emptyCard = NSHostingView(rootView: LanguageRoot { DrawerEmptyCard(shortcut: shortcut()) })
        let sheet = glass ? DrawerGlass.makeView(cornerRadius: Self.cornerRadius) : nil
        glassSheet = sheet
        usesGlass = sheet != nil
        if let sheet {
            background = sheet
        } else {
            background = Self.makeMaterial()
        }
        super.init(frame: .zero)

        emptyCard.sizingOptions = []
        var layers: [NSView] = [background, strip, emptyCard]
        // The glass has an edge of its own, and a line drawn over it would be a second one.
        if !usesGlass { layers.append(border) }
        for view in layers {
            view.autoresizingMask = [.width, .height]
            view.frame = bounds
            addSubview(view)
        }
        controller.onChange = { [weak self] in self?.update() }
        update()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Whether the empty card is what the drawer shows.
    var isShowingEmptyCard: Bool { !emptyCard.isHidden }

    /// The glass under the strip and the card, or nil when the drawer is the material.
    var glassStyle: DrawerGlass.Style? { glassSheet?.style }

    /// The shortcut the empty card names now.
    var emptyCardShortcut: String? { emptyCard.rootView.content.shortcut }

    /// Speaks the app's language for the strip's tooltips and VoiceOver (F-009,
    /// ADR-057). The tiles and the empty card follow LanguageRoot.
    func applyLocale(_ locale: Locale) {
        strip.applyLocale(locale)
    }

    /// Shows what the controller says: the strip, or the card when there is nothing to put on it,
    /// and on the glass that suits it.
    func update() {
        let isEmpty = controller.isEmpty
        strip.isHidden = isEmpty
        emptyCard.isHidden = !isEmpty
        glassSheet?.style = DrawerGlass.style(isEmpty: isEmpty)
        if isEmpty {
            let current = shortcut()
            if emptyCard.rootView.content.shortcut != current {
                emptyCard.rootView = LanguageRoot { DrawerEmptyCard(shortcut: current) }
            }
        }
        strip.update()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override var mouseDownCanMoveWindow: Bool { false }

    // MARK: Material

    /// The popover material, seen through the window, and cut to the shape of the drawer. It
    /// stays active when the app is not the front one, as the drawer never is.
    private static func makeMaterial() -> NSVisualEffectView {
        let material = NSVisualEffectView()
        material.material = .popover
        material.blendingMode = .behindWindow
        material.state = .active
        material.maskImage = maskImage()
        return material
    }

    // MARK: Shape

    /// A rounded rectangle that stretches by its middle, for the material to be cut to: the
    /// corners keep their radius at any size of the drawer.
    static func maskImage(radius: CGFloat = cornerRadius) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }

    /// The one point border around the drawer, on top of everything and taking no event.
    private final class BorderView: NSView {
        /// Dark on a light drawer and light on a dark one, so the edge shows on any desktop.
        private static let color = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(white: 1, alpha: 0.18) : NSColor(white: 0, alpha: 0.14)
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func draw(_ dirtyRect: NSRect) {
            let radius = DrawerContentView.cornerRadius - 0.5
            let path = NSBezierPath(
                roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius)
            path.lineWidth = 1
            Self.color.setStroke()
            path.stroke()
        }
    }
}
