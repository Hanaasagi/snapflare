import AppKit
import Foundation
import Testing

@testable import SnapFlare

/// The Copy and the Save of an editor that is detecting (F-103, M6.2): they do not work, so that
/// what leaves the editor is a picture whose regions the user has had the chance to see, and they
/// work again when the detection is over, however it ended. The detector is a stand-in that the
/// test finishes, and the exporter one that writes down what it was given, so that a test can say
/// what the picture had when it was exported. What the real exporter makes of a picture is
/// tested in `EditorSessionTests`; that the buttons are dimmed is tested with the bar
/// (`EditorBars`).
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

        func copy(
            _ shot: Shot, annotations: [Annotation], crop: CGRect?, decoration: Decoration?,
            watermark: WatermarkSettings?
        ) async throws {
            copies.append(annotations)
        }

        func save(
            _ shot: Shot, annotations: [Annotation], crop: CGRect?, decoration: Decoration?,
            watermark: WatermarkSettings?, to url: URL
        ) async throws {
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

    private let file = URL(fileURLWithPath: "/nonexistent/snapflare-tests/Chosen.png")

    /// Taps the button, waits until the detector was asked, and gives the task that waits for it.
    private func startDetecting(_ h: Harness) async throws -> Task<Void, Never> {
        h.auto.openCard()
        await h.gate.untilCalled(1)
        return try #require(h.auto.detection)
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

    /// A rectangle drawn on the right of the picture.
    private func drawRectangle(_ h: Harness) {
        h.state.selectTool(.rectangle)
        h.state.pointerDown(at: CGPoint(x: 60, y: 10))
        h.state.pointerDragged(to: CGPoint(x: 90, y: 40), constrained: false)
        h.state.pointerUp(at: CGPoint(x: 90, y: 40), constrained: false)
    }

    /// The text tool pressed at (20, 10) and two letters in the text view: the typing is not over.
    private func type(_ h: Harness) {
        h.state.selectTool(.text)
        h.state.pointerDown(at: CGPoint(x: 20, y: 10))
        h.state.textChanged(to: "Hi")
    }

    // MARK: While it detects

    @Test("Copy while it detects does nothing: nothing is copied, the editor is not busy")
    func copyDoesNothing() async throws {
        let h = harness()
        defer { h.tearDown() }
        _ = try await startDetecting(h)

        h.session.copy()
        h.session.copy()

        #expect(h.exporter.copies.isEmpty)
        #expect(h.session.exportTask == nil)
        #expect(!h.state.isBusy)
        #expect(h.window.closed == 0)
        #expect(h.window.alerts.isEmpty)
    }

    @Test("Save while it detects does nothing: no panel is asked for, no file is written")
    func saveDoesNothing() async throws {
        let h = harness()
        defer { h.tearDown() }
        h.window.chosenFile = file
        _ = try await startDetecting(h)

        h.session.save()

        #expect(h.window.panels == 0)
        #expect(h.exporter.saves.isEmpty)
        #expect(h.session.exportTask == nil)
        #expect(!h.state.isBusy)
        #expect(h.window.closed == 0)
    }

    @Test("⌘C and ⌘S are keys of the window all the same, and do nothing either")
    func shortcutsDoNothing() async throws {
        let h = harness()
        defer { h.tearDown() }
        h.window.chosenFile = file
        _ = try await startDetecting(h)

        #expect(h.session.commands.handle(key("c", code: 8)))
        #expect(h.session.commands.handle(key("s", code: 1)))

        #expect(h.exporter.copies.isEmpty)
        #expect(h.exporter.saves.isEmpty)
        #expect(h.window.panels == 0)
    }

    @Test("⌘C with an annotation selected is for the annotation, and works while it detects")
    func copyOfTheSelection() async throws {
        let h = harness()
        defer { h.tearDown() }
        _ = try await startDetecting(h)
        drawRectangle(h)
        #expect(!h.state.canPaste)

        #expect(h.session.commands.handle(key("c", code: 8)))

        #expect(h.state.canPaste)
        #expect(h.exporter.copies.isEmpty)
    }

    @Test("a text that is being typed goes on while it detects: the keys do not end it")
    func typingGoesOn() async throws {
        let h = harness()
        defer { h.tearDown() }
        _ = try await startDetecting(h)
        type(h)

        h.session.copy()
        h.session.save()

        #expect(h.state.isEditingText)
        #expect(h.exporter.copies.isEmpty)
        #expect(h.window.panels == 0)
    }

    // MARK: When it is over

    /// The ways a detection ends.
    enum Ending: CaseIterable {
        case regions, nothing, failure, stop
    }

    @Test("Copy works again at once when it is over, however it ended", arguments: Ending.allCases)
    func copyWorksAgain(ending: Ending) async throws {
        let h = harness()
        defer { h.tearDown() }
        let detection = try await startDetecting(h)
        h.session.copy()

        switch ending {
        case .regions: h.gate.succeed(found)
        case .nothing: h.gate.succeed([])
        case .failure: h.gate.fail()
        // What the detector reports after the Stop is thrown away.
        case .stop:
            h.auto.stop()
            h.gate.succeed(found)
        }
        await detection.value

        #expect(!h.auto.isDetecting)
        // What was asked for while it detected is not done by itself, now or later.
        #expect(h.exporter.copies.isEmpty)
        #expect(h.window.closed == 0)

        h.session.copy()
        await h.session.exportTask?.value

        #expect(h.exporter.copies.count == 1)
        #expect(regions(in: exported(h)) == (ending == .regions ? 2 : 0))
        #expect(h.window.closed == 1)
    }

    @Test("Save works again when the regions are on: the panel is asked for, and the file has them")
    func saveWorksAgain() async throws {
        let h = harness()
        defer { h.tearDown() }
        h.window.chosenFile = file
        let detection = try await startDetecting(h)
        h.session.save()

        h.gate.succeed(found)
        await detection.value
        #expect(h.window.panels == 0)

        h.session.save()
        await h.session.exportTask?.value

        #expect(h.window.panels == 1)
        #expect(h.exporter.saves.count == 1)
        #expect(h.exporter.saves.first?.url == file)
        #expect(regions(in: exported(h)) == 2)
        #expect(h.window.closed == 1)
    }

    @Test("with nothing to detect, Copy and Save go at once, as they did")
    func nothingToDetect() async throws {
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
        #expect(h.window.closed == 2)
    }

    // MARK: What is on the picture

    @Test("what is drawn while it detects is in the picture, above the regions")
    func drawnWhileDetecting() async throws {
        let h = harness()
        defer { h.tearDown() }
        let detection = try await startDetecting(h)
        drawRectangle(h)
        h.gate.succeed(found)
        await detection.value

        h.session.copy()
        await h.session.exportTask?.value

        #expect(exported(h)?.map(\.kind) == [.region, .region, .rectangle])
    }

    @Test("regions that wait for the typing are on when the typing ends, and then Copy goes")
    func theRegionsWaitForTheTyping() async throws {
        let h = harness()
        defer { h.tearDown() }
        let detection = try await startDetecting(h)
        type(h)
        h.gate.succeed(found)
        await detection.value

        // The result is there, and waits for the typing: as far as the user sees it still detects.
        #expect(h.auto.isDetecting)
        #expect(h.state.autoRegionCount == 0)
        h.session.copy()
        #expect(h.exporter.copies.isEmpty)
        #expect(h.state.isEditingText)

        // A click on the picture ends the typing.
        h.state.endTextEditing()
        #expect(!h.auto.isDetecting)
        #expect(h.state.autoRegionCount == 2)

        h.session.copy()
        await h.session.exportTask?.value

        #expect(h.exporter.copies.count == 1)
        #expect(exported(h)?.contains { $0.kind == .text } == true)
        #expect(regions(in: exported(h)) == 2)
    }
}
