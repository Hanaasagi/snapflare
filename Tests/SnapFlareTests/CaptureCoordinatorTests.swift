import CoreGraphics
import Foundation
import ScreenCaptureKit
import Testing
import os

@testable import SnapFlare

/// An ordered record of what the coordinator did, safe to write from any thread.
private final class EventLog: Sendable {
    private let events = OSAllocatedUnfairLock<[String]>(initialState: [])
    /// A log that gets every event as well, in the same order.
    private let mirror: EventLog?

    init(mirror: EventLog? = nil) {
        self.mirror = mirror
    }

    func add(_ event: String) {
        events.withLock { $0.append(event) }
        mirror?.add(event)
    }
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

/// What ScreenCaptureKit throws when macOS does not allow the capture, as the app gets it:
/// error -3801, "The user declined TCC for application, window, display capture".
private let refusal = NSError(
    domain: SCStreamErrorDomain, code: -3801,
    userInfo: [
        NSLocalizedDescriptionKey: "The user declined TCC for application, window, display capture"
    ])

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
private typealias CaptureWindowStep = @Sendable (CGWindowID) async throws -> Shot
private typealias SaveStep = @Sendable (EncodedPNG) async -> Result<URL, SaveFailure>

/// What the coordinator asked the selection session to do.
private struct SelectionRequest {
    let mode: SelectionModel.Mode
    let displays: [FrozenDisplay]
    let candidates: [WindowCandidate]
    let purpose: SelectionPurpose
    let switching: PurposeSwitching?
    let quickEdit: QuickEditPlan?
}

/// A coordinator wired to stand-ins. Every collaborator writes into `log`; no file is written.
@MainActor
private final class Harness {
    let log: EventLog
    /// Everything in `log`, and what the pins were told, in order. The pins are kept out of `log`
    /// on purpose: it is the order of what the user sees of a capture, and the pins are not part
    /// of it.
    let logWithPins: EventLog
    let shot: Shot
    let permission: PermissionDouble
    private let captureStep: OSAllocatedUnfairLock<CaptureStep>
    private let captureWindowStep: OSAllocatedUnfairLock<CaptureWindowStep>
    private let saveStep: OSAllocatedUnfairLock<SaveStep>
    private let saved: OSAllocatedUnfairLock<[EncodedPNG]>
    private var coordinator: CaptureCoordinator?

    var displays = [
        DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1512, height: 982)),
        DisplayInfo(id: 2, frame: CGRect(x: -1920, y: -98, width: 1920, height: 1080)),
    ]
    var mouse = CGPoint(x: 700, y: 400)
    var clipboardError: Error?
    /// Whether a delivery copies to the clipboard, as the preference says.
    var copiesToClipboard = true
    /// The windows on screen, front to back, as the system lists them when a window session
    /// starts.
    var windows: [WindowCandidate] = []
    /// The windows of the app that stay in a capture: the editor windows that are on screen.
    var keptWindows: Set<CGWindowID> = []
    /// What the engine was told to keep, with each picture of a display it took, in order.
    var keptForDisplays: [Set<CGWindowID>] { keptForDisplaysLock.withLock { $0 } }
    /// What the list of windows was told to keep, with each reading, in order.
    private(set) var keptForWindowList: [Set<CGWindowID>] = []
    private let keptForDisplaysLock = OSAllocatedUnfairLock<[Set<CGWindowID>]>(initialState: [])
    /// What the user does in a selection session. The default gives up.
    var selection:
        @MainActor (SelectionModel.Mode, [FrozenDisplay], [WindowCandidate]) async ->
            SelectionOutcome = { _, _, _ in .cancelled }
    /// The sessions the coordinator started, in order.
    private(set) var selections: [SelectionRequest] = []
    /// What the setting for editing a selection in place gives the coordinator: nothing when it
    /// is off, which is how it starts, and a plan when it is on (F-014).
    var quickEditPlan: QuickEditPlan?
    /// The modifier keys of the shortcut of each capture, as Settings has them. The shortcuts of
    /// the region and the scrolling capture differ, so that a session that was given the
    /// modifiers of the wrong shortcut shows.
    var triggerModifiers: [ScreenshotCaptureKind: HotKeyBinding.Modifiers] = [
        .region: [.control, .option], .window: [.control, .option],
        .fullScreen: [.control, .option], .scroll: [.command, .option],
    ]
    /// What the user does in a scroll session. The default gives up.
    var scrolling: @MainActor (ScrollRequest) async -> ScrollOutcome = { _ in .cancelled }
    /// The scroll sessions the coordinator started, in order.
    private(set) var scrolls: [ScrollRequest] = []
    /// The encoding each screenshot was handed to the clipboard with, in order.
    private(set) var copiedPNGs: [EncodedPNG] = []
    /// The screenshots handed to the clipboard, in order.
    private(set) var copiedShots: [Shot] = []
    var userOpensSettings = false
    /// The permission guide that opening System Settings starts, for a test that looks for it.
    /// None by default: with one, a lack of the permission would ask for it a second time.
    var guide: PermissionGuideLink?
    /// Runs while a save failure alert is "on screen", like a save that fails behind a modal alert.
    var onSaveFailureShown: (@MainActor (SaveFailure) -> Void)?
    /// The clipboard flag each save-failure alert was given, in order.
    private(set) var saveFailureClipboard: [Bool] = []
    /// The clipboard flag each recent-failure alert was given, in order.
    private(set) var recentFailureClipboard: [Bool] = []
    /// Runs while a drag failure alert is "on screen".
    var onDragFailureShown: (@MainActor (Error) -> Void)?
    /// What the thumbnail was asked to show, in order.
    private(set) var thumbnails: [ThumbnailController.Request] = []
    /// What the pins were asked to put on the screen for a selection that was pinned from its
    /// editing (M11.4), in order.
    private(set) var pins: [PinController.Request] = []
    /// The screenshots the editor was asked to open, in order.
    private(set) var editedShots: [Shot] = []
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
    var onEditFailureShown: (@MainActor (Error) -> Void)?
    var onPinFailureShown: (@MainActor (Error) -> Void)?
    var onTrashFailureShown: (@MainActor (URL) -> Void)?
    /// The clock of the coordinator. A screenshot is named after the moment it was taken.
    var now = Date(timeIntervalSince1970: 1_700_000_000)

    /// What the engine does when asked to capture a display.
    var capture: CaptureStep {
        get { captureStep.withLock { $0 } }
        set { captureStep.withLock { $0 = newValue } }
    }

    /// What the engine does when asked to capture a window.
    var captureWindow: CaptureWindowStep {
        get { captureWindowStep.withLock { $0 } }
        set { captureWindowStep.withLock { $0 = newValue } }
    }

    /// What the saver does with the PNG of a screenshot. The default records it and succeeds.
    var save: SaveStep {
        get { saveStep.withLock { $0 } }
        set { saveStep.withLock { $0 = newValue } }
    }

    /// The encodings the default saver has received.
    var savedPNGs: [EncodedPNG] { saved.withLock { $0 } }

    init(granted: Bool = true) {
        let logWithPins = EventLog()
        let log = EventLog(mirror: logWithPins)
        let shot = Shot(image: TestImages.redBlue(width: 8, height: 4), scale: 2)
        let saved = OSAllocatedUnfairLock<[EncodedPNG]>(initialState: [])
        self.log = log
        self.logWithPins = logWithPins
        self.shot = shot
        self.saved = saved
        permission = PermissionDouble(granted: granted)
        captureStep = OSAllocatedUnfairLock<CaptureStep>(
            initialState: { id in
                log.add("capture(\(id))")
                return shot
            })
        captureWindowStep = OSAllocatedUnfairLock<CaptureWindowStep>(
            initialState: { id in
                log.add("captureWindow(\(id))")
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
        let logWithPins = logWithPins
        let captureStep = captureStep
        let captureWindowStep = captureWindowStep
        let saveStep = saveStep
        let keptForDisplaysLock = keptForDisplaysLock
        let coordinator = CaptureCoordinator(
            permission: PermissionState(permission: permission.permission, guide: guide),
            engine: CaptureEngine(
                prewarm: {},
                captureDisplay: { id, kept in
                    keptForDisplaysLock.withLock { $0.append(kept) }
                    return try await captureStep.withLock { $0 }(id)
                },
                captureWindow: { id in try await captureWindowStep.withLock { $0 }(id) }
            ),
            copyToClipboard: { [unowned self] shot, png in
                log.add("clipboard")
                self.copiedPNGs.append(png)
                self.copiedShots.append(shot)
                if let error = self.clipboardError { throw error }
            },
            copiesToClipboard: { [weak self] in self?.copiesToClipboard ?? true },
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
            openEditor: { [weak self] in self?.editedShots.append($0) },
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
                // Background saves and drag promises can finish after the test releases its harness.
                showSaveFailure: { [weak self] failure, clipboard in
                    log.add("alert.saveFailed(\(failure.folderName))")
                    self?.saveFailureClipboard.append(clipboard)
                    self?.onSaveFailureShown?(failure)
                },
                showThumbnail: { [unowned self] request in
                    log.add("thumbnail(\(request.displayID))")
                    self.thumbnails.append(request)
                },
                pin: { [unowned self] request in
                    log.add("pin")
                    self.pins.append(request)
                },
                showDragFailure: { [weak self] error in
                    log.add("alert.dragFailed(\(error))")
                    self?.onDragFailureShown?(error)
                },
                showRecentFailure: { [weak self] error, clipboard in
                    log.add("alert.recentFailed(\(error))")
                    self?.recentFailureClipboard.append(clipboard)
                    self?.onRecentFailureShown?(error)
                },
                showCopyFailure: { [unowned self] error in
                    log.add("alert.copyFailed(\(error))")
                    self.onCopyFailureShown?(error)
                },
                showEditFailure: { [unowned self] error in
                    log.add("alert.editFailed(\(error))")
                    self.onEditFailureShown?(error)
                },
                showPinFailure: { [unowned self] error in
                    log.add("alert.pinFailed(\(error))")
                    self.onPinFailureShown?(error)
                },
                showTrashFailure: { [unowned self] file, _ in
                    log.add("alert.trashFailed(\(file.lastPathComponent))")
                    self.onTrashFailureShown?(file)
                },
                dismissThumbnail: { log.add("dismissThumbnail") },
                hidePins: { logWithPins.add("hidePins") },
                restorePins: { logWithPins.add("restorePins") }
            ),
            displays: { [unowned self] in self.displays },
            mouseLocation: { [unowned self] in self.mouse },
            now: { [unowned self] in self.now },
            selection: SelectionRunner {
                [unowned self] mode, displays, candidates, purpose, switching, quickEdit in
                log.add("selection(\(mode))")
                self.selections.append(
                    SelectionRequest(
                        mode: mode, displays: displays, candidates: candidates, purpose: purpose,
                        switching: switching, quickEdit: quickEdit))
                return await self.selection(mode, displays, candidates)
            },
            keptWindows: { [unowned self] in self.keptWindows },
            windowList: { [unowned self] kept in
                log.add("windows")
                self.keptForWindowList.append(kept)
                return self.windows
            },
            // Never the real wait: it is the time the other apps need to look as they did.
            settleWindows: { log.add("settle") },
            // Always a stand-in: the real runner opens windows on the screen.
            scrolling: ScrollRunner { [unowned self] request in
                log.add("scroll")
                self.scrolls.append(request)
                return await self.scrolling(request)
            },
            triggerModifiers: { [unowned self] in self.triggerModifiers[$0] ?? [] },
            quickEdit: { [unowned self] in self.quickEditPlan }
        )
        self.coordinator = coordinator
        return coordinator
    }

    /// Waits until every screenshot file that was started has been saved or has failed.
    func settle(sourceLocation: SourceLocation = #_sourceLocation) async {
        guard let coordinator else { return }
        await waitUntil(sourceLocation: sourceLocation) { coordinator.pendingSaves == 0 }
    }
}

/// Polls until `condition` holds, so a test can wait for work that runs on another task.
///
/// The limit only decides how long a test that is wrong takes to fail; one that is right returns
/// as soon as the condition holds. It is long because the tests of the suite share one main
/// actor: another test can hold it for seconds, and the work that is waited for does not get its
/// turn until it lets go, so a short limit ends the wait before that work has even started.
@MainActor
private func waitUntil(
    sourceLocation: SourceLocation = #_sourceLocation, _ condition: () -> Bool
) async {
    let deadline = ContinuousClock.now + .seconds(30)
    while !condition() {
        guard ContinuousClock.now < deadline else {
            // Let tests release their gates and join any tasks even on failure.
            Issue.record(
                "Timed out waiting for the capture coordinator", sourceLocation: sourceLocation)
            return
        }
        try? await Task.sleep(for: .milliseconds(2))
    }
}

@MainActor
@Suite("CaptureCoordinator", MainActorWorkload())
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
        let png = try #require(harness.savedPNGs.first)
        let saved = try TestPNG.decode(png.data())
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

    @Test("with the clipboard copy off, the screenshot is still flashed, shown, recorded and saved")
    func clipboardCopyOff() async {
        let harness = Harness()
        harness.copiesToClipboard = false

        await harness.makeCoordinator().captureFullScreen()
        await harness.settle()

        #expect(harness.log.all == ["capture(1)", "flash(1)", "thumbnail(1)", "save"])
        #expect(harness.copiedShots.isEmpty)
        #expect(harness.copiedPNGs.isEmpty)
        #expect(harness.savedPNGs.count == 1)
        #expect(harness.recorded.count == 1)
    }

    @Test("the clipboard copy is asked for each delivery, not only when the coordinator is made")
    func clipboardCopyAskedEachDelivery() async {
        let harness = Harness()
        let coordinator = harness.makeCoordinator()
        harness.copiesToClipboard = false

        await coordinator.captureFullScreen()
        await harness.settle()
        harness.copiesToClipboard = true
        await coordinator.captureFullScreen()
        await harness.settle()

        #expect(harness.copiedShots.count == 1)
        #expect(harness.savedPNGs.count == 2)
        #expect(harness.log.count("clipboard") == 1)
    }

    @Test("a save failure with the clipboard copy off does not say the clipboard has the image")
    func saveFailureWithoutClipboard() async {
        let harness = Harness()
        harness.copiesToClipboard = false
        harness.save = { _ in
            .failure(
                SaveFailure(
                    folder: URL(fileURLWithPath: "/Users/tester/Shots", isDirectory: true),
                    underlying: CocoaError(.fileWriteNoPermission)))
        }

        await harness.makeCoordinator().captureFullScreen()
        await harness.settle()

        #expect(harness.saveFailureClipboard == [false])
    }

    @Test("a recent failure with the clipboard copy off does not say the clipboard has the image")
    func recentFailureWithoutClipboard() {
        let harness = Harness()
        harness.copiesToClipboard = false
        let coordinator = harness.makeCoordinator()

        coordinator.reportRecentFailure(SomeFailure())

        #expect(harness.recentFailureClipboard == [false])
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

    @Test("a click on the thumbnail opens the editor with the screenshot of that thumbnail")
    func thumbnailOpensTheEditor() async throws {
        let harness = Harness()

        await harness.makeCoordinator().captureFullScreen()
        await harness.settle()
        let request = try #require(harness.thumbnails.first)
        // Nothing opens by itself.
        #expect(harness.editedShots.isEmpty)

        request.onEdit()

        #expect(harness.editedShots.count == 1)
        #expect(harness.editedShots.first?.image === harness.shot.image)
    }

    @Test("each thumbnail opens the editor with its own screenshot")
    func eachThumbnailOpensItsOwn() async throws {
        let harness = Harness()
        let coordinator = harness.makeCoordinator()

        await coordinator.captureFullScreen()
        await harness.settle()
        let second = Shot(image: TestImages.redBlue(width: 30, height: 20), scale: 1)
        harness.capture = { _ in second }
        await coordinator.captureFullScreen()
        await harness.settle()
        #expect(harness.thumbnails.count == 2)

        harness.thumbnails[0].onEdit()
        #expect(harness.editedShots.count == 1)
        #expect(harness.editedShots[0].image === harness.shot.image)

        harness.thumbnails[1].onEdit()
        #expect(harness.editedShots.count == 2)
        #expect(harness.editedShots[1].image === second.image)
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

    @Test("a failed save can finish after the test harness has gone away")
    func lateSaveFailure() async {
        let gate = Gate()
        weak var owner: Harness?
        let coordinator: CaptureCoordinator
        let log: EventLog
        do {
            let harness = Harness()
            owner = harness
            log = harness.log
            harness.save = { _ in
                await gate.wait()
                return .failure(
                    SaveFailure(
                        folder: FileManager.default.temporaryDirectory.appendingPathComponent(
                            "Shots"),
                        underlying: SomeFailure()))
            }
            coordinator = harness.makeCoordinator()
            await coordinator.captureFullScreen()
        }

        #expect(owner == nil)
        #expect(coordinator.pendingSaves == 1)
        gate.open()
        await waitUntil { coordinator.pendingSaves == 0 }
        #expect(log.count("alert.saveFailed(Shots)") == 1)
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

    @Test("a capture that macOS refuses is a lack of the permission: the user is guided")
    func captureRefused() async {
        let harness = Harness()
        harness.capture = { _ in throw refusal }

        await harness.makeCoordinator().captureFullScreen()

        // The alert of a capture that finds the permission missing, and not the alert of a
        // failure that says what the system said in its own words.
        #expect(harness.log.all == ["alert.permission"])
        #expect(harness.permission.requests == 1)
        #expect(harness.permission.settingsOpened == 0)
        #expect(harness.copiedShots.isEmpty)
    }

    @Test("choosing System Settings in the alert after a refused capture opens it, with the guide")
    func refusedCaptureOpensSettings() async {
        let harness = Harness()
        harness.userOpensSettings = true
        let log = harness.log
        // The permission was read as there, which is why the capture was tried.
        harness.guide = PermissionGuideLink(isAvailable: { true }, begin: { log.add("guide") })
        harness.capture = { _ in throw refusal }

        await harness.makeCoordinator().captureFullScreen()

        #expect(harness.log.all == ["alert.permission", "guide"])
        #expect(harness.permission.settingsOpened == 1)
    }

    @Test("an error of another kind is still a failure, and no guide starts")
    func otherErrorsAreFailures() async {
        let harness = Harness()
        harness.userOpensSettings = true
        let log = harness.log
        harness.guide = PermissionGuideLink(isAvailable: { true }, begin: { log.add("guide") })
        // The same number in another domain, and another error of the same domain.
        for error in [
            NSError(domain: NSCocoaErrorDomain, code: -3801),
            NSError(domain: SCStreamErrorDomain, code: -3802),
        ] {
            harness.capture = { _ in throw error }
            await harness.makeCoordinator().captureFullScreen()
        }

        #expect(harness.log.count("alert.permission") == 0)
        #expect(harness.log.all.count == 2)
        #expect(harness.log.all.allSatisfy { $0.hasPrefix("alert.failure") })
        #expect(harness.permission.settingsOpened == 0)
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

    @Test("the coordinator says it is capturing from the press until the capture is done")
    func isCapturingWhileBusy() async {
        let harness = Harness()
        let gate = Gate()
        let log = harness.log
        let shot = harness.shot
        harness.capture = { id in
            log.add("capture(\(id))")
            await gate.wait()
            return shot
        }
        let coordinator = harness.makeCoordinator()
        #expect(!coordinator.isCapturing)

        let first = Task { await coordinator.captureFullScreen() }
        await waitUntil { log.count("capture(1)") == 1 }
        #expect(coordinator.isCapturing)

        gate.open()
        await first.value
        #expect(!coordinator.isCapturing)
        await harness.settle()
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
        harness.onSaveFailureShown = { [weak harness] _ in
            notesWhenTheAlertOpened = harness?.savedFileNotes ?? []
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

    @Test("only one alert about a screenshot that does not open is on screen at a time")
    func oneEditAlertAtATime() {
        let harness = Harness()
        let coordinator = harness.makeCoordinator()
        harness.onEditFailureShown = { error in
            if (error as? NumberedFailure)?.number == 1 {
                coordinator.reportEditFailure(NumberedFailure(number: 2))
            }
        }

        coordinator.reportEditFailure(NumberedFailure(number: 1))
        #expect(harness.log.all == ["alert.editFailed(NumberedFailure(number: 1))"])

        coordinator.reportEditFailure(NumberedFailure(number: 3))
        #expect(
            harness.log.all == [
                "alert.editFailed(NumberedFailure(number: 1))",
                "alert.editFailed(NumberedFailure(number: 3))",
            ])
    }

    @Test("only one alert about a screenshot that does not pin is on screen at a time")
    func onePinAlertAtATime() {
        let harness = Harness()
        let coordinator = harness.makeCoordinator()
        harness.onPinFailureShown = { error in
            if (error as? NumberedFailure)?.number == 1 {
                coordinator.reportPinFailure(NumberedFailure(number: 2))
            }
        }

        coordinator.reportPinFailure(NumberedFailure(number: 1))
        #expect(harness.log.all == ["alert.pinFailed(NumberedFailure(number: 1))"])

        coordinator.reportPinFailure(NumberedFailure(number: 3))
        #expect(
            harness.log.all == [
                "alert.pinFailed(NumberedFailure(number: 1))",
                "alert.pinFailed(NumberedFailure(number: 3))",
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

/// The region and window flows: from the key press to the clipboard, with the selection session
/// replaced by what the test says the user does.
@MainActor
@Suite("CaptureCoordinator, region and window", MainActorWorkload())
struct SelectionCaptureTests {
    /// 4 × 2 points at two pixels to the point: the 8 × 4 pixel picture the harness captures,
    /// red on the left half and blue on the right half.
    private static let smallDisplay = DisplayInfo(
        id: 1, frame: CGRect(x: 0, y: 0, width: 4, height: 2))
    private static let secondSmallDisplay = DisplayInfo(
        id: 2, frame: CGRect(x: -4, y: 0, width: 4, height: 2))

    private let finder = WindowCandidate(
        windowID: 77, ownerPID: 500, appName: "Finder",
        frame: CGRect(x: 100, y: 100, width: 600, height: 400))

    /// The log without the captures of the frozen pictures, which run side by side and so come in
    /// any order.
    private func steps(_ harness: Harness) -> [String] {
        harness.log.all.filter { !$0.hasPrefix("capture(") }
    }

    private func start(_ mode: SelectionModel.Mode, _ coordinator: CaptureCoordinator) async {
        switch mode {
        case .region: await coordinator.captureRegion()
        case .window: await coordinator.captureWindow()
        }
    }

    @Test("each shortcut starts its own capture", arguments: ScreenshotCaptureKind.allCases)
    func captureByKind(kind: ScreenshotCaptureKind) async {
        let harness = Harness()

        await harness.makeCoordinator().capture(kind)
        await harness.settle()

        switch kind {
        case .region:
            #expect(harness.selections.map(\.mode) == [.region])
        case .window:
            #expect(harness.selections.map(\.mode) == [.window])
        case .fullScreen:
            // Nothing is chosen: the display under the mouse is captured and flashes.
            #expect(harness.selections.isEmpty)
            #expect(harness.log.all.contains("flash(1)"))
            #expect(harness.copiedShots.count == 1)
        case .scroll:
            // The area is chosen like a region, on an overlay that says what it is for.
            #expect(harness.selections.map(\.mode) == [.region])
            #expect(harness.selections.map(\.purpose) == [.scrollingCapture])
        }
    }

    @Test("a region and a window are chosen for a screenshot, not for a scrolling capture")
    func screenshotPurpose() async {
        let harness = Harness()
        let coordinator = harness.makeCoordinator()

        await coordinator.captureRegion()
        await coordinator.captureWindow()

        #expect(harness.selections.map(\.purpose) == [.screenshot, .screenshot])
    }

    // MARK: Region

    @Test("a region is cut from the frozen picture, copied and shown, with no flash")
    func regionCompletes() async throws {
        let harness = Harness()
        harness.displays = [Self.smallDisplay]
        harness.selection = { _, displays, _ in
            .region(display: displays[0].info, rect: CGRect(x: 0, y: 0, width: 2, height: 2))
        }

        await harness.makeCoordinator().captureRegion()
        await harness.settle()

        #expect(
            harness.log.all == [
                "windows", "dismissThumbnail", "capture(1)", "selection(region)", "clipboard",
                "thumbnail(1)", "save",
            ])
        // The left half of the picture is red: 2 × 2 points are 4 × 4 pixels of it.
        let copied = try #require(harness.copiedShots.first)
        #expect(copied.image.width == 4)
        #expect(copied.image.height == 4)
        #expect(copied.scale == 2)
        let pixels = RenderedImage(copied.image)
        #expect(pixels.pixel(column: 0, row: 0).red == 255)
        #expect(pixels.pixel(column: 3, row: 3).red == 255)
        #expect(pixels.pixel(column: 3, row: 3).blue == 0)
    }

    @Test("the right half of the picture is blue, so the crop is not shifted")
    func regionIsNotShifted() async throws {
        let harness = Harness()
        harness.displays = [Self.smallDisplay]
        harness.selection = { _, displays, _ in
            .region(display: displays[0].info, rect: CGRect(x: 2, y: 0, width: 2, height: 2))
        }

        await harness.makeCoordinator().captureRegion()
        await harness.settle()

        let copied = try #require(harness.copiedShots.first)
        let pixels = RenderedImage(copied.image)
        #expect(pixels.pixel(column: 0, row: 0).blue == 255)
        #expect(pixels.pixel(column: 3, row: 3).blue == 255)
        #expect(pixels.pixel(column: 0, row: 0).red == 0)
    }

    @Test(
        "the thumbnail, the record and the file get the same cut, and the thumbnail is on the mouse's display"
    )
    func regionOutputs() async throws {
        let harness = Harness()
        harness.displays = [Self.smallDisplay, Self.secondSmallDisplay]
        harness.selection = { [unowned harness] _, displays, _ in
            // The user ends the drag with the mouse on the other display.
            harness.mouse = CGPoint(x: -2, y: 1)
            return .region(
                display: displays[0].info, rect: CGRect(x: 0, y: 0, width: 2, height: 2))
        }

        await harness.makeCoordinator().captureRegion()
        await harness.settle()

        let copied = try #require(harness.copiedShots.first)
        let request = try #require(harness.thumbnails.first)
        #expect(request.displayID == 2)
        #expect(request.shot.image === copied.image)
        #expect(request.png === harness.copiedPNGs.first)
        #expect(harness.recorded.count == 1)
        #expect(harness.recorded.first?.shot.image === copied.image)
        #expect(harness.recorded.first?.png === harness.copiedPNGs.first)
        #expect(harness.savedPNGs.first === harness.copiedPNGs.first)
    }

    @Test("the session is started with every display frozen, and the windows listed before that")
    func regionSession() async throws {
        let harness = Harness()
        harness.windows = [finder]
        let coordinator = harness.makeCoordinator()

        await coordinator.captureRegion()

        let request = try #require(harness.selections.first)
        #expect(harness.selections.count == 1)
        #expect(request.mode == .region)
        #expect(request.displays.map(\.id).sorted() == [1, 2])
        #expect(request.displays.allSatisfy { $0.shot.image === harness.shot.image })
        #expect(request.displays.first { $0.id == 2 }?.frame == harness.displays[1].frame)
        // A window can be picked from a region session: a click on the one the mouse rests on.
        #expect(request.candidates == [finder])
        #expect(harness.log.count("windows") == 1)
        let log = harness.log.all
        let listed = try #require(log.firstIndex(of: "windows"))
        let firstPicture = try #require(log.firstIndex { $0.hasPrefix("capture(") })
        #expect(listed < firstPicture)
    }

    @Test("a session for a scrolling capture is given the windows too: it can be switched")
    func scrollSessionGetsTheWindows() async throws {
        let harness = Harness()
        harness.windows = [finder]
        harness.keptWindows = [41]

        await harness.makeCoordinator().captureScroll()

        let request = try #require(harness.selections.first)
        #expect(request.purpose == .scrollingCapture)
        #expect(request.switching != nil)
        #expect(request.candidates == [finder])
        #expect(harness.keptForWindowList == [[41]])
    }

    @Test("the previous thumbnail is put away before the pictures are taken")
    func thumbnailIsDismissedFirst() async {
        let harness = Harness()

        await harness.makeCoordinator().captureRegion()

        #expect(Array(harness.log.all.prefix(2)) == ["windows", "dismissThumbnail"])
        #expect(harness.log.all.last == "selection(region)")
    }

    @Test("giving up leaves everything as it was: no clipboard, no thumbnail, no record, no alert")
    func cancelled() async {
        let harness = Harness()
        let coordinator = harness.makeCoordinator()

        await coordinator.captureRegion()
        await harness.settle()

        #expect(steps(harness) == ["windows", "dismissThumbnail", "selection(region)"])
        #expect(harness.copiedShots.isEmpty)
        #expect(harness.thumbnails.isEmpty)
        #expect(harness.recorded.isEmpty)
        #expect(harness.savedPNGs.isEmpty)
    }

    @Test("a region on a display that was not frozen is reported and copies nothing")
    func regionOnUnknownDisplay() async {
        let harness = Harness()
        harness.selection = { _, _, _ in
            .region(
                display: DisplayInfo(id: 99, frame: CGRect(x: 0, y: 0, width: 4, height: 2)),
                rect: CGRect(x: 0, y: 0, width: 2, height: 2))
        }

        await harness.makeCoordinator().captureRegion()
        await harness.settle()

        #expect(
            steps(harness) == [
                "windows", "dismissThumbnail", "selection(region)",
                "alert.failure(displayNotFound)",
            ])
        #expect(harness.copiedShots.isEmpty)
    }

    @Test("a region whose copy fails is reported, and nothing is shown or recorded")
    func regionCopyFails() async {
        let harness = Harness()
        harness.displays = [Self.smallDisplay]
        harness.selection = { _, displays, _ in
            .region(display: displays[0].info, rect: CGRect(x: 0, y: 0, width: 2, height: 2))
        }
        harness.clipboardError = ClipboardWriter.Failure.writeFailed

        await harness.makeCoordinator().captureRegion()
        await harness.settle()

        #expect(
            steps(harness) == [
                "windows", "dismissThumbnail", "selection(region)", "clipboard",
                "alert.failure(writeFailed)",
            ])
        #expect(harness.thumbnails.isEmpty)
        #expect(harness.recorded.isEmpty)
    }

    // MARK: Pins

    /// What the user sees, with the pins: they step aside before the pictures are taken, and come
    /// back as soon as the session is over (F-105).
    @Test("the pins step aside for a region session, and come back when it has ended")
    func pinsStepAsideForARegion() async {
        let harness = Harness()
        harness.displays = [Self.smallDisplay]
        harness.selection = { _, displays, _ in
            .region(display: displays[0].info, rect: CGRect(x: 0, y: 0, width: 2, height: 2))
        }

        await harness.makeCoordinator().captureRegion()
        await harness.settle()

        #expect(
            harness.logWithPins.all == [
                "windows", "dismissThumbnail", "hidePins", "capture(1)", "selection(region)",
                "restorePins",
                "clipboard", "thumbnail(1)", "save",
            ])
    }

    @Test("the pins come back when the user gives up")
    func pinsComeBackWhenCancelled() async {
        let harness = Harness()
        harness.displays = [Self.smallDisplay]

        await harness.makeCoordinator().captureRegion()

        #expect(
            harness.logWithPins.all == [
                "windows", "dismissThumbnail", "hidePins", "capture(1)", "selection(region)",
                "restorePins",
            ])
    }

    @Test("the pins come back before the alert of a picture that could not be taken")
    func pinsComeBackWhenTheFreezeFails() async {
        let harness = Harness()
        harness.displays = [Self.smallDisplay]
        harness.capture = { _ in throw SomeFailure() }

        await harness.makeCoordinator().captureRegion()

        #expect(
            harness.logWithPins.all == [
                "windows", "dismissThumbnail", "hidePins", "restorePins",
                "alert.failure(SomeFailure())",
            ])
    }

    @Test("the pins are back before the window is captured")
    func pinsAreBackBeforeTheWindowIsCaptured() async {
        let harness = Harness()
        harness.displays = [Self.smallDisplay]
        harness.windows = [finder]
        let candidate = finder
        harness.selection = { _, _, _ in .window(candidate) }

        await harness.makeCoordinator().captureWindow()
        await harness.settle()

        #expect(
            harness.logWithPins.all == [
                "windows", "dismissThumbnail", "hidePins", "capture(1)", "selection(window)",
                "restorePins", "captureWindow(77)", "clipboard", "thumbnail(1)", "save",
            ])
    }

    @Test("the pins are back, once, before the alert about a region that cannot be cut")
    func pinsAreBackBeforeAnAlertAboutTheRegion() async throws {
        let harness = Harness()
        harness.displays = [Self.smallDisplay]
        harness.selection = { _, _, _ in
            .region(
                display: DisplayInfo(id: 99, frame: CGRect(x: 0, y: 0, width: 4, height: 2)),
                rect: CGRect(x: 0, y: 0, width: 2, height: 2))
        }

        await harness.makeCoordinator().captureRegion()

        let all = harness.logWithPins.all
        #expect(harness.logWithPins.count("restorePins") == 1)
        let restored = try #require(all.firstIndex(of: "restorePins"))
        let alerted = try #require(all.firstIndex(of: "alert.failure(displayNotFound)"))
        #expect(restored < alerted)
    }

    @Test("a full-screen capture leaves the pins alone: the engine does not take the app's windows")
    func fullScreenLeavesThePins() async {
        let harness = Harness()

        await harness.makeCoordinator().captureFullScreen()
        await harness.settle()

        #expect(
            harness.logWithPins.all == [
                "capture(1)", "clipboard", "flash(1)", "thumbnail(1)", "save",
            ])
    }

    @Test("without the permission nothing is hidden: there is no session")
    func pinsStayWithoutPermission() async {
        let harness = Harness(granted: false)

        await harness.makeCoordinator().captureRegion()

        #expect(harness.logWithPins.count("hidePins") == 0)
        #expect(harness.logWithPins.count("restorePins") == 0)
    }

    // MARK: Editor windows

    /// The engine leaves out every window of the app: the flash, the thumbnail, the overlay. The
    /// editor is the one the user may want a picture of, so the coordinator says which editor
    /// windows are on screen and the engine keeps them (L4, 2026-11-24: with an editor open, a
    /// capture could not show it).
    @Test("a full-screen capture asks the engine to keep the editor windows")
    func fullScreenKeepsEditors() async {
        let harness = Harness()
        harness.keptWindows = [41, 42]

        await harness.makeCoordinator().captureFullScreen()

        #expect(harness.keptForDisplays == [[41, 42]])
    }

    @Test("a region capture keeps them in the picture of every display")
    func regionKeepsEditors() async {
        let harness = Harness()
        harness.keptWindows = [41]

        await harness.makeCoordinator().captureRegion()

        #expect(harness.keptForDisplays == [[41], [41]])
    }

    @Test("a window capture lists them as candidates, and keeps them in the frozen pictures")
    func windowCaptureKeepsEditors() async {
        let harness = Harness()
        harness.keptWindows = [41, 42]

        await harness.makeCoordinator().captureWindow()

        #expect(harness.keptForWindowList == [[41, 42]])
        #expect(harness.keptForDisplays == [[41, 42], [41, 42]])
    }

    @Test("the editor windows are looked up for each capture, not once")
    func editorsAreLookedUpEachTime() async {
        let harness = Harness()
        let coordinator = harness.makeCoordinator()

        harness.keptWindows = [41]
        await coordinator.captureFullScreen()
        harness.keptWindows = [42, 43]
        await coordinator.captureFullScreen()
        harness.keptWindows = []
        await coordinator.captureFullScreen()

        #expect(harness.keptForDisplays == [[41], [42, 43], []])
    }

    // MARK: Window

    @Test("a window session gets the windows that were listed, before the pictures are taken")
    func windowSession() async throws {
        let harness = Harness()
        harness.windows = [finder]

        await harness.makeCoordinator().captureWindow()

        let request = try #require(harness.selections.first)
        #expect(request.mode == .window)
        #expect(request.candidates == [finder])
        #expect(request.displays.map(\.id).sorted() == [1, 2])
        let log = harness.log.all
        let listed = try #require(log.firstIndex(of: "windows"))
        let firstPicture = try #require(log.firstIndex { $0.hasPrefix("capture(") })
        #expect(listed < firstPicture)
    }

    @Test("a clicked window is captured by the system, copied and shown, with no flash")
    func windowCompletes() async throws {
        let harness = Harness()
        harness.windows = [finder]
        let candidate = finder
        harness.selection = { _, _, _ in .window(candidate) }

        await harness.makeCoordinator().captureWindow()
        await harness.settle()

        #expect(
            steps(harness) == [
                "windows", "dismissThumbnail", "selection(window)", "captureWindow(77)",
                "clipboard", "thumbnail(1)", "save",
            ])
        // What the system captured goes on as it is: it is not cut from the frozen picture.
        let copied = try #require(harness.copiedShots.first)
        #expect(copied.image === harness.shot.image)
        let request = try #require(harness.thumbnails.first)
        #expect(request.shot.image === harness.shot.image)
        #expect(harness.recorded.count == 1)
        #expect(harness.savedPNGs.first === harness.copiedPNGs.first)
    }

    @Test(
        "a window joined with its title strip is cut from the frozen picture, not captured by the system"
    )
    func joinedWindowIsCut() async throws {
        let harness = Harness()
        harness.displays = [Self.smallDisplay]
        // The left half of the picture, which is red, as the window and its strip.
        let joined = WindowCandidate(
            windowID: 77, ownerPID: 500, appName: "Safari",
            frame: CGRect(x: 0, y: 0, width: 2, height: 2), companionIDs: [78])
        harness.selection = { _, _, _ in .window(joined) }

        await harness.makeCoordinator().captureWindow()
        await harness.settle()

        // The system captures one window at a time, so it is not asked.
        #expect(
            steps(harness) == [
                "windows", "dismissThumbnail", "selection(window)", "clipboard", "thumbnail(1)",
                "save",
            ])
        let copied = try #require(harness.copiedShots.first)
        #expect(copied.image.width == 4)
        #expect(copied.image.height == 4)
        #expect(copied.scale == 2)
        let pixels = RenderedImage(copied.image)
        #expect(pixels.pixel(column: 0, row: 0).red == 255)
        #expect(pixels.pixel(column: 3, row: 3).blue == 0)
    }

    @Test(
        "a joined window that no single display holds is captured by the system, without the strip")
    func joinedWindowOnTwoDisplays() async throws {
        let harness = Harness()
        harness.displays = [Self.smallDisplay, Self.secondSmallDisplay]
        // Across the edge between the two displays: no single frozen picture holds it.
        let joined = WindowCandidate(
            windowID: 77, ownerPID: 500, appName: "Safari",
            frame: CGRect(x: -2, y: 0, width: 4, height: 2), companionIDs: [78])
        harness.selection = { _, _, _ in .window(joined) }

        await harness.makeCoordinator().captureWindow()
        await harness.settle()

        #expect(steps(harness).contains("captureWindow(77)"))
        let copied = try #require(harness.copiedShots.first)
        #expect(copied.image === harness.shot.image)
    }

    @Test("a window that is gone when it is clicked is reported, and nothing is copied")
    func windowGone() async {
        let harness = Harness()
        let candidate = finder
        harness.selection = { _, _, _ in .window(candidate) }
        harness.captureWindow = { _ in throw CaptureEngine.Failure.windowNotFound }

        await harness.makeCoordinator().captureWindow()
        await harness.settle()

        #expect(
            steps(harness) == [
                "windows", "dismissThumbnail", "selection(window)",
                "alert.failure(windowNotFound)",
            ])
        #expect(harness.copiedShots.isEmpty)
        #expect(harness.thumbnails.isEmpty)
        #expect(harness.recorded.isEmpty)
    }

    @Test("a window capture that fails for another reason is reported with its own error")
    func windowCaptureFails() async {
        let harness = Harness()
        let candidate = finder
        harness.selection = { _, _, _ in .window(candidate) }
        harness.captureWindow = { _ in throw SomeFailure() }

        await harness.makeCoordinator().captureWindow()

        #expect(steps(harness).last == "alert.failure(SomeFailure())")
        #expect(harness.copiedShots.isEmpty)
    }

    @Test("a window that macOS refuses to capture is a lack of the permission: the user is guided")
    func windowCaptureRefused() async {
        let harness = Harness()
        let candidate = finder
        harness.selection = { _, _, _ in .window(candidate) }
        harness.captureWindow = { _ in throw refusal }

        await harness.makeCoordinator().captureWindow()

        #expect(steps(harness).last == "alert.permission")
        #expect(!harness.log.all.contains { $0.hasPrefix("alert.failure") })
        #expect(harness.copiedShots.isEmpty)
    }

    @Test("a window whose copy fails is reported, and nothing is shown or recorded")
    func windowCopyFails() async {
        let harness = Harness()
        let candidate = finder
        harness.selection = { _, _, _ in .window(candidate) }
        harness.clipboardError = ClipboardWriter.Failure.writeFailed

        await harness.makeCoordinator().captureWindow()
        await harness.settle()

        #expect(
            steps(harness) == [
                "windows", "dismissThumbnail", "selection(window)", "captureWindow(77)",
                "clipboard", "alert.failure(writeFailed)",
            ])
        #expect(harness.thumbnails.isEmpty)
        #expect(harness.recorded.isEmpty)
    }

    // MARK: Window picked in a region session

    @Test("the windows get 80 milliseconds to look as they do when this app is not in front")
    func settleTime() {
        #expect(CaptureCoordinator.settleTime == .milliseconds(80))
    }

    @Test("a window picked in a region session is captured by the system after the wait")
    func regionWindowIsCapturedAfterTheWait() async throws {
        let harness = Harness()
        harness.windows = [finder]
        let candidate = finder
        harness.selection = { _, _, _ in .window(candidate) }

        await harness.makeCoordinator().captureRegion()
        await harness.settle()

        // The session handed the front back as it ended, and the window still shows the look it
        // had with this app in front: it is captured when the other apps have settled.
        #expect(
            steps(harness) == [
                "windows", "dismissThumbnail", "selection(region)", "settle", "captureWindow(77)",
                "clipboard", "thumbnail(1)", "save",
            ])
        let copied = try #require(harness.copiedShots.first)
        #expect(copied.image === harness.shot.image)
        #expect(harness.recorded.count == 1)
    }

    @Test("the pins are back before a window picked in a region session is captured")
    func pinsAreBackBeforeTheWait() async {
        let harness = Harness()
        harness.displays = [Self.smallDisplay]
        harness.windows = [finder]
        let candidate = finder
        harness.selection = { _, _, _ in .window(candidate) }

        await harness.makeCoordinator().captureRegion()
        await harness.settle()

        #expect(
            harness.logWithPins.all == [
                "windows", "dismissThumbnail", "hidePins", "capture(1)", "selection(region)",
                "restorePins", "settle", "captureWindow(77)", "clipboard", "thumbnail(1)", "save",
            ])
    }

    @Test("a window picked after a switch from a scrolling capture is captured the same way")
    func scrollSessionWindowIsCapturedAfterTheWait() async {
        let harness = Harness()
        harness.windows = [finder]
        let candidate = finder
        harness.selection = { _, _, _ in .window(candidate) }

        await harness.makeCoordinator().captureScroll()
        await harness.settle()

        #expect(
            steps(harness) == [
                "windows", "dismissThumbnail", "selection(region)", "settle", "captureWindow(77)",
                "clipboard", "thumbnail(1)", "save",
            ])
    }

    @Test("a joined window picked in a region session is cut from the frozen picture, no wait")
    func regionJoinedWindowIsCutWithoutTheWait() async throws {
        let harness = Harness()
        harness.displays = [Self.smallDisplay]
        let joined = WindowCandidate(
            windowID: 77, ownerPID: 500, appName: "Safari",
            frame: CGRect(x: 0, y: 0, width: 2, height: 2), companionIDs: [78])
        harness.selection = { _, _, _ in .window(joined) }

        await harness.makeCoordinator().captureRegion()
        await harness.settle()

        #expect(
            steps(harness) == [
                "windows", "dismissThumbnail", "selection(region)", "clipboard", "thumbnail(1)",
                "save",
            ])
        let copied = try #require(harness.copiedShots.first)
        #expect(copied.image.width == 4)
    }

    @Test("a window that is gone when it is clicked in a region session is reported")
    func regionWindowGone() async {
        let harness = Harness()
        let candidate = finder
        harness.selection = { _, _, _ in .window(candidate) }
        harness.captureWindow = { _ in throw CaptureEngine.Failure.windowNotFound }

        await harness.makeCoordinator().captureRegion()
        await harness.settle()

        #expect(
            steps(harness) == [
                "windows", "dismissThumbnail", "selection(region)", "settle",
                "alert.failure(windowNotFound)",
            ])
        #expect(harness.copiedShots.isEmpty)
        #expect(harness.thumbnails.isEmpty)
    }

    @Test("a region that is chosen in a region session is cut at once, with no wait")
    func regionIsCutWithoutTheWait() async {
        let harness = Harness()
        harness.displays = [Self.smallDisplay]
        harness.selection = { _, displays, _ in
            .region(display: displays[0].info, rect: CGRect(x: 0, y: 0, width: 2, height: 2))
        }

        await harness.makeCoordinator().captureRegion()
        await harness.settle()

        #expect(!harness.log.all.contains("settle"))
    }

    // MARK: Both

    @Test(
        "without permission there is no session: the user is guided and nothing is captured",
        arguments: [SelectionModel.Mode.region, .window])
    func permissionDenied(mode: SelectionModel.Mode) async {
        let harness = Harness(granted: false)

        await start(mode, harness.makeCoordinator())

        #expect(harness.log.all == ["alert.permission"])
        #expect(harness.permission.requests == 1)
        #expect(harness.selections.isEmpty)
    }

    @Test(
        "permission is checked again before every session",
        arguments: [SelectionModel.Mode.region, .window])
    func permissionIsRechecked(mode: SelectionModel.Mode) async {
        let harness = Harness(granted: true)
        let coordinator = harness.makeCoordinator()

        await start(mode, coordinator)
        harness.permission.setGranted(false)
        await start(mode, coordinator)

        #expect(harness.selections.count == 1)
        #expect(harness.log.count("alert.permission") == 1)
    }

    @Test(
        "a picture that cannot be taken is reported, and no session starts",
        arguments: [SelectionModel.Mode.region, .window])
    func freezeFails(mode: SelectionModel.Mode) async {
        let harness = Harness()
        harness.capture = { id in
            if id == 2 { throw SomeFailure() }
            return Shot(image: TestImages.redBlue(width: 8, height: 4), scale: 2)
        }

        await start(mode, harness.makeCoordinator())

        #expect(harness.selections.isEmpty)
        #expect(harness.copiedShots.isEmpty)
        #expect(steps(harness).last == "alert.failure(SomeFailure())")
    }

    @Test(
        "a picture that macOS refuses is a lack of the permission: the user is guided, and no session starts",
        arguments: [SelectionModel.Mode.region, .window])
    func freezeRefused(mode: SelectionModel.Mode) async {
        let harness = Harness()
        harness.capture = { _ in throw refusal }

        await start(mode, harness.makeCoordinator())

        #expect(harness.selections.isEmpty)
        #expect(steps(harness).last == "alert.permission")
        #expect(!harness.log.all.contains { $0.hasPrefix("alert.failure") })
        #expect(harness.permission.requests == 1)
    }

    @Test(
        "with no display there is nothing to freeze, and the user is told",
        arguments: [SelectionModel.Mode.region, .window])
    func noDisplays(mode: SelectionModel.Mode) async {
        let harness = Harness()
        harness.displays = []

        await start(mode, harness.makeCoordinator())

        #expect(harness.selections.isEmpty)
        #expect(steps(harness).last == "alert.failure(displayNotFound)")
    }

    @Test("a press of any capture shortcut while a session is on screen is ignored")
    func busyDuringTheSession() async {
        let harness = Harness()
        let gate = Gate()
        harness.selection = { _, _, _ in
            await gate.wait()
            return .cancelled
        }
        let coordinator = harness.makeCoordinator()
        let log = harness.log

        let first = Task { await coordinator.captureRegion() }
        await waitUntil { log.count("selection(region)") == 1 }
        await coordinator.captureRegion()
        await coordinator.captureWindow()
        await coordinator.captureFullScreen()

        // Nothing else started: neither a second session, nor a window session, nor a capture
        // of the display under the mouse, whose picture would have the same name.
        #expect(log.count("selection(region)") == 1)
        #expect(log.count("selection(window)") == 0)
        #expect(log.count("dismissThumbnail") == 1)
        #expect(log.count("capture(1)") == 1)
        #expect(log.count("flash(1)") == 0)

        gate.open()
        await first.value
    }

    @Test("the next session starts after one that was given up, and after one that failed")
    func readyAgain() async {
        let harness = Harness()
        let coordinator = harness.makeCoordinator()

        await coordinator.captureRegion()
        harness.capture = { _ in throw SomeFailure() }
        await coordinator.captureWindow()
        harness.capture = { [shot = harness.shot] _ in shot }
        await coordinator.captureWindow()

        #expect(harness.selections.map(\.mode) == [.region, .window])
    }

    // MARK: Alerts during the session

    @Test("an alert that is due during the session waits until it is over, and then appears once")
    func alertsWaitForTheSession() async throws {
        let harness = Harness()
        harness.displays = [Self.smallDisplay]
        let coordinator = harness.makeCoordinator()
        let log = harness.log
        let failure = SaveFailure(
            folder: URL(fileURLWithPath: "/Users/tester/Shots", isDirectory: true),
            underlying: SomeFailure())
        var duringTheSession: [String] = []
        harness.selection = { _, displays, _ in
            coordinator.reportSaveFailure(failure)
            coordinator.reportDragFailure(SomeFailure())
            coordinator.reportTrashFailure(URL(fileURLWithPath: "/tmp/A.png"), SomeFailure())
            coordinator.reportEditFailure(SomeFailure())
            coordinator.reportPinFailure(SomeFailure())
            duringTheSession = log.all
            return .region(display: displays[0].info, rect: CGRect(x: 0, y: 0, width: 2, height: 2))
        }

        await coordinator.captureRegion()
        await harness.settle()

        #expect(!duringTheSession.contains { $0.hasPrefix("alert.") })
        let all = log.all
        let thumbnail = try #require(all.firstIndex(of: "thumbnail(1)"))
        let alerts = all.enumerated().filter { $0.element.hasPrefix("alert.") }
        #expect(
            alerts.map(\.element) == [
                "alert.saveFailed(Shots)", "alert.dragFailed(SomeFailure())",
                "alert.trashFailed(A.png)", "alert.editFailed(SomeFailure())",
                "alert.pinFailed(SomeFailure())",
            ])
        // After the clipboard and the thumbnail: the alerts are modal and wait for the user.
        #expect(alerts.allSatisfy { $0.offset > thumbnail })
    }

    @Test("an alert that is due during a session that is given up appears after it")
    func alertsAfterACancel() async {
        let harness = Harness()
        let coordinator = harness.makeCoordinator()
        let log = harness.log
        var duringTheSession: [String] = []
        harness.selection = { _, _, _ in
            coordinator.reportDragFailure(SomeFailure())
            coordinator.reportDragFailure(SomeFailure())
            duringTheSession = log.all
            return .cancelled
        }

        await coordinator.captureWindow()

        #expect(!duringTheSession.contains { $0.hasPrefix("alert.") })
        // Each failure is shown once, one after the other.
        #expect(log.count("alert.dragFailed(SomeFailure())") == 2)
        #expect(log.all.last == "alert.dragFailed(SomeFailure())")
    }

    @Test("an alert after a session is not held back")
    func alertsAreImmediateOutsideASession() async {
        let harness = Harness()
        let coordinator = harness.makeCoordinator()
        await coordinator.captureRegion()

        coordinator.reportDragFailure(SomeFailure())

        #expect(harness.log.all.last == "alert.dragFailed(SomeFailure())")
    }
}

/// The coordinator and a scrolling capture (F-101). What the scroll session does with the
/// pictures is in `ScrollSessionTests`; here the session is replaced by what the test says its
/// outcome is.
@MainActor
@Suite("CaptureCoordinator, scrolling", MainActorWorkload())
struct ScrollCaptureTests {
    /// 4 × 2 points at two pixels to the point: the 8 × 4 pixel picture the harness captures,
    /// red on the left half and blue on the right half.
    private static let smallDisplay = DisplayInfo(
        id: 1, frame: CGRect(x: 0, y: 0, width: 4, height: 2))
    private static let secondSmallDisplay = DisplayInfo(
        id: 2, frame: CGRect(x: -4, y: 0, width: 4, height: 2))
    /// The left half of the small display, which is red.
    private static let area = CGRect(x: 0, y: 0, width: 2, height: 2)

    /// The long picture of a finished capture: a page much taller than the area.
    private static func longShot() -> Shot {
        Shot(image: TestImages.redBlue(width: 4, height: 40), scale: 2)
    }

    private static func finished(
        _ shot: Shot, isIncomplete: Bool = false, reachedLimit: Bool = false
    ) -> ScrollOutcome {
        .finished(
            ScrollCapture(shot: shot, isIncomplete: isIncomplete, reachedLimit: reachedLimit))
    }

    /// A harness on the small display, whose user drags out the left half of it.
    private func makeHarness(granted: Bool = true) -> Harness {
        let harness = Harness(granted: granted)
        harness.displays = [Self.smallDisplay]
        harness.selection = { _, displays, _ in
            .scrollRegion(display: displays[0].info, rect: Self.area)
        }
        return harness
    }

    // MARK: Delivery

    @Test("a finished capture is copied, shown and saved like a screenshot, and does not flash")
    func completes() async throws {
        let harness = makeHarness()
        let long = Self.longShot()
        harness.scrolling = { _ in Self.finished(long) }

        await harness.makeCoordinator().captureScroll()
        await harness.settle()

        #expect(
            harness.log.all == [
                "windows", "dismissThumbnail", "capture(1)", "selection(region)", "scroll",
                "clipboard",
                "thumbnail(1)", "save",
            ])
        // The long picture goes everywhere, with the one encoding.
        #expect(harness.copiedShots.first?.image === long.image)
        #expect(harness.thumbnails.first?.shot.image === long.image)
        #expect(harness.recorded.first?.shot.image === long.image)
        #expect(harness.thumbnails.first?.png === harness.copiedPNGs.first)
        #expect(harness.recorded.first?.png === harness.copiedPNGs.first)
        #expect(harness.savedPNGs.first === harness.copiedPNGs.first)
    }

    @Test("the thumbnail is on the display the mouse is on, not on the display of the area")
    func thumbnailOnTheMouseDisplay() async {
        let harness = makeHarness()
        harness.displays = [Self.smallDisplay, Self.secondSmallDisplay]
        harness.scrolling = { [unowned harness] _ in
            // The user is done with the mouse on the other display.
            harness.mouse = CGPoint(x: -2, y: 1)
            return Self.finished(Self.longShot())
        }

        await harness.makeCoordinator().captureScroll()
        await harness.settle()

        #expect(harness.thumbnails.map(\.displayID) == [2])
    }

    @Test("a capture that is incomplete, or at its limit, is delivered all the same")
    func incompleteIsDelivered() async {
        let harness = makeHarness()
        harness.scrolling = { _ in
            Self.finished(Self.longShot(), isIncomplete: true, reachedLimit: true)
        }

        await harness.makeCoordinator().captureScroll()
        await harness.settle()

        #expect(harness.copiedShots.count == 1)
        #expect(harness.thumbnails.count == 1)
        #expect(!harness.log.all.contains { $0.hasPrefix("alert.") })
    }

    @Test("a long picture whose copy fails is reported, and nothing is shown or recorded")
    func copyFails() async {
        let harness = makeHarness()
        harness.scrolling = { _ in Self.finished(Self.longShot()) }
        harness.clipboardError = ClipboardWriter.Failure.writeFailed

        await harness.makeCoordinator().captureScroll()
        await harness.settle()

        #expect(harness.log.all.last == "alert.failure(writeFailed)")
        #expect(harness.thumbnails.isEmpty)
        #expect(harness.recorded.isEmpty)
    }

    // MARK: The request

    @Test("the request carries the area cut from the frozen picture, as the user saw it")
    func requestHasTheFirstPicture() async throws {
        let harness = makeHarness()

        await harness.makeCoordinator().captureScroll()

        let request = try #require(harness.scrolls.first)
        #expect(harness.scrolls.count == 1)
        #expect(request.display == Self.smallDisplay)
        #expect(request.region == Self.area)
        // 2 × 2 points at two pixels to the point, from the red half.
        #expect(request.first.scale == 2)
        #expect(request.first.image.width == 4)
        #expect(request.first.image.height == 4)
        let pixels = RenderedImage(request.first.image)
        #expect(pixels.pixel(column: 0, row: 0).red == 255)
        #expect(pixels.pixel(column: 3, row: 3).blue == 0)
    }

    @Test("the editor windows stay in the frozen pictures and in the pictures of the capture")
    func keepsEditors() async throws {
        let harness = makeHarness()
        harness.keptWindows = [41, 42]

        await harness.makeCoordinator().captureScroll()

        #expect(harness.keptForDisplays == [[41, 42]])
        #expect(try #require(harness.scrolls.first).keeping == [41, 42])
    }

    @Test("the area is a region on an overlay made for scrolling")
    func selectionIsARegion() async throws {
        let harness = makeHarness()

        await harness.makeCoordinator().captureScroll()

        let request = try #require(harness.selections.first)
        #expect(harness.selections.count == 1)
        #expect(request.mode == .region)
        #expect(request.purpose == .scrollingCapture)
        #expect(request.displays.map(\.id) == [1])
        // The windows are listed once, for Space can turn the session into a screenshot.
        #expect(harness.log.count("windows") == 1)
    }

    // MARK: Giving up

    @Test("giving up in the selection leaves everything as it was, and no capture starts")
    func cancelledInTheSelection() async {
        let harness = makeHarness()
        harness.selection = { _, _, _ in .cancelled }

        await harness.makeCoordinator().captureScroll()
        await harness.settle()

        #expect(
            harness.logWithPins.all == [
                "windows", "dismissThumbnail", "hidePins", "capture(1)", "selection(region)",
                "restorePins",
            ])
        #expect(harness.scrolls.isEmpty)
        #expect(harness.copiedShots.isEmpty)
        #expect(harness.thumbnails.isEmpty)
        #expect(harness.recorded.isEmpty)
        #expect(harness.savedPNGs.isEmpty)
    }

    @Test("giving up while scrolling leaves everything as it was")
    func cancelledWhileScrolling() async {
        let harness = makeHarness()
        harness.scrolling = { _ in .cancelled }

        await harness.makeCoordinator().captureScroll()
        await harness.settle()

        #expect(
            harness.logWithPins.all == [
                "windows", "dismissThumbnail", "hidePins", "capture(1)", "selection(region)",
                "scroll",
                "restorePins",
            ])
        #expect(harness.copiedShots.isEmpty)
        #expect(harness.thumbnails.isEmpty)
        #expect(harness.recorded.isEmpty)
        #expect(harness.savedPNGs.isEmpty)
    }

    // MARK: Choosing again

    @Test("Reselect chooses the area again over a new picture of the screen, with the pins away")
    func reselect() async {
        let harness = makeHarness()
        var answers: [ScrollOutcome] = [.reselect, .reselect, Self.finished(Self.longShot())]
        harness.scrolling = { _ in answers.removeFirst() }

        await harness.makeCoordinator().captureScroll()
        await harness.settle()

        #expect(
            harness.logWithPins.all == [
                "windows", "dismissThumbnail", "hidePins",
                "capture(1)", "selection(region)", "scroll",
                "capture(1)", "selection(region)", "scroll",
                "capture(1)", "selection(region)", "scroll",
                "restorePins", "clipboard", "thumbnail(1)", "save",
            ])
        #expect(harness.copiedShots.count == 1)
        #expect(harness.scrolls.count == 3)
    }

    @Test("giving up after Reselect leaves everything as it was")
    func reselectThenGiveUp() async {
        let harness = makeHarness()
        var chosen = 0
        harness.selection = { _, displays, _ in
            chosen += 1
            if chosen == 2 { return .cancelled }
            return .scrollRegion(display: displays[0].info, rect: Self.area)
        }
        harness.scrolling = { _ in .reselect }

        await harness.makeCoordinator().captureScroll()
        await harness.settle()

        #expect(
            harness.logWithPins.all == [
                "windows", "dismissThumbnail", "hidePins",
                "capture(1)", "selection(region)", "scroll",
                "capture(1)", "selection(region)",
                "restorePins",
            ])
        #expect(harness.copiedShots.isEmpty)
        #expect(harness.thumbnails.isEmpty)
    }

    @Test(
        "a picture that cannot be taken after Reselect brings the pins back once, before the alert")
    func reselectThenTheFreezeFails() async {
        let harness = makeHarness()
        let log = harness.log
        let shot = harness.shot
        harness.capture = { id in
            log.add("capture(\(id))")
            // The first picture is taken, the one for choosing again is not.
            if log.count("capture(\(id))") > 1 { throw SomeFailure() }
            return shot
        }
        harness.scrolling = { _ in .reselect }

        await harness.makeCoordinator().captureScroll()
        await harness.settle()

        #expect(
            harness.logWithPins.all == [
                "windows", "dismissThumbnail", "hidePins",
                "capture(1)", "selection(region)", "scroll",
                "capture(1)",
                "restorePins", "alert.failure(SomeFailure())",
            ])
        #expect(harness.scrolls.count == 1)
        #expect(harness.copiedShots.isEmpty)
    }

    // MARK: Failures

    @Test(
        "a capture that fails is reported once the pins are back, and copies nothing",
        arguments: [
            ScrollFailure.displayChanged, .areaUnusable, .captureKeepsFailing,
        ])
    func failed(failure: ScrollFailure) async {
        let harness = makeHarness()
        harness.scrolling = { _ in .failed(failure) }

        await harness.makeCoordinator().captureScroll()
        await harness.settle()

        #expect(
            harness.logWithPins.all == [
                "windows", "dismissThumbnail", "hidePins", "capture(1)", "selection(region)",
                "scroll",
                "restorePins", "alert.failure(\(failure))",
            ])
        #expect(harness.copiedShots.isEmpty)
        #expect(harness.thumbnails.isEmpty)
        #expect(harness.recorded.isEmpty)
    }

    @Test("a scrolling capture that macOS refuses is a lack of the permission: the user is guided")
    func refusedScroll() async {
        let harness = makeHarness()
        harness.scrolling = { _ in .failed(refusal) }

        await harness.makeCoordinator().captureScroll()

        #expect(harness.logWithPins.all.suffix(2) == ["restorePins", "alert.permission"])
        #expect(!harness.log.all.contains { $0.hasPrefix("alert.failure") })
        #expect(harness.copiedShots.isEmpty)
    }

    @Test("an error of the system is reported as it is")
    func systemErrorIsReported() async {
        let harness = makeHarness()
        harness.scrolling = { _ in .failed(SomeFailure()) }

        await harness.makeCoordinator().captureScroll()

        #expect(harness.log.all.last == "alert.failure(SomeFailure())")
    }

    @Test("a picture that cannot be taken is reported, and no session starts")
    func freezeFails() async {
        let harness = makeHarness()
        harness.capture = { _ in throw SomeFailure() }

        await harness.makeCoordinator().captureScroll()

        #expect(harness.selections.isEmpty)
        #expect(harness.scrolls.isEmpty)
        #expect(
            harness.logWithPins.all.suffix(2) == ["restorePins", "alert.failure(SomeFailure())"])
    }

    @Test("with no display there is nothing to freeze, and the user is told")
    func noDisplays() async {
        let harness = makeHarness()
        harness.displays = []

        await harness.makeCoordinator().captureScroll()

        #expect(harness.selections.isEmpty)
        #expect(harness.log.all.last == "alert.failure(displayNotFound)")
    }

    @Test("an area on a display that was not frozen is reported, and no capture starts")
    func unknownDisplay() async {
        let harness = makeHarness()
        harness.selection = { _, _, _ in
            .scrollRegion(
                display: DisplayInfo(id: 99, frame: CGRect(x: 0, y: 0, width: 4, height: 2)),
                rect: Self.area)
        }

        await harness.makeCoordinator().captureScroll()

        #expect(harness.scrolls.isEmpty)
        #expect(harness.log.all.last == "alert.failure(displayNotFound)")
    }

    @Test("an area with no pixels in the picture is reported as unusable, and nothing starts")
    func areaWithoutPixels() async {
        let harness = makeHarness()
        // Beyond the 4 × 2 points of the display, so that the cut of its picture has no pixel.
        harness.selection = { _, displays, _ in
            .scrollRegion(
                display: displays[0].info, rect: CGRect(x: 10, y: 10, width: 2, height: 2))
        }

        await harness.makeCoordinator().captureScroll()

        #expect(harness.scrolls.isEmpty)
        #expect(
            harness.logWithPins.all.suffix(2) == ["restorePins", "alert.failure(areaUnusable)"])
    }

    // MARK: Permission and busy

    @Test("without the permission there is no session: the user is guided, and the pins stay")
    func permissionDenied() async {
        let harness = makeHarness(granted: false)

        await harness.makeCoordinator().captureScroll()

        #expect(harness.logWithPins.all == ["alert.permission"])
        #expect(harness.permission.requests == 1)
        #expect(harness.selections.isEmpty)
    }

    @Test("permission is checked again before every capture")
    func permissionIsRechecked() async {
        let harness = makeHarness()
        let coordinator = harness.makeCoordinator()

        await coordinator.captureScroll()
        harness.permission.setGranted(false)
        await coordinator.captureScroll()

        #expect(harness.selections.count == 1)
        #expect(harness.log.count("alert.permission") == 1)
    }

    @Test("a press of any capture shortcut while the page is scrolled is ignored")
    func busyWhileScrolling() async {
        let harness = makeHarness()
        let gate = Gate()
        harness.scrolling = { _ in
            await gate.wait()
            return .cancelled
        }
        let coordinator = harness.makeCoordinator()
        let log = harness.log

        let first = Task { await coordinator.captureScroll() }
        await waitUntil { log.count("scroll") == 1 }
        // The presses are tasks of their own, counted when they return: a coordinator that let
        // one of them start a capture would hold it at the gate, and the test has to fail then
        // instead of waiting for the gate for ever.
        let returned = OSAllocatedUnfairLock(initialState: 0)
        let presses = [
            Task {
                await coordinator.captureScroll()
                returned.withLock { $0 += 1 }
            },
            Task {
                await coordinator.captureRegion()
                returned.withLock { $0 += 1 }
            },
            Task {
                await coordinator.captureWindow()
                returned.withLock { $0 += 1 }
            },
            Task {
                await coordinator.captureFullScreen()
                returned.withLock { $0 += 1 }
            },
        ]
        await waitUntil { returned.withLock { $0 } == presses.count }

        // Every press returned at once, and nothing else started: neither a second capture, nor
        // a selection for a screenshot, nor a picture of the display under the mouse.
        #expect(returned.withLock { $0 } == presses.count)
        #expect(log.count("selection(region)") == 1)
        #expect(log.count("selection(window)") == 0)
        #expect(log.count("scroll") == 1)
        #expect(log.count("dismissThumbnail") == 1)
        #expect(log.count("capture(1)") == 1)
        #expect(log.count("flash(1)") == 0)

        gate.open()
        await first.value
        for press in presses { await press.value }
    }

    @Test("the next capture starts after one that was given up, and after one that failed")
    func readyAgain() async {
        let harness = makeHarness()
        let coordinator = harness.makeCoordinator()

        await coordinator.captureScroll()
        harness.scrolling = { _ in .failed(ScrollFailure.displayChanged) }
        await coordinator.captureScroll()
        harness.scrolling = { _ in Self.finished(Self.longShot()) }
        await coordinator.captureScroll()
        await harness.settle()

        #expect(harness.scrolls.count == 3)
        #expect(harness.copiedShots.count == 1)
    }

    // MARK: Alerts during the capture

    @Test("an alert that is due while the page is scrolled waits until the capture is over")
    func alertsWait() async throws {
        let harness = makeHarness()
        let coordinator = harness.makeCoordinator()
        let log = harness.log
        let failure = SaveFailure(
            folder: URL(fileURLWithPath: "/Users/tester/Shots", isDirectory: true),
            underlying: SomeFailure())
        var duringTheCapture: [String] = []
        harness.scrolling = { _ in
            coordinator.reportSaveFailure(failure)
            coordinator.reportDragFailure(SomeFailure())
            duringTheCapture = log.all
            return Self.finished(Self.longShot())
        }

        await coordinator.captureScroll()
        await harness.settle()

        #expect(!duringTheCapture.contains { $0.hasPrefix("alert.") })
        let all = log.all
        let thumbnail = try #require(all.firstIndex(of: "thumbnail(1)"))
        let alerts = all.enumerated().filter { $0.element.hasPrefix("alert.") }
        #expect(
            alerts.map(\.element) == ["alert.saveFailed(Shots)", "alert.dragFailed(SomeFailure())"])
        // After the clipboard and the thumbnail: the alerts are modal and wait for the user.
        #expect(alerts.allSatisfy { $0.offset > thumbnail })
    }

    @Test("an alert that is due while the page is scrolled and the user gives up appears after it")
    func alertsAfterAGiveUp() async {
        let harness = makeHarness()
        let coordinator = harness.makeCoordinator()
        let log = harness.log
        var duringTheCapture: [String] = []
        harness.scrolling = { _ in
            coordinator.reportDragFailure(SomeFailure())
            duringTheCapture = log.all
            return .cancelled
        }

        await coordinator.captureScroll()

        #expect(!duringTheCapture.contains { $0.hasPrefix("alert.") })
        #expect(log.all.last == "alert.dragFailed(SomeFailure())")
    }

    // MARK: Switching between a screenshot and a scrolling capture (F-012)

    @Test("the capture shortcut starts a session for a screenshot that the user can switch")
    func captureSessionCanBeSwitched() async {
        let harness = makeHarness()

        await harness.makeCoordinator().captureRegion()

        #expect(harness.selections.map(\.purpose) == [.screenshot])
        // With the modifiers of the shortcut of the region capture.
        #expect(
            harness.selections.map(\.switching) == [
                PurposeSwitching(modifiers: [.control, .option])
            ])
    }

    @Test("the scrolling shortcut starts a session for scrolling that the user can switch")
    func scrollingSessionCanBeSwitched() async {
        let harness = makeHarness()

        await harness.makeCoordinator().captureScroll()

        #expect(harness.selections.map(\.purpose) == [.scrollingCapture])
        // With the modifiers of the shortcut of the scrolling capture, not of the other one.
        #expect(
            harness.selections.map(\.switching) == [
                PurposeSwitching(modifiers: [.command, .option])
            ])
    }

    @Test("a window session is never offered a switch")
    func windowSessionCannotBeSwitched() async {
        let harness = makeHarness()

        await harness.makeCoordinator().captureWindow()

        #expect(harness.selections.map(\.switching) == [nil])
    }

    @Test("a session switched to scrolling goes on to scroll the area, and the pins stay away")
    func switchedToScrolling() async throws {
        let harness = makeHarness()
        let long = Self.longShot()
        harness.scrolling = { _ in Self.finished(long) }

        await harness.makeCoordinator().captureRegion()
        await harness.settle()

        #expect(
            harness.logWithPins.all == [
                "windows", "dismissThumbnail", "hidePins", "capture(1)", "selection(region)",
                "scroll",
                "restorePins", "clipboard", "thumbnail(1)", "save",
            ])
        #expect(harness.copiedShots.first?.image === long.image)
        #expect(harness.scrolls.count == 1)
        #expect(try #require(harness.scrolls.first).region == Self.area)
    }

    @Test("a session switched to a screenshot cuts the area from the picture, and the pins return")
    func switchedToAScreenshot() async throws {
        let harness = makeHarness()
        harness.selection = { _, displays, _ in
            .region(display: displays[0].info, rect: Self.area)
        }

        await harness.makeCoordinator().captureScroll()
        await harness.settle()

        #expect(
            harness.logWithPins.all == [
                "windows", "dismissThumbnail", "hidePins", "capture(1)", "selection(region)",
                "restorePins",
                "clipboard", "thumbnail(1)", "save",
            ])
        #expect(harness.scrolls.isEmpty)
        // 2 × 2 points at two pixels to the point, from the red half: no flash, no scrolling.
        let copied = try #require(harness.copiedShots.first)
        #expect(copied.scale == 2)
        #expect(copied.image.width == 4)
        #expect(copied.image.height == 4)
        #expect(!harness.log.all.contains("flash(1)"))
    }

    @Test("a session switched to a screenshot and then given up leaves everything as it was")
    func switchedThenCancelled() async {
        let harness = makeHarness()
        harness.selection = { _, _, _ in .cancelled }

        await harness.makeCoordinator().captureScroll()

        #expect(harness.scrolls.isEmpty)
        #expect(harness.copiedShots.isEmpty)
        #expect(harness.logWithPins.all.suffix(2) == ["selection(region)", "restorePins"])
    }

    @Test("after Reselect the session is for scrolling and is not offered a switch")
    func reselectIsForScrollingOnly() async {
        let harness = makeHarness()
        var answers: [ScrollOutcome] = [.reselect, Self.finished(Self.longShot())]
        harness.scrolling = { _ in answers.removeFirst() }

        // Started as a screenshot, which the user switched to scrolling.
        await harness.makeCoordinator().captureRegion()

        #expect(harness.selections.map(\.purpose) == [.screenshot, .scrollingCapture])
        #expect(
            harness.selections.map(\.switching) == [
                PurposeSwitching(modifiers: [.control, .option]), nil,
            ])
    }

    @Test("Reselect after the scrolling shortcut is for scrolling only too")
    func reselectAfterTheScrollingShortcut() async {
        let harness = makeHarness()
        var answers: [ScrollOutcome] = [.reselect, .reselect, Self.finished(Self.longShot())]
        harness.scrolling = { _ in answers.removeFirst() }

        await harness.makeCoordinator().captureScroll()

        #expect(harness.selections.map(\.purpose) == Array(repeating: .scrollingCapture, count: 3))
        #expect(
            harness.selections.map(\.switching) == [
                PurposeSwitching(modifiers: [.command, .option]), nil, nil,
            ])
    }
}

/// Editing a selection in place, as far as the coordinator is concerned: what it asks the session
/// for, and what it makes of what comes back (M10.5, F-014).
@MainActor
@Suite("CaptureCoordinator, editing in place", MainActorWorkload())
struct QuickEditCaptureTests {
    /// 4 × 2 points at two pixels to the point: the 8 × 4 pixel picture the harness captures,
    /// red on the left half and blue on the right half.
    private static let smallDisplay = DisplayInfo(
        id: 1, frame: CGRect(x: 0, y: 0, width: 4, height: 2))
    private static let secondSmallDisplay = DisplayInfo(
        id: 2, frame: CGRect(x: -4, y: 0, width: 4, height: 2))

    private static func plan() -> QuickEditPlan {
        QuickEditPlan(memory: nil, visibleFrame: { _ in nil })
    }

    /// A harness on the small display, with the setting for editing in place on.
    private func makeHarness(on: Bool = true) -> Harness {
        let harness = Harness()
        harness.displays = [Self.smallDisplay]
        harness.mouse = CGPoint(x: 1, y: 1)
        if on { harness.quickEditPlan = Self.plan() }
        return harness
    }

    /// A filled green rectangle between two corners, in the points of the picture of the display.
    private static func fill(from start: CGPoint, to end: CGPoint) -> Annotation {
        Annotation(
            id: 1, kind: .rectangle, start: start, end: end,
            style: AnnotationStyle(color: .green, isFilled: true))
    }

    // MARK: What the session is asked for

    @Test("with the setting off, no session is given a plan, which is how it always was")
    func settingOff() async {
        let harness = makeHarness(on: false)
        let coordinator = harness.makeCoordinator()

        await coordinator.captureRegion()
        await coordinator.captureScroll()
        await coordinator.captureWindow()

        #expect(harness.selections.count == 3)
        #expect(harness.selections.allSatisfy { $0.quickEdit == nil })
    }

    @Test("with it on, a region session is given the plan, and the plan is not for one display")
    func regionIsGivenThePlan() async throws {
        let harness = makeHarness()

        await harness.makeCoordinator().captureRegion()

        let request = try #require(harness.selections.first)
        let plan = try #require(request.quickEdit)
        #expect(plan.startsOn == nil)
        #expect(request.purpose == .screenshot)
    }

    @Test("a session for scrolling has the plan too: it may be switched to a screenshot")
    func scrollSessionIsGivenThePlan() async {
        let harness = makeHarness()

        await harness.makeCoordinator().captureScroll()

        #expect(harness.selections.map { $0.quickEdit != nil } == [true])
        #expect(harness.selections.map(\.purpose) == [.scrollingCapture])
    }

    @Test("a window session is given the plan too: a window is edited like a region")
    func windowIsGivenThePlan() async throws {
        let harness = makeHarness()

        await harness.makeCoordinator().captureWindow()

        let request = try #require(harness.selections.first)
        #expect(harness.selections.count == 1)
        #expect(request.mode == .window)
        let plan = try #require(request.quickEdit)
        // Not for one display: that is the full screen.
        #expect(plan.startsOn == nil)
    }

    @Test("the setting is read when each capture starts")
    func readAtTheStartOfEachCapture() async {
        let harness = makeHarness(on: false)
        let coordinator = harness.makeCoordinator()

        await coordinator.captureRegion()
        harness.quickEditPlan = Self.plan()
        await coordinator.captureRegion()
        harness.quickEditPlan = nil
        await coordinator.captureRegion()

        #expect(harness.selections.map { $0.quickEdit != nil } == [false, true, false])
    }

    @Test("a plan that is given for a screenshot is not given again after Reselect")
    func reselectGoesOnWithoutThePlan() async {
        let harness = makeHarness()
        harness.selection = { _, displays, _ in
            .scrollRegion(display: displays[0].info, rect: CGRect(x: 0, y: 0, width: 2, height: 2))
        }
        var answers: [ScrollOutcome] = [
            .reselect,
            .finished(
                ScrollCapture(
                    shot: Shot(image: TestImages.redBlue(width: 4, height: 40), scale: 2),
                    isIncomplete: false, reachedLimit: false)),
        ]
        harness.scrolling = { _ in answers.removeFirst() }

        await harness.makeCoordinator().captureRegion()

        #expect(harness.selections.map { $0.quickEdit != nil } == [true, false])
        #expect(harness.selections.map(\.purpose) == [.screenshot, .scrollingCapture])
    }

    // MARK: A full screen

    @Test("a full screen with it off is taken at once, as it always was, with no session")
    func fullScreenOff() async {
        let harness = makeHarness(on: false)

        await harness.makeCoordinator().captureFullScreen()
        await harness.settle()

        #expect(harness.selections.isEmpty)
        #expect(harness.log.all == ["capture(1)", "clipboard", "flash(1)", "thumbnail(1)", "save"])
    }

    @Test(
        "a full screen with it on is a session for a screenshot that starts on the mouse's display")
    func fullScreenIsASession() async throws {
        let harness = makeHarness()
        harness.displays = [Self.smallDisplay, Self.secondSmallDisplay]
        harness.mouse = CGPoint(x: -2, y: 1)

        await harness.makeCoordinator().captureFullScreen()

        let request = try #require(harness.selections.first)
        #expect(harness.selections.count == 1)
        #expect(request.mode == .region)
        #expect(request.purpose == .screenshot)
        // Nothing to switch to, and no window to point at: the whole display is the selection.
        #expect(request.switching == nil)
        #expect(request.candidates.isEmpty)
        #expect(request.displays.map(\.id) == [1, 2])
        #expect(request.quickEdit?.startsOn == 2)
        // The windows are not listed for it.
        #expect(!harness.log.all.contains("windows"))
    }

    @Test("without the permission a full screen asks for nothing, with the setting on too")
    func fullScreenWithoutPermission() async {
        let harness = Harness(granted: false)
        harness.displays = [Self.smallDisplay]
        harness.mouse = CGPoint(x: 1, y: 1)
        harness.quickEditPlan = Self.plan()

        await harness.makeCoordinator().captureFullScreen()

        #expect(harness.selections.isEmpty)
        #expect(harness.copiedShots.isEmpty)
    }

    @Test("what is taken from a full screen is shown as a region is, with no flash")
    func fullScreenIsDeliveredWithoutAFlash() async throws {
        let harness = makeHarness()
        harness.selection = { _, displays, _ in
            .region(display: displays[0].info, rect: CGRect(x: 0, y: 0, width: 4, height: 2))
        }

        await harness.makeCoordinator().captureFullScreen()
        await harness.settle()

        let steps = harness.log.all.filter { !$0.hasPrefix("capture(") }
        #expect(
            steps == ["dismissThumbnail", "selection(region)", "clipboard", "thumbnail(1)", "save"])
        let copied = try #require(harness.copiedShots.first)
        #expect(copied.image.width == 8)
        #expect(copied.image.height == 4)
        #expect(copied.scale == 2)
    }

    @Test("giving up a full screen leaves everything as it was, and the pins come back")
    func fullScreenCancelled() async {
        let harness = makeHarness()

        await harness.makeCoordinator().captureFullScreen()
        await harness.settle()

        #expect(harness.copiedShots.isEmpty)
        #expect(harness.thumbnails.isEmpty)
        #expect(harness.recorded.isEmpty)
        #expect(harness.logWithPins.all.suffix(2) == ["selection(region)", "restorePins"])
    }

    // MARK: A window

    private let finder = WindowCandidate(
        windowID: 77, ownerPID: 500, appName: "Finder",
        frame: CGRect(x: 0, y: 0, width: 2, height: 1))

    @Test("a window that came out of the editing untouched waits for the other apps first")
    func windowAfterTheEditingWaits() async throws {
        let harness = makeHarness()
        harness.windows = [finder]
        let candidate = finder
        harness.selection = { _, _, _ in .window(candidate) }

        await harness.makeCoordinator().captureWindow()
        await harness.settle()

        // The session gave the front back as it ended, so the window is captured when the windows
        // of the other apps look as they did.
        let steps = harness.log.all.filter { !$0.hasPrefix("capture(") }
        #expect(
            steps == [
                "windows", "dismissThumbnail", "selection(window)", "settle", "captureWindow(77)",
                "clipboard", "thumbnail(1)", "save",
            ])
        let copied = try #require(harness.copiedShots.first)
        #expect(copied.image === harness.shot.image)
    }

    @Test("with the setting off a window is captured at once, as it always was")
    func windowWithTheSettingOffDoesNotWait() async {
        let harness = makeHarness(on: false)
        harness.windows = [finder]
        let candidate = finder
        harness.selection = { _, _, _ in .window(candidate) }

        await harness.makeCoordinator().captureWindow()
        await harness.settle()

        #expect(!harness.log.all.contains("settle"))
        #expect(harness.log.all.contains("captureWindow(77)"))
    }

    /// The picture of a window of 40 × 20 points at one pixel to the point: blue, with the corner
    /// at the bottom left cut off by the rounding of the window, which is transparent.
    private static func windowPicture() -> Shot {
        Shot(
            image: TestImages.solid(
                width: 40, height: 20, red: 0, green: 0, blue: 1,
                clear: CGRect(x: 0, y: 0, width: 4, height: 4)),
            scale: 1)
    }

    @Test("a window that was edited is its own picture, cut and drawn on, not the screen under it")
    func editedWindowIsRendered() async throws {
        let harness = makeHarness()
        harness.windows = [finder]
        let candidate = finder
        let picture = Self.windowPicture()
        // The right three quarters of the window, with a rectangle in the points of the window,
        // not of the selection.
        harness.selection = { _, _, _ in
            .editedWindow(
                WindowEdit(
                    window: candidate, shot: picture,
                    rect: CGRect(x: 10, y: 0, width: 30, height: 20),
                    annotations: [Self.fill(from: CGPoint(x: 20, y: 6), to: CGPoint(x: 30, y: 14))])
            )
        }

        await harness.makeCoordinator().captureWindow()
        await harness.settle()

        // The window is not captured again, and the other apps are not waited for: what the user
        // edited is the picture that was taken when the window was picked.
        #expect(!harness.log.all.contains("settle"))
        #expect(!harness.log.all.contains("captureWindow(77)"))
        let copied = try #require(harness.copiedShots.first)
        #expect(copied.image.width == 30)
        #expect(copied.image.height == 20)
        #expect(copied.scale == 1)
        let pixels = RenderedImage(copied.image)
        // Where nothing is drawn the picture is the window's, which is blue; the screen under it
        // is red on its left half.
        let plain = pixels.pixel(column: 2, row: 2)
        #expect(plain.blue == 255)
        #expect(plain.red < 50)
        // Where the rectangle is, it is green: 20 across the window is 10 across the selection.
        let drawn = pixels.pixel(column: 15, row: 10)
        #expect(drawn.green > 150)
        #expect(drawn.blue < 150)
    }

    @Test("what is cut from a window keeps its density and the transparency of its corners")
    func editedWindowKeepsItsDensityAndCorners() async throws {
        let harness = makeHarness()
        harness.windows = [finder]
        let candidate = finder
        // 40 × 20 points at two pixels to the point, with the bottom left corner of 4 × 4 pixels
        // cut off.
        let picture = Shot(
            image: TestImages.solid(
                width: 80, height: 40, red: 0, green: 0, blue: 1,
                clear: CGRect(x: 0, y: 0, width: 4, height: 4)),
            scale: 2)
        harness.selection = { _, _, _ in
            .editedWindow(
                WindowEdit(
                    window: candidate, shot: picture,
                    rect: CGRect(x: 0, y: 0, width: 20, height: 20),
                    annotations: [Self.fill(from: CGPoint(x: 5, y: 5), to: CGPoint(x: 10, y: 10))]))
        }

        await harness.makeCoordinator().captureWindow()
        await harness.settle()

        let copied = try #require(harness.copiedShots.first)
        #expect(copied.image.width == 40)
        #expect(copied.image.height == 40)
        #expect(copied.scale == 2)
        let pixels = RenderedImage(copied.image)
        #expect(pixels.pixel(column: 1, row: 38).isEmpty)
        #expect(pixels.pixel(column: 30, row: 5).blue == 255)
    }

    @Test("a window that was edited is copied, shown and saved like a region, and does not flash")
    func editedWindowIsDelivered() async throws {
        let harness = makeHarness()
        harness.windows = [finder]
        let candidate = finder
        let picture = Self.windowPicture()
        harness.selection = { _, _, _ in
            .editedWindow(
                WindowEdit(
                    window: candidate, shot: picture,
                    rect: CGRect(x: 0, y: 0, width: 20, height: 20), annotations: []))
        }

        await harness.makeCoordinator().captureWindow()
        await harness.settle()

        let steps = harness.log.all.filter { !$0.hasPrefix("capture(") }
        #expect(
            steps == [
                "windows", "dismissThumbnail", "selection(window)", "clipboard", "thumbnail(1)",
                "save",
            ])
        let copied = try #require(harness.copiedShots.first)
        #expect(copied.image.width == 20)
        let request = try #require(harness.thumbnails.first)
        #expect(request.shot.image === copied.image)
        #expect(harness.recorded.first?.shot.image === copied.image)
        #expect(harness.savedPNGs.first === harness.copiedPNGs.first)
    }

    @Test("a window that was edited and is not in its picture is reported, and nothing is copied")
    func editedWindowOutsideItsPicture() async {
        let harness = makeHarness()
        harness.windows = [finder]
        let candidate = finder
        let picture = Self.windowPicture()
        harness.selection = { _, _, _ in
            .editedWindow(
                WindowEdit(
                    window: candidate, shot: picture,
                    rect: CGRect(x: 100, y: 100, width: 10, height: 10), annotations: []))
        }

        await harness.makeCoordinator().captureWindow()
        await harness.settle()

        #expect(harness.log.all.contains("alert.failure(windowNotFound)"))
        #expect(harness.copiedShots.isEmpty)
        #expect(harness.thumbnails.isEmpty)
    }

    // MARK: The picture of a window that is picked

    /// The plan that the session was given, for the closure that takes the picture of a window.
    private func windowPictureStep(of harness: Harness) async throws
        -> @MainActor (WindowCandidate) async -> Shot?
    {
        await harness.makeCoordinator().captureWindow()
        return try #require(harness.selections.last?.quickEdit).windowPicture
    }

    @Test("the picture of a window that is picked is the one the system gives, of the window alone")
    func windowPictureIsTakenByTheSystem() async throws {
        let harness = makeHarness()
        harness.windows = [finder]
        let step = try await windowPictureStep(of: harness)

        let picture = await step(finder)

        #expect(picture?.image === harness.shot.image)
        #expect(harness.log.all.contains("captureWindow(77)"))
    }

    @Test("a window whose picture the system does not give has no picture, and the session knows")
    func windowPictureCannotBeTaken() async throws {
        let harness = makeHarness()
        harness.windows = [finder]
        harness.captureWindow = { _ in throw CaptureEngine.Failure.windowNotFound }
        let step = try await windowPictureStep(of: harness)

        let picture = await step(finder)

        #expect(picture == nil)
    }

    @Test("the picture of a joined window is cut from the frozen picture, which the system lacks")
    func joinedWindowPictureIsCut() async throws {
        let harness = makeHarness()
        let joined = WindowCandidate(
            windowID: 77, ownerPID: 500, appName: "Safari",
            frame: CGRect(x: 0, y: 0, width: 2, height: 2), companionIDs: [78])
        let step = try await windowPictureStep(of: harness)

        let picture = try #require(await step(joined))

        // The left half of the picture, which is red, as the window and its strip.
        #expect(picture.image.width == 4)
        #expect(picture.image.height == 4)
        #expect(picture.scale == 2)
        #expect(RenderedImage(picture.image).pixel(column: 0, row: 0).red == 255)
        #expect(!harness.log.all.contains("captureWindow(77)"))
    }

    @Test("the picture of a joined window that no single display holds is the system's")
    func joinedWindowPictureOnTwoDisplays() async throws {
        let harness = makeHarness()
        harness.displays = [Self.smallDisplay, Self.secondSmallDisplay]
        let joined = WindowCandidate(
            windowID: 77, ownerPID: 500, appName: "Safari",
            frame: CGRect(x: -2, y: 0, width: 4, height: 2), companionIDs: [78])
        let step = try await windowPictureStep(of: harness)

        let picture = await step(joined)

        #expect(picture?.image === harness.shot.image)
        #expect(harness.log.all.contains("captureWindow(77)"))
    }

    @Test("a window that is gone by the time it is confirmed is reported, after the wait")
    func windowGoneAfterTheEditing() async {
        let harness = makeHarness()
        harness.windows = [finder]
        let candidate = finder
        harness.selection = { _, _, _ in .window(candidate) }
        harness.captureWindow = { _ in throw CaptureEngine.Failure.windowNotFound }

        await harness.makeCoordinator().captureWindow()
        await harness.settle()

        let steps = harness.log.all.filter { !$0.hasPrefix("capture(") }
        #expect(
            steps == [
                "windows", "dismissThumbnail", "selection(window)", "settle",
                "alert.failure(windowNotFound)",
            ])
        #expect(harness.copiedShots.isEmpty)
    }

    // MARK: What the user edited

    @Test("an edited selection is the cut of the picture with the annotations on it")
    func editedIsRendered() async throws {
        let harness = makeHarness()
        // A display of 40 × 20 points at one pixel to the point, red on the left half and blue
        // on the right half.
        harness.displays = [DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 40, height: 20))]
        harness.capture = { _ in Shot(image: TestImages.redBlue(width: 40, height: 20), scale: 1) }
        // The selection is the right half. The annotation is on the right half of that, in the
        // points of the display, not of the selection.
        harness.selection = { _, displays, _ in
            .edited(
                display: displays[0].info, rect: CGRect(x: 20, y: 0, width: 20, height: 20),
                annotations: [Self.fill(from: CGPoint(x: 30, y: 6), to: CGPoint(x: 40, y: 14))],
                watermark: .standard)
        }

        await harness.makeCoordinator().captureRegion()
        await harness.settle()

        let copied = try #require(harness.copiedShots.first)
        #expect(copied.image.width == 20)
        #expect(copied.image.height == 20)
        #expect(copied.scale == 1)
        let pixels = RenderedImage(copied.image)
        // Where nothing is drawn the picture is as it was.
        let left = pixels.pixel(column: 1, row: 10)
        #expect(left.blue == 255)
        #expect(left.green < 50)
        let above = pixels.pixel(column: 15, row: 1)
        #expect(above.blue == 255)
        #expect(above.green < 50)
        // Where the rectangle is, it is green.
        let drawn = pixels.pixel(column: 15, row: 10)
        #expect(drawn.green > 150)
        #expect(drawn.blue < 150)
    }

    @Test("an edited selection is in the global points of its display, which is not at the origin")
    func editedAwayFromTheOrigin() async throws {
        let harness = makeHarness()
        // A display of 40 × 20 points, 40 to the left of the main display and 10 up from its
        // bottom, so that its points are not the global ones.
        harness.displays = [DisplayInfo(id: 1, frame: CGRect(x: -40, y: 10, width: 40, height: 20))]
        harness.capture = { _ in Shot(image: TestImages.redBlue(width: 40, height: 20), scale: 1) }
        // The upper half of the display, which from the bottom of the space is y 20 to 30. The
        // annotation is in the upper half too, 2 to 6 points from the top of the display.
        harness.selection = { _, displays, _ in
            .edited(
                display: displays[0].info, rect: CGRect(x: -40, y: 20, width: 40, height: 10),
                annotations: [Self.fill(from: CGPoint(x: 10, y: 2), to: CGPoint(x: 20, y: 6))],
                watermark: .standard)
        }

        await harness.makeCoordinator().captureRegion()
        await harness.settle()

        let copied = try #require(harness.copiedShots.first)
        #expect(copied.image.width == 40)
        #expect(copied.image.height == 10)
        let pixels = RenderedImage(copied.image)
        let drawn = pixels.pixel(column: 15, row: 4)
        #expect(drawn.green > 150)
        let beside = pixels.pixel(column: 30, row: 4)
        #expect(beside.blue == 255)
    }

    @Test("an edited selection is copied, shown and saved like a region, and does not flash")
    func editedIsDelivered() async throws {
        let harness = makeHarness()
        harness.selection = { _, displays, _ in
            .edited(
                display: displays[0].info, rect: CGRect(x: 0, y: 0, width: 2, height: 2),
                annotations: [Self.fill(from: CGPoint(x: 0, y: 0), to: CGPoint(x: 1, y: 1))],
                watermark: .standard)
        }

        await harness.makeCoordinator().captureRegion()
        await harness.settle()

        let steps = harness.log.all.filter { !$0.hasPrefix("capture(") }
        #expect(
            steps == [
                "windows", "dismissThumbnail", "selection(region)", "clipboard", "thumbnail(1)",
                "save",
            ])
        let copied = try #require(harness.copiedShots.first)
        let request = try #require(harness.thumbnails.first)
        #expect(request.shot.image === copied.image)
        #expect(harness.recorded.first?.shot.image === copied.image)
        #expect(harness.savedPNGs.first === harness.copiedPNGs.first)
    }

    @Test("an edited selection on a display that was not frozen is reported and copies nothing")
    func editedOnUnknownDisplay() async {
        let harness = makeHarness()
        harness.selection = { _, _, _ in
            .edited(
                display: DisplayInfo(id: 99, frame: CGRect(x: 0, y: 0, width: 4, height: 2)),
                rect: CGRect(x: 0, y: 0, width: 2, height: 2), annotations: [],
                watermark: .standard)
        }

        await harness.makeCoordinator().captureRegion()
        await harness.settle()

        #expect(harness.log.all.contains("alert.failure(displayNotFound)"))
        #expect(harness.copiedShots.isEmpty)
        #expect(harness.thumbnails.isEmpty)
    }

    // MARK: What the user pinned from the editing (M11.4)

    /// A display of 40 × 20 points at one pixel to the point, red on the left half and blue on
    /// the right half, which the selection of a pin is made on.
    private func pinHarness() -> Harness {
        let harness = makeHarness()
        harness.displays = [DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 40, height: 20))]
        harness.capture = { _ in Shot(image: TestImages.redBlue(width: 40, height: 20), scale: 1) }
        return harness
    }

    @Test("a pinned selection is the cut of the picture with the annotations, put where it was")
    func pinnedIsPutWhereItWas() async throws {
        let harness = pinHarness()
        // The right half, with the annotation on the right half of that, in the points of the
        // display, which are those of the picture. Where it is on the screen is the business of
        // the session, which says: the frame is not the selection.
        let frame = CGRect(x: 120, y: 80, width: 20, height: 20)
        harness.selection = { _, displays, _ in
            .pinned(
                PinnedEdit(
                    display: displays[0].info, shot: displays[0].shot,
                    rect: CGRect(x: 20, y: 0, width: 20, height: 20),
                    annotations: [Self.fill(from: CGPoint(x: 30, y: 6), to: CGPoint(x: 40, y: 14))],
                    frame: frame))
        }

        await harness.makeCoordinator().captureRegion()
        await harness.settle()

        let request = try #require(harness.pins.first)
        #expect(harness.pins.count == 1)
        #expect(request.arrival == .inPlace(frame))
        #expect(request.displayID == 1)
        #expect(request.capturedAt == harness.now)
        let shot = request.shot
        #expect(shot.image.width == 20)
        #expect(shot.image.height == 20)
        #expect(shot.scale == 1)
        let pixels = RenderedImage(shot.image)
        let plain = pixels.pixel(column: 1, row: 10)
        #expect(plain.blue == 255)
        #expect(plain.green < 50)
        let drawn = pixels.pixel(column: 15, row: 10)
        #expect(drawn.green > 150)
        #expect(drawn.blue < 150)
        // What a drag of the pin takes out is the picture that the pin shows.
        let decoded = try TestPNG.decode(request.png.data())
        #expect(decoded.width == 20)
        #expect(decoded.height == 20)
    }

    /// The center of a small cut carries a whole watermark; the exact middle pixel can be an
    /// anti-aliased glyph edge, so look at a small room around it.
    private func hasWhiteCenter(_ image: CGImage, at center: CGPoint) -> Bool {
        let pixels = RenderedImage(image)
        for dx in -3...3 {
            for dy in -3...3
            where pixels.pixel(column: Int(center.x) + dx, row: Int(center.y) + dy).isWhite {
                return true
            }
        }
        return false
    }

    @Test("an edited selection with only a watermark still delivers the watermark (M11.9)")
    func editedWatermarkOnly() async throws {
        let harness = makeHarness()
        harness.displays = [DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 40, height: 20))]
        harness.capture = { _ in Shot(image: TestImages.redBlue(width: 40, height: 20), scale: 1) }
        harness.selection = { _, displays, _ in
            .edited(
                display: displays[0].info, rect: CGRect(x: 0, y: 0, width: 40, height: 20),
                annotations: [],
                watermark: WatermarkSettings(text: "X", color: .white, opacity: 100))
        }

        await harness.makeCoordinator().captureRegion()
        await harness.settle()

        let copied = try #require(harness.copiedShots.first)
        #expect(hasWhiteCenter(copied.image, at: CGPoint(x: 20, y: 10)))
    }

    @Test("a pinned selection with only a watermark still shows the watermark (M11.9)")
    func pinnedWatermarkOnly() async throws {
        let harness = pinHarness()
        harness.displays = [DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 40, height: 20))]
        harness.capture = { _ in Shot(image: TestImages.redBlue(width: 40, height: 20), scale: 1) }
        let frame = CGRect(x: 0, y: 0, width: 40, height: 20)
        harness.selection = { _, displays, _ in
            .pinned(
                PinnedEdit(
                    display: displays[0].info, shot: displays[0].shot, rect: frame,
                    annotations: [],
                    frame: frame,
                    watermark: WatermarkSettings(text: "X", color: .white, opacity: 100)))
        }

        await harness.makeCoordinator().captureRegion()
        await harness.settle()

        let request = try #require(harness.pins.first)
        #expect(hasWhiteCenter(request.shot.image, at: CGPoint(x: 20, y: 10)))
    }

    @Test("a pin is not a screenshot: nothing is copied, flashed, shown, recorded or saved")
    func pinnedIsNotAScreenshot() async {
        let harness = pinHarness()
        harness.selection = { _, displays, _ in
            .pinned(
                PinnedEdit(
                    display: displays[0].info, shot: displays[0].shot,
                    rect: CGRect(x: 0, y: 0, width: 20, height: 20), annotations: [],
                    frame: CGRect(x: 0, y: 0, width: 20, height: 20)))
        }

        await harness.makeCoordinator().captureRegion()
        await harness.settle()

        let steps = harness.log.all.filter { !$0.hasPrefix("capture(") }
        #expect(steps == ["windows", "dismissThumbnail", "selection(region)", "pin"])
        // The pins that stepped aside for the selection are back before the new one is put.
        let withPins = harness.logWithPins.all.filter { !$0.hasPrefix("capture(") }
        #expect(
            withPins == [
                "windows", "dismissThumbnail", "hidePins", "selection(region)", "restorePins",
                "pin",
            ])
        #expect(harness.copiedShots.isEmpty)
        #expect(harness.copiedPNGs.isEmpty)
        #expect(harness.thumbnails.isEmpty)
        #expect(harness.recorded.isEmpty)
        #expect(harness.savedPNGs.isEmpty)
        #expect(harness.editedShots.isEmpty)
    }

    @Test("a window that was pinned is its own picture, cut and drawn on, put where it was shown")
    func pinnedWindow() async throws {
        let harness = makeHarness()
        harness.windows = [finder]
        let picture = Self.windowPicture()
        let frame = CGRect(x: 300, y: 200, width: 30, height: 20)
        harness.selection = { _, displays, _ in
            .pinned(
                PinnedEdit(
                    display: displays[0].info, shot: picture,
                    rect: CGRect(x: 10, y: 0, width: 30, height: 20),
                    annotations: [Self.fill(from: CGPoint(x: 20, y: 6), to: CGPoint(x: 30, y: 14))],
                    frame: frame))
        }

        await harness.makeCoordinator().captureWindow()
        await harness.settle()

        // The window is not captured again, and the other apps are not waited for: what the user
        // pinned is the picture that was taken when the window was picked.
        #expect(!harness.log.all.contains("settle"))
        #expect(!harness.log.all.contains("captureWindow(77)"))
        let request = try #require(harness.pins.first)
        #expect(request.arrival == .inPlace(frame))
        #expect(request.shot.image.width == 30)
        #expect(request.shot.image.height == 20)
        let pixels = RenderedImage(request.shot.image)
        #expect(pixels.pixel(column: 2, row: 2).blue == 255)
        #expect(pixels.pixel(column: 15, row: 10).green > 150)
    }

    @Test("a pinned selection that is not in its picture is reported, and nothing is pinned")
    func pinnedOutsideItsPicture() async {
        let harness = pinHarness()
        harness.selection = { _, displays, _ in
            .pinned(
                PinnedEdit(
                    display: displays[0].info, shot: displays[0].shot,
                    rect: CGRect(x: 100, y: 100, width: 10, height: 10), annotations: [],
                    frame: CGRect(x: 0, y: 0, width: 10, height: 10)))
        }

        await harness.makeCoordinator().captureRegion()
        await harness.settle()

        #expect(harness.log.all.contains("alert.failure(displayNotFound)"))
        #expect(harness.pins.isEmpty)
        #expect(harness.copiedShots.isEmpty)
    }

    @Test("a drag of a pin that fails is reported as the drag of a thumbnail is")
    func pinnedDragFailure() async throws {
        let harness = pinHarness()
        harness.selection = { _, displays, _ in
            .pinned(
                PinnedEdit(
                    display: displays[0].info, shot: displays[0].shot,
                    rect: CGRect(x: 0, y: 0, width: 20, height: 20), annotations: [],
                    frame: CGRect(x: 0, y: 0, width: 20, height: 20)))
        }
        await harness.makeCoordinator().captureRegion()
        await harness.settle()
        let request = try #require(harness.pins.first)

        // The file promise reports from the queue that writes the file, not from the main thread.
        await Task.detached { request.onDragFailure(SomeFailure()) }.value
        await waitUntil { harness.log.count("alert.dragFailed(SomeFailure())") == 1 }

        #expect(harness.log.count("alert.dragFailed(SomeFailure())") == 1)
    }
}
