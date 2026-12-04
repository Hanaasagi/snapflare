import CoreGraphics

/// A display with the frozen picture of its screen, which is what a selection works on.
struct FrozenDisplay: Sendable {
    let info: DisplayInfo
    let shot: Shot

    var id: CGDirectDisplayID { info.id }
    /// In AppKit's global coordinates, like `DisplayInfo.frame`.
    var frame: CGRect { info.frame }
    /// Pixels per point of the frozen picture.
    var scale: CGFloat { shot.scale }
}

/// What the area that the user chooses is for. The choosing is the same; the overlay of a
/// scrolling capture says what it is for, which an area alone cannot tell (F-101). A region
/// session can be switched from one purpose to the other while it goes on (F-012).
enum SelectionPurpose: Equatable, Sendable {
    case screenshot
    case scrollingCapture
}

extension SelectionPurpose {
    /// Whether the overlays say what the choice is for. Only a scrolling capture says anything,
    /// and only until the user begins to choose: a screenshot is what a selection always was.
    func showsHint(isChoosing: Bool) -> Bool {
        self == .scrollingCapture && !isChoosing
    }
}

/// How a selection session ended.
enum SelectionOutcome: Equatable, Sendable {
    /// A rectangle was dragged out on `display`, for a screenshot. `rect` is in global points,
    /// already rounded to the pixels of the display.
    case region(display: DisplayInfo, rect: CGRect)
    /// A rectangle was dragged out on `display`, for a scrolling capture: the same rectangle as
    /// `region` has, for the other purpose.
    case scrollRegion(display: DisplayInfo, rect: CGRect)
    /// A window was clicked.
    case window(WindowCandidate)
    /// The user gave up, or something took the screen away from the session.
    case cancelled
}

/// What the overlay of one display shows over its frozen picture: everything dimmed, except the
/// part that is highlighted.
struct SelectionScene: Equatable, Sendable {
    struct Highlight: Equatable, Sendable {
        enum Kind: Equatable, Sendable {
            /// A rectangle the user is dragging: thin white border, nothing laid over it.
            case region
            /// A window under the mouse: blue border and a light blue wash.
            case window
        }

        /// What the label next to or inside the highlight says.
        enum Label: Equatable, Sendable {
            /// The size of a region in points.
            case size(CGSize)
            /// The name of the app and the size of a window in points.
            case window(app: String, size: CGSize)
        }

        var kind: Kind
        /// The highlighted part, in the coordinates of the display: the origin is the bottom-left
        /// corner of the display.
        var rect: CGRect
        /// Present on one display only, so that a window across two displays has one label.
        var label: Label?
    }

    /// Nil dims the whole display.
    var highlight: Highlight?
}

/// What a selection session does with the mouse, without any window: which rectangle a drag
/// selects, which window the mouse is over, and when the user has chosen. The overlay draws
/// `scenes`; the session reads the outcome (F-001, F-002).
///
/// A window session highlights the window under the mouse at once, and a click picks it. A region
/// session for a screenshot does the same for a window that the mouse has rested on for
/// `hoverDelay`, and a press on a window that goes no further than a click picks it; a press
/// that does is a drag, which selects a region as it always did (F-012).
///
/// Points are in AppKit's global coordinates, like `NSEvent.mouseLocation`.
struct SelectionModel {
    enum Mode: Equatable, Sendable {
        case region
        case window
    }

    /// How long the mouse has to rest on a window in a region session before the window is
    /// highlighted. The session asks for `hoverDelayPassed()` when it is over.
    static let hoverDelay: Duration = .milliseconds(150)

    /// A drag in region mode: on which display it began, and the selection so far.
    private struct Drag {
        let display: FrozenDisplay
        let start: CGPoint
        var rect: CGRect
        /// Whether the press may still be a click that picks a window: it began on a window, and
        /// the mouse has not gone further than a click allows. Nothing is selected until this is
        /// false.
        var mayBeClick: Bool
    }

    private let mode: Mode
    private let displays: [FrozenDisplay]
    /// Front to back, and fixed for the whole session.
    private let candidates: [WindowCandidate]
    /// What a region that is dragged out is for. A window session has the one purpose, a
    /// screenshot, and a window is never the area of a scrolling capture.
    private(set) var purpose: SelectionPurpose

    /// What every display shows now, by display ID.
    private(set) var scenes: [CGDirectDisplayID: SelectionScene]

    private var drag: Drag?
    /// The window under the mouse, in window mode.
    private var hovered: WindowCandidate?
    private var isPressed = false

    /// Where the mouse was last seen, in region mode.
    private var pointer: CGPoint?
    /// The window that is highlighted, in a region session.
    private var lit: WindowCandidate?
    /// The window under the mouse that is waiting to be highlighted, in a region session: the
    /// session lets `hoverDelay` pass, and then calls `hoverDelayPassed()`. It stays the same
    /// while the mouse stays on the window, so the session can tell that the wait goes on.
    private(set) var pendingHover: WindowCandidate?

    init(
        mode: Mode, displays: [FrozenDisplay], candidates: [WindowCandidate],
        purpose: SelectionPurpose = .screenshot
    ) {
        self.mode = mode
        self.displays = displays
        self.candidates = candidates
        self.purpose = purpose
        scenes = Self.dimmed(displays)
    }

    // MARK: - Purpose

    /// Switches a region session from a screenshot to a scrolling capture, or back. Returns
    /// whether it did. It does nothing while the mouse is down, for the user is in the middle of
    /// a drag and the key is not made up for afterwards, and in a window session, which has the
    /// one purpose. A selection is drawn the same for either purpose; a window is highlighted
    /// for a screenshot only, so the highlight goes with a switch to a scrolling capture, and
    /// the window under the mouse waits for its turn again when it is switched back.
    mutating func switchPurpose() -> Bool {
        guard mode == .region, drag == nil else { return false }
        purpose = purpose == .screenshot ? .scrollingCapture : .screenshot
        lit = nil
        pendingHover = nil
        scenes = Self.dimmed(displays)
        if let pointer { follow(pointer) }
        return true
    }

    // MARK: - Mouse

    /// The mouse moved with no button down. Window mode highlights the window under it at once;
    /// a region session for a screenshot makes it wait for `hoverDelay`.
    mutating func mouseMoved(to point: CGPoint) {
        switch mode {
        case .region: follow(point)
        case .window: hover(at: point)
        }
    }

    /// `hoverDelay` has passed since the window that waits, `pendingHover`, came under the mouse:
    /// highlights it. Does nothing when no window waits, which is the case when the mouse has
    /// left it, pressed or gone away from windows in the meantime.
    mutating func hoverDelayPassed() {
        guard drag == nil, offersWindows, let window = pendingHover, let pointer else { return }
        pendingHover = nil
        lit = window
        highlight(window, mouse: pointer)
    }

    mutating func mouseDown(at point: CGPoint) {
        switch mode {
        case .region: beginDrag(at: point)
        case .window: isPressed = true
        }
    }

    /// The mouse moved with the button down.
    mutating func mouseDragged(to point: CGPoint) {
        switch mode {
        case .region: extendDrag(to: point)
        case .window: hover(at: point)
        }
    }

    /// The button went up. Returns the outcome when this completes the session; nil when the
    /// session goes on, which is the case after a mistouch, after a click where there is no
    /// window, and for a release that no press came before.
    mutating func mouseUp(at point: CGPoint) -> SelectionOutcome? {
        switch mode {
        case .region: endDrag(at: point)
        case .window: pick(at: point)
        }
    }

    // MARK: - Region

    /// Whether the mouse can pick a window in this session: it is a region session for a
    /// screenshot, and it was given windows.
    private var offersWindows: Bool {
        mode == .region && purpose == .screenshot && !candidates.isEmpty
    }

    /// The mouse is at `point`, with no button down. The highlight goes the moment the mouse is
    /// no longer on its window, and the window that is under the mouse waits for its turn.
    private mutating func follow(_ point: CGPoint) {
        pointer = point
        guard drag == nil, offersWindows else { return }
        let under = WindowCandidate.hit(at: point, in: candidates)
        guard under != lit else {
            pendingHover = nil
            return
        }
        if lit != nil {
            lit = nil
            scenes = Self.dimmed(displays)
        }
        pendingHover = under
    }

    private mutating func beginDrag(at point: CGPoint) {
        pointer = point
        guard let display = display(containing: point) else { return }
        pendingHover = nil
        let window = offersWindows ? WindowCandidate.hit(at: point, in: candidates) : nil
        drag = Drag(
            display: display, start: point,
            rect: SelectionGeometry.region(
                from: point, to: point, in: display.frame, scale: display.scale),
            mayBeClick: window != nil)
        // A press on the window that is highlighted may be a click that picks it, so the
        // highlight stays until the mouse goes further than a click. Any other press selects.
        guard window == nil || window != lit else { return }
        lit = nil
        showSelection()
    }

    private mutating func extendDrag(to point: CGPoint) {
        pointer = point
        guard var current = drag else { return }
        if current.mayBeClick {
            guard !SelectionGeometry.isClick(from: current.start, to: point) else { return }
            current.mayBeClick = false
            lit = nil
        }
        current.rect = SelectionGeometry.region(
            from: current.start, to: point, in: current.display.frame,
            scale: current.display.scale)
        drag = current
        showSelection()
    }

    private mutating func endDrag(at point: CGPoint) -> SelectionOutcome? {
        guard let pressed = drag else { return nil }
        if pressed.mayBeClick, SelectionGeometry.isClick(from: pressed.start, to: point) {
            drag = nil
            pointer = point
            // The window under the mouse at the release counts, not the one at the press.
            guard let window = WindowCandidate.hit(at: point, in: candidates) else {
                return mistouched(at: point)
            }
            return .window(window)
        }
        extendDrag(to: point)
        guard let finished = drag else { return nil }
        drag = nil
        guard !SelectionGeometry.isMistouch(finished.rect) else { return mistouched(at: point) }
        switch purpose {
        case .screenshot:
            return .region(display: finished.display.info, rect: finished.rect)
        case .scrollingCapture:
            return .scrollRegion(display: finished.display.info, rect: finished.rect)
        }
    }

    /// A press that came to nothing: everything is dimmed again, and the window that is under
    /// the mouse now waits for its turn.
    private mutating func mistouched(at point: CGPoint) -> SelectionOutcome? {
        lit = nil
        scenes = Self.dimmed(displays)
        follow(point)
        return nil
    }

    private mutating func showSelection() {
        scenes = Self.dimmed(displays)
        guard let drag, drag.rect.width > 0, drag.rect.height > 0 else { return }
        scenes[drag.display.id] = SelectionScene(
            highlight: .init(
                kind: .region, rect: Self.local(drag.rect, on: drag.display),
                label: .size(drag.rect.size)))
    }

    // MARK: - Window

    private mutating func hover(at point: CGPoint) {
        hovered = WindowCandidate.hit(at: point, in: candidates)
        scenes = Self.dimmed(displays)
        guard let window = hovered else { return }
        highlight(window, mouse: point)
    }

    /// Lays the highlight of `window` over each display it is on, with the label on the display
    /// that `point`, the mouse, is on. A window session and a region session draw it alike.
    private mutating func highlight(_ window: WindowCandidate, mouse point: CGPoint) {
        scenes = Self.dimmed(displays)
        let parts = window.visibleParts(on: displays.map(\.info))
        let labelled = display(containing: point)?.id
        for display in displays {
            guard let part = parts[display.id] else { continue }
            scenes[display.id] = SelectionScene(
                highlight: .init(
                    kind: .window, rect: Self.local(part, on: display),
                    label: display.id == labelled
                        ? .window(app: window.appName, size: window.frame.size) : nil))
        }
    }

    private mutating func pick(at point: CGPoint) -> SelectionOutcome? {
        let wasPressed = isPressed
        isPressed = false
        guard wasPressed else { return nil }
        // The window under the mouse at the release counts, not the one at the press.
        hover(at: point)
        return hovered.map { .window($0) }
    }

    // MARK: - Helpers

    private func display(containing point: CGPoint) -> FrozenDisplay? {
        guard let info = CaptureGeometry.display(containing: point, in: displays.map(\.info))
        else { return nil }
        return displays.first { $0.id == info.id }
    }

    private static func dimmed(_ displays: [FrozenDisplay]) -> [CGDirectDisplayID: SelectionScene] {
        Dictionary(uniqueKeysWithValues: displays.map { ($0.id, SelectionScene()) })
    }

    private static func local(_ rect: CGRect, on display: FrozenDisplay) -> CGRect {
        rect.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
    }
}
