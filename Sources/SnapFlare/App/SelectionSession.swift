import AppKit
import os

/// What the mouse does on the overlay, as the overlay reports it. Points are in AppKit's global
/// coordinates.
enum SelectionInput: Equatable, Sendable {
    case mouseMoved(CGPoint)
    case mouseDown(CGPoint)
    case mouseDragged(CGPoint)
    case mouseUp(CGPoint)
    /// The right button, or Control with a click, went down: the user gives up.
    case rightMouseDown
}

/// The overlays on screen, one for each display. The session drives them and they report the
/// mouse. The real ones are windows; tests use stand-ins.
@MainActor
protocol SelectionSurface: AnyObject {
    /// Puts the overlays on screen. From now on every move and click is reported to `onInput`.
    func present(onInput: @escaping @MainActor (SelectionInput) -> Void)
    /// Shows `scenes`, by display ID.
    func update(_ scenes: [CGDirectDisplayID: SelectionScene])
    /// Tells the overlays what the choice is for now. The scenes do not change with it; what the
    /// overlays say before the user begins to choose does.
    func show(purpose: SelectionPurpose)
    /// Hands the mouse and the keyboard to the editing of a selection in place (F-014): the
    /// overlay of the display that `editing` is on shows the tools over the selection and takes
    /// what the user does with them, to `editing`. The other overlays stay as they are, and take
    /// nothing. From now on `onInput` has nothing more to say.
    func beginEditing(_ editing: QuickEditController)
    /// Takes all the overlays off the screen at once.
    func dismiss()
}

/// The Esc key for as long as a session lasts. It is a global hot key, so it reaches the app no
/// matter who is in front, and so that other apps do not get the key while the overlay is up
/// (ADR-017).
struct EscapeKey {
    /// Starts listening and calls `handler` for each press. Returns false when the system did not
    /// accept the key.
    var start: @MainActor (_ handler: @escaping @MainActor () -> Void) -> Bool
    /// Stops listening. Does nothing when nothing is listening.
    var stop: @MainActor () -> Void
}

/// The app in front, as far as a session has to care. Apps are told apart by process ID.
struct SelectionFocus {
    var ownPID: pid_t
    /// The app in front now, if there is one.
    var frontmostPID: @MainActor () -> pid_t?
    /// Asks the system to make this app the one in front. A region session does it to get the
    /// crosshair, which the system only lets the front app show.
    var activateSelf: @MainActor () -> Void
    /// Gives the front to another app. Does nothing when that app has quit.
    var activate: @MainActor (pid_t) -> Void
}

/// The wait before a window that the mouse rests on is highlighted, in a region session (F-012).
/// The real one sleeps; tests fire theirs by hand.
struct HoverTimer {
    /// Calls `fire` once, after `delay`. Starting a wait while another is going on replaces it.
    var start: @MainActor (_ delay: Duration, _ fire: @escaping @MainActor () -> Void) -> Void
    /// Ends the wait that is going on, so that it does not fire. Does nothing when none is.
    var cancel: @MainActor () -> Void
}

/// One selection session, from the overlays going up to the user choosing or giving up
/// (F-001, F-002, F-012).
///
/// It joins the parts: `SelectionModel` says what the mouse selects, the surface draws it, the
/// Esc key and the triggers end it from outside, the switch key changes what the choice is for,
/// the hover timer lets a region session highlight the window that the mouse rests on, and the
/// focus is given back at the end of a session that took it. It ends exactly once, whatever
/// comes first.
@MainActor
final class SelectionSession {
    private var model: SelectionModel
    private let mode: SelectionModel.Mode
    private let displays: [FrozenDisplay]
    private let surface: any SelectionSurface
    private let escape: EscapeKey
    /// Nil when the session cannot be switched: a window session, or a session that is already
    /// scrolling for good.
    private let switchKey: SwitchKey?
    private let focus: SelectionFocus
    private let triggers: SelectionTriggers
    private let hoverTimer: HoverTimer
    private let mouseLocation: @MainActor () -> CGPoint
    /// What it takes to edit a selection in place, or nil for a session that ends with the
    /// selection (F-014).
    private let quickEdit: QuickEditPlan?

    private var onFinish: (@MainActor (SelectionOutcome) -> Void)?
    /// The editing of the selection, from the moment a selection for a screenshot is made until
    /// the user ends it with ✓ or ✕.
    private var editing: QuickEditController?
    /// What the surface shows now, so that an input that changes nothing draws nothing.
    private var drawn: [CGDirectDisplayID: SelectionScene] = [:]
    /// The wait that the hover timer is running for, or nil when it is not running.
    private var timedWait: HoverWait?
    /// The app that was in front when a session began that may take the front, and gets it back.
    /// Nil when nothing was in front, or when it was this app itself.
    private var previousApp: pid_t?
    /// Whether this session made the app the one in front, which it gives back at the end. A
    /// region session does at its start, for the crosshair. A window session never took the front
    /// until a window that is picked is edited in place, which needs the keyboard (F-014, M10.6).
    private var tookTheFront = false
    /// The window that the editing began from, and the selection the editing began with, in
    /// global points: what ✓ gives back when nothing has been done. Nil when the editing began
    /// from a region.
    private var pickedWindow: (candidate: WindowCandidate, start: CGRect)?
    private var isStarted = false
    private var isFinished = false

    private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "selection")

    /// - Parameters:
    ///   - purpose: What the choice is for at the start.
    ///   - switchKey: The key that switches the session between its purposes, or nil for a
    ///     session that cannot be switched. A window session ignores it: it has the one purpose,
    ///     and it never takes a key from the app in front.
    ///   - candidates: The windows the user may click, front to back. A window session
    ///     highlights the one under the mouse at once; a region session for a screenshot does
    ///     it for the one the mouse has come to rest on, and only a click on a window that is
    ///     highlighted picks it. A scrolling capture has no use for windows.
    ///   - hoverTimer: The wait before a window that the mouse rests on is highlighted in a
    ///     region session.
    ///   - mouseLocation: Where the mouse is now. The window under it is highlighted from the
    ///     first picture on in a window session. A region session counts the mouse's rest from
    ///     there, and waits for nothing until the mouse has moved.
    ///   - quickEdit: Present when the user has turned on the editing of a selection in place
    ///     (F-014): a region that is chosen for a screenshot, or a window that is picked, is not
    ///     the end of the session, but the start of the editing, which ends with ✓ or ✕. The
    ///     selection of a scrolling capture is not edited. When the plan names a display, a
    ///     region session starts with the whole of it selected, for a full-screen capture.
    init(
        mode: SelectionModel.Mode, displays: [FrozenDisplay], candidates: [WindowCandidate],
        surface: any SelectionSurface, escape: EscapeKey, focus: SelectionFocus,
        triggers: SelectionTriggers, hoverTimer: HoverTimer,
        purpose: SelectionPurpose = .screenshot, switchKey: SwitchKey? = nil,
        mouseLocation: @escaping @MainActor () -> CGPoint = { NSEvent.mouseLocation },
        quickEdit: QuickEditPlan? = nil
    ) {
        self.mode = mode
        self.displays = displays
        self.quickEdit = quickEdit
        model = SelectionModel(
            mode: mode, displays: displays, candidates: candidates, purpose: purpose)
        self.surface = surface
        self.escape = escape
        self.switchKey = mode == .region ? switchKey : nil
        self.focus = focus
        self.triggers = triggers
        self.hoverTimer = hoverTimer
        self.mouseLocation = mouseLocation
    }

    /// Shows the overlays and starts listening. `onFinish` is called once, with how the session
    /// ended, after everything is put back: the overlays are gone, the keys are let go and the
    /// front is given back. Starting a session that has started does nothing.
    func start(onFinish: @escaping @MainActor (SelectionOutcome) -> Void) {
        guard !isStarted else { return }
        isStarted = true
        self.onFinish = onFinish

        // A window session only takes the front when a window is edited; it notes who had it
        // for that.
        if mode == .region || quickEdit != nil {
            previousApp = focus.frontmostPID().flatMap { $0 == focus.ownPID ? nil : $0 }
        }
        model.begin(at: mouseLocation())
        surface.present { [weak self] input in self?.handle(input) }
        if mode == .region, let plan = quickEdit, let id = plan.startsOn,
            let display = displays.first(where: { $0.id == id })
        {
            // A full-screen capture, edited in place: the selection is all of the display from
            // the start, and nothing is chosen.
            beginEditing(on: display, selecting: display.frame, plan: plan)
        } else {
            sync()
        }
        if mode == .region { takeTheFront() }
        if !escape.start({ [weak self] in self?.escapePressed() }) {
            // Right click still cancels. Only the key is missing.
            log.error("the Esc hot key could not be registered: the session goes on without it")
        }
        if let switchKey, !switchKey.start({ [weak self] in self?.switchPurpose() }) {
            // The user cannot switch then, and the session is what it was before the key.
            log.error("the switch key could not be registered: the session goes on without it")
        }
        triggers.start { [weak self] in self?.cancel() }
    }

    /// Runs the session and returns how it ended.
    func run() async -> SelectionOutcome {
        guard !isStarted else { return .cancelled }
        return await withCheckedContinuation { continuation in
            start { continuation.resume(returning: $0) }
        }
    }

    /// Ends the session without a selection. Does nothing once it has ended.
    func cancel() {
        finish(.cancelled)
    }

    // MARK: - Input

    private func handle(_ input: SelectionInput) {
        // Once the selection is edited, the mouse is the editing's, and what the choosing was
        // told is no longer anything.
        guard !isFinished, editing == nil else { return }
        switch input {
        case .rightMouseDown:
            finish(.cancelled)
        case .mouseMoved(let point):
            model.mouseMoved(to: point)
            sync()
        case .mouseDown(let point):
            model.mouseDown(at: point)
            sync()
        case .mouseDragged(let point):
            model.mouseDragged(to: point)
            sync()
        case .mouseUp(let point):
            if let outcome = model.mouseUp(at: point) {
                // The selection is made, and that is not the end of it: the user edits it.
                if let plan = quickEdit, beginEditing(after: outcome, plan: plan) { return }
                finish(outcome)
            } else {
                sync()
            }
        }
    }

    // MARK: - Editing

    /// Begins the editing in place of what `outcome` chose, when it is something to edit: a
    /// region, or a window that has a part on a display. Returns whether it began.
    private func beginEditing(after outcome: SelectionOutcome, plan: QuickEditPlan) -> Bool {
        switch outcome {
        case .region(let display, let rect):
            guard let frozen = displays.first(where: { $0.id == display.id }) else { return false }
            redraw()
            beginEditing(on: frozen, selecting: rect, plan: plan)
            return true
        case .window(let candidate):
            let screens = displays.map { (id: $0.id, frame: $0.frame, scale: $0.scale) }
            guard let start = SelectionGeometry.editingStart(of: candidate.frame, on: screens),
                let frozen = displays.first(where: { $0.id == start.display })
            else { return false }
            // What the click chose was the highlight of the window, on every display it is on.
            // The selection takes its place, on one display, and the others are dimmed.
            drawn = [:]
            surface.update(drawn)
            takeTheFront()
            beginEditing(on: frozen, selecting: start.rect, plan: plan, picking: candidate)
            return true
        case .edited, .scrollRegion, .cancelled:
            return false
        }
    }

    /// Hands the selection `rect`, in global points, on `display`, to the editing in place. The
    /// switch key stops, since the purpose of the selection is chosen. No window waits to be
    /// highlighted by then: the press that began the selection ended the wait, and a full-screen
    /// capture has no windows to wait for. `window` is the window that the selection is the
    /// part of, when the editing began from one.
    private func beginEditing(
        on display: FrozenDisplay, selecting rect: CGRect, plan: QuickEditPlan,
        picking window: WindowCandidate? = nil
    ) {
        switchKey?.stop()
        let size = display.frame.size
        let visible =
            plan.visibleFrame(display.id).map {
                SelectionGeometry.imageRect(of: $0, in: display.frame)
            }
            ?? CGRect(origin: .zero, size: size)
        let controller = QuickEditController(
            display: display.info, shot: display.shot,
            region: SelectionGeometry.imageRect(of: rect, in: display.frame), visibleFrame: visible,
            memory: plan.memory)
        controller.onFinish = { [weak self] result in
            self?.editingFinished(result, on: display.info)
        }
        // The selection as the editing took it, on the pixels: ✓ gives it back as it is when the
        // user has done nothing.
        pickedWindow = window.map {
            ($0, SelectionGeometry.globalRect(of: controller.region, in: display.frame))
        }
        editing = controller
        surface.beginEditing(controller)
    }

    /// Esc, which is a hot key for the length of the session: it is the editing's while there is
    /// one, which ends a text, or puts a drag back, or else gives the screenshot up.
    private func escapePressed() {
        if let editing {
            editing.escape()
        } else {
            cancel()
        }
    }

    /// The user ended the editing. A selection that nothing was drawn on is a region, as it was
    /// before there was an editing at all. A window that nothing was done to, not drawn on and
    /// not moved or resized, is the window that was picked, as it was before there was an editing
    /// at all: the capture of that window alone.
    private func editingFinished(_ result: QuickEditResult, on display: DisplayInfo) {
        editing = nil
        switch result {
        case .cancelled:
            finish(.cancelled)
        case .confirmed(let rect, let annotations):
            // The picture that was edited is the display's: its points are those of the display.
            let selected = SelectionGeometry.globalRect(of: rect, in: display.frame)
            if annotations.isEmpty, let picked = pickedWindow,
                SelectionGeometry.isSameSelection(selected, picked.start)
            {
                finish(.window(picked.candidate))
            } else {
                finish(
                    annotations.isEmpty
                        ? .region(display: display, rect: selected)
                        : .edited(display: display, rect: selected, annotations: annotations))
            }
        }
    }

    /// Puts what the model says on the surface and on the hover timer.
    private func sync() {
        redraw()
        followHover()
    }

    private func redraw() {
        guard model.scenes != drawn else { return }
        drawn = model.scenes
        surface.update(drawn)
    }

    /// Keeps the hover timer running for the wait that the model has, and for no other: it starts
    /// when a window begins to wait, starts over when the mouse settles somewhere else, is left
    /// alone while the mouse rests where it settled, and stops when no window waits.
    private func followHover() {
        let waiting = model.pendingHover
        guard waiting != timedWait else { return }
        timedWait = waiting
        if let waiting {
            hoverTimer.start(SelectionModel.hoverDelay) { [weak self] in
                self?.hoverDelayPassed(for: waiting)
            }
        } else {
            hoverTimer.cancel()
        }
    }

    /// `wait` is over. A wait that comes late, for a window or a place that the mouse has moved
    /// on from, or after the session ended, does nothing.
    private func hoverDelayPassed(for wait: HoverWait) {
        guard !isFinished, editing == nil, timedWait == wait else { return }
        timedWait = nil
        model.hoverDelayPassed()
        // Dev builds only (ADR-011): a window that is highlighted when the user did not mean it is
        // for the L4 to tell, and this says which window, and where the mouse had come to rest.
        #if DEBUG
            log.info(
                """
                window highlighted: \(wait.window.appName, privacy: .public), the mouse had rested \
                at \(Double(wait.place.x), format: .fixed(precision: 0)), \
                \(Double(wait.place.y), format: .fixed(precision: 0))
                """)
        #endif
        sync()
    }

    /// The switch key was pressed. Nothing happens while the mouse is down, and nothing after the
    /// end: the key can be held by the system for a moment longer than the session.
    private func switchPurpose() {
        guard !isFinished, editing == nil, model.switchPurpose() else { return }
        surface.show(purpose: model.purpose)
        // The highlight of a window is for a screenshot only.
        sync()
    }

    // MARK: - Ending

    private func finish(_ outcome: SelectionOutcome) {
        guard isStarted, !isFinished else { return }
        isFinished = true
        // An editing that is cut off, by the shortcut or the screen, has nothing to say any more.
        editing?.onFinish = nil
        editing = nil
        if timedWait != nil {
            timedWait = nil
            hoverTimer.cancel()
        }
        triggers.stop()
        escape.stop()
        switchKey?.stop()
        surface.dismiss()
        if tookTheFront { giveTheFrontBack() }
        let deliver = onFinish
        onFinish = nil
        deliver?(outcome)
    }

    /// Makes this app the one in front, once: a region session does it at its start, a window
    /// session when a window is edited.
    private func takeTheFront() {
        guard !tookTheFront else { return }
        tookTheFront = true
        focus.activateSelf()
    }

    /// The session made this app the one in front. Whoever was in front before gets it back,
    /// unless the user has moved on since: then this app is no longer in front, and the front is
    /// not taken from the app the user chose.
    private func giveTheFrontBack() {
        guard let previousApp, focus.frontmostPID() == focus.ownPID else { return }
        focus.activate(previousApp)
    }
}
