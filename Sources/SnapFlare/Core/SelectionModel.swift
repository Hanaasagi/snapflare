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

/// A window that was picked and then edited in place (M10.6, F-014, ADR-044): the picture of the
/// window, and what the user did to it. The picture is the whole window, taken by itself when the
/// window was picked, so it has what another window was in front of and what was beyond the edge
/// of the screen, and nothing of what was round it.
struct WindowEdit: Equatable, Sendable {
    let window: WindowCandidate
    /// The picture of the window, as it was when the window was picked.
    let shot: Shot
    /// The selection: the part of the picture that is kept, in the points of the picture counted
    /// from its top left, and on its pixels. It is never out of the picture.
    let rect: CGRect
    /// What the user drew on the picture, in its points. There may be none: the selection was
    /// changed, and nothing else was done.
    let annotations: [Annotation]
    /// The one global watermark of the editing (M11.9, F-023), drawn over the annotations.
    var watermark: WatermarkSettings = .standard

    static func == (lhs: WindowEdit, rhs: WindowEdit) -> Bool {
        // The same picture, not the same pixels: a test compares what it handed in.
        lhs.window == rhs.window && lhs.shot.image === rhs.shot.image
            && lhs.shot.scale == rhs.shot.scale && lhs.rect == rhs.rect
            && lhs.annotations == rhs.annotations && lhs.watermark == rhs.watermark
    }
}

/// A selection that the user pinned to the screen from its editing (M11.4, F-020): the picture
/// that was edited, the part of it that is kept with what was drawn on it, and the place where the
/// pin stays, which is where the selection was.
struct PinnedEdit: Equatable, Sendable {
    /// The display it was selected on.
    let display: DisplayInfo
    /// The picture that was edited: the frozen picture of `display`, or the picture of the window
    /// that was picked, as it was when the window was picked.
    let shot: Shot
    /// The selection: the part of the picture that is kept, in the points of the picture counted
    /// from its top left, and on its pixels. It is never out of the picture.
    let rect: CGRect
    /// What the user drew on the picture, in its points. There may be none: a pin is not a
    /// capture, so a selection that was not drawn on is a pin all the same.
    let annotations: [Annotation]
    /// Where the selection was on the screen, in AppKit's global coordinates and at the size it
    /// was shown, which is where and how large the pin is.
    let frame: CGRect
    /// The one global watermark of the editing (M11.9, F-023), drawn over the annotations.
    var watermark: WatermarkSettings = .standard

    static func == (lhs: PinnedEdit, rhs: PinnedEdit) -> Bool {
        // The same picture, not the same pixels: a test compares what it handed in.
        lhs.display == rhs.display && lhs.shot.image === rhs.shot.image
            && lhs.shot.scale == rhs.shot.scale && lhs.rect == rhs.rect
            && lhs.annotations == rhs.annotations && lhs.frame == rhs.frame
            && lhs.watermark == rhs.watermark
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
    /// A rectangle was chosen on `display` for a screenshot, and then edited in place (M10.5,
    /// F-014): `rect` is the selection as it ended, in global points on the pixels of the display,
    /// as for `region`, and `annotations` are what the user drew on the picture of the display,
    /// in its points counted from its top left, where they are on the picture. There is at least
    /// one: a selection that was not drawn on is a `region`.
    case edited(
        display: DisplayInfo, rect: CGRect, annotations: [Annotation],
        watermark: WatermarkSettings)
    /// A window was picked for a screenshot and then edited in place (M10.6, F-014, ADR-044): not
    /// the screen that was under it, but the picture of the window itself. A window that nothing
    /// was done to is a `window`, which is captured when the session is over.
    case editedWindow(WindowEdit)
    /// A selection, of a display or of a window, was pinned to the screen from its editing
    /// (M11.4, F-020). Nothing is captured for it: it is the picture that was edited, cut and
    /// drawn on, and it is put where it was.
    case pinned(PinnedEdit)
    /// A window was clicked.
    case window(WindowCandidate)
    /// The user gave up, or something took the screen away from the session.
    case cancelled
}

/// A window that waits to be highlighted in a region session: the mouse is on it, and has rested
/// where it settled, `place`, since the wait began. The place is part of the wait: a mouse that
/// settles somewhere else begins another wait, even over the same window.
struct HoverWait: Equatable, Sendable {
    let window: WindowCandidate
    let place: CGPoint
}

/// What the overlay of one display shows over its frozen picture: everything dimmed, except the
/// part that is highlighted.
struct SelectionScene: Equatable, Sendable {
    struct Highlight: Equatable, Sendable {
        enum Kind: Equatable, Sendable {
            /// A rectangle the user is dragging: thin white border, nothing laid over it.
            case region
            /// A window under the mouse: blue border only, no wash.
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
/// session for a screenshot is about the region first: a mouse that is on the move is looking for
/// where to begin one, and highlights nothing. When the mouse stops over a window, and stays
/// there for `hoverDelay`, the window is highlighted, and the highlight goes the moment the mouse
/// moves again. A press on the highlighted window that goes no further than a click picks that
/// window. Any other press, and a press that goes further, selects a region as it always did, and
/// a click that selects nothing is a mistouch: a window that is not highlighted is not picked by
/// a click, for the user cannot know that it would be (F-012).
///
/// Points are in AppKit's global coordinates, like `NSEvent.mouseLocation`.
struct SelectionModel {
    enum Mode: Equatable, Sendable {
        case region
        case window
    }

    /// How long the mouse has to rest on a window in a region session before the window is
    /// highlighted: half a second. Windows waits 400 ms before it takes a mouse for hovering, and
    /// this is a little longer, because the region is the main thing here, and a window that is
    /// highlighted by mistake costs the user more than one that comes late. The session asks for
    /// `hoverDelayPassed()` when it is over.
    static let hoverDelay: Duration = .milliseconds(500)

    /// A drag in region mode: on which display it began, and the selection so far.
    private struct Drag {
        let display: FrozenDisplay
        let start: CGPoint
        var rect: CGRect
        /// The window that a click picks: the one that was highlighted when the button went down,
        /// as long as the mouse has not gone further than a click allows. Nil when no window was
        /// highlighted, and from the moment the mouse goes further. Nothing is selected while it
        /// is there.
        var pick: WindowCandidate?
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

    /// The aspect ratio a region drag is constrained to, in a region session (F-021).
    private(set) var ratio: SelectionRatio = .free

    private var drag: Drag?
    /// The window under the mouse, in window mode.
    private var hovered: WindowCandidate?
    private var isPressed = false

    /// Where the mouse was last seen, in region mode.
    private var pointer: CGPoint?
    /// Where the mouse last settled, in region mode: the place that a rest is counted from. The
    /// mouse is at rest while it stays within `SelectionGeometry.restRadius` of it. Counting from
    /// where it settled, and not from where it was last seen, is what makes a slow drift a move.
    /// `begin(at:)` sets it. A model that has not begun has none until the mouse moves, and a
    /// mouse that was not anywhere before has moved.
    private var restPlace: CGPoint?
    /// Whether the mouse has moved, or pressed, since the session began. Until it has, it is
    /// where the shortcut found it, and the user who has just pressed the shortcut is not looking
    /// at the window under it yet: nothing waits.
    private var hasMoved = false
    /// The window that is highlighted, in a region session.
    private var lit: WindowCandidate?
    /// The window under the mouse that is waiting to be highlighted, in a region session: the
    /// session lets `hoverDelay` pass, and then calls `hoverDelayPassed()`. It stays the same
    /// while the mouse rests where it settled, so the session can tell that the wait goes on, and
    /// is another wait as soon as the mouse settles somewhere else. A press ends it. So it is
    /// there only while the mouse is within the rest radius of its place, and a window that is
    /// highlighted when the delay has passed is the one under a mouse that has not moved.
    private(set) var pendingHover: HoverWait?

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

    // MARK: - Magnifier accessors (F-021)

    /// Where the mouse was last seen, in region mode; nil before the first move and in window mode.
    var regionPointer: CGPoint? { pointer }

    /// A snapshot of the current drag, for the magnifier card; nil when no drag is active.
    struct DragSnapshot: Sendable {
        let display: FrozenDisplay
        let start: CGPoint
        let rect: CGRect
    }

    var dragSnapshot: DragSnapshot? {
        drag.map { DragSnapshot(display: $0.display, start: $0.start, rect: $0.rect) }
    }

    /// Advances the aspect ratio to the next value. Does nothing during a drag, since the ratio
    /// only governs the creating drag, not an in-progress one. Returns whether it changed.
    mutating func cycleRatio() -> Bool {
        guard drag == nil else { return false }
        ratio = ratio.next
        return true
    }

    // MARK: - Purpose

    /// Switches a region session from a screenshot to a scrolling capture, or back. Returns
    /// whether it did. It does nothing while the mouse is down, for the user is in the middle of
    /// a drag and the key is not made up for afterwards, and in a window session, which has the
    /// one purpose. A selection is drawn the same for either purpose; a window is highlighted
    /// for a screenshot only, so the highlight goes with a switch to a scrolling capture. When it
    /// is switched back, the window under the mouse waits for its turn again, if there is one and
    /// the mouse has moved since the session began.
    mutating func switchPurpose() -> Bool {
        guard mode == .region, drag == nil else { return false }
        purpose = purpose == .screenshot ? .scrollingCapture : .screenshot
        lit = nil
        scenes = Self.dimmed(displays)
        if let pointer {
            rest(at: pointer)
        } else {
            pendingHover = nil
        }
        return true
    }

    // MARK: - Mouse

    /// The session starts with the mouse at `point`, wherever the shortcut found it. A window
    /// session highlights the window under it at once. A region session waits for nothing: the
    /// mouse has not moved, and the first thing it does is for the user to say.
    mutating func begin(at point: CGPoint) {
        switch mode {
        case .region:
            pointer = point
            restPlace = point
        case .window:
            hover(at: point)
        }
    }

    /// The mouse moved with no button down. Window mode highlights the window under it at once;
    /// a region session for a screenshot waits for the mouse to rest, and then for `hoverDelay`.
    mutating func mouseMoved(to point: CGPoint) {
        switch mode {
        case .region: follow(point)
        case .window: hover(at: point)
        }
    }

    /// `hoverDelay` has passed since the mouse settled on the window that waits, `pendingHover`:
    /// highlights it. Does nothing when no window waits, which is the case when the mouse has
    /// moved on, pressed or gone away from windows in the meantime.
    mutating func hoverDelayPassed() {
        guard drag == nil, offersWindows, let wait = pendingHover, let pointer else { return }
        pendingHover = nil
        lit = wait.window
        highlight(wait.window, mouse: pointer)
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

    /// The mouse is at `point`, with no button down. A mouse that stays within the rest radius of
    /// where it settled is at rest, and nothing changes: the wait goes on, the highlight stays.
    /// One that goes further is on the move, and settles where it is (`rest(at:)`). That counts
    /// whatever the session is for, so that a switch finds out whether the mouse has moved.
    private mutating func follow(_ point: CGPoint) {
        pointer = point
        if let place = restPlace, SelectionGeometry.isAtRest(from: place, to: point) { return }
        hasMoved = true
        rest(at: point)
    }

    /// The mouse settles at `point`: a rest is counted from here. The highlight goes, for a mouse
    /// that has moved is looking for a region again, and the window under the mouse waits for its
    /// turn, if the session offers windows and the mouse has moved before.
    private mutating func rest(at point: CGPoint) {
        restPlace = point
        pendingHover = nil
        guard drag == nil, offersWindows else { return }
        if lit != nil {
            lit = nil
            scenes = Self.dimmed(displays)
        }
        guard hasMoved, let window = WindowCandidate.hit(at: point, in: candidates) else { return }
        pendingHover = HoverWait(window: window, place: point)
    }

    /// The window that is highlighted, as far as a press at `point` is concerned: the mouse has
    /// to be where it settled, within the rest radius. A mouse that has moved on has taken the
    /// highlight away (`rest(at:)`), but the system folds the moves of a fast hand together, and
    /// a press can be the first the model hears of where the mouse has gone.
    private func highlighted(at point: CGPoint) -> WindowCandidate? {
        guard let lit, let place = restPlace, SelectionGeometry.isAtRest(from: place, to: point)
        else { return nil }
        return lit
    }

    private mutating func beginDrag(at point: CGPoint) {
        pointer = point
        // A press is the mouse doing something, so what is under it waits after a mistouch.
        hasMoved = true
        pendingHover = nil
        guard let display = display(containing: point) else { return }
        // Only the window that is highlighted can be picked by a click: the highlight is what
        // tells the user that it can be. A press on a window that is not highlighted is a press
        // like any other in a region session, and a click of it is a mistouch.
        let window = offersWindows ? highlighted(at: point) : nil
        drag = Drag(
            display: display, start: point,
            rect: SelectionGeometry.region(
                from: point, to: point, ratio: ratio, in: display.frame, scale: display.scale),
            pick: window)
        // A press on the highlighted window may be a click that picks it, so the highlight stays
        // until the mouse goes further than a click. Any other press selects.
        guard window == nil else { return }
        lit = nil
        showSelection()
    }

    private mutating func extendDrag(to point: CGPoint) {
        pointer = point
        guard var current = drag else { return }
        if current.pick != nil {
            guard !SelectionGeometry.isClick(from: current.start, to: point) else { return }
            current.pick = nil
            lit = nil
        }
        current.rect = SelectionGeometry.region(
            from: current.start, to: point, ratio: ratio,
            in: current.display.frame, scale: current.display.scale)
        drag = current
        showSelection()
    }

    private mutating func endDrag(at point: CGPoint) -> SelectionOutcome? {
        guard let pressed = drag else { return nil }
        if let window = pressed.pick, SelectionGeometry.isClick(from: pressed.start, to: point) {
            drag = nil
            pointer = point
            // The window that was highlighted is the one the user saw, wherever within the reach
            // of a click the mouse has come to be.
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

    /// A press that came to nothing: everything is dimmed again, and the mouse settles where it
    /// is, with the window under it waiting for its turn.
    private mutating func mistouched(at point: CGPoint) -> SelectionOutcome? {
        lit = nil
        scenes = Self.dimmed(displays)
        rest(at: point)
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
