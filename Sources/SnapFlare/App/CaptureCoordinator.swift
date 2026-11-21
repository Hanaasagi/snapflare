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
    /// Reports that the screenshot file could not be saved. The clipboard has the image anyway.
    var showSaveFailure: @MainActor (SaveFailure) -> Void
    /// Shows the thumbnail of the screenshot that was just taken.
    var showThumbnail: @MainActor (ThumbnailController.Request) -> Void
    /// Reports that dragging the thumbnail out did not deliver the file.
    var showDragFailure: @MainActor (Error) -> Void
    /// Reports that a screenshot could not be added to the recent screenshots.
    var showRecentFailure: @MainActor (Error) -> Void
    /// Reports that the original of a recent screenshot could not be read to copy it.
    var showCopyFailure: @MainActor (Error) -> Void
    /// Reports that the screenshot file of a deleted recent screenshot could not be moved to the
    /// Trash.
    var showTrashFailure: @MainActor (URL, Error) -> Void
}

extension CapturePresenter {
    static let live = CapturePresenter(
        flash: { ScreenFlash.show(on: $0) },
        showPermissionNeeded: { CaptureAlert.permissionNeeded.run() == 0 },
        showFailure: { _ = CaptureAlert.captureFailed($0).run() },
        showSaveFailure: { _ = CaptureAlert.saveFailed($0).run() },
        showThumbnail: { ThumbnailController.shared.show($0) },
        showDragFailure: { _ = CaptureAlert.dragFailed($0).run() },
        showRecentFailure: { _ = CaptureAlert.recentFailed($0).run() },
        showCopyFailure: { _ = CaptureAlert.recentCopyFailed($0).run() },
        showTrashFailure: { _ = CaptureAlert.trashFailed(file: $0, error: $1).run() }
    )
}

/// Runs one full-screen capture from the hot key to the clipboard and the screenshot folder.
///
/// Order of work: check the permission, capture the display under the mouse, put the image on the
/// clipboard, flash, show the thumbnail, and only then record the screenshot in the recent ones and
/// save the file in the background. Nothing before the clipboard write is slower than it has to
/// be, a capture that fails never touches the clipboard, and a file that cannot be saved never
/// takes the image off it.
@MainActor
final class CaptureCoordinator {
    private let permission: PermissionState
    private let engine: CaptureEngine
    private let copyToClipboard: @MainActor (Shot, EncodedPNG) throws -> Void
    private let saver: ScreenshotSaver
    private let recents: RecentsRecorder
    private let presenter: CapturePresenter
    private let displays: @MainActor () -> [DisplayInfo]
    private let mouseLocation: @MainActor () -> CGPoint
    private let now: @MainActor () -> Date

    /// True from the start of a capture until it is completely done, including any alert. Presses
    /// in that time are ignored instead of starting a second capture.
    private var isBusy = false

    /// How many screenshot files are still being saved. Saving does not make the coordinator busy;
    /// the count exists so that tests can wait for it.
    private(set) var pendingSaves = 0
    private var isShowingSaveFailure = false
    private var isShowingDragFailure = false
    private var isShowingRecentFailure = false
    private var isShowingCopyFailure = false
    private var isShowingTrashFailure = false

    private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "capture")

    /// - Parameters:
    ///   - saver: Has no default on purpose: a test that forgot to pass one must not write files
    ///     into the real screenshot folder.
    ///   - recents: Has no default either, so that a test cannot write into the real Application
    ///     Support folder.
    init(
        permission: PermissionState,
        engine: CaptureEngine = .live,
        copyToClipboard: @escaping @MainActor (Shot, EncodedPNG) throws -> Void,
        saver: ScreenshotSaver,
        recents: RecentsRecorder,
        presenter: CapturePresenter = .live,
        displays: @escaping @MainActor () -> [DisplayInfo] = { NSScreen.displayInfos },
        mouseLocation: @escaping @MainActor () -> CGPoint = { NSEvent.mouseLocation },
        now: @escaping @MainActor () -> Date = { Date() }
    ) {
        self.permission = permission
        self.engine = engine
        self.copyToClipboard = copyToClipboard
        self.saver = saver
        self.recents = recents
        self.presenter = presenter
        self.displays = displays
        self.mouseLocation = mouseLocation
        self.now = now
    }

    /// Captures the display under the mouse into the clipboard.
    func captureFullScreen() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        let clock = ContinuousClock()
        let start = clock.now

        // Never trust an earlier "granted": macOS can take the permission back while we run.
        permission.refresh()
        guard permission.status == .granted else {
            // The first time this shows the system prompt. Afterwards macOS stays silent, which
            // is why the alert below always follows.
            permission.requestAccess()
            if presenter.showPermissionNeeded() {
                permission.openSystemSettings()
            }
            return
        }
        let checked = clock.now

        guard
            let display = CaptureGeometry.display(containing: mouseLocation(), in: displays())
        else {
            presenter.showFailure(CaptureEngine.Failure.displayNotFound)
            return
        }

        do {
            let shot = try await engine.captureDisplay(display.id)
            let captured = clock.now
            let capturedAt = now()
            // The one and only PNG encoding of this screenshot starts here, in the background. The
            // clipboard, the file and a drag of the thumbnail wait for these same bytes instead of
            // encoding their own.
            let png = EncodedPNG(shot)
            try copyToClipboard(shot, png)
            let copied = clock.now
            presenter.flash(display.id)
            presenter.showThumbnail(
                ThumbnailController.Request(
                    shot: shot, png: png, capturedAt: capturedAt, displayID: display.id,
                    onDragFailure: { [weak self] error in
                        // The promise reports from the queue that writes its file, the real file
                        // from the thread that puts the drag item on the pasteboard.
                        Task { @MainActor in self?.reportDragFailure(error) }
                    }))
            // Neither of the two makes anybody wait: the record is written in the background, and
            // so is the file. The id carries the capture time, and ties the file to the record.
            let recordID = RecentID.make(capturedAt: capturedAt)
            recents.record(recordID, shot, png)
            saveInBackground(png, recordID: recordID)

            // Timing for the 500 ms budget. Encoding continues in the background and is not
            // counted: the clipboard already holds the image when this is logged. Diagnostic
            // logs exist in dev (debug) builds only (ADR-011).
            #if DEBUG
                log.info(
                    """
                    full-screen capture: permission \((checked - start).milliseconds, format: .fixed(precision: 1)) ms, \
                    capture \((captured - checked).milliseconds, format: .fixed(precision: 1)) ms, \
                    clipboard \((copied - captured).milliseconds, format: .fixed(precision: 1)) ms, \
                    total \((copied - start).milliseconds, format: .fixed(precision: 1)) ms
                    """)
            #endif
        } catch {
            presenter.showFailure(error)
        }
    }

    /// Saves the screenshot file without making anybody wait. The clipboard already holds the
    /// image, so neither the busy flag nor the next capture depends on the file.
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

    /// Tells the user that a screenshot file could not be saved, unless an earlier failure is
    /// still on screen: the alert is modal, and a second one would only pile up behind it. A
    /// failure that is not shown is still logged.
    func reportSaveFailure(_ failure: SaveFailure) {
        log.error(
            "screenshot file not saved: \(failure.underlying.localizedDescription, privacy: .public)"
        )
        guard !isShowingSaveFailure else { return }
        isShowingSaveFailure = true
        defer { isShowingSaveFailure = false }
        presenter.showSaveFailure(failure)
    }

    /// Tells the user that dragging the thumbnail out did not deliver the file, unless an earlier
    /// failure is still on screen, for the same reason as with a save failure. A failure that is
    /// not shown is still logged.
    func reportDragFailure(_ error: Error) {
        log.error("thumbnail drag failed: \(error.localizedDescription, privacy: .public)")
        guard !isShowingDragFailure else { return }
        isShowingDragFailure = true
        defer { isShowingDragFailure = false }
        presenter.showDragFailure(error)
    }

    /// Tells the user that a screenshot could not be added to the recent screenshots. The failure
    /// is logged by whoever found it; this only keeps alerts from piling up behind a modal one.
    func reportRecentFailure(_ error: Error) {
        guard !isShowingRecentFailure else { return }
        isShowingRecentFailure = true
        defer { isShowingRecentFailure = false }
        presenter.showRecentFailure(error)
    }

    /// Tells the user that a copy from the popover failed: the original image could not be read.
    func reportCopyFailure(_ error: Error) {
        guard !isShowingCopyFailure else { return }
        isShowingCopyFailure = true
        defer { isShowingCopyFailure = false }
        presenter.showCopyFailure(error)
    }

    /// Tells the user that a copy from the popover failed: macOS refused the image. It is the same
    /// alert as for a capture whose copy failed, and shares its guard with the other copy failure.
    func reportClipboardFailure(_ error: Error) {
        guard !isShowingCopyFailure else { return }
        isShowingCopyFailure = true
        defer { isShowingCopyFailure = false }
        presenter.showFailure(error)
    }

    /// Tells the user that the file of a deleted recent screenshot is still where it was saved.
    func reportTrashFailure(_ file: URL, _ error: Error) {
        guard !isShowingTrashFailure else { return }
        isShowingTrashFailure = true
        defer { isShowingTrashFailure = false }
        presenter.showTrashFailure(file, error)
    }
}

extension Duration {
    fileprivate var milliseconds: Double {
        Double(components.seconds) * 1000 + Double(components.attoseconds) / 1e15
    }
}
