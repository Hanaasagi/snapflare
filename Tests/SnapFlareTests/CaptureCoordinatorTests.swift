import CoreGraphics
import Foundation
import Testing
import os

@testable import SnapFlare

/// An ordered record of what the coordinator did, safe to write from any thread.
private final class EventLog: Sendable {
    private let events = OSAllocatedUnfairLock<[String]>(initialState: [])

    func add(_ event: String) { events.withLock { $0.append(event) } }
    var all: [String] { events.withLock { $0 } }
    func count(_ event: String) -> Int { all.filter { $0 == event }.count }
}

/// Holds a capture until the test lets it go, to observe the coordinator while it is busy.
private final class Gate: Sendable {
    private struct State {
        var isOpen = false
        var waiters: [CheckedContinuation<Void, Never>] = []
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    func wait() async {
        await withCheckedContinuation { continuation in
            let resumeNow = state.withLock { state -> Bool in
                if state.isOpen { return true }
                state.waiters.append(continuation)
                return false
            }
            if resumeNow { continuation.resume() }
        }
    }

    func open() {
        let waiters = state.withLock { state -> [CheckedContinuation<Void, Never>] in
            state.isOpen = true
            defer { state.waiters = [] }
            return state.waiters
        }
        for waiter in waiters { waiter.resume() }
    }
}

private struct SomeFailure: Error {}

private typealias CaptureStep = @Sendable (CGDirectDisplayID) async throws -> Shot

/// A coordinator wired to stand-ins. Every collaborator writes into `log`.
@MainActor
private final class Harness {
    let log: EventLog
    let shot: Shot
    let permission: PermissionDouble
    private let captureStep: OSAllocatedUnfairLock<CaptureStep>

    var displays = [
        DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1512, height: 982)),
        DisplayInfo(id: 2, frame: CGRect(x: -1920, y: -98, width: 1920, height: 1080)),
    ]
    var mouse = CGPoint(x: 700, y: 400)
    var clipboardError: Error?
    var userOpensSettings = false

    /// What the engine does when asked to capture a display.
    var capture: CaptureStep {
        get { captureStep.withLock { $0 } }
        set { captureStep.withLock { $0 = newValue } }
    }

    init(granted: Bool = true) {
        let log = EventLog()
        let shot = Shot(image: TestImages.redBlue(width: 8, height: 4), scale: 2)
        self.log = log
        self.shot = shot
        permission = PermissionDouble(granted: granted)
        captureStep = OSAllocatedUnfairLock<CaptureStep>(
            initialState: { id in
                log.add("capture(\(id))")
                return shot
            })
    }

    func makeCoordinator() -> CaptureCoordinator {
        let log = log
        let captureStep = captureStep
        return CaptureCoordinator(
            permission: PermissionState(permission: permission.permission),
            engine: CaptureEngine(
                prewarm: {},
                captureDisplay: { id in try await captureStep.withLock { $0 }(id) }
            ),
            copyToClipboard: { [unowned self] _ in
                log.add("clipboard")
                if let error = self.clipboardError { throw error }
            },
            presenter: CapturePresenter(
                flash: { log.add("flash(\($0))") },
                showPermissionNeeded: { [unowned self] in
                    log.add("alert.permission")
                    return self.userOpensSettings
                },
                showFailure: { log.add("alert.failure(\($0))") }
            ),
            displays: { [unowned self] in self.displays },
            mouseLocation: { [unowned self] in self.mouse }
        )
    }
}

/// Polls until `condition` holds, so a test can wait for work that runs on another task.
@MainActor
private func waitUntil(_ condition: () -> Bool) async {
    let deadline = ContinuousClock.now + .seconds(5)
    while !condition(), ContinuousClock.now < deadline {
        try? await Task.sleep(for: .milliseconds(2))
    }
}

@MainActor
@Suite("CaptureCoordinator")
struct CaptureCoordinatorTests {
    @Test("captures the display under the mouse, copies it, then flashes it")
    func happyPath() async {
        let harness = Harness()
        harness.mouse = CGPoint(x: -500, y: 300)  // on the second display

        await harness.makeCoordinator().captureFullScreen()

        #expect(harness.log.all == ["capture(2)", "clipboard", "flash(2)"])
    }

    @Test("without permission nothing is captured or copied, and the user is guided")
    func permissionDenied() async {
        let harness = Harness(granted: false)

        await harness.makeCoordinator().captureFullScreen()

        #expect(harness.log.all == ["alert.permission"])
        #expect(harness.permission.requests == 1)
        #expect(harness.permission.settingsOpened == 0)
    }

    @Test("choosing System Settings in the alert opens it")
    func opensSettings() async {
        let harness = Harness(granted: false)
        harness.userOpensSettings = true

        await harness.makeCoordinator().captureFullScreen()

        #expect(harness.permission.settingsOpened == 1)
    }

    @Test("permission is checked again before every capture")
    func permissionIsRechecked() async {
        let harness = Harness(granted: true)
        let coordinator = harness.makeCoordinator()

        await coordinator.captureFullScreen()
        #expect(harness.log.count("capture(1)") == 1)

        // Access is revoked while the app keeps running.
        harness.permission.setGranted(false)
        await coordinator.captureFullScreen()
        #expect(harness.log.count("capture(1)") == 1)
        #expect(harness.log.count("alert.permission") == 1)

        // Access comes back, for example after the user allowed it in System Settings.
        harness.permission.setGranted(true)
        await coordinator.captureFullScreen()
        #expect(harness.log.count("capture(1)") == 2)
    }

    @Test("a failed capture is reported and leaves the clipboard alone")
    func captureFails() async {
        let harness = Harness()
        harness.capture = { _ in throw SomeFailure() }

        await harness.makeCoordinator().captureFullScreen()

        #expect(harness.log.all == ["alert.failure(SomeFailure())"])
    }

    @Test("a failed copy is reported and nothing flashes")
    func clipboardFails() async {
        let harness = Harness()
        harness.clipboardError = ClipboardWriter.Failure.writeFailed

        await harness.makeCoordinator().captureFullScreen()

        #expect(harness.log.all == ["capture(1)", "clipboard", "alert.failure(writeFailed)"])
    }

    @Test("with no display to capture, the user is told and nothing is captured")
    func noDisplays() async {
        let harness = Harness()
        harness.displays = []

        await harness.makeCoordinator().captureFullScreen()

        #expect(harness.log.all == ["alert.failure(displayNotFound)"])
    }

    @Test("a second press while a capture is running is ignored")
    func ignoresPressesWhileBusy() async {
        let harness = Harness()
        let gate = Gate()
        let log = harness.log
        let shot = harness.shot
        harness.capture = { id in
            log.add("capture(\(id))")
            // Only the first capture is held. A second one, if the guard failed, would run to the
            // end and show up in the log instead of hanging the test.
            if log.count("capture(1)") == 1 { await gate.wait() }
            return shot
        }
        let coordinator = harness.makeCoordinator()

        let first = Task { await coordinator.captureFullScreen() }
        await waitUntil { log.count("capture(1)") == 1 }

        await coordinator.captureFullScreen()  // returns at once: the first capture is running
        gate.open()
        await first.value

        #expect(log.all == ["capture(1)", "clipboard", "flash(1)"])
    }

    @Test("the coordinator is ready again after a failure")
    func readyAfterFailure() async {
        let harness = Harness()
        harness.capture = { _ in throw SomeFailure() }
        let coordinator = harness.makeCoordinator()
        await coordinator.captureFullScreen()

        let log = harness.log
        let shot = harness.shot
        harness.capture = { id in
            log.add("capture(\(id))")
            return shot
        }
        await coordinator.captureFullScreen()

        #expect(log.all == ["alert.failure(SomeFailure())", "capture(1)", "clipboard", "flash(1)"])
    }
}
