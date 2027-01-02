import Combine
import CoreGraphics
import OSLog

/// How the editing of a selection in place ended (F-014).
enum QuickEditResult: Equatable, Sendable {
    /// ✓: the selection, in the points of the picture that was edited, counted from its top left
    /// and on its pixels, and the annotations that the user made on that picture, in the same
    /// points. The picture is the display's or a window's: the one that asked for the editing
    /// knows which, and what the points are on the screen.
    case confirmed(rect: CGRect, annotations: [Annotation], watermark: WatermarkSettings)
    /// Pin to Screen (M11.4, F-020): the selection stays on the screen where it is, as a pin, and
    /// nothing is taken of it: it is not a screenshot. `rect` and `annotations` are what
    /// `confirmed` has, and `shownAt` is where the selection is on the display, in the points of
    /// the display counted from its top left, at the size it is shown: for the picture of a
    /// display it is `rect`, and for the picture of a window, which may be shown smaller, it is
    /// where and as large as the user sees that part of it.
    case pinned(
        rect: CGRect, annotations: [Annotation], shownAt: CGRect, watermark: WatermarkSettings)
    /// ✕, Esc, or the right button.
    case cancelled
}

/// The annotation that is the active box of the editing, with what the mouse does to its
/// handles: what the layer draws round it (M10.7).
struct QuickEditObject: Equatable {
    /// The annotation that is selected, in the points of the picture.
    var annotation: Annotation
    /// The handle that the mouse is on, or presses.
    var activeHandle: AnnotationHandle?
    /// Whether the mouse presses `activeHandle`.
    var isPressed: Bool
    var typing = false
    var visible: CGRect = .infinite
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
    /// Whether the selection has its brackets, its bars and its size to show. Only one box has
    /// its marks at a time (M10.7): an annotation that is selected, drawn or typed has them, and
    /// the selection has none while it does.
    var showsFrameMarks = true
    /// The corner or the edge of the selection that the mouse is on, or presses, which is drawn
    /// thicker.
    var activeMark: AnnotationHandle?
    /// Whether the mouse presses `activeMark`.
    var isPressingMark = false
    /// The annotation that is selected, which has the frame, the handles or the thin line; nil
    /// with none.
    var object: QuickEditObject?
}

extension QuickEditLayout {
    /// What the picture under the layer shows for a selection that is edited: it is lit, with its
    /// outline, and with its size while the selection has its marks to show (M10.7). The size is
    /// that of the picture that is saved, which is more than what is on the screen when the
    /// picture of a window is shown smaller.
    func scene(height: CGFloat) -> SelectionScene {
        SelectionScene(
            highlight: .init(
                kind: .region, rect: QuickEditGeometry.flipped(region, in: height),
                label: showsFrameMarks ? .size(pictureRegion.size) : nil))
    }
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
#if DEBUG
    private let quickEditControllerLog = Logger(
        subsystem: "io.github.hanaasagi.snapflare", category: "quickedit")
#endif

@MainActor
final class QuickEditController {
    let display: DisplayInfo
    /// The picture that is edited: the frozen picture of the whole display, or the picture of a
    /// window, the whole of it.
    let shot: Shot
    let state: EditorState
    /// The QR codes of the picture that is edited (F-019, M11.3): the button of the bar and the
    /// badges that the layer puts over the picture go by it. The selection is the part of the
    /// picture that is kept: a code that it cuts is not one of the codes of the editing.
    let qr: QRCodeScan
    /// The automatic mosaic of the selection (F-103, M11.7): the button of the bar and the veil
    /// over the selection go by it. It detects in what the selection keeps of the picture, not in
    /// the whole of it; the selection changing makes the old detection and its regions go.
    /// Assembled on first use, so that the detection can ask this controller for the selection as
    /// it is when the detection begins; a test or a preview puts its own in.
    lazy var auto: AutoMosaic =
        injectedAuto
        ?? AutoMosaic(
            state: state,
            detect: { [weak self] in
                guard let self else { return [] }
                let snap = await self.detectionSnapshot()
                guard let cropped = snap.image.cropping(to: snap.pixelRect) else { return [] }
                let detect: PictureDetect =
                    self.injectedDetector
                    ?? { image, scale in
                        try await SensitiveDetector.live.detect(in: image, scale: scale)
                    }
                let found = try await detect(cropped, snap.scale)
                return found.map {
                    SensitiveRegion(
                        rect: $0.rect.offsetBy(dx: snap.origin.x, dy: snap.origin.y),
                        categories: $0.categories)
                }
            },
            memory: smartMemory)
    private let injectedAuto: AutoMosaic?
    /// What finds sensitive regions in a picture of the selection, off the main thread. The real
    /// one is the editor's detector; a test puts its own in, to see the crop and the offset.
    typealias PictureDetect = @Sendable (CGImage, CGFloat) async throws -> [SensitiveRegion]
    private let injectedDetector: PictureDetect?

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
    /// Whether a field has the keyboard: the words of a card of a QR code that are selected, which
    /// ⌘C copies, and not the picture. The keys of editing are the field's then, and the editing
    /// keeps only the keys that have nothing to do with it: ⌘S, ⌘W, Esc, ↩ and the zoom.
    var isTypingInField: () -> Bool = { false }
    /// What Esc does before anything else: takes down the card of a QR code that was kept up, and
    /// says whether it did, in which case the key is spent. The layer puts the card there.
    var dismissCard: () -> Bool = { false }

    /// The selection, in the points of the picture, y down, on the pixels of the picture.
    private(set) var region: CGRect
    /// Whether the mouse is changing the selection.
    private(set) var isAdjusting = false
    /// Whether the mouse carries the bar.
    private(set) var isDraggingBar = false
    /// The flow phase handed off from the session's drag selection (F-024); nil fades in fresh.
    var flowPhase: CGFloat?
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
    private var smartButtonFrame: CGRect?
    private let smartMemory: EditorStyleMemory?
    /// Where the user put the bar, or nil while it follows the selection. Not the place the bar
    /// is in, which is held inside the display: the place the drag asked for.
    private var movedBar: CGPoint?
    private var barDragStart: CGPoint?

    /// A drag of the selection: where the selection was when the mouse went down, so that every
    /// step is worked out from it and a step cannot drift, and what the drag does.
    private struct RegionDrag {
        enum Kind {
            /// By a corner or an edge. `grab` is how far the corner or the edge was from the
            /// mouse when it went down, so that it does not jump to the mouse, in the points of
            /// the display.
            case resizing(AnnotationHandle, grab: CGSize)
            /// The whole of it, from the place of the picture where the mouse went down.
            case carrying(from: CGPoint)
        }

        let original: CGRect
        let kind: Kind
    }

    private var regionDrag: RegionDrag?
    /// Whether the mouse that is down is the editor's: a tool is at work on the picture.
    private var isDrawing = false
    /// The corner or the edge of the selection that the mouse is on, with no button down.
    private var hoveredMark: AnnotationHandle?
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
    ///   - qr: The QR codes of the picture, searched for from the moment the editing begins and
    ///     for as long as it lasts. The default has none to look for.
    ///   - scheduler: Gives the turn of the main loop that follows a change of the state.
    init(
        display: DisplayInfo, shot: Shot, region: CGRect, visibleFrame: CGRect,
        memory: EditorStyleMemory?, pictureFrame: CGRect? = nil, displayScale: CGFloat? = nil,
        state: EditorState? = nil, qr: QRCodeScan = QRCodeScan(),
        auto: AutoMosaic? = nil, detector: PictureDetect? = nil,
        scheduler: any Scheduler = MainScheduler()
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
        state.quickEditRegion = self.region
        self.qr = qr
        qr.setRegion(self.region)
        qr.start()
        injectedAuto = auto
        injectedDetector = detector
        smartMemory = memory
        // One point of the picture is one point of the screen: the picture of the display is
        // what is on it, where it was. The picture of a window that is shown smaller is edited at
        // the scale it is shown at, so that what is marks on the screen has the size it should.
        state.actualSize()
        if zoom != 1 { state.userZoomed(to: zoom) }
        state.objectWillChange.sink { [weak self] _ in
            MainActor.assumeIsolated { self?.stateWillChange() }
        }
        .store(in: &subscriptions)
        // The typing handle follows the provisional text box before there is a selection.
        state.draftChanges.sink { [weak self] change in
            guard
                change.before?.style.textBackground == .callout
                    || change.after?.style.textBackground == .callout
            else { return }
            MainActor.assumeIsolated { self?.layoutChanged.send() }
        }
        .store(in: &subscriptions)
        // The handle that the mouse is on is drawn larger at once, in the turn it moves in.
        state.activeHandleChanges.sink { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.isFinished else { return }
                self.layoutChanged.send()
            }
        }
        .store(in: &subscriptions)
    }

    // MARK: What the views draw

    /// Where things are, now.
    var layout: QuickEditLayout {
        var layout = QuickEditLayout(
            region: onDisplay(region), pictureRegion: region, bar: nil, card: nil,
            isAdjusting: isAdjusting)
        layout.showsFrameMarks = !isAnnotating
        if case .resizing(let handle, _)? = regionDrag?.kind {
            layout.activeMark = handle
            layout.isPressingMark = true
        } else {
            layout.activeMark = hoveredMark
        }
        layout.object = state.chromeAnnotation.map {
            QuickEditObject(
                annotation: $0, activeHandle: state.activeHandle,
                isPressed: state.isPressingHandle, typing: state.isEditingText, visible: region)
        }
        guard !isAdjusting, barSize.width > 0, barSize.height > 0 else { return layout }
        let bar = barPlacement(of: barSize).frame
        layout.bar = bar
        layout.card = card(forBar: bar)
        return layout
    }

    /// Whether an annotation is the active box: one is selected, or being drawn, or a text is
    /// being typed. The selection has no marks then, and takes hold of nothing (M10.7).
    private var isAnnotating: Bool {
        isDrawing || state.selectedAnnotation != nil || state.isEditingText
    }

    private func barPlacement(of size: CGSize) -> QuickEditGeometry.BarPlacement {
        QuickEditGeometry.placeBar(
            size: size, for: onDisplay(region), within: visible, moved: movedBar)
    }

    // MARK: Points of the picture and points of the display

    /// The part of the display that the bar and the cards are kept in: what is free of the menu
    /// bar and the Dock, in the points of the display with the origin at its top left.
    var visibleArea: CGRect { visible }

    /// A point of the display, where the mouse is, as the point of the picture that is under it.
    /// The same point for the picture of the display, which is shown where it was.
    private func inPicture(_ point: CGPoint) -> CGPoint {
        CGPoint(
            x: (point.x - pictureFrame.minX) / zoom, y: (point.y - pictureFrame.minY) / zoom)
    }

    /// A rectangle of the picture as it is on the display.
    func onDisplay(_ rect: CGRect) -> CGRect {
        CGRect(
            x: pictureFrame.minX + rect.minX * zoom, y: pictureFrame.minY + rect.minY * zoom,
            width: rect.width * zoom, height: rect.height * zoom)
    }

    /// The card of the attributes under or over the button of the tool that is on, nil when the
    /// state has nothing to show, or the button or the card have not been measured. Under the
    /// button when there is room and it does not cover the selection, as
    /// `QuickEditGeometry.cardPlacement` says.
    private func card(forBar bar: CGRect) -> AttributeLayerGeometry.Placement? {
        guard state.isAttributeLayerShown, cardSize.width > 0, cardSize.height > 0
        else { return nil }
        let button: CGRect?
        if case .smartMosaic = state.attributes {
            button = smartButtonFrame
        } else {
            button = toolFrames[state.tool]
        }
        // The smart card keeps one height while open (its footer is always there), so its size is
        // the measured one, like every other card; no reserved height is needed.
        let size = cardSize
        guard let button else { return nil }
        // The geometry of the card counts from the bottom of the display, as the screen does; the
        // two places it can have are turned back to the points of the display.
        let height = bounds.height
        let anchor = QuickEditGeometry.flipped(
            button.offsetBy(dx: bar.minX, dy: bar.minY), in: height)
        let window = QuickEditGeometry.flipped(bounds, in: height)
        let area = QuickEditGeometry.flipped(visible, in: height)
        func place(_ edge: AttributeLayerGeometry.Edge) -> AttributeLayerGeometry.Placement {
            let placed = AttributeLayerGeometry.place(
                anchor: anchor, window: window, visible: area, size: size, prefers: edge)
            return AttributeLayerGeometry.Placement(
                frame: QuickEditGeometry.flipped(placed.frame, in: height), caretX: placed.caretX,
                edge: placed.edge)
        }
        let under = place(.below)
        // No room under the bar: the card goes above, as the other cards do, instead of being
        // clamped onto the bar.
        if under.edge == .above {
            return under
        }
        return QuickEditGeometry.cardPlacement(
            below: under, above: place(.above), selection: onDisplay(region))
    }

    /// The views tell how large the bar is when it is laid out, and where its buttons are, in
    /// the points of the bar with the origin at its top left.
    func setBarSize(_ size: CGSize) {
        guard size != barSize else { return }
        #if DEBUG
            quickEditControllerLog.info(
                "setBarSize \(size.width, format: .fixed(precision: 1))x\(size.height, format: .fixed(precision: 1))"
            )
        #endif
        barSize = size
        layoutChanged.send()
    }

    func setToolFrames(_ frames: [EditorTool: CGRect]) {
        guard frames != toolFrames else { return }
        #if DEBUG
            quickEditControllerLog.info("setToolFrames")
        #endif
        toolFrames = frames
        layoutChanged.send()
    }

    func setSmartButtonFrame(_ frame: CGRect) {
        guard frame != smartButtonFrame else { return }
        #if DEBUG
            quickEditControllerLog.info(
                "setSmartButtonFrame \(frame.debugDescription, privacy: .public)")
        #endif
        smartButtonFrame = frame
        layoutChanged.send()
    }

    /// The card is another size: a tool with other attributes is a card of another width.
    func setCardSize(_ size: CGSize) {
        guard size != cardSize else { return }
        #if DEBUG
            quickEditControllerLog.info(
                "setCardSize \(self.cardSize.width, format: .fixed(precision: 1))x\(self.cardSize.height, format: .fixed(precision: 1)) -> \(size.width, format: .fixed(precision: 1))x\(size.height, format: .fixed(precision: 1))"
            )
        #endif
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
            #if DEBUG
                quickEditControllerLog.info("stateWillChange fire layoutChanged")
            #endif
            layoutChanged.send()
        }
    }
    /// Probe hook: the size the controller currently places the card with.
    var debugCardSize: CGSize { cardSize }

    /// What a detection of the selection needs, taken on the main actor: the picture, the pixels
    /// of the selection in it, and where the selection is, so that what is found in the crop can
    /// be put back in the points of the picture.
    private struct DetectionSnapshot {
        let image: CGImage
        let pixelRect: CGRect
        let scale: CGFloat
        let origin: CGPoint
    }

    private func detectionSnapshot() -> DetectionSnapshot {
        let scale = shot.scale
        let pixelRect = CGRect(
            x: region.minX * scale, y: region.minY * scale,
            width: region.width * scale, height: region.height * scale
        ).integral
        return DetectionSnapshot(
            image: shot.image, pixelRect: pixelRect, scale: scale, origin: region.origin)
    }

    // MARK: The selection

    /// Puts the selection where `proposed` is, on the pixels, when that is somewhere else. Never
    /// out of the picture.
    private func move(to proposed: CGRect) {
        let aligned = CropGeometry.aligned(proposed, scale: shot.scale, within: pictureBounds)
        guard aligned != region else { return }
        region = aligned
        state.quickEditRegion = aligned
        qr.setRegion(aligned)
        if auto.isCardOpen { auto.closeCard() }
        // The selection is another picture: a detection of the old one is of no use. While it is
        // being dragged the old regions stay until the drag ends; a move that is not a drag takes
        // them off at once.
        if isAdjusting {
            auto.pictureChanged()
        } else {
            auto.reset()
        }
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
        auto.reset()
        layoutChanged.send()
    }

    /// The mouse is at `point`, in the points of the display, in the middle of a drag. `constrained`
    /// is ⇧ and `centered` is ⌥, which change what a corner or an edge does (M10.7).
    private func adjust(
        _ drag: RegionDrag, to point: CGPoint, constrained: Bool = false, centered: Bool = false
    ) {
        switch drag.kind {
        case .resizing(let handle, let grab):
            let mouse = inPicture(point.shifted(by: grab))
            move(
                to: CropGeometry.resized(
                    drag.original, handle, to: mouse, within: pictureBounds,
                    proportional: constrained, fromCenter: centered))
        case .carrying(let start):
            let now = inPicture(point)
            let delta = CGSize(width: now.x - start.x, height: now.y - start.y)
            move(to: CropGeometry.moved(drag.original, by: delta, within: pictureBounds))
        }
    }

    // MARK: The mouse

    /// A press at `point`, in the points of the display, goes to the first of these that takes
    /// it (M10.7):
    ///
    /// 1. The handles and the edges of the annotation that is selected, wherever they are, in the
    ///    selection or round it: with whatever tool.
    /// 2. The corners and the edges of the selection, where its brackets and bars are, which
    ///    change its size. They take hold only while no annotation is the active box.
    /// 3. Inside the selection: ⌥ carries it, when no annotation is the active box; the select
    ///    tool does when it takes hold of nothing of the picture and nothing was selected; and
    ///    every other press is the tool's.
    /// 4. Outside it nothing happens, but a press on the dark takes the selection off an
    ///    annotation, as the press on a blank place of the picture does.
    ///
    /// A text that is being typed is ended first: a press anywhere is a press outside the text.
    ///
    /// What is on the selection is told in the points of the display, as the user sees it: a
    /// corner is taken from as far as it reaches on the screen, whatever the picture is shown at.
    func pointerDown(at point: CGPoint, clickCount: Int = 1, option: Bool = false) {
        guard !isFinished, !isAdjusting, !isDrawing, !state.isBusy else { return }
        let spot = inPicture(point)
        // The typing handle can move when the editor trims the last line.
        if state.isEditingText, state.chromeGrab(at: spot) == nil { state.endTextEditing() }
        if state.chromeGrab(at: spot) != nil {
            state.pointerDown(at: spot, clickCount: clickCount)
            isDrawing = true
            layoutChanged.send()
            return
        }

        let shown = onDisplay(region)
        switch QuickEditGeometry.target(at: point, of: shown, takesHold: !isAnnotating) {
        case .handle(let handle):
            let place =
                AnnotationHandle.positions(ofBox: shown).first { $0.handle == handle }?.position
                ?? point
            hoveredMark = nil
            beginAdjusting(
                RegionDrag(
                    original: region,
                    kind: .resizing(
                        handle, grab: CGSize(width: place.x - point.x, height: place.y - point.y))
                ))
        case .outside:
            if state.selectedAnnotation != nil {
                state.escape()
                layoutChanged.send()
            }
        case .inside:
            let isActive = isAnnotating
            if option, !isActive {
                beginAdjusting(RegionDrag(original: region, kind: .carrying(from: spot)))
                return
            }
            state.pointerDown(at: spot, clickCount: clickCount)
            if state.tool == .select, !isActive, state.selectedAnnotation == nil,
                !state.isEditingText
            {
                // The select tool took hold of nothing: the selection is what is carried.
                beginAdjusting(RegionDrag(original: region, kind: .carrying(from: spot)))
            } else {
                isDrawing = true
                layoutChanged.send()
            }
        }
    }

    /// The mouse is down and moved to `point`, in the points of the display. `constrained` is ⇧
    /// and `centered` is ⌥.
    func pointerDragged(to point: CGPoint, constrained: Bool = false, centered: Bool = false) {
        if let regionDrag {
            adjust(regionDrag, to: point, constrained: constrained, centered: centered)
            return
        }
        guard isDrawing else { return }
        state.pointerDragged(
            to: dragPoint(point), constrained: constrained, centered: centered)
        layoutChanged.send()
    }

    func pointerUp(at point: CGPoint, constrained: Bool = false, centered: Bool = false) {
        if let regionDrag {
            adjust(regionDrag, to: point, constrained: constrained, centered: centered)
            endAdjusting()
            // The mouse is still where it was let go: on the mark it took, or not.
            setHoveredMark(markTarget(at: point))
            return
        }
        guard isDrawing else { return }
        let spot = dragPoint(point)
        isDrawing = false
        state.pointerUp(at: spot, constrained: constrained, centered: centered)
        layoutChanged.send()
    }

    /// Where the mouse that is down goes in the picture: inside the selection, except when it is
    /// bending an arrow — the arc may be pulled out of the selection, and what is outside is cut
    /// when the picture is taken (M11.11, L4 2026-12-29).
    private func dragPoint(_ point: CGPoint) -> CGPoint {
        let spot = inPicture(point)
        // A callout compares the raw down and up positions before clamping its target.
        if state.isBending || state.isPointingCallout { return spot }
        return QuickEditGeometry.clamped(spot, to: region)
    }

    /// Whether the mouse that is down is changing the selection or drawing.
    var isDragging: Bool { isAdjusting || isDrawing }

    // MARK: The mouse with no button down

    /// The mouse moved to `point`, in the points of the display, with no button down. The handle
    /// or the mark that it is on is drawn larger (M10.7); the cursor says what is under it, and
    /// nothing else is drawn for it.
    func pointerMoved(to point: CGPoint) {
        guard !isFinished, !isDragging, !isDraggingBar, !state.isBusy else { return }
        state.pointerMoved(to: inPicture(point))
        setHoveredMark(markTarget(at: point))
    }

    /// The mouse left the display, or the layer.
    func pointerLeft() {
        guard !isFinished, !isDragging else { return }
        state.pointerLeft()
        setHoveredMark(nil)
    }

    private func markTarget(at point: CGPoint) -> AnnotationHandle? {
        guard !isAnnotating else { return nil }
        if case .handle(let handle) = QuickEditGeometry.target(at: point, of: onDisplay(region)) {
            return handle
        }
        return nil
    }

    private func setHoveredMark(_ mark: AnnotationHandle?) {
        guard mark != hoveredMark else { return }
        hoveredMark = mark
        layoutChanged.send()
    }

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
        let spot = inPicture(point)
        let editor = EditorCursor.at(spot, in: state)
        // The handles of an annotation that is selected may be round the selection, outside it.
        if state.isPointingCallout || state.chromeGrab(at: spot) != nil { return editor }
        switch QuickEditGeometry.target(at: point, of: onDisplay(region), takesHold: !isAnnotating)
        {
        case .handle(let handle):
            return EditorCursor.cursor(for: handle)
        case .outside:
            return .arrow
        case .inside:
            if option, !isAnnotating { return .openHand }
            // The select tool over nothing of the picture carries the selection, unless an
            // annotation is the active box: the press then only takes it off.
            if state.tool == .select, !isAnnotating, editor == .arrow, !isOnAnAnnotation(spot) {
                return .openHand
            }
            return editor
        }
    }

    private func isOnAnAnnotation(_ point: CGPoint) -> Bool {
        state.annotationBody(at: point) != nil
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
    /// where it is a new line), Esc is as for `escape()`, the arrow keys move the annotation that
    /// is selected, or the selection when none is (M10.7), and the editor's shortcuts are the
    /// editor's, with Copy and Save as ✓, Close as ✕, and the zoom taken away. A key that is
    /// nothing of this is left to the text that is being typed, or to nobody.
    func handle(_ event: EditorKeyEvent) -> Bool {
        guard !isFinished else { return false }
        if event.modifiers.isEmpty {
            if event.keyCode == Self.escapeKey {
                // While the watermark's field has the keyboard, Esc is the field's (it ends the
                // typing), as it is in the editor window; not a give-up of the screenshot.
                guard !(state.tool == .watermark && isTypingInField()) else { return false }
                escape()
                return true
            }
            if Self.returnKeys.contains(event.keyCode) {
                guard !state.isEditingText, !isComposing(),
                    !(state.tool == .watermark && isTypingInField())
                else { return false }
                confirm()
                return true
            }
        }
        if let action = EditorKeyMap.action(for: event) {
            switch action {
            case .zoomIn, .zoomOut, .zoomToFit, .zoomToActualSize:
                // The picture is at 100%, which is where the selection was made.
                return true
            case .nudge(let dx, let dy):
                if auto.isCardOpen, auto.leverFocused, dy == 0, dx != 0 {
                    auto.moveLever(by: dx > 0 ? 1 : -1)
                    return true
                }
                if commands.handle(event) { return true }
                return nudgeSelection(by: CGSize(width: dx, height: dy))
            default:
                break
            }
        }
        return commands.handle(event)
    }

    /// Moves the selection, which is the box that an arrow key moves when no annotation is
    /// selected, by `delta` points of the picture, on the pixels and never out of the picture. Not
    /// while a text is typed or words are selected, which have the arrow keys, or while the mouse
    /// is changing anything.
    private func nudgeSelection(by delta: CGSize) -> Bool {
        guard
            !state.isEditingText, !isComposing(), !isTypingInField(), !isDragging, !isDraggingBar,
            !state.isBusy
        else { return false }
        move(to: CropGeometry.moved(region, by: delta, within: pictureBounds))
        return true
    }

    private var commands: EditorCommands {
        EditorCommands(
            state: state, hasSheet: { false }, copy: { [weak self] in self?.confirm() },
            save: { [weak self] in self?.confirm() }, close: { [weak self] in self?.cancel() },
            isComposing: { [weak self] in self?.isComposing() ?? false },
            isTypingInField: { [weak self] in self?.isTypingInField() ?? false })
    }

    // MARK: Ending

    /// Esc: takes down a card that was kept up, or ends the typing of a text, or puts what the
    /// mouse is doing back as it was, or else gives the screenshot up.
    func escape() {
        guard !isFinished else { return }
        if state.isSmartLeverDragging {
            auto.cancelLeverDrag()
            return
        }
        if state.isSmartCardOpen {
            auto.closeCard()
            return
        }
        if dismissCard() {
            return
        } else if state.isWatermarkDensityDragging {
            state.cancelWatermarkDensityDrag()
            return
        } else if state.tool == .watermark && isTypingInField() {
            state.endWatermarkText()
            return
        } else if let drag = regionDrag {
            move(to: drag.original)
            endAdjusting()
        } else if isDrawing {
            isDrawing = false
            state.escape()
            layoutChanged.send()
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
        guard !isFinished, !isDragging, !auto.blocksOutput else { return }
        state.endTextEditing()
        state.endWatermarkText()
        state.endWatermarkDensityDrag()
        finish(
            .confirmed(rect: region, annotations: state.annotations, watermark: state.watermark))
    }

    /// Pin to Screen (M11.4, F-020): the selection stays on the screen, where it is and as large
    /// as it is shown. It ends the editing as ✓ does and is taken at the same moments: the text
    /// that is being typed is kept, and it waits for the mouse to be let go.
    func pin() {
        guard !isFinished, !isDragging, !auto.blocksOutput else { return }
        state.endTextEditing()
        state.endWatermarkText()
        state.endWatermarkDensityDrag()
        finish(
            .pinned(
                rect: region, annotations: state.annotations, shownAt: onDisplay(region),
                watermark: state.watermark))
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
        // What the search of the QR codes finds from now on is of no use to anyone.
        qr.cancel()
        auto.cancel()
        let deliver = onFinish
        onFinish = nil
        deliver?(result)
    }
}
