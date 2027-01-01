import AppKit
import os

/// What the capture flow shows the user. Closures, so tests can record instead of drawing.
struct CapturePresenter {
    /// A brief flash on the display that was captured.
    var flash: @MainActor (CGDirectDisplayID) -> Void
    /// Explains the missing permission. Returns true when the user chose to open System Settings.
    var showPermissionNeeded: @MainActor () -> Bool
    /// Reports a failed capture or copy.
    var showFailure: @MainActor (Error) -> Void
    /// Reports that the screenshot file could not be saved. The Bool says whether the clipboard
    /// has the image anyway, so the words do not promise a copy that was not made.
    var showSaveFailure: @MainActor (SaveFailure, Bool) -> Void
    /// Shows the thumbnail of the screenshot that was just taken.
    var showThumbnail: @MainActor (ThumbnailController.Request) -> Void
    /// Puts a picture on the screen as a pin at once (M11.4, F-020): a selection that was pinned
    /// from its editing, which is not a screenshot and has no thumbnail.
    var pin: @MainActor (PinController.Request) -> Void
    /// Reports that dragging the thumbnail out did not deliver the file.
    var showDragFailure: @MainActor (Error) -> Void
    /// Reports that a screenshot could not be added to the recent screenshots. The Bool says
    /// whether the clipboard has the image.
    var showRecentFailure: @MainActor (Error, Bool) -> Void
    /// Reports that the original of a recent screenshot could not be read to copy it.
    var showCopyFailure: @MainActor (Error) -> Void
    /// Reports that a recent screenshot could not be opened in the editor.
    var showEditFailure: @MainActor (Error) -> Void
    /// Reports that a recent screenshot could not be pinned to the screen from the drawer.
    var showPinFailure: @MainActor (Error) -> Void
    /// Reports that the screenshot file of a deleted recent screenshot could not be moved to the
    /// Trash.
    var showTrashFailure: @MainActor (URL, Error) -> Void
    /// Takes the thumbnail of the previous screenshot off the screen at once, so it is not in the
    /// way of a selection.
    var dismissThumbnail: @MainActor () -> Void
    /// Takes the pins off the screen at once, for a selection session (F-105). They are not in
    /// the pictures the session shows, and nothing of them can be clicked.
    var hidePins: @MainActor () -> Void
    /// Brings the pins back, after the session.
    var restorePins: @MainActor () -> Void
}

extension CapturePresenter {
    static let live = CapturePresenter(
        flash: { ScreenFlash.show(on: $0) },
        showPermissionNeeded: { IconAlertPanel.run(CaptureAlert.permissionNeeded.content) == 0 },
        showFailure: { _ = CaptureAlert.captureFailed($0).run() },
        showSaveFailure: { _ = CaptureAlert.saveFailed($0, clipboard: $1).run() },
        showThumbnail: { ThumbnailController.shared.show($0) },
        pin: { PinController.shared.pin($0) },
        showDragFailure: { _ = CaptureAlert.dragFailed($0).run() },
        showRecentFailure: { _ = CaptureAlert.recentFailed($0, clipboard: $1).run() },
        showCopyFailure: { _ = CaptureAlert.recentCopyFailed($0).run() },
        showEditFailure: { _ = CaptureAlert.editFailed($0).run() },
        showPinFailure: { _ = CaptureAlert.recentPinFailed($0).run() },
        showTrashFailure: { _ = CaptureAlert.trashFailed(file: $0, error: $1).run() },
        dismissThumbnail: { ThumbnailController.shared.dismiss() },
        hidePins: { PinController.shared.hideForSelection() },
        restorePins: { PinController.shared.restoreAfterSelection() }
    )
}

/// Runs one capture from the hot key to the screenshot folder, and to the clipboard when that
/// is on: the whole
/// display under the mouse, a region the user drags out, a window the user clicks, or a long
/// picture of a page that the user scrolls under an area they drag out. The two that start with
/// an area are one session, which the user can switch between the two with Space (F-012).
///
/// Order of work: check the permission; capture (for a region or a window, first freeze every
/// display, run the selection session over the pictures, and cut the region from its picture or
/// capture the window; for a scrolling capture, the same freezing and selection, then a scroll
/// session over the area that ends with the long picture); copy the image to the clipboard when
/// that is on; flash (the full-screen capture only, the selection is the feedback of the others);
/// show the thumbnail; and only then record the screenshot in the recent ones and save the file
/// in the background. Nothing before the delivery is slower than it has to be, a capture that
/// fails never touches the clipboard, and a file that cannot be saved never takes the copied
/// image off it.
@MainActor
final class CaptureCoordinator {
    /// The modifier keys of the shortcut of a capture, as Settings has them now.
    typealias TriggerModifiers = @MainActor (ScreenshotCaptureKind) -> HotKeyBinding.Modifiers

    private let permission: PermissionState
    private let engine: CaptureEngine
    private let copyToClipboard: @MainActor (Shot, EncodedPNG) throws -> Void
    /// Whether a delivery copies the image to the clipboard; asked at each delivery. The file,
    /// the thumbnail and the recent screenshot are made either way.
    private let copiesToClipboard: @MainActor () -> Bool
    private let saver: ScreenshotSaver
    private let recents: RecentsRecorder
    private let openEditor: @MainActor (Shot) -> Void
    private let presenter: CapturePresenter
    private let displays: @MainActor () -> [DisplayInfo]
    private let mouseLocation: @MainActor () -> CGPoint
    private let now: @MainActor () -> Date
    private let selection: SelectionRunner
    private let keptWindows: @MainActor () -> Set<CGWindowID>
    private let windowList: @MainActor (Set<CGWindowID>) -> [WindowCandidate]
    private let settleWindows: @MainActor () async -> Void
    private let scrolling: ScrollRunner
    private let triggerModifiers: TriggerModifiers
    /// What it takes to edit a selection in place, read at the start of every capture, or nil
    /// when the user has not turned that on (F-014).
    private let quickEdit: @MainActor () -> QuickEditPlan?

    /// True from the start of a capture until it is completely done, including any alert. Presses
    /// in that time are ignored instead of starting a second capture.
    private var isBusy = false

    /// Whether a capture is under way, from the press of its shortcut until it is completely
    /// done. The drawer of the recent screenshots does not open in that time: the capture has
    /// the screen and the keyboard.
    var isCapturing: Bool { isBusy }

    /// True while a selection session or a scroll session is under way, and until its screenshot
    /// is delivered. An alert that is due then waits (`deferredAlerts`): it is modal, and would be
    /// on top of the overlay, or in front of the screenshot of the user.
    private var isSelecting = false
    private var deferredAlerts: [@MainActor () -> Void] = []

    /// How many screenshot files are still being saved. Saving does not make the coordinator busy;
    /// the count exists so that tests can wait for it.
    private(set) var pendingSaves = 0
    private var isShowingSaveFailure = false
    private var isShowingDragFailure = false
    private var isShowingRecentFailure = false
    private var isShowingCopyFailure = false
    private var isShowingEditFailure = false
    private var isShowingPinFailure = false
    private var isShowingTrashFailure = false

    private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "capture")

    /// How long a window that is picked in a region session waits before it is captured. The
    /// session made this app the one in front, so the windows of the other apps drew themselves
    /// as inactive ones. Nothing tells when a window has drawn itself as it was again
    /// (`SCWindow.isActive` is true all the time), so the wait is a time and not a signal. In
    /// probe P2 (2026-12-04, F-012) a picture asked for 17 milliseconds after the front was
    /// given back already showed the windows of all ten apps as they were; 80 milliseconds is
    /// more than four times that.
    static let settleTime: Duration = .milliseconds(80)

    /// - Parameters:
    ///   - saver: Has no default on purpose: a test that forgot to pass one must not write files
    ///     into the real screenshot folder.
    ///   - recents: Has no default either, so that a test cannot write into the real Application
    ///     Support folder.
    ///   - openEditor: Opens a screenshot in the editor. It is what a click on the thumbnail of
    ///     that screenshot does. Has no default, so that a test cannot open a window.
    ///   - settleWindows: Waits until the windows of the other apps look as they do when this app
    ///     is not the one in front, which is what a window needs that is captured after a
    ///     session that took the front: a region session, or a window that was edited in place.
    ///     Tests pass one that does not wait.
    ///   - triggerModifiers: The modifier keys of the shortcut of a capture, as Settings has them
    ///     now. A session that the user can switch also takes its switch key with them, for a
    ///     user who has not let go of them yet.
    ///   - quickEdit: The plan for editing a selection in place, when the user has that turned on,
    ///     and nil when not, which is what the capture does by default. It is asked once for
    ///     each capture, at its start: a change of the setting in the middle of one is for the
    ///     next. A region, a full screen and a window are edited when it is on; the area of a
    ///     scrolling capture never is.
    init(
        permission: PermissionState,
        engine: CaptureEngine = .live,
        copyToClipboard: @escaping @MainActor (Shot, EncodedPNG) throws -> Void,
        copiesToClipboard: @escaping @MainActor () -> Bool = { true },
        saver: ScreenshotSaver,
        recents: RecentsRecorder,
        openEditor: @escaping @MainActor (Shot) -> Void,
        presenter: CapturePresenter = .live,
        displays: @escaping @MainActor () -> [DisplayInfo] = { NSScreen.displayInfos },
        mouseLocation: @escaping @MainActor () -> CGPoint = { NSEvent.mouseLocation },
        now: @escaping @MainActor () -> Date = { Date() },
        selection: SelectionRunner = .live,
        keptWindows: @escaping @MainActor () -> Set<CGWindowID> = {
            EditorWindow.onScreenWindowIDs()
        },
        windowList: @escaping @MainActor (Set<CGWindowID>) -> [WindowCandidate] = {
            WindowList.live(keeping: $0)
        },
        settleWindows: @escaping @MainActor () async -> Void = {
            try? await Task.sleep(for: CaptureCoordinator.settleTime)
        },
        scrolling: ScrollRunner? = nil,
        triggerModifiers: @escaping TriggerModifiers = { _ in [] },
        quickEdit: @escaping @MainActor () -> QuickEditPlan? = { nil }
    ) {
        self.permission = permission
        self.engine = engine
        self.copyToClipboard = copyToClipboard
        self.copiesToClipboard = copiesToClipboard
        self.saver = saver
        self.recents = recents
        self.openEditor = openEditor
        self.presenter = presenter
        self.displays = displays
        self.mouseLocation = mouseLocation
        self.now = now
        self.selection = selection
        self.keptWindows = keptWindows
        self.windowList = windowList
        self.settleWindows = settleWindows
        // A default of its own cannot name the engine, which is another parameter.
        self.scrolling = scrolling ?? .live(engine: engine)
        self.triggerModifiers = triggerModifiers
        self.quickEdit = quickEdit
    }

    /// Starts the capture that `kind` is the shortcut of.
    func capture(_ kind: ScreenshotCaptureKind) async {
        switch kind {
        case .region: await captureRegion()
        case .window: await captureWindow()
        case .fullScreen: await captureFullScreen()
        case .scroll: await captureScroll()
        }
    }

    /// Captures the display under the mouse into the clipboard. With the editing of a selection
    /// in place turned on (F-014) it is a selection session that starts with the whole display
    /// selected, which the user can change and draw on before ✓ takes it.
    func captureFullScreen() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        let clock = ContinuousClock()
        let start = clock.now

        guard hasPermission() else { return }
        let checked = clock.now

        guard
            let display = CaptureGeometry.display(containing: mouseLocation(), in: displays())
        else {
            presenter.showFailure(CaptureEngine.Failure.displayNotFound)
            return
        }

        if let plan = quickEdit() {
            isSelecting = true
            await captureChosen(
                by: .region, purpose: .screenshot, trigger: nil,
                quickEdit: plan.starting(on: display.id))
            showDeferredAlerts()
            return
        }

        do {
            let shot = try await engine.captureDisplay(display.id, keptWindows())
            let captured = clock.now
            let delivered = try deliver(shot, capturedAt: now(), on: display.id, flashes: true)

            // Timing for the 500 ms budget. Encoding continues in the background and is not
            // counted: the clipboard already holds the image when this is logged. Diagnostic
            // logs exist in dev (debug) builds only (ADR-011).
            #if DEBUG
                log.info(
                    """
                    full-screen capture: permission \((checked - start).milliseconds, format: .fixed(precision: 1)) ms, \
                    capture \((captured - checked).milliseconds, format: .fixed(precision: 1)) ms, \
                    delivery \((delivered - captured).milliseconds, format: .fixed(precision: 1)) ms, \
                    total \((delivered - start).milliseconds, format: .fixed(precision: 1)) ms
                    """)
            #endif
        } catch {
            reportCaptureFailure(error)
        }
    }

    /// Lets the user drag out a region over a frozen picture of the screen, and puts that
    /// region on the clipboard (F-001). A window that the mouse rests on is highlighted, and a
    /// click on the highlighted window puts that window on the clipboard instead. The user can
    /// switch the session to a scrolling capture of the area with Space, and back (F-012).
    func captureRegion() async {
        await captureBySelection(.region, purpose: .screenshot, trigger: .region)
    }

    /// Lets the user click a window over a frozen picture of the screen, and puts that window
    /// on the clipboard (F-002).
    func captureWindow() async {
        await captureBySelection(.window, purpose: .screenshot, trigger: nil)
    }

    // MARK: - Selection

    /// Lets the user drag out an area over a frozen picture of the screen, then scroll the page
    /// under it while the pictures are put together, and puts the long picture on the clipboard
    /// (F-101). The user can switch the session to a screenshot of the area with Space, and
    /// back (F-012).
    func captureScroll() async {
        await captureBySelection(.region, purpose: .scrollingCapture, trigger: .scroll)
    }

    /// The flow of a capture that starts with a selection session: permission, the frozen
    /// pictures, the session, and what the session chose.
    private func captureBySelection(
        _ mode: SelectionModel.Mode, purpose: SelectionPurpose, trigger: ScreenshotCaptureKind?
    ) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        isSelecting = true
        // A region and a window are edited when the setting says so; the session knows which of
        // its outcomes have something to edit.
        await captureChosen(
            by: mode, purpose: purpose, trigger: trigger, quickEdit: quickEdit())
        showDeferredAlerts()
    }

    /// - Parameters:
    ///   - purpose: What the area is for at the start. A region session can be switched to the
    ///     other purpose, and what the session chose decides which capture it is.
    ///   - trigger: The capture whose shortcut started the session. Its modifier keys are the
    ///     ones the switch key is also taken with. Nil for a session that cannot be switched, a
    ///     window session.
    ///   - quickEdit: The plan to edit a selection for a screenshot in place, or nil. A plan that
    ///     starts on a display is the full-screen capture: there is nothing to choose from, so no
    ///     window is listed.
    private func captureChosen(
        by mode: SelectionModel.Mode, purpose: SelectionPurpose, trigger: ScreenshotCaptureKind?,
        quickEdit plan: QuickEditPlan?
    ) async {
        let clock = ContinuousClock()
        let start = clock.now

        guard hasPermission() else { return }
        let checked = clock.now

        // The editor windows are looked up now, for this capture: they open and close. The
        // windows are read before the pictures are taken, so the list is as close as it can be in
        // time to what the pictures show. A window session picks from them, and so does a region
        // session for a screenshot, or one that is switched to it (F-012): the list is read for
        // every session that has a region, the session decides whether it has a use for it.
        let kept = keptWindows()
        let listedFrom = clock.now
        let candidates = plan?.startsOn == nil ? windowList(kept) : []
        let listed = clock.now
        // The thumbnail of the last screenshot is on top of everything the overlay could show.
        presenter.dismissThumbnail()
        // The pins step aside too, from here until the session is over (F-105). A scrolling
        // capture is over when the page has been scrolled, however often the area is chosen
        // again: they would be in the way of the page.
        presenter.hidePins()

        // Dev builds only (ADR-011). The list is read before the first picture, so what it takes
        // is added to the time the overlay needs to appear (F-012, ADR-031).
        #if DEBUG
            log.info(
                """
                \(String(describing: mode), privacy: .public) session: \
                permission \((checked - start).milliseconds, format: .fixed(precision: 1)) ms, \
                window list \((listed - listedFrom).milliseconds, format: .fixed(precision: 1)) ms \
                (\(candidates.count) windows)
                """)
        #endif

        var purpose = purpose
        var switching = trigger.map { PurposeSwitching(modifiers: triggerModifiers($0)) }
        var plan = plan

        while true {
            let frozenFrom = clock.now
            let frozen: [FrozenDisplay]
            do {
                frozen = try await freezeDisplays(keeping: kept)
            } catch {
                presenter.restorePins()
                reportCaptureFailure(error)
                return
            }
            let frozenAt = clock.now

            // Dev builds only (ADR-011). The time the overlay takes to appear is logged by the
            // overlay itself; together they are the 200 ms budget.
            #if DEBUG
                log.info(
                    """
                    \(String(describing: mode), privacy: .public) session: \
                    frozen \((frozenAt - frozenFrom).milliseconds, format: .fixed(precision: 1)) ms
                    """)
            #endif

            let outcome = await selection.run(
                mode, frozen, candidates, purpose, switching,
                plan.map { windowPictures(for: $0, from: frozen) })
            guard case .scrollRegion(let display, let rect) = outcome else {
                // What follows the session, the cut and the capture of a window, does not need
                // the pins out of the way: the cut is from the frozen picture, and a window is
                // captured alone.
                presenter.restorePins()
                await deliverChosen(
                    outcome, from: frozen, mode: mode,
                    tookTheFront: mode == .region || plan != nil, selectedAt: clock.now)
                return
            }

            switch await scroll(rect, on: display, from: frozen, keeping: kept) {
            case .reselect:
                // Back to choosing, over a new picture of the screen. The area is for scrolling
                // now, and nothing else: there is no screenshot to switch to from here.
                purpose = .scrollingCapture
                switching = nil
                plan = nil
            case .cancelled:
                presenter.restorePins()
                return
            case .failed(let error):
                presenter.restorePins()
                reportCaptureFailure(error)
                return
            case .finished(let capture):
                presenter.restorePins()
                deliverScrolled(capture)
                return
            }
        }
    }

    /// `plan` with the way to take the picture of a window that is picked, for the editing of it
    /// (M10.6, ADR-044): the window by itself and whole, as the system gives it, which has what
    /// another window is in front of and what is beyond the edge of the screen, and nothing that
    /// is round it. A window that was joined with its title strip is not one window for the
    /// system: it is cut from the frozen picture, which shows what the highlight showed, as the
    /// capture of it is.
    ///
    /// Nil is the answer when the picture cannot be taken, and the session then gives the window
    /// back as it was before there was an editing: the capture that follows says what is wrong.
    private func windowPictures(for plan: QuickEditPlan, from frozen: [FrozenDisplay])
        -> QuickEditPlan
    {
        var plan = plan
        plan.windowPicture = { [engine, log] window in
            if window.isJoined, let cut = Self.crop(window: window.frame, from: frozen) {
                return cut
            }
            do {
                return try await engine.captureWindow(window.windowID)
            } catch {
                log.error(
                    """
                    the picture of a window could not be taken for the editing: \
                    \(String(describing: error), privacy: .public)
                    """)
                return nil
            }
        }
        return plan
    }

    /// Cuts what the session chose from the frozen pictures, or captures the window, and
    /// delivers it.
    ///
    /// `tookTheFront` is whether the session made this app the one in front and gave the front
    /// back as it ended: a region session did, a window session did when it was given a plan.
    private func deliverChosen(
        _ outcome: SelectionOutcome, from frozen: [FrozenDisplay], mode: SelectionModel.Mode,
        tookTheFront: Bool, selectedAt selected: ContinuousClock.Instant
    ) async {
        let clock = ContinuousClock()
        do {
            let shot: Shot
            switch outcome {
            case .cancelled, .scrollRegion:
                // A scrolling capture is not delivered here: it goes on to scroll.
                return
            case .region(let display, let rect):
                guard let source = frozen.first(where: { $0.id == display.id }),
                    let cut = Self.crop(source, to: rect)
                else { throw CaptureEngine.Failure.displayNotFound }
                shot = cut
            case .edited(let display, let rect, let annotations, let watermark):
                // The selection with what was drawn on it (F-014): the whole picture of the
                // display with the annotations where they are, cut to the selection. A selection
                // that is not drawn on never comes here, so a region is the same pixels as ever.
                guard let source = frozen.first(where: { $0.id == display.id }) else {
                    throw CaptureEngine.Failure.displayNotFound
                }
                let part = SelectionGeometry.imageRect(of: rect, in: display.frame)
                let picture = source.shot
                guard
                    let rendered = await Task.detached(
                        priority: .userInitiated,
                        operation: {
                            Renderer.render(
                                picture, annotations: annotations, crop: part,
                                watermark: watermark)
                        }
                    ).value
                else { throw CaptureEngine.Failure.displayNotFound }
                shot = rendered
            case .editedWindow(let edit):
                // A window that was picked and edited in place (M10.6, ADR-044): its own picture,
                // as it was taken when it was picked, with the annotations where they are, cut to
                // the selection. Not the screen under it: what was in front of the window is not
                // in it, and what was beyond the edge of the screen is.
                let picture = edit.shot
                let annotations = edit.annotations
                let part = edit.rect
                let watermark = edit.watermark
                guard
                    let rendered = await Task.detached(
                        priority: .userInitiated,
                        operation: {
                            Renderer.render(
                                picture, annotations: annotations, crop: part,
                                watermark: watermark)
                        }
                    ).value
                else { throw CaptureEngine.Failure.windowNotFound }
                shot = rendered
            case .pinned(let edit):
                // Pinned from the editing in place (M11.4, F-020): cut and drawn on as an edited
                // selection is, and then put on the screen where the selection was. It is not a
                // screenshot, so nothing of the delivery is done: the clipboard keeps what it
                // has, and there is no flash, no thumbnail, no recent screenshot and no file.
                let picture = edit.shot
                let annotations = edit.annotations
                let part = edit.rect
                let watermark = edit.watermark
                guard
                    let rendered = await Task.detached(
                        priority: .userInitiated,
                        operation: {
                            Renderer.render(
                                picture, annotations: annotations, crop: part,
                                watermark: watermark)
                        }
                    ).value
                else { throw CaptureEngine.Failure.displayNotFound }
                presenter.pin(
                    PinController.Request(
                        shot: rendered, png: EncodedPNG(rendered), capturedAt: now(),
                        arrival: .inPlace(edit.frame), displayID: edit.display.id,
                        onDragFailure: { [weak self] error in
                            // The same as the thumbnail's: reported from the queue that writes
                            // the file, or from the main thread.
                            Task { @MainActor in self?.reportDragFailure(error) }
                        }))
                return
            case .window(let candidate):
                // The system captures one window at a time, so a window joined with its title
                // strip is cut from the frozen picture instead, which shows what the highlight
                // showed. Only a window that no single display holds is left to the system.
                if candidate.isJoined, let cut = Self.crop(window: candidate.frame, from: frozen) {
                    shot = cut
                } else {
                    // A session that made this app the one in front gave the front back as it
                    // ended. The windows of the other apps drew themselves as inactive ones
                    // meanwhile, and a window captured now would show that: the capture waits
                    // for them to be as they were. A window session that is not edited in place
                    // never took the front.
                    if tookTheFront { await settleWindows() }
                    shot = try await engine.captureWindow(candidate.windowID)
                }
            }
            let captured = clock.now
            // The thumbnail goes to the display the mouse ended on, which is not necessarily
            // the display of the selection.
            guard
                let target = CaptureGeometry.display(containing: mouseLocation(), in: displays())
            else { throw CaptureEngine.Failure.displayNotFound }
            let delivered = try deliver(shot, capturedAt: now(), on: target.id, flashes: false)

            #if DEBUG
                log.info(
                    """
                    \(String(describing: mode), privacy: .public) capture: \
                    cut \((captured - selected).milliseconds, format: .fixed(precision: 1)) ms, \
                    delivery \((delivered - captured).milliseconds, format: .fixed(precision: 1)) ms, \
                    from the click \((delivered - selected).milliseconds, format: .fixed(precision: 1)) ms
                    """)
            #endif
        } catch {
            reportCaptureFailure(error)
        }
    }

    // MARK: - Scrolling

    /// Scrolls the page under `rect`, an area chosen on `display` over the frozen pictures. The
    /// session ends with the long picture, or the user gives up, or asks to choose the area
    /// again (Reselect, in the bar of the scroll session), or it fails.
    private func scroll(
        _ rect: CGRect, on display: DisplayInfo, from frozen: [FrozenDisplay],
        keeping kept: Set<CGWindowID>
    ) async -> ScrollOutcome {
        guard let source = frozen.first(where: { $0.id == display.id }) else {
            return .failed(CaptureEngine.Failure.displayNotFound)
        }
        // An area with no pixel in the picture cannot be the first picture of a capture.
        guard let first = Self.crop(source, to: rect) else {
            return .failed(ScrollFailure.areaUnusable)
        }
        return await scrolling.run(
            ScrollRequest(display: display, region: rect, first: first, keeping: kept))
    }

    /// Delivers the long picture of a scrolling capture like a screenshot.
    private func deliverScrolled(_ capture: ScrollCapture) {
        do {
            // The thumbnail goes to the display the mouse is on, which is not necessarily the
            // display of the area.
            guard
                let target = CaptureGeometry.display(containing: mouseLocation(), in: displays())
            else { throw CaptureEngine.Failure.displayNotFound }
            try deliver(capture.shot, capturedAt: now(), on: target.id, flashes: false)
            #if DEBUG
                log.info(
                    """
                    scrolling capture delivered: \(capture.shot.image.width) x \
                    \(capture.shot.image.height) px, incomplete \(capture.isIncomplete), \
                    reached the limit \(capture.reachedLimit)
                    """)
            #endif
        } catch {
            presenter.showFailure(error)
        }
    }

    /// One picture of every display, taken at the same time. If one of them cannot be taken,
    /// none is used. The windows in `keeping`, which are the app's own, are in the pictures.
    private func freezeDisplays(keeping kept: Set<CGWindowID>) async throws -> [FrozenDisplay] {
        let infos = displays()
        guard !infos.isEmpty else { throw CaptureEngine.Failure.displayNotFound }
        let engine = engine
        let frozen = try await withThrowingTaskGroup(of: FrozenDisplay.self) { group in
            for info in infos {
                group.addTask {
                    FrozenDisplay(info: info, shot: try await engine.captureDisplay(info.id, kept))
                }
            }
            var all: [FrozenDisplay] = []
            for try await display in group { all.append(display) }
            return all
        }
        // In the order of the displays, whichever picture came first.
        return infos.compactMap { info in frozen.first { $0.id == info.id } }
    }

    /// The part of the frozen pictures that the window at `frame`, in global points, covers, if
    /// one display holds all of it.
    private static func crop(window frame: CGRect, from frozen: [FrozenDisplay]) -> Shot? {
        guard let source = frozen.first(where: { $0.frame.contains(frame) }) else { return nil }
        return crop(source, to: frame)
    }

    /// The part of the frozen picture that `rect`, in global points, covers. The picture it
    /// returns shares the pixels of the whole picture: nothing is copied, and the whole picture
    /// stays in memory for as long as the cut does.
    private static func crop(_ source: FrozenDisplay, to rect: CGRect) -> Shot? {
        let pixels = SelectionGeometry.cropRect(
            of: rect, in: source.frame, scale: source.scale)
        guard let image = source.shot.image.cropping(to: pixels) else { return nil }
        return Shot(image: image, scale: source.scale)
    }

    /// Shows the alerts that were held back during the session, one after the other.
    private func showDeferredAlerts() {
        isSelecting = false
        let alerts = deferredAlerts
        deferredAlerts = []
        for alert in alerts { alert() }
    }

    /// Runs `alert` now, or once the session and the delivery of its screenshot are over.
    private func showWhenFree(_ alert: @escaping @MainActor () -> Void) {
        if isSelecting {
            deferredAlerts.append(alert)
        } else {
            alert()
        }
    }

    // MARK: - Shared steps

    /// Whether the app may capture the screen. If not, the user is guided: the first time with the
    /// prompt of the system, then with an alert that leads to System Settings.
    private func hasPermission() -> Bool {
        // Never trust an earlier "granted": macOS can take the permission back while we run.
        permission.refresh()
        guard permission.status == .granted else {
            guideToPermission()
            return false
        }
        return true
    }

    /// Tells the user that the permission is missing, and leads them to System Settings, and to
    /// the guide there, when they choose to go.
    private func guideToPermission(afterRefusal: Bool = false) {
        // The first time this shows the system prompt. Afterwards macOS stays silent, which is
        // why the alert below always follows.
        permission.requestAccess()
        if presenter.showPermissionNeeded() {
            permission.openSystemSettings(afterRefusal: afterRefusal)
        }
    }

    /// Tells the user that a capture failed. A capture that macOS refused did not fail: the
    /// permission that was read as there is not, and the user is guided to it like one who has
    /// none (`PermissionRefusal`), and not given the words of the system.
    private func reportCaptureFailure(_ error: Error) {
        if PermissionRefusal.isRefusal(error) {
            guideToPermission(afterRefusal: true)
        } else {
            presenter.showFailure(error)
        }
    }

    /// Delivers `shot`: copies it to the clipboard when that is on, shows its thumbnail on
    /// display `displayID`, and records it. The screenshot file is saved in the background either
    /// way. Returns the moment the clipboard write finished, or the moment the rest of the
    /// delivery began when the copy is skipped, for the timing log.
    @discardableResult
    private func deliver(
        _ shot: Shot, capturedAt: Date, on displayID: CGDirectDisplayID, flashes: Bool
    ) throws -> ContinuousClock.Instant {
        // The one and only PNG encoding of this screenshot starts here, in the background. The
        // clipboard, the file and a drag of the thumbnail wait for these same bytes instead of
        // encoding their own.
        let png = EncodedPNG(shot)
        if copiesToClipboard() { try copyToClipboard(shot, png) }
        let delivered = ContinuousClock.now
        if flashes { presenter.flash(displayID) }
        presenter.showThumbnail(
            ThumbnailController.Request(
                shot: shot, png: png, capturedAt: capturedAt, displayID: displayID,
                onDragFailure: { [weak self] error in
                    // The promise reports from the queue that writes its file, the real file
                    // from the thread that puts the drag item on the pasteboard.
                    Task { @MainActor in self?.reportDragFailure(error) }
                },
                // The editor opens the screenshot as it is in memory, not the file: the file
                // may still be on its way, and the user may have moved it.
                onEdit: { [openEditor] in openEditor(shot) }))
        // Neither of the two makes anybody wait: the record is written in the background, and
        // so is the file. The id carries the capture time, and ties the file to the record.
        let recordID = RecentID.make(capturedAt: capturedAt)
        recents.record(recordID, shot, png)
        saveInBackground(png, recordID: recordID)
        return delivered
    }

    /// Saves the screenshot file without making anybody wait. The delivery has already happened,
    /// so neither the busy flag nor the next capture depends on the file.
    private func saveInBackground(_ png: EncodedPNG, recordID: String) {
        pendingSaves += 1
        Task {
            let clock = ContinuousClock()
            let start = clock.now
            switch await saver.save(png) {
            case .success(let file):
                recents.fileSaved(recordID, file)
                // Dev builds only; a failure is logged in every build (see below).
                #if DEBUG
                    log.info(
                        """
                        screenshot file saved: \(file.lastPathComponent, privacy: .public) in \
                        \((clock.now - start).milliseconds, format: .fixed(precision: 1)) ms
                        """)
                #endif
            case .failure(let failure):
                // Told first: the alert below is modal, and a deletion must not wait behind it.
                recents.fileSaved(recordID, nil)
                reportSaveFailure(failure)
            }
            pendingSaves -= 1
        }
    }

    // The reports below are shown at once, or after the selection session when one is on screen
    // (`showWhenFree`). The guard against a pile of alerts is checked when the alert would appear.

    /// Tells the user that a screenshot file could not be saved, unless an earlier failure is
    /// still on screen: the alert is modal, and a second one would only pile up behind it. A
    /// failure that is not shown is still logged.
    func reportSaveFailure(_ failure: SaveFailure) {
        log.error(
            "screenshot file not saved: \(failure.underlying.localizedDescription, privacy: .public)"
        )
        showWhenFree { [self] in
            guard !isShowingSaveFailure else { return }
            isShowingSaveFailure = true
            defer { isShowingSaveFailure = false }
            presenter.showSaveFailure(failure, copiesToClipboard())
        }
    }

    /// Tells the user that dragging the thumbnail out did not deliver the file, unless an earlier
    /// failure is still on screen, for the same reason as with a save failure. A failure that is
    /// not shown is still logged.
    func reportDragFailure(_ error: Error) {
        log.error("thumbnail drag failed: \(error.localizedDescription, privacy: .public)")
        showWhenFree { [self] in
            guard !isShowingDragFailure else { return }
            isShowingDragFailure = true
            defer { isShowingDragFailure = false }
            presenter.showDragFailure(error)
        }
    }

    /// Tells the user that a screenshot could not be added to the recent screenshots. The failure
    /// is logged by whoever found it; this only keeps alerts from piling up behind a modal one.
    func reportRecentFailure(_ error: Error) {
        showWhenFree { [self] in
            guard !isShowingRecentFailure else { return }
            isShowingRecentFailure = true
            defer { isShowingRecentFailure = false }
            presenter.showRecentFailure(error, copiesToClipboard())
        }
    }

    /// Tells the user that a copy from the popover failed: the original image could not be read.
    func reportCopyFailure(_ error: Error) {
        showWhenFree { [self] in
            guard !isShowingCopyFailure else { return }
            isShowingCopyFailure = true
            defer { isShowingCopyFailure = false }
            presenter.showCopyFailure(error)
        }
    }

    /// Tells the user that a copy from the popover failed: macOS refused the image. It is the same
    /// alert as for a capture whose copy failed, and shares its guard with the other copy failure.
    func reportClipboardFailure(_ error: Error) {
        showWhenFree { [self] in
            guard !isShowingCopyFailure else { return }
            isShowingCopyFailure = true
            defer { isShowingCopyFailure = false }
            presenter.showFailure(error)
        }
    }

    /// Tells the user that a recent screenshot did not open in the editor: its original could not
    /// be read or decoded. The failure is logged by whoever found it.
    func reportEditFailure(_ error: Error) {
        showWhenFree { [self] in
            guard !isShowingEditFailure else { return }
            isShowingEditFailure = true
            defer { isShowingEditFailure = false }
            presenter.showEditFailure(error)
        }
    }

    /// Tells the user that a recent screenshot was not pinned from the drawer: its original could
    /// not be read. The failure is logged by whoever found it; this only keeps alerts from piling
    /// up behind a modal one.
    func reportPinFailure(_ error: Error) {
        showWhenFree { [self] in
            guard !isShowingPinFailure else { return }
            isShowingPinFailure = true
            defer { isShowingPinFailure = false }
            presenter.showPinFailure(error)
        }
    }

    /// Tells the user that the file of a deleted recent screenshot is still where it was saved.
    func reportTrashFailure(_ file: URL, _ error: Error) {
        showWhenFree { [self] in
            guard !isShowingTrashFailure else { return }
            isShowingTrashFailure = true
            defer { isShowingTrashFailure = false }
            presenter.showTrashFailure(file, error)
        }
    }
}

extension Duration {
    fileprivate var milliseconds: Double {
        Double(components.seconds) * 1000 + Double(components.attoseconds) / 1e15
    }
}
