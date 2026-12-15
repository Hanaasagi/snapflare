import Combine
import CoreGraphics

/// How the editing of a selection in place ended (F-014).
enum QuickEditResult: Equatable, Sendable {
    /// ✓: the selection, in the points of the picture that was edited, counted from its top left
    /// and on its pixels, and the annotations that the user made on that picture, in the same
    /// points. The picture is the display's or a window's: the one that asked for the editing
    /// knows which, and what the points are on the screen.
    case confirmed(rect: CGRect, annotations: [Annotation])
    /// ✕, Esc, or the right button.
    case cancelled
}

/// Where the views of the editing of a selection put things, in the points of the display with
/// the origin at its top left (`QuickEditGeometry`).
struct QuickEditLayout: Equatable {
    /// The selection, where it is on the display.
    var region: CGRect
    /// The same selection in the points of the picture, which are what its size is counted in: as
    /// large as `region`, or larger when the picture is shown smaller than it is.
    var pictureRegion: CGRect
    /// The bar of tools; nil while it is not to be seen: the selection is being changed, or the
    /// bar has not been measured yet.
    var bar: CGRect?
    /// The card of the attributes of the tool, with the side of its tool button it is on; nil
    /// when there is nothing to show.
    var card: AttributeLayerGeometry.Placement?
    /// Whether the selection is being changed with the mouse.
    var isAdjusting: Bool
}

/// What a selection session needs to let the user edit the selection in place (F-014): the
/// memory of the tools, the part of a display that is free of the menu bar and the Dock, for a
/// full-screen capture the display whose whole picture is the selection from the start, and for a
/// window that is picked the picture of the window.
struct QuickEditPlan {
    /// The tools and styles the editor remembers. The editing starts with the tool that was used
    /// last, and what the user chooses in it is remembered for the editor too.
    var memory: EditorStyleMemory?
    /// The usable part of the display `id` in AppKit's global coordinates; nil when it is not
    /// known, which is the whole display.
    var visibleFrame: @MainActor (_ id: CGDirectDisplayID) -> CGRect?
    /// For a full-screen capture: the display whose whole picture is the selection at once.
    var startsOn: CGDirectDisplayID?
    /// For a window that is picked (M10.6, ADR-044): the picture of that window by itself, the
    /// whole of it, taken now. The window is edited on it, and not on the screen it is on, which
    /// has the windows in front of it and ends where the display does. Nil when it cannot be
    /// taken: the window is then what the session gives back, as it was before there was an
    /// editing, and the capture that follows says what is wrong. The default takes none.
    var windowPicture: @MainActor (_ window: WindowCandidate) async -> Shot? = { _ in nil }

    /// The plan with `startsOn`.
    func starting(on id: CGDirectDisplayID) -> QuickEditPlan {
        var plan = self
        plan.startsOn = id
        return plan
    }
}

/// The editing of a selection in place (M10.5, F-014, ADR-042): the selection that can be taken
/// hold of and changed, the annotations that are made on it, and where the bar and the card go.
///
/// The selection is a rectangle in the points of the picture, on its pixels, and never out of it.
/// It is held here and not in the `EditorState`: the editor's crop is a step of the history and
/// changes the size of the canvas, and this selection is dragged all the time. The state has the
/// picture, the tool and the annotations, and does everything about them: the controller only
/// sorts out what a press is for, a handle or an edge of the selection or the picture, and keeps
/// the points of the annotations inside the selection.
///
/// The picture is the frozen picture of a display, which is shown where it was, at 100%; or the
/// picture of a window, which is shown where `pictureFrame` is, at 100% or smaller (M10.6,
/// ADR-044). The selection and the annotations are in the points of the picture. What the
/// views send, the mouse and the cursor, and what they draw, the bar and the card, are in the
/// points of the display, which is what the user sees; the controller turns the one into the
/// other.
///
/// The views send what the mouse and the keyboard do, and draw what `layout` says when
/// `layoutChanged` sends.
@MainActor
final class QuickEditController {
    let display: DisplayInfo
    /// The picture that is edited: the frozen picture of the whole display, or the picture of a
    /// window, the whole of it.
    let shot: Shot
    let state: EditorState

    /// Where the picture is on the display, in its points with the origin at its top left: all of
    /// the display for its own picture, and for the picture of a window the place it is shown at.
    let pictureFrame: CGRect
    /// How large the picture is shown compared to what it is: one, or less when the picture of a
    /// window is larger than the room that the display has for it.
    let zoom: CGFloat
    /// Whether the picture is one of a window, shown over the screen, and not the picture of the
    /// display that is the screen.
    let showsWindowPicture: Bool
    /// The pixels to the point of the display, which what is drawn on it, as the size label, is
    /// put on. The picture's own are `shot.scale`.
    let displayScale: CGFloat

    /// Sends when anything the views draw may have changed. The views read `layout`.
    let layoutChanged = PassthroughSubject<Void, Never>()

    /// Called once, with how the editing ended.
    var onFinish: (@MainActor (QuickEditResult) -> Void)?
    /// Whether an input method is composing in the text view, which then has every key.
    var isComposing: () -> Bool = { false }

    /// The selection, in the points of the picture, y down, on the pixels of the picture.
    private(set) var region: CGRect
    /// Whether the mouse is changing the selection.
    private(set) var isAdjusting = false
    /// Whether the mouse carries the bar.
    private(set) var isDraggingBar = false
    private(set) var isFinished = false

    /// The display, in its own points.
    private let bounds: CGRect
    /// The picture, in its own points: where the selection is kept.
    private let pictureBounds: CGRect
    private let visible: CGRect
    private let scheduler: any Scheduler
    private var barSize: CGSize = .zero
    private var cardSize: CGSize = .zero
    private var toolFrames: [EditorTool: CGRect] = [:]
    /// Where the user put the bar, or nil while it follows the selection. Not the place the bar
    /// is in, which is held inside the display: the place the drag asked for.
    private var movedBar: CGPoint?
    private var barDragStart: CGPoint?

    /// A drag of the selection: where the selection was when the mouse went down, so that every
    /// step is worked out from it and a step cannot drift, and what the drag does.
    private struct RegionDrag {
        enum Kind {
            /// By a handle or an edge. `offset` is how far the mouse was from the handle when it
            /// went down, so that the edge does not jump to the mouse, in the points of the
            /// display.
            case resizing(AnnotationHandle, offset: CGSize)
            /// The whole of it, from the place of the picture where the mouse went down.
            case carrying(from: CGPoint)
        }

        let original: CGRect
        let kind: Kind
    }

    private var regionDrag: RegionDrag?
    /// Whether the mouse that is down is the editor's: a tool is at work on the picture.
    private var isDrawing = false
    private var pending: ScheduledWork?
    private var subscriptions: Set<AnyCancellable> = []

    /// The tools the bar has: those of the editor, without the crop, which the selection is.
    static let tools: [EditorTool] = EditorTool.allCases.filter { $0 != .crop }

    /// - Parameters:
    ///   - display: The display the selection is on.
    ///   - shot: The picture that is edited: the frozen picture of the whole display, or, with
    ///     `pictureFrame`, the picture of a window.
    ///   - region: The selection to start with, in the points of the picture with the origin at
    ///     its top left. It is put on the pixels of the picture.
    ///   - visibleFrame: The part of the display that is free of the menu bar and the Dock, in
    ///     the points of the display; the bar stays inside it.
    ///   - memory: The tools and styles that the editor remembers.
    ///   - pictureFrame: Where the picture of a window is shown, in the points of the display
    ///     with the origin at its top left, as large as it is or smaller, in proportion. Nil for
    ///     the picture of the display, which is shown where it was, as large as it was.
    ///   - displayScale: The pixels to the point of the display; the pixels of the picture
    ///     when nil.
    ///   - state: The state of the editor on the picture; made here by default, a test or a
    ///     preview puts in one that has things on it.
    ///   - scheduler: Gives the turn of the main loop that follows a change of the state.
    init(
        display: DisplayInfo, shot: Shot, region: CGRect, visibleFrame: CGRect,
        memory: EditorStyleMemory?, pictureFrame: CGRect? = nil, displayScale: CGFloat? = nil,
        state: EditorState? = nil, scheduler: any Scheduler = MainScheduler()
    ) {
        self.display = display
        self.shot = shot
        bounds = CGRect(origin: .zero, size: display.frame.size)
        // The picture of the display is the display, whatever its pixels make of it.
        let pictureSize = pictureFrame == nil ? display.frame.size : shot.pointSize
        pictureBounds = CGRect(origin: .zero, size: pictureSize)
        self.pictureFrame = pictureFrame ?? bounds
        zoom = pictureSize.width > 0 ? self.pictureFrame.width / pictureSize.width : 1
        showsWindowPicture = pictureFrame != nil
        self.displayScale = displayScale ?? shot.scale
        // Part of the display, or all of it when what was given does not meet it: a bar that is held
        // inside an area that is not there would have no place at all.
        let clipped = visibleFrame.intersection(bounds)
        visible = clipped.isEmpty ? bounds : clipped
        self.scheduler = scheduler
        self.region = CropGeometry.aligned(region, scale: shot.scale, within: pictureBounds)
        let state =
            state
            ?? EditorState(
                imageSize: shot.pointSize, viewport: shot.pointSize, pixelScale: shot.scale,
                memory: memory)
        self.state = state
        // One point of the picture is one point of the screen: the picture of the display is
        // what is on it, where it was. The picture of a window that is shown smaller is edited at
        // the scale it is shown at, so that what is marks on the screen has the size it should.
        state.actualSize()
        if zoom != 1 { state.userZoomed(to: zoom) }
        state.objectWillChange.sink { [weak self] _ in
            MainActor.assumeIsolated { self?.stateWillChange() }
        }
        .store(in: &subscriptions)
    }

    // MARK: What the views draw

    /// Where things are, now.
    var layout: QuickEditLayout {
        let shown = onDisplay(region)
        guard !isAdjusting, barSize.width > 0, barSize.height > 0 else {
            return QuickEditLayout(
                region: shown, pictureRegion: region, bar: nil, card: nil,
                isAdjusting: isAdjusting)
        }
        let bar = barPlacement(of: barSize).frame
        return QuickEditLayout(
            region: shown, pictureRegion: region, bar: bar, card: card(forBar: bar),
            isAdjusting: isAdjusting)
    }

    private func barPlacement(of size: CGSize) -> QuickEditGeometry.BarPlacement {
        QuickEditGeometry.placeBar(
            size: size, for: onDisplay(region), within: visible, moved: movedBar)
    }

    // MARK: Points of the picture and points of the display

    /// A point of the display, where the mouse is, as the point of the picture that is under it.
    /// The same point for the picture of the display, which is shown where it was.
    private func inPicture(_ point: CGPoint) -> CGPoint {
        CGPoint(
            x: (point.x - pictureFrame.minX) / zoom, y: (point.y - pictureFrame.minY) / zoom)
    }

    /// A rectangle of the picture as it is on the display.
    private func onDisplay(_ rect: CGRect) -> CGRect {
        CGRect(
            x: pictureFrame.minX + rect.minX * zoom, y: pictureFrame.minY + rect.minY * zoom,
            width: rect.width * zoom, height: rect.height * zoom)
    }

    /// The card of the attributes under or over the button of the tool that is on, nil when the
    /// state has nothing to show, or the button or the card have not been measured. Under the
    /// button when there is room and it does not cover the selection, as
    /// `QuickEditGeometry.cardPlacement` says.
    private func card(forBar bar: CGRect) -> AttributeLayerGeometry.Placement? {
        guard state.isAttributeLayerShown, cardSize.width > 0, cardSize.height > 0,
            let button = toolFrames[state.tool]
        else { return nil }
        // The geometry of the card counts from the bottom of the display, as the screen does; the
        // two places it can have are turned back to the points of the display.
        let height = bounds.height
        let anchor = QuickEditGeometry.flipped(
            button.offsetBy(dx: bar.minX, dy: bar.minY), in: height)
        let window = QuickEditGeometry.flipped(bounds, in: height)
        let area = QuickEditGeometry.flipped(visible, in: height)
        func place(_ edge: AttributeLayerGeometry.Edge) -> AttributeLayerGeometry.Placement {
            let placed = AttributeLayerGeometry.place(
                anchor: anchor, window: window, visible: area, size: cardSize, prefers: edge)
            return AttributeLayerGeometry.Placement(
                frame: QuickEditGeometry.flipped(placed.frame, in: height), caretX: placed.caretX,
                edge: placed.edge)
        }
        return QuickEditGeometry.cardPlacement(
            below: place(.below), above: place(.above), selection: onDisplay(region))
    }

    /// The views tell how large the bar is when it is laid out, and where its buttons are, in
    /// the points of the bar with the origin at its top left.
    func setBarSize(_ size: CGSize) {
        guard size != barSize else { return }
        barSize = size
        layoutChanged.send()
    }

    func setToolFrames(_ frames: [EditorTool: CGRect]) {
        guard frames != toolFrames else { return }
        toolFrames = frames
        layoutChanged.send()
    }

    /// The card is another size: a tool with other attributes is a card of another width.
    func setCardSize(_ size: CGSize) {
        guard size != cardSize else { return }
        cardSize = size
        layoutChanged.send()
    }

    /// Something of the state is about to change: what the card shows, the tool, the selected
    /// annotation. The change is not made yet, so the layout is worked out in the next turn of
    /// the main loop, once for all the changes of that turn.
    private func stateWillChange() {
        guard !isFinished, pending == nil else { return }
        pending = scheduler.schedule(after: 0) { [weak self] in
            guard let self else { return }
            pending = nil
            guard !isFinished else { return }
            layoutChanged.send()
        }
    }

    // MARK: The selection

    /// Puts the selection where `proposed` is, on the pixels, when that is somewhere else. Never
    /// out of the picture.
    private func move(to proposed: CGRect) {
        let aligned = CropGeometry.aligned(proposed, scale: shot.scale, within: pictureBounds)
        guard aligned != region else { return }
        region = aligned
        layoutChanged.send()
    }

    private func beginAdjusting(_ drag: RegionDrag) {
        regionDrag = drag
        isAdjusting = true
        layoutChanged.send()
    }

    private func endAdjusting() {
        regionDrag = nil
        isAdjusting = false
        layoutChanged.send()
    }

    /// The mouse is at `point`, in the points of the display, in the middle of a drag.
    private func adjust(_ drag: RegionDrag, to point: CGPoint) {
        switch drag.kind {
        case .resizing(let handle, let offset):
            let mouse = inPicture(CGPoint(x: point.x - offset.width, y: point.y - offset.height))
            move(
                to: CropGeometry.resized(drag.original, handle, to: mouse, within: pictureBounds))
        case .carrying(let start):
            let now = inPicture(point)
            let delta = CGSize(width: now.x - start.x, height: now.y - start.y)
            move(to: CropGeometry.moved(drag.original, by: delta, within: pictureBounds))
        }
    }

    // MARK: The mouse

    /// A press at `point`, in the points of the display. A handle or an edge of the selection
    /// changes its size, whatever the tool is. Inside it, ⌥ carries the selection, the select
    /// tool does when it takes hold of nothing of the picture, and every other press is the
    /// tool's. Outside it nothing happens, but a text that is being typed is ended: a press
    /// anywhere is a press outside the text.
    ///
    /// What is on the selection is told in the points of the display, as the user sees it: a
    /// handle is taken from as far as it reaches on the screen, whatever the picture is shown at.
    func pointerDown(at point: CGPoint, clickCount: Int = 1, option: Bool = false) {
        guard !isFinished, !isAdjusting, !isDrawing, !state.isBusy else { return }
        state.endTextEditing()
        let shown = onDisplay(region)
        switch QuickEditGeometry.target(at: point, of: shown, handleReach: EditorState.handleReach)
        {
        case .handle(let handle):
            let place =
                CropGeometry.handlePositions(of: shown).first { $0.handle == handle }?.position
                ?? point
            beginAdjusting(
                RegionDrag(
                    original: region,
                    kind: .resizing(
                        handle, offset: CGSize(width: point.x - place.x, height: point.y - place.y))
                ))
        case .outside:
            break
        case .inside:
            let spot = inPicture(point)
            if option {
                beginAdjusting(RegionDrag(original: region, kind: .carrying(from: spot)))
                return
            }
            state.pointerDown(at: spot, clickCount: clickCount)
            if state.tool == .select, state.selectedAnnotation == nil, !state.isEditingText {
                // The select tool took hold of nothing: the selection is what is carried.
                beginAdjusting(RegionDrag(original: region, kind: .carrying(from: spot)))
            } else {
                isDrawing = true
            }
        }
    }

    /// The mouse is down and moved to `point`, in the points of the display. `constrained` is ⇧.
    func pointerDragged(to point: CGPoint, constrained: Bool = false) {
        if let regionDrag {
            adjust(regionDrag, to: point)
            return
        }
        guard isDrawing else { return }
        state.pointerDragged(
            to: QuickEditGeometry.clamped(inPicture(point), to: region), constrained: constrained)
    }

    func pointerUp(at point: CGPoint, constrained: Bool = false) {
        if let regionDrag {
            adjust(regionDrag, to: point)
            endAdjusting()
            return
        }
        guard isDrawing else { return }
        isDrawing = false
        state.pointerUp(
            at: QuickEditGeometry.clamped(inPicture(point), to: region), constrained: constrained)
    }

    /// Whether the mouse that is down is changing the selection or drawing.
    var isDragging: Bool { isAdjusting || isDrawing }

    /// What the cursor shows at `point`, in the points of the display. `option` is whether ⌥ is
    /// down.
    func cursor(at point: CGPoint, option: Bool = false) -> EditorCursor {
        if isDraggingBar { return .closedHand }
        if let regionDrag {
            switch regionDrag.kind {
            case .carrying: return .closedHand
            case .resizing(let handle, _): return EditorCursor.cursor(for: handle)
            }
        }
        switch QuickEditGeometry.target(
            at: point, of: onDisplay(region), handleReach: EditorState.handleReach)
        {
        case .handle(let handle):
            return EditorCursor.cursor(for: handle)
        case .outside:
            return .arrow
        case .inside:
            if option { return .openHand }
            let spot = inPicture(point)
            let editor = EditorCursor.at(spot, in: state)
            // The select tool over nothing of the picture carries the selection.
            if state.tool == .select, editor == .arrow, !isOnAnAnnotation(spot) {
                return .openHand
            }
            return editor
        }
    }

    private func isOnAnAnnotation(_ point: CGPoint) -> Bool {
        let reach = EditorState.hitReach / state.zoom.scale
        return state.annotations.contains { $0.isHit(at: point, tolerance: reach) }
    }

    // MARK: The bar

    /// The grip of the bar is carried, and has gone `translation` since the mouse went down, in
    /// points, down being positive. The bar is where the drag would put it, held inside the
    /// display.
    func barDragged(by translation: CGSize) {
        guard !isFinished else { return }
        if barDragStart == nil {
            guard let bar = layout.bar else { return }
            barDragStart = bar.origin
            isDraggingBar = true
        }
        guard let start = barDragStart else { return }
        movedBar = CGPoint(x: start.x + translation.width, y: start.y + translation.height)
        layoutChanged.send()
    }

    /// The grip is let go: the bar stays where it is, as far as the display lets it be.
    func barDragEnded() {
        guard barDragStart != nil else { return }
        barDragStart = nil
        isDraggingBar = false
        if let bar = layout.bar { movedBar = bar.origin }
        layoutChanged.send()
    }

    // MARK: The keyboard

    private static let returnKeys: Set<UInt16> = [36, 76]
    private static let escapeKey: UInt16 = 53

    /// Takes a key press, and says whether it was one of the editing's: ↩ is ✓ (except in a text,
    /// where it is a new line), Esc is as for `escape()`, and the editor's shortcuts are the
    /// editor's, with Copy and Save as ✓, Close as ✕, and the zoom taken away. A key that is
    /// nothing of this is left to the text that is being typed, or to nobody.
    func handle(_ event: EditorKeyEvent) -> Bool {
        guard !isFinished else { return false }
        if event.modifiers.isEmpty {
            if event.keyCode == Self.escapeKey {
                escape()
                return true
            }
            if Self.returnKeys.contains(event.keyCode) {
                guard !state.isEditingText, !isComposing() else { return false }
                confirm()
                return true
            }
        }
        if let action = EditorKeyMap.action(for: event) {
            switch action {
            case .zoomIn, .zoomOut, .zoomToFit, .zoomToActualSize:
                // The picture is at 100%, which is where the selection was made.
                return true
            default:
                break
            }
        }
        return commands.handle(event)
    }

    private var commands: EditorCommands {
        EditorCommands(
            state: state, hasSheet: { false }, copy: { [weak self] in self?.confirm() },
            save: { [weak self] in self?.confirm() }, close: { [weak self] in self?.cancel() },
            isComposing: { [weak self] in self?.isComposing() ?? false })
    }

    // MARK: Ending

    /// Esc: ends the typing of a text, or puts what the mouse is doing back as it was, or else
    /// gives the screenshot up.
    func escape() {
        guard !isFinished else { return }
        if let drag = regionDrag {
            move(to: drag.original)
            endAdjusting()
        } else if isDrawing {
            isDrawing = false
            state.escape()
        } else if state.isEditingText {
            state.escape()
        } else {
            cancel()
        }
    }

    /// ✓. The text that is being typed is kept. It is not taken while the mouse is down on the
    /// selection or on a drawing, which is not what the user sees yet; it is taken while the bar is
    /// carried, because nothing of that is unfinished, and a ✓ that waited for a mouse-up that
    /// never came would be dead.
    func confirm() {
        guard !isFinished, !isDragging else { return }
        state.endTextEditing()
        finish(.confirmed(rect: region, annotations: state.annotations))
    }

    /// ✕.
    func cancel() {
        finish(.cancelled)
    }

    private func finish(_ result: QuickEditResult) {
        guard !isFinished else { return }
        isFinished = true
        pending?.cancel()
        pending = nil
        subscriptions.removeAll()
        let deliver = onFinish
        onFinish = nil
        deliver?(result)
    }
}
