import AppKit
import Combine

/// The ✕ or the ✓ under what the crop tool has chosen (F-005, M10.2): a square of 28 points with
/// round corners, in the colors of the two buttons at the top right of the bar: gray for the ✕,
/// as Save is, and in the accent color for the ✓, as Copy is, with the picture of the editor's own
/// set on it. The gray follows the appearance, as Save does: nearly white in the light one, a
/// middle gray in the dark one.
///
/// It is a real button, so that a click, the tooltip and VoiceOver are the system's, and it
/// leaves the keyboard to the picture. How it looks is drawn here, not by the system: it lies on
/// a screenshot, which a system bezel is not made for (it takes its color from the window behind
/// it), and a dimmed one has to stay what it is.
final class EditorCropButton: NSButton {
    /// What the button is for.
    enum Role: CaseIterable {
        /// ✕: gives up what the crop tool has chosen.
        case cancel
        /// ✓: keeps what it has chosen.
        case apply

        var icon: EditorIcon {
            switch self {
            case .cancel: .cancel
            case .apply: .confirm
            }
        }

        /// The picture of the editor's set. It is a template, with no color of its own: the
        /// button draws it in the color of `paint`.
        var image: NSImage? {
            Bundle.snapflare.image(forResource: NSImage.Name(icon.assetName))
        }

        /// The name, which is the tooltip and what VoiceOver says: the button has no room for
        /// words.
        func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
            let bundle = bundle ?? .snapflare(matching: locale)
            return switch self {
            case .cancel:
                String(
                    localized: "editor.crop.cancel", defaultValue: "Cancel", bundle: bundle,
                    locale: locale)
            case .apply:
                String(
                    localized: "editor.crop.apply", defaultValue: "Apply", bundle: bundle,
                    locale: locale)
            }
        }

        /// What the square is painted with.
        fileprivate var paint: Paint {
            switch self {
            case .cancel:
                Paint(face: Self.grayOfSave, picture: .labelColor, edge: 0.2, veil: 0.16)
            case .apply:
                Paint(face: .controlAccentColor, picture: .white, edge: 0.18, veil: 0.2)
            }
        }

        /// The gray of the Save button at the top of the bar, in the two appearances. These are
        /// fixed values and not the system's "control" color, which is translucent in the dark
        /// appearance: over a screenshot a translucent square would be a different gray on each
        /// one. They were measured on Save as `make app` builds it, in the look that macOS keeps
        /// for apps built before it (ADR-019): a middle gray, 101 of 255, in the dark appearance,
        /// and white in the light one, where the ✕ is a little grayer (235) so that it keeps its
        /// edge on a white screenshot, which a white square would not.
        private static var grayOfSave: NSColor {
            NSColor(name: nil) { appearance in
                if appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua {
                    NSColor(srgbRed: 101 / 255, green: 101 / 255, blue: 101 / 255, alpha: 1)
                } else {
                    NSColor(srgbRed: 235 / 255, green: 235 / 255, blue: 235 / 255, alpha: 1)
                }
            }
        }
    }

    /// The colors a role is drawn in.
    fileprivate struct Paint {
        /// The square.
        let face: NSColor
        /// The picture on it, which is the color of the edge and of what a press lays over it.
        let picture: NSColor
        /// How strong the hairline round the square is: `picture` at this alpha.
        let edge: CGFloat
        /// How strong the veil of a press is: `picture` at this alpha, so that it lightens a dark
        /// square and darkens a light one.
        let veil: CGFloat
    }

    /// The side of the square, in points.
    static let side: CGFloat = 28

    /// How round its corners are.
    static let cornerRadius: CGFloat = 8

    /// How much of itself a button that cannot be used shows, as the buttons of the bars do.
    static let dimmedStrength: CGFloat = 0.35

    let role: Role
    private let onClick: () -> Void

    /// - Parameters:
    ///   - role: Whether it is the ✕ or the ✓.
    ///   - locale: The language of its name.
    ///   - onClick: What a click on it does.
    init(role: Role, locale: Locale = .current, onClick: @escaping () -> Void) {
        self.role = role
        self.onClick = onClick
        super.init(frame: NSRect(x: 0, y: 0, width: Self.side, height: Self.side))

        let name = role.title(locale: locale)
        title = ""
        isBordered = false
        toolTip = name
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(name)
        target = self
        action = #selector(clicked)
        // The keys stay with the picture: the button is for the mouse and for VoiceOver.
        refusesFirstResponder = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: Self.side, height: Self.side)
    }

    @objc private func clicked() {
        onClick()
    }

    // MARK: Drawing

    /// A button that is pressed has a veil on it: lighter on the dark square, darker on the light
    /// one.
    override var isHighlighted: Bool {
        didSet { needsDisplay = true }
    }

    override var isEnabled: Bool {
        didSet { needsDisplay = true }
    }

    /// The colors are the system's, or are chosen by the appearance, so they are what the
    /// appearance makes of them as the button is drawn. Nothing is kept from one drawing to the
    /// next, which is why it is right again at once when the appearance changes.
    override func draw(_ dirtyRect: NSRect) {
        let paint = role.paint
        let strength = isEnabled ? 1 : Self.dimmedStrength
        let square = NSBezierPath(
            roundedRect: bounds, xRadius: Self.cornerRadius, yRadius: Self.cornerRadius)
        paint.face.withAlphaComponent(strength).setFill()
        square.fill()
        if isHighlighted {
            paint.picture.withAlphaComponent(paint.veil * strength).setFill()
            square.fill()
        }

        // A hairline, so that a square of the color of the screenshot under it has an edge.
        let edge = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.25, dy: 0.25), xRadius: Self.cornerRadius - 0.25,
            yRadius: Self.cornerRadius - 0.25)
        edge.lineWidth = 0.5
        paint.picture.withAlphaComponent(paint.edge * strength).setStroke()
        edge.stroke()

        guard let picture = role.image else { return }
        let side = EditorIcon.size
        // A button is flipped, as the picture is not: asked to respect it, the picture is drawn
        // the right way up. Without that a ✓ comes out upside down, as a caret.
        Self.tinted(picture, with: paint.picture).draw(
            in: NSRect(
                x: (bounds.width - side) / 2, y: (bounds.height - side) / 2, width: side,
                height: side),
            from: .zero, operation: .sourceOver, fraction: strength, respectFlipped: true,
            hints: nil)
    }

    /// `template` in `color`: a template takes the color of what draws it, and nothing that
    /// draws here has one to give.
    private static func tinted(_ template: NSImage, with color: NSColor) -> NSImage {
        NSImage(size: template.size, flipped: false) { rect in
            template.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
    }
}

/// What the crop tool shows over the picture besides what it has chosen (F-005, M10.2): the two
/// buttons under the choice, ✕ and ✓. They are real controls and not drawn on the canvas, so the
/// mouse, the tooltips and VoiceOver treat them as buttons; they are in a view of their own, over
/// the scroll view, so that they are as large on the screen at every zoom, and are not cut off by
/// the edge of the picture.
///
/// The view is as large as the scroll view and lets the mouse through everywhere but on the
/// buttons and between them, so the picture under it keeps every click. The buttons go with the
/// choice while it is dragged, with the scrolling and with the zoom; with no choice they are not
/// there.
final class EditorCropOverlayView: NSView {
    /// The room between the two buttons.
    static let buttonSpacing: CGFloat = 6

    /// The two buttons together, which is what is put under the choice.
    static let barSize = CGSize(
        width: 2 * EditorCropButton.side + buttonSpacing, height: EditorCropButton.side)

    let cancelButton: EditorCropButton
    let applyButton: EditorCropButton

    /// What holds the two buttons, and is where they are. It takes the mouse as a whole, so a
    /// click between the buttons is not a click on the picture.
    let bar = NSView()

    private let state: EditorState
    private weak var scrollView: NSScrollView?
    private var subscriptions: Set<AnyCancellable> = []
    private var followers: Set<AnyCancellable> = []

    /// - Parameters:
    ///   - state: The state of the editor, whose crop tool the buttons end.
    ///   - locale: The language of the names of the buttons.
    init(state: EditorState, locale: Locale = .current) {
        self.state = state
        cancelButton = EditorCropButton(
            role: .cancel, locale: locale, onClick: { [weak state] in state?.cancelCrop() })
        applyButton = EditorCropButton(
            role: .apply, locale: locale, onClick: { [weak state] in state?.applyCrop() })
        super.init(frame: .zero)

        bar.frame = CGRect(origin: .zero, size: Self.barSize)
        applyButton.frame.origin = CGPoint(
            x: EditorCropButton.side + Self.buttonSpacing, y: 0)
        bar.addSubview(cancelButton)
        bar.addSubview(applyButton)
        bar.isHidden = true
        addSubview(bar)

        // What is chosen changes with every move of the mouse: the buttons go with it.
        state.cropSelectionChanges
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.place() }
            }
            .store(in: &subscriptions)
        // While Copy or Save works, nothing of the picture changes. The value is the one that is
        // coming: the state does not have it yet.
        state.$isBusy
            .sink { [weak self] busy in
                MainActor.assumeIsolated { self?.setBusy(busy) }
            }
            .store(in: &subscriptions)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// The y axis points down, as it does for the rectangles the buttons are put by.
    override var isFlipped: Bool { true }

    /// Puts the buttons by `scrollView`, which holds the picture they are under: they are kept
    /// in what can be seen of it, and go with it when it is scrolled, zoomed or made larger.
    func follow(_ scrollView: NSScrollView) {
        self.scrollView = scrollView
        followers.removeAll()
        let clip = scrollView.contentView
        clip.postsBoundsChangedNotifications = true
        clip.postsFrameChangedNotifications = true
        for name in [NSView.boundsDidChangeNotification, NSView.frameDidChangeNotification] {
            NotificationCenter.default.publisher(for: name, object: clip)
                .sink { [weak self] _ in
                    MainActor.assumeIsolated { self?.place() }
                }
                .store(in: &followers)
        }
        place()
    }

    override func layout() {
        super.layout()
        place()
    }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        place()
    }

    // MARK: Where the buttons are

    /// Puts the bar under the choice, or takes it away when there is none. The spot is the one
    /// `CropGeometry` gives, in the points of the screen, on whole points so that the buttons are
    /// sharp.
    private func place() {
        guard let chosen = state.cropSelection, let scrollView,
            let canvas = scrollView.documentView,
            superview != nil
        else {
            bar.isHidden = true
            return
        }
        let onCanvas = EditorCanvasGeometry.canvasRect(
            forImageRect: chosen, picture: state.picture)
        let selection = convert(onCanvas, from: canvas)
        let seen = convert(scrollView.contentView.frame, from: scrollView)
        let spot = CropGeometry.buttonFrame(under: selection, size: Self.barSize, within: seen)
        bar.setFrameOrigin(CGPoint(x: spot.minX.rounded(), y: spot.minY.rounded()))
        bar.isHidden = false
    }

    private func setBusy(_ busy: Bool) {
        cancelButton.isEnabled = !busy
        applyButton.isEnabled = !busy
    }

    // MARK: The mouse

    /// Only the buttons, and the room between them, take the mouse. The rest of the overlay lets
    /// it through, to the picture; with the bar away nothing is hit.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === self ? nil : hit
    }

    /// Whether the bar is on the picture at `point`, which is a point of the window. There the
    /// pointer is the arrow, as it is over any button: the crosshair of the crop over a button
    /// reads as "choose here". The rest of the overlay lets the mouse through, and the pointer
    /// with it, so the tool keeps its own there.
    func covers(windowPoint point: CGPoint) -> Bool {
        guard !bar.isHidden else { return false }
        return bar.bounds.contains(bar.convert(point, from: nil))
    }
}
