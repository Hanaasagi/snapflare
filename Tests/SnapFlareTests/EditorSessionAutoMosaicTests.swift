import AppKit
import Foundation
import Testing

@testable import SnapFlare

/// The Copy and the Save of an editor that is detecting (F-103, M6.2): they wait for the regions
/// and go when the regions are on, so that what leaves the editor is the picture with the
/// mosaic. The detector is a stand-in that the test finishes, and the exporter one that writes
/// down what it was given, so that a test can say what the picture had when it was exported.
/// What the real exporter makes of a picture is tested in `EditorSessionTests`.
@MainActor
@Suite("EditorSessionAutoMosaic")
struct EditorSessionAutoMosaicTests {
    /// A detection that the test finishes: it waits until the test says how it ends.
    private final class Gate: @unchecked Sendable {
        struct Broken: Error {}

        private let lock = NSLock()
        private var waiting: [CheckedContinuation<[SensitiveRegion], any Error>] = []
        private var asked = 0

        var calls: Int { lock.withLock { asked } }

        func detect() async throws -> [SensitiveRegion] {
            try await withCheckedThrowingContinuation { continuation in
                lock.withLock {
                    asked += 1
                    waiting.append(continuation)
                }
            }
        }

        private func oldest() -> CheckedContinuation<[SensitiveRegion], any Error>? {
            lock.withLock { waiting.isEmpty ? nil : waiting.removeFirst() }
        }

        func succeed(_ regions: [SensitiveRegion]) { oldest()?.resume(returning: regions) }

        func fail() { oldest()?.resume(throwing: Broken()) }

        /// Ends every detection that waits, so that nothing is left when a test is over.
        func releaseAll() {
            while let continuation = oldest() { continuation.resume(returning: []) }
        }

        /// Lets the other tasks run until it was asked `count` times. The task that asks is on
        /// another thread, which a busy machine is slow to give a turn: this waits by the clock.
        func untilCalled(_ count: Int) async {
            let deadline = ContinuousClock.now + .seconds(10)
            while calls < count, ContinuousClock.now < deadline {
                try? await Task.sleep(for: .milliseconds(1))
            }
        }
    }

    /// What the session asked of the window, and what the test lets the user answer.
    private final class Window {
        var closed = 0
        var alerts: [CaptureAlert] = []
        var hasSheet = false
        /// How many times the save panel was asked for.
        var panels = 0
        /// The file the user picks in the save panel. Nil is Cancel.
        var chosenFile: URL?
    }

    /// An exporter that writes down the pictures it was given: what they had on them.
    @MainActor
    private final class RecordingExporter: EditorExporting {
        var copies: [[Annotation]] = []
        var saves: [(annotations: [Annotation], url: URL)] = []

        var suggestedFileName: String { "Recorded.png" }
        var suggestedFolder: URL { URL(fileURLWithPath: "/nonexistent/snapflare-tests") }

        func copy(_ shot: Shot, annotations: [Annotation]) async throws {
            copies.append(annotations)
        }

        func save(_ shot: Shot, annotations: [Annotation], to url: URL) async throws {
            saves.append((annotations, url))
        }
    }

    @MainActor
    private struct Harness {
        let session: EditorSession
        let state: EditorState
        let auto: AutoMosaic
        let window: Window
        let exporter: RecordingExporter
        let gate: Gate

        /// Ends whatever is still waiting, so that no test leaves a task behind.
        func tearDown() {
            auto.cancel()
            gate.releaseAll()
        }
    }

    /// An editor of 100 × 60 points, with the detector and the exporter stood in for. Nothing
    /// here depends on the time: a sleep ends only when it is cancelled.
    private func harness() -> Harness {
        let state = EditorState(
            imageSize: CGSize(width: 100, height: 60), viewport: CGSize(width: 900, height: 600))
        let gate = Gate()
        let auto = AutoMosaic(
            state: state, detect: { try await gate.detect() },
            sleep: { _ in try? await Task.sleep(for: .seconds(3600)) })
        let window = Window()
        let exporter = RecordingExporter()
        let hooks = EditorSession.Hooks(
            closeWindow: { window.closed += 1 },
            performClose: {},
            showAlert: { window.alerts.append($0) },
            chooseFile: { _, _, completion in
                window.panels += 1
                completion(window.chosenFile)
            },
            confirmDiscard: { _ in },
            hasSheet: { window.hasSheet })
        let session = EditorSession(
            shot: Shot(image: TestImages.redBlue(width: 200, height: 120), scale: 2),
            state: state, exporter: exporter, hooks: hooks, auto: auto)
        return Harness(
            session: session, state: state, auto: auto, window: window, exporter: exporter,
            gate: gate)
    }

    /// What detection finds in these tests: two lines of text, one above the other.
    private var found: [SensitiveRegion] {
        [
            SensitiveRegion(
                rect: CGRect(x: 10, y: 10, width: 40, height: 8), categories: [.phoneNumber]),
            SensitiveRegion(
                rect: CGRect(x: 10, y: 30, width: 40, height: 8), categories: [.email]),
        ]
    }

    private let file = URL(fileURLWithPath: "/nonexistent/snapflare-tests/Waited.png")

    /// Taps the button, waits until the detector was asked, and gives the task that waits for it.
    private func startDetecting(_ h: Harness) async throws -> Task<Void, Never> {
        h.auto.buttonTapped()
        await h.gate.untilCalled(1)
        return try #require(h.auto.detection)
    }

    /// The detector finds `regions`; waits until they are on and the export that waited is over.
    private func finish(
        _ h: Harness, with regions: [SensitiveRegion], _ detection: Task<Void, Never>
    ) async {
        h.gate.succeed(regions)
        await detection.value
        await h.session.exportTask?.value
    }

    /// The annotations of the picture that was exported, by Copy or by Save.
    private func exported(_ h: Harness) -> [Annotation]? {
        h.exporter.copies.first ?? h.exporter.saves.first?.annotations
    }

    private func regions(in annotations: [Annotation]?) -> Int {
        annotations?.filter { $0.kind == .region }.count ?? 0
    }

    private func key(_ characters: String, code: UInt16) -> EditorKeyEvent {
        EditorKeyEvent(keyCode: code, characters: characters, modifiers: [.command])
    }

    /// The text tool pressed at (20, 10) and two letters in the text view: the typing is not over.
    private func type(_ h: Harness) {
        h.state.selectTool(.text)
        h.state.pointerDown(at: CGPoint(x: 20, y: 10))
        h.state.textChanged(to: "Hi")
    }

    // MARK: Waiting

    @Test("Copy while it detects waits, and copies the picture with the regions when they are on")
    func copyWaits() async throws {
        let h = harness()
        defer { h.tearDown() }
        let detection = try await startDetecting(h)

        h.session.copy()
        h.session.copy()

        #expect(h.auto.queued == .copy)
        #expect(h.exporter.copies.isEmpty)
        #expect(h.session.exportTask == nil)
        #expect(!h.state.isBusy)
        #expect(h.window.closed == 0)

        await finish(h, with: found, detection)

        #expect(h.exporter.copies.count == 1)
        #expect(regions(in: exported(h)) == 2)
        #expect(h.window.closed == 1)
        #expect(h.auto.queued == nil)
    }

    @Test("Save while it detects asks for the file when the regions are on, not before")
    func saveWaits() async throws {
        let h = harness()
        defer { h.tearDown() }
        h.window.chosenFile = file
        let detection = try await startDetecting(h)

        h.session.save()

        #expect(h.auto.queued == .save)
        #expect(h.window.panels == 0)
        #expect(h.exporter.saves.isEmpty)

        await finish(h, with: found, detection)

        #expect(h.window.panels == 1)
        #expect(h.exporter.saves.count == 1)
        #expect(h.exporter.saves.first?.url == file)
        #expect(regions(in: exported(h)) == 2)
        #expect(h.window.closed == 1)
    }

    @Test(
        "with a Copy and a Save both asked for, the last one is the one that goes",
        arguments: [
            true, false,
        ])
    func lastOneWins(copyLast: Bool) async throws {
        let h = harness()
        defer { h.tearDown() }
        h.window.chosenFile = file
        let detection = try await startDetecting(h)

        if copyLast {
            h.session.save()
            h.session.copy()
        } else {
            h.session.copy()
            h.session.save()
        }
        await finish(h, with: found, detection)

        #expect(h.exporter.copies.count == (copyLast ? 1 : 0))
        #expect(h.exporter.saves.count == (copyLast ? 0 : 1))
        #expect(h.window.closed == 1)
    }

    @Test("⌘C and ⌘S wait as the buttons do")
    func shortcutsWait() async throws {
        let h = harness()
        defer { h.tearDown() }
        _ = try await startDetecting(h)

        #expect(h.session.commands.handle(key("c", code: 8)))
        #expect(h.auto.queued == .copy)
        #expect(h.session.commands.handle(key("s", code: 1)))
        #expect(h.auto.queued == .save)

        #expect(h.window.panels == 0)
        #expect(h.exporter.copies.isEmpty)
        #expect(h.exporter.saves.isEmpty)
    }

    @Test("with nothing to wait for, Copy and Save go at once, as they did")
    func nothingToWaitFor() async throws {
        let h = harness()
        defer { h.tearDown() }
        h.window.chosenFile = file

        h.session.copy()
        #expect(h.state.isBusy)
        await h.session.exportTask?.value
        h.session.save()
        await h.session.exportTask?.value

        #expect(h.exporter.copies.count == 1)
        #expect(h.exporter.saves.count == 1)
        #expect(h.auto.queued == nil)
        #expect(h.window.closed == 2)
    }

    // MARK: How the detection ends

    @Test("a detection that finds nothing lets the Copy go, with no regions on the picture")
    func nothingFound() async throws {
        let h = harness()
        defer { h.tearDown() }
        let detection = try await startDetecting(h)
        h.session.copy()

        await finish(h, with: [], detection)

        #expect(h.exporter.copies.count == 1)
        #expect(regions(in: exported(h)) == 0)
        #expect(h.window.closed == 1)
    }

    @Test("a detection that fails drops the Copy: the window stays, and Copy goes again at once")
    func failure() async throws {
        let h = harness()
        defer { h.tearDown() }
        let detection = try await startDetecting(h)
        h.session.copy()

        h.gate.fail()
        await detection.value

        #expect(h.exporter.copies.isEmpty)
        #expect(h.auto.queued == nil)
        #expect(h.auto.toast == .failed)
        #expect(h.window.closed == 0)
        #expect(h.window.alerts.isEmpty)

        h.session.copy()
        await h.session.exportTask?.value
        #expect(h.exporter.copies.count == 1)
    }

    @Test("Stop drops the Copy that waits, and what the detector reports after that does nothing")
    func stopDropsIt() async throws {
        let h = harness()
        defer { h.tearDown() }
        let detection = try await startDetecting(h)
        h.session.copy()

        h.auto.stop()
        #expect(h.auto.queued == nil)
        await finish(h, with: found, detection)

        #expect(h.exporter.copies.isEmpty)
        #expect(h.state.autoRegionCount == 0)
        #expect(h.window.closed == 0)
    }

    @Test("a sheet that is open when the regions come keeps the Copy from going; it is asked again")
    func sheetWhenTheRegionsCome() async throws {
        let h = harness()
        defer { h.tearDown() }
        let detection = try await startDetecting(h)
        h.session.copy()

        h.window.hasSheet = true
        await finish(h, with: found, detection)

        #expect(h.exporter.copies.isEmpty)
        #expect(h.auto.queued == nil)
        #expect(h.state.autoRegionCount == 2)
        #expect(h.window.closed == 0)

        h.window.hasSheet = false
        h.session.copy()
        await h.session.exportTask?.value
        #expect(h.exporter.copies.count == 1)
    }

    // MARK: What is on the picture

    @Test("what is drawn while it waits is in the picture, above the regions")
    func drawnWhileWaiting() async throws {
        let h = harness()
        defer { h.tearDown() }
        let detection = try await startDetecting(h)
        h.session.copy()

        h.state.selectTool(.rectangle)
        h.state.pointerDown(at: CGPoint(x: 60, y: 10))
        h.state.pointerDragged(to: CGPoint(x: 90, y: 40), constrained: false)
        h.state.pointerUp(at: CGPoint(x: 90, y: 40), constrained: false)
        await finish(h, with: found, detection)

        #expect(exported(h)?.map(\.kind) == [.region, .region, .rectangle])
    }

    @Test(
        "a text that is being typed is over when the export is asked for, and it is in the picture",
        arguments: [AutoMosaic.Export.copy, .save])
    func typingEndsWhenItWaits(export: AutoMosaic.Export) async throws {
        let h = harness()
        defer { h.tearDown() }
        h.window.chosenFile = file
        let detection = try await startDetecting(h)
        type(h)
        #expect(h.state.isEditingText)

        switch export {
        case .copy: h.session.copy()
        case .save: h.session.save()
        }

        #expect(h.auto.queued == export)
        #expect(!h.state.isEditingText)
        #expect(h.state.annotations.contains { $0.kind == .text })

        await finish(h, with: found, detection)

        #expect(exported(h)?.contains { $0.kind == .text } == true)
        #expect(regions(in: exported(h)) == 2)
    }

    @Test("regions that waited for the typing are on when the Copy ends it, and the Copy goes")
    func theRegionsWaitedForTheTyping() async throws {
        let h = harness()
        defer { h.tearDown() }
        let detection = try await startDetecting(h)
        type(h)
        h.gate.succeed(found)
        await detection.value
        #expect(h.auto.isDetecting)
        #expect(h.state.autoRegionCount == 0)

        h.session.copy()
        await h.session.exportTask?.value

        #expect(h.state.autoRegionCount == 2)
        #expect(h.auto.queued == nil)
        #expect(h.exporter.copies.count == 1)
        #expect(exported(h)?.contains { $0.kind == .text } == true)
        #expect(regions(in: exported(h)) == 2)
    }
}
