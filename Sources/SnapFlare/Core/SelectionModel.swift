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
/// Points are in AppKit's global coordinates, like `NSEvent.mouseLocation`.
struct SelectionModel {
    enum Mode: Equatable, Sendable {
        case region
        case window
    }

    /// A drag in region mode: on which display it began, and the selection so far.
    private struct Drag {
        let display: FrozenDisplay
        let start: CGPoint
        var rect: CGRect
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
    /// one purpose. Nothing is drawn differently for either purpose, so the scenes stay as they
    /// are.
    mutating func switchPurpose() -> Bool {
        guard mode == .region, drag == nil else { return false }
        purpose = purpose == .screenshot ? .scrollingCapture : .screenshot
        return true
    }

    // MARK: - Mouse

    /// The mouse moved with no button down. Window mode follows it; region mode has nothing to
    /// show until a drag begins.
    mutating func mouseMoved(to point: CGPoint) {
        if mode == .window { hover(at: point) }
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

    private mutating func beginDrag(at point: CGPoint) {
        guard let display = display(containing: point) else { return }
        drag = Drag(
            display: display, start: point,
            rect: SelectionGeometry.region(
                from: point, to: point, in: display.frame, scale: display.scale))
        showSelection()
    }

    private mutating func extendDrag(to point: CGPoint) {
        guard var current = drag else { return }
        current.rect = SelectionGeometry.region(
            from: current.start, to: point, in: current.display.frame,
            scale: current.display.scale)
        drag = current
        showSelection()
    }

    private mutating func endDrag(at point: CGPoint) -> SelectionOutcome? {
        guard drag != nil else { return nil }
        extendDrag(to: point)
        guard let finished = drag else { return nil }
        drag = nil
        guard !SelectionGeometry.isMistouch(finished.rect) else {
            scenes = Self.dimmed(displays)
            return nil
        }
        switch purpose {
        case .screenshot:
            return .region(display: finished.display.info, rect: finished.rect)
        case .scrollingCapture:
            return .scrollRegion(display: finished.display.info, rect: finished.rect)
        }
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
