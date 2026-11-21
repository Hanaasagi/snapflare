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

private struct NumberedFailure: Error {
    let number: Int
}

/// A screenshot the coordinator handed to the recent screenshots.
private struct RecordedShot {
    let id: String
    let shot: Shot
    let png: EncodedPNG
}

/// What the coordinator told a record about its screenshot file.
private struct SavedFileNote {
    let id: String
    let file: URL?
}

private typealias CaptureStep = @Sendable (CGDirectDisplayID) async throws -> Shot
private typealias SaveStep = @Sendable (EncodedPNG) async -> Result<URL, SaveFailure>

/// A coordinator wired to stand-ins. Every collaborator writes into `log`; no file is written.
@MainActor
private final class Harness {
    let log: EventLog
    let shot: Shot
    let permission: PermissionDouble
    private let captureStep: OSAllocatedUnfairLock<CaptureStep>
    private let saveStep: OSAllocatedUnfairLock<SaveStep>
    private let saved: OSAllocatedUnfairLock<[EncodedPNG]>
    private var coordinator: CaptureCoordinator?

    var displays = [
        DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1512, height: 982)),
        DisplayInfo(id: 2, frame: CGRect(x: -1920, y: -98, width: 1920, height: 1080)),
    ]
    var mouse = CGPoint(x: 700, y: 400)
    var clipboardError: Error?
    /// The encoding each screenshot was handed to the clipboard with, in order.
    private(set) var copiedPNGs: [EncodedPNG] = []
    var userOpensSettings = false
    /// Runs while a save failure alert is "on screen", like a save that fails behind a modal alert.
    var onSaveFailureShown: (@MainActor (SaveFailure) -> Void)?
    /// Runs while a drag failure alert is "on screen".
    var onDragFailureShown: (@MainActor (Error) -> Void)?
    /// What the thumbnail was asked to show, in order.
    private(set) var thumbnails: [ThumbnailController.Request] = []
    /// What the recent screenshots were handed, in order. Kept out of `log` on purpose: the log
    /// is the order of what the user sees.
    private(set) var recorded: [RecordedShot] = []
    /// How many thumbnails had been shown when each screenshot was handed over.
    private(set) var thumbnailsShownWhenRecorded: [Int] = []
    /// What the recent screenshots were told about the screenshot files, in order.
    private(set) var savedFileNotes: [SavedFileNote] = []
    /// Runs while the alert about an image the clipboard refused is "on screen".
    var onFailureShown: (@MainActor (Error) -> Void)?
    /// Runs while an alert about the recent screenshots is "on screen".
    var onRecentFailureShown: (@MainActor (Error) -> Void)?
    var onCopyFailureShown: (@MainActor (Error) -> Void)?
    var onTrashFailureShown: (@MainActor (URL) -> Void)?
    /// The clock of the coordinator. A screenshot is named after the moment it was taken.
    var now = Date(timeIntervalSince1970: 1_700_000_000)

    /// What the engine does when asked to capture a display.
    var capture: CaptureStep {
        get { captureStep.withLock { $0 } }
        set { captureStep.withLock { $0 = newValue } }
    }

    /// What the saver does with the PNG of a screenshot. The default records it and succeeds.
    var save: SaveStep {
        get { saveStep.withLock { $0 } }
        set { saveStep.withLock { $0 = newValue } }
    }

    /// The encodings the default saver has received.
    var savedPNGs: [EncodedPNG] { saved.withLock { $0 } }

    init(granted: Bool = true) {
        let log = EventLog()
        let shot = Shot(image: TestImages.redBlue(width: 8, height: 4), scale: 2)
        let saved = OSAllocatedUnfairLock<[EncodedPNG]>(initialState: [])
        self.log = log
        self.shot = shot
        self.saved = saved
        permission = PermissionDouble(granted: granted)
        captureStep = OSAllocatedUnfairLock<CaptureStep>(
            initialState: { id in
                log.add("capture(\(id))")
                return shot
            })
        saveStep = OSAllocatedUnfairLock<SaveStep>(
            initialState: { png in
                log.add("save")
                saved.withLock { $0.append(png) }
                return .success(URL(fileURLWithPath: "/tmp/Screenshot.png"))
            })
    }

    func makeCoordinator() -> CaptureCoordinator {
        let log = log
        let captureStep = captureStep
        let saveStep = saveStep
        let coordinator = CaptureCoordinator(
            permission: PermissionState(permission: permission.permission),
            engine: CaptureEngine(
                prewarm: {},
                captureDisplay: { id in try await captureStep.withLock { $0 }(id) }
            ),
            copyToClipboard: { [unowned self] _, png in
                log.add("clipboard")
                self.copiedPNGs.append(png)
                if let error = self.clipboardError { throw error }
            },
            saver: ScreenshotSaver { png in await saveStep.withLock { $0 }(png) },
            // Weak: the file of a test that does not wait for it is saved after the test is over.
            recents: RecentsRecorder(
                record: { [weak self] id, shot, png in
                    guard let self else { return }
                    recorded.append(RecordedShot(id: id, shot: shot, png: png))
                    thumbnailsShownWhenRecorded.append(thumbnails.count)
                },
                fileSaved: { [weak self] id, file in
                    self?.savedFileNotes.append(SavedFileNote(id: id, file: file))
                }),
            presenter: CapturePresenter(
                flash: { log.add("flash(\($0))") },
                showPermissionNeeded: { [unowned self] in
                    log.add("alert.permission")
                    return self.userOpensSettings
                },
                showFailure: { [unowned self] error in
                    log.add("alert.failure(\(error))")
                    self.onFailureShown?(error)
                },
                showSaveFailure: { [unowned self] failure in
                    log.add("alert.saveFailed(\(failure.folderName))")
                    self.onSaveFailureShown?(failure)
                },
                showThumbnail: { [unowned self] request in
                    log.add("thumbnail(\(request.displayID))")
                    self.thumbnails.append(request)
                },
                showDragFailure: { [unowned self] error in
                    log.add("alert.dragFailed(\(error))")
                    self.onDragFailureShown?(error)
                },
                showRecentFailure: { [unowned self] error in
                    log.add("alert.recentFailed(\(error))")
                    self.onRecentFailureShown?(error)
                },
                showCopyFailure: { [unowned self] error in
                    log.add("alert.copyFailed(\(error))")
                    self.onCopyFailureShown?(error)
                },
                showTrashFailure: { [unowned self] file, _ in
                    log.add("alert.trashFailed(\(file.lastPathComponent))")
                    self.onTrashFailureShown?(file)
                }
            ),
            displays: { [unowned self] in self.displays },
            mouseLocation: { [unowned self] in self.mouse },
            now: { [unowned self] in self.now }
        )
        self.coordinator = coordinator
        return coordinator
    }

    /// Waits until every screenshot file that was started has been saved or has failed.
    func settle() async {
        guard let coordinator else { return }
        await waitUntil { coordinator.pendingSaves == 0 }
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
    @Test(
        "captures the display under the mouse, copies it, flashes it, shows the thumbnail, then saves the file"
    )
    func happyPath() async throws {
        let harness = Harness()
        harness.mouse = CGPoint(x: -500, y: 300)  // on the second display

        await harness.makeCoordinator().captureFullScreen()
        await harness.settle()

        #expect(
            harness.log.all == ["capture(2)", "clipboard", "flash(2)", "thumbnail(2)", "save"])
        #expect(harness.savedPNGs.count == 1)
        // What is saved is the PNG of the image that was captured.
        let saved = try TestPNG.decode(harness.savedPNGs[0].data())
        #expect(saved.width == harness.shot.image.width)
        #expect(saved.height == harness.shot.image.height)
    }

    @Test("the clipboard and the file get the same encoding of the screenshot, not one each")
    func oneEncodingForBoth() async {
        let harness = Harness()

        await harness.makeCoordinator().captureFullScreen()
        await harness.settle()

        #expect(harness.copiedPNGs.count == 1)
        #expect(harness.savedPNGs.count == 1)
        #expect(harness.savedPNGs.first === harness.copiedPNGs.first)
    }

    @Test(
        "the thumbnail gets the screenshot, its display, the moment it was taken and its encoding")
    func thumbnailRequest() async throws {
        let harness = Harness()
        harness.mouse = CGPoint(x: -500, y: 300)  // on the second display
        harness.now = Date(timeIntervalSince1970: 1_700_000_123)

        await harness.makeCoordinator().captureFullScreen()
        await harness.settle()

        #expect(harness.thumbnails.count == 1)
        let request = try #require(harness.thumbnails.first)
        #expect(request.shot.image === harness.shot.image)
        #expect(request.displayID == 2)
        #expect(request.capturedAt == harness.now)
        // A drag carries the same encoding as the clipboard and the file, not a fourth one.
        #expect(request.png === harness.copiedPNGs.first)
    }

    @Test("a drag that fails on the writing queue is reported to the user once")
    func dragFailureFromAnyThread() async throws {
        let harness = Harness()
        await harness.makeCoordinator().captureFullScreen()
        await harness.settle()
        let request = try #require(harness.thumbnails.first)

        // The file promise reports from the queue that writes the file, not from the main thread.
        await Task.detached { request.onDragFailure(SomeFailure()) }.value
        await waitUntil { harness.log.count("alert.dragFailed(SomeFailure())") == 1 }

        #expect(harness.log.count("alert.dragFailed(SomeFailure())") == 1)
    }

    @Test("only one drag failure alert is on screen at a time")
    func oneDragAlertAtATime() {
        let harness = Harness()
        let coordinator = harness.makeCoordinator()
        // The real alert is modal, so a second drag can fail while the first alert is still open.
        harness.onDragFailureShown = { error in
            if (error as? NumberedFailure)?.number == 1 {
                coordinator.reportDragFailure(NumberedFailure(number: 2))
            }
        }

        coordinator.reportDragFailure(NumberedFailure(number: 1))
        #expect(harness.log.all == ["alert.dragFailed(NumberedFailure(number: 1))"])

        // Once the first alert is gone, the next failure is shown again.
        coordinator.reportDragFailure(NumberedFailure(number: 3))
        #expect(
            harness.log.all == [
                "alert.dragFailed(NumberedFailure(number: 1))",
                "alert.dragFailed(NumberedFailure(number: 3))",
            ])
    }

    @Test("a file that cannot be saved is reported, and the capture itself still counts")
    func saveFails() async {
        let harness = Harness()
        let log = harness.log
        let failure = SaveFailure(
            folder: URL(fileURLWithPath: "/Users/tester/Shots", isDirectory: true),
            underlying: CocoaError(.fileWriteNoPermission))
        harness.save = { _ in
            log.add("save")
            return .failure(failure)
        }
        let coordinator = harness.makeCoordinator()

        await coordinator.captureFullScreen()
        await harness.settle()

        // The failure is about the file only: the image was copied, flashed and shown before.
        #expect(
            log.all == [
                "capture(1)", "clipboard", "flash(1)", "thumbnail(1)", "save",
                "alert.saveFailed(Shots)",
            ])
    }

    @Test("a slow save does not keep the next capture waiting")
    func savingDoesNotBlockCaptures() async {
        let harness = Harness()
        let log = harness.log
        let gate = Gate()
        harness.save = { _ in
            log.add("save")
            await gate.wait()
            return .success(URL(fileURLWithPath: "/tmp/Screenshot.png"))
        }
        let coordinator = harness.makeCoordinator()

        // Run in a task, so a coordinator that waited for the file would fail the test below
        // instead of hanging it.
        let first = Task { await coordinator.captureFullScreen() }
        await waitUntil { log.count("save") == 1 }
        // The first file is still being written, yet the next capture runs to the end.
        await coordinator.captureFullScreen()
        #expect(log.count("capture(1)") == 2)
        #expect(log.count("flash(1)") == 2)
        #expect(log.count("thumbnail(1)") == 2)

        gate.open()
        await first.value
        await harness.settle()
        #expect(log.count("save") == 2)
        #expect(coordinator.pendingSaves == 0)
    }

    @Test("only one save failure alert is on screen at a time")
    func oneSaveAlertAtATime() {
        let harness = Harness()
        let coordinator = harness.makeCoordinator()
        let a = SaveFailure(
            folder: URL(fileURLWithPath: "/Users/tester/A", isDirectory: true),
            underlying: SomeFailure())
        let b = SaveFailure(
            folder: URL(fileURLWithPath: "/Users/tester/B", isDirectory: true),
            underlying: SomeFailure())
        // The real alert is modal, so a second save can fail while the first alert is still open.
        harness.onSaveFailureShown = { failure in
            if failure.folderName == "A" { coordinator.reportSaveFailure(b) }
        }

        coordinator.reportSaveFailure(a)
        #expect(harness.log.all == ["alert.saveFailed(A)"])

        // Once the first alert is gone, the next failure is shown again.
        coordinator.reportSaveFailure(b)
        #expect(harness.log.all == ["alert.saveFailed(A)", "alert.saveFailed(B)"])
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

    @Test("a failed copy is reported, and nothing flashes or appears as a thumbnail")
    func clipboardFails() async {
        let harness = Harness()
        harness.clipboardError = ClipboardWriter.Failure.writeFailed

        await harness.makeCoordinator().captureFullScreen()
        await harness.settle()  // a file saved by mistake would show up in the log by now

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
        await harness.settle()

        #expect(log.all == ["capture(1)", "clipboard", "flash(1)", "thumbnail(1)", "save"])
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
        await harness.settle()

        #expect(
            log.all == [
                "alert.failure(SomeFailure())", "capture(1)", "clipboard", "flash(1)",
                "thumbnail(1)", "save",
            ])
    }

    @Test("every screenshot is recorded once, with the encoding the clipboard and the file got")
    func recordsTheScreenshot() async throws {
        let harness = Harness()
        harness.now = Date(timeIntervalSince1970: 1_700_000_123)

        await harness.makeCoordinator().captureFullScreen()
        await harness.settle()

        let recorded = try #require(harness.recorded.first)
        #expect(harness.recorded.count == 1)
        #expect(recorded.shot.image === harness.shot.image)
        #expect(recorded.png === harness.copiedPNGs.first)
        #expect(recorded.png === harness.savedPNGs.first)
        // The name of the record is the moment the screenshot was taken.
        #expect(RecentID.date(of: recorded.id) == harness.now)
    }

    @Test("a screenshot is recorded after its thumbnail is on screen, not before")
    func recordsAfterTheThumbnail() async {
        let harness = Harness()

        await harness.makeCoordinator().captureFullScreen()
        await harness.settle()

        #expect(harness.thumbnailsShownWhenRecorded == [1])
    }

    @Test("a capture that fails, or whose copy fails, leaves no record")
    func failuresAreNotRecorded() async {
        let denied = Harness(granted: false)
        await denied.makeCoordinator().captureFullScreen()

        let broken = Harness()
        broken.capture = { _ in throw SomeFailure() }
        await broken.makeCoordinator().captureFullScreen()

        let refused = Harness()
        refused.clipboardError = ClipboardWriter.Failure.writeFailed
        await refused.makeCoordinator().captureFullScreen()
        await refused.settle()

        let noDisplay = Harness()
        noDisplay.displays = []
        await noDisplay.makeCoordinator().captureFullScreen()

        #expect(denied.recorded.isEmpty)
        #expect(broken.recorded.isEmpty)
        #expect(refused.recorded.isEmpty)
        #expect(noDisplay.recorded.isEmpty)
        #expect(refused.savedFileNotes.isEmpty)
    }

    @Test("the record is told where its screenshot file was saved")
    func notesTheSavedFile() async throws {
        let harness = Harness()

        await harness.makeCoordinator().captureFullScreen()
        await harness.settle()

        let note = try #require(harness.savedFileNotes.first)
        #expect(harness.savedFileNotes.count == 1)
        #expect(note.id == harness.recorded.first?.id)
        #expect(note.file == URL(fileURLWithPath: "/tmp/Screenshot.png"))
    }

    @Test("a screenshot file that could not be saved is noted as missing, before the alert opens")
    func notesAFailedSave() async throws {
        let harness = Harness()
        harness.save = { _ in
            .failure(
                SaveFailure(
                    folder: URL(fileURLWithPath: "/Users/tester/Shots", isDirectory: true),
                    underlying: SomeFailure()))
        }
        // The alert is modal. A record that is deleted behind it must not have to wait for it.
        var notesWhenTheAlertOpened: [SavedFileNote] = []
        harness.onSaveFailureShown = { _ in
            notesWhenTheAlertOpened = harness.savedFileNotes
        }

        await harness.makeCoordinator().captureFullScreen()
        await harness.settle()

        let note = try #require(notesWhenTheAlertOpened.first)
        #expect(notesWhenTheAlertOpened.count == 1)
        #expect(note.id == harness.recorded.first?.id)
        #expect(note.file == nil)
    }

    @Test("only one alert about the recent screenshots is on screen at a time")
    func oneRecentAlertAtATime() {
        let harness = Harness()
        let coordinator = harness.makeCoordinator()
        harness.onRecentFailureShown = { error in
            if (error as? NumberedFailure)?.number == 1 {
                coordinator.reportRecentFailure(NumberedFailure(number: 2))
            }
        }

        coordinator.reportRecentFailure(NumberedFailure(number: 1))
        #expect(harness.log.all == ["alert.recentFailed(NumberedFailure(number: 1))"])

        coordinator.reportRecentFailure(NumberedFailure(number: 3))
        #expect(
            harness.log.all == [
                "alert.recentFailed(NumberedFailure(number: 1))",
                "alert.recentFailed(NumberedFailure(number: 3))",
            ])
    }

    @Test("a failed copy from the popover is one alert whatever the reason, and one at a time")
    func oneCopyAlertAtATime() {
        let harness = Harness()
        let coordinator = harness.makeCoordinator()
        // While the alert about the unreadable original is open, the pasteboard refuses as well.
        harness.onCopyFailureShown = { _ in
            coordinator.reportClipboardFailure(ClipboardWriter.Failure.writeFailed)
        }

        coordinator.reportCopyFailure(NumberedFailure(number: 1))
        #expect(harness.log.all == ["alert.copyFailed(NumberedFailure(number: 1))"])

        // The refusal of the pasteboard is the alert of a capture whose copy failed.
        coordinator.reportClipboardFailure(ClipboardWriter.Failure.writeFailed)
        #expect(
            harness.log.all == [
                "alert.copyFailed(NumberedFailure(number: 1))", "alert.failure(writeFailed)",
            ])
    }

    @Test("a clipboard that refuses an image shows one alert at a time, and then again")
    func oneClipboardAlertAtATime() {
        let harness = Harness()
        let coordinator = harness.makeCoordinator()
        // While the alert is open, the pasteboard refuses once more.
        harness.onFailureShown = { error in
            if (error as? NumberedFailure)?.number == 1 {
                coordinator.reportClipboardFailure(NumberedFailure(number: 2))
            }
        }

        coordinator.reportClipboardFailure(NumberedFailure(number: 1))
        #expect(harness.log.all == ["alert.failure(NumberedFailure(number: 1))"])

        // Once the alert is closed, the next failure is shown again.
        coordinator.reportClipboardFailure(NumberedFailure(number: 3))
        #expect(
            harness.log.all == [
                "alert.failure(NumberedFailure(number: 1))",
                "alert.failure(NumberedFailure(number: 3))",
            ])
    }

    @Test("only one alert about a file that stays in the Trash's way is on screen at a time")
    func oneTrashAlertAtATime() {
        let harness = Harness()
        let coordinator = harness.makeCoordinator()
        let first = URL(fileURLWithPath: "/Users/tester/Desktop/First.png")
        let second = URL(fileURLWithPath: "/Users/tester/Desktop/Second.png")
        harness.onTrashFailureShown = { file in
            if file == first { coordinator.reportTrashFailure(second, SomeFailure()) }
        }

        coordinator.reportTrashFailure(first, SomeFailure())
        #expect(harness.log.all == ["alert.trashFailed(First.png)"])

        coordinator.reportTrashFailure(second, SomeFailure())
        #expect(
            harness.log.all == ["alert.trashFailed(First.png)", "alert.trashFailed(Second.png)"])
    }
}
