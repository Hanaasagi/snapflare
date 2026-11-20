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
}

extension CapturePresenter {
    static let live = CapturePresenter(
        flash: { ScreenFlash.show(on: $0) },
        showPermissionNeeded: { CaptureAlert.permissionNeeded.run() == 0 },
        showFailure: { _ = CaptureAlert.captureFailed($0).run() }
    )
}

/// Runs one full-screen capture from the hot key to the clipboard.
///
/// Order of work: check the permission, capture the display under the mouse, put the image on the
/// clipboard, flash. Nothing before the clipboard write is slower than it has to be, and a capture
/// that fails never touches the clipboard.
@MainActor
final class CaptureCoordinator {
    private let permission: PermissionState
    private let engine: CaptureEngine
    private let copyToClipboard: @MainActor (Shot) throws -> Void
    private let presenter: CapturePresenter
    private let displays: @MainActor () -> [DisplayInfo]
    private let mouseLocation: @MainActor () -> CGPoint

    /// True from the start of a capture until it is completely done, including any alert. Presses
    /// in that time are ignored instead of starting a second capture.
    private var isBusy = false

    private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "capture")

    init(
        permission: PermissionState,
        engine: CaptureEngine = .live,
        copyToClipboard: @escaping @MainActor (Shot) throws -> Void,
        presenter: CapturePresenter = .live,
        displays: @escaping @MainActor () -> [DisplayInfo] = { NSScreen.displayInfos },
        mouseLocation: @escaping @MainActor () -> CGPoint = { NSEvent.mouseLocation }
    ) {
        self.permission = permission
        self.engine = engine
        self.copyToClipboard = copyToClipboard
        self.presenter = presenter
        self.displays = displays
        self.mouseLocation = mouseLocation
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
            try copyToClipboard(shot)
            let copied = clock.now
            presenter.flash(display.id)

            // Timing for the 500 ms budget. Encoding continues in the background and is not
            // counted: the clipboard already holds the image when this is logged.
            log.info(
                """
                full-screen capture: permission \((checked - start).milliseconds, format: .fixed(precision: 1)) ms, \
                capture \((captured - checked).milliseconds, format: .fixed(precision: 1)) ms, \
                clipboard \((copied - captured).milliseconds, format: .fixed(precision: 1)) ms, \
                total \((copied - start).milliseconds, format: .fixed(precision: 1)) ms
                """)
        } catch {
            presenter.showFailure(error)
        }
    }
}

extension Duration {
    fileprivate var milliseconds: Double {
        Double(components.seconds) * 1000 + Double(components.attoseconds) / 1e15
    }
}
