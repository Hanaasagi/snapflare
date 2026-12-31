import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

/// The editing of a selection in place (M10.5, F-014): what a press, a drag and a key do to the
/// selection, to the annotations and to how the bar is placed, on the real state of the editor and
/// with no window.
@MainActor
@Suite("QuickEditController")
struct QuickEditControllerTests {
    /// A display of 1000 × 700 points, with the origin of its own: not that of the global space, so
    /// that a rectangle that is turned into global points shows it.
    private let display = DisplayInfo(
        id: 7, frame: CGRect(x: -1000, y: 50, width: 1000, height: 700))
    private let selection = CGRect(x: 300, y: 200, width: 400, height: 300)
    private let bar = CGSize(width: 480, height: 40)

    /// The picture of the display: two pixels to the point unless `scale` says otherwise.
    private func shot(scale: CGFloat = 2) -> Shot {
        Shot(
            image: TestImages.redBlue(width: Int(1000 * scale), height: Int(700 * scale)),
            scale: scale)
    }

    private func make(
        region: CGRect? = nil, memory: EditorStyleMemory? = nil,
        scheduler: any Scheduler = ManualScheduler(),
        visible: CGRect = CGRect(x: 0, y: 33, width: 1000, height: 667), scale: CGFloat = 2,
        state: EditorState? = nil, auto: AutoMosaic? = nil,
        detector: QuickEditController.PictureDetect? = nil
    ) -> QuickEditController {
        QuickEditController(
            display: display, shot: shot(scale: scale), region: region ?? selection,
            visibleFrame: visible, memory: memory, state: state, auto: auto,
            detector: detector, scheduler: scheduler)
    }

    private func result(of controller: QuickEditController) -> QuickEditResultBox {
        let box = QuickEditResultBox()
        controller.onFinish = { box.results.append($0) }
        return box
    }

    private func key(
        _ code: UInt16, _ characters: String = "", _ modifiers: EditorKeyEvent.Modifiers = []
    ) -> EditorKeyEvent {
        EditorKeyEvent(keyCode: code, characters: characters, modifiers: modifiers)
    }

    private let returnKey: UInt16 = 36
    private let escapeKey: UInt16 = 53

    /// A drag with a press at `from`, a move to `to`, and the release there.
    private func drag(
        _ controller: QuickEditController, from: CGPoint, to: CGPoint, option: Bool = false
    ) {
        controller.pointerDown(at: from, option: option)
        controller.pointerDragged(to: to)
        controller.pointerUp(at: to)
    }

    // MARK: The start

    @Test("the picture is the whole display at 100%, and the selection is where it was made")
    func start() {
        let controller = make()

        #expect(controller.region == selection)
        #expect(controller.state.imageSize == CGSize(width: 1000, height: 700))
        #expect(controller.state.zoom.scale == 1)
        #expect(controller.state.annotations.isEmpty)
        #expect(!controller.isFinished)
    }

    @Test("a selection that is not on the pixels is put on them, as it is made")
    func startOnThePixels() {
        let off = CGRect(x: 300.3, y: 200.2, width: 400.4, height: 300.1)

        let controller = make(region: off)

        // Two pixels to the point: every edge is on a multiple of a half, the nearest one.
        #expect(controller.region == CGRect(x: 300.5, y: 200, width: 400, height: 300.5))
    }

    @Test("on a display of one pixel to the point, the selection is on whole points, pulled or not")
    func wholePointsAtAScaleOfOne() {
        let off = CGRect(x: 300.3, y: 200.2, width: 400.4, height: 300.1)

        let controller = make(region: off, scale: 1)

        // The nearest whole point for every edge: 300.3 and 700.7, 200.2 and 500.3.
        #expect(controller.region == CGRect(x: 300, y: 200, width: 401, height: 300))

        // A corner that is pulled to a place between two points ends on one of them too.
        drag(controller, from: CGPoint(x: 701, y: 500), to: CGPoint(x: 650.4, y: 420.6))
        #expect(controller.region == CGRect(x: 300, y: 200, width: 350, height: 221))
    }

    @Test("the tool that was used last is the one the editing starts with, arrow when none was")
    func startingTool() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)

        #expect(make(memory: memory).state.tool == .arrow)
        memory.setLastTool(.spotlight)
        #expect(make(memory: memory).state.tool == .spotlight)
        #expect(make(memory: nil).state.tool == .arrow)
    }

    // MARK: The automatic mosaic (M11.7)

    @Test("✓ and pin wait while the automatic mosaic detects; ✕ ends it")
    func endingWaitsForTheDetection() {
        let state = EditorState(
            imageSize: CGSize(width: 1000, height: 700),
            viewport: CGSize(width: 1000, height: 700))
        let auto = AutoMosaic(
            state: state,
            detect: {
                try await Task.sleep(for: .seconds(3600))
                return []
            })
        defer { auto.cancel() }
        let controller = make(state: state, auto: auto)
        let box = result(of: controller)

        auto.buttonTapped()
        #expect(auto.isDetecting)

        controller.confirm()
        controller.pin()
        #expect(box.results.isEmpty)
        #expect(!controller.isFinished)

        controller.cancel()
        #expect(box.results.count == 1)
        #expect(!auto.isDetecting)
    }

    @Test(
        "the automatic mosaic detects in the selection, and what it finds is put back where it is")
    func detectionIsOfTheSelection() async throws {
        let state = EditorState(
            imageSize: CGSize(width: 1000, height: 700),
            viewport: CGSize(width: 1000, height: 700))
        let controller = make(
            state: state,
            detector: { _, _ in
                [
                    SensitiveRegion(
                        rect: CGRect(x: 0, y: 0, width: 10, height: 10),
                        categories: [.phoneNumber])
                ]
            })
        #expect(controller.region == selection)
        let auto = controller.auto

        auto.buttonTapped()
        await auto.detection?.value

        #expect(state.autoRegionCount == 1)
        let region = try #require(state.annotations.first)
        #expect(region.start == selection.origin)
        #expect(region.end == CGPoint(x: selection.minX + 10, y: selection.minY + 10))
    }

    @Test(
        "changing the selection takes the old automatic regions off, and the cached detection with them"
    )
    func selectionChangeResetsTheAutomaticMosaic() async {
        let state = EditorState(
            imageSize: CGSize(width: 1000, height: 700),
            viewport: CGSize(width: 1000, height: 700))
        let controller = make(
            state: state,
            detector: { _, _ in
                [
                    SensitiveRegion(
                        rect: CGRect(x: 0, y: 0, width: 10, height: 10),
                        categories: [.phoneNumber])
                ]
            })
        let auto = controller.auto

        auto.buttonTapped()
        await auto.detection?.value
        #expect(state.autoRegionCount == 1)

        // Pull the bottom-right corner in: the selection is another picture.
        drag(controller, from: CGPoint(x: 700, y: 500), to: CGPoint(x: 650, y: 450))

        #expect(state.autoRegionCount == 0)
        #expect(auto.buttonState == .idle)
    }

    @Test("a tool that is chosen in the editing is the tool that the editor starts with next time")
    func choosingIsRemembered() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        let controller = make(memory: memory)

        controller.state.pressTool(.mosaic)

        #expect(memory.lastTool() == .mosaic)
    }

    private func watermarkDefaults() -> UserDefaults {
        UserDefaults(
            suiteName: "io.github.hanaasagi.snapflare.tests.quickwatermark.\(UUID().uuidString)")!
    }

    @Test("✓ ends the watermark typing and remembers it, as the editor's export does")
    func confirmCommitsTheWatermark() throws {
        let defaults = watermarkDefaults()
        defer { defaults.removePersistentDomain(forName: defaults.volatileDomainNames.first ?? "") }
        let memory = EditorStyleMemory(defaults: defaults)
        let controller = make(memory: memory)
        let box = result(of: controller)
        controller.state.selectTool(.watermark)
        controller.state.watermarkTextLive("内部")

        controller.confirm()

        #expect(memory.watermark().text == "内部")
        guard case .confirmed(_, _, let watermark)? = box.results.first else {
            Issue.record("no confirmation: \(box.results)")
            return
        }
        #expect(watermark.renderedText == "内部")
    }

    @Test("cancel discards uncommitted watermark typing, does not overwrite the memory")
    func cancelDoesNotOverwriteTheWatermark() throws {
        let defaults = watermarkDefaults()
        defer { defaults.removePersistentDomain(forName: defaults.volatileDomainNames.first ?? "") }
        let memory = EditorStyleMemory(defaults: defaults)
        memory.setWatermark(WatermarkSettings(text: "旧", color: .red, opacity: 20))
        let controller = make(memory: memory)
        controller.state.selectTool(.watermark)
        controller.state.watermarkTextLive("新")

        controller.cancel()

        #expect(memory.watermark().text == "旧")
    }

    @Test("Esc while the watermark field has the keyboard is the field's, not a give-up")
    func escWhileWatermarkTyping() {
        let controller = make()
        let box = result(of: controller)
        controller.state.selectTool(.watermark)
        controller.state.watermarkTextLive("x")
        controller.isTypingInField = { true }

        #expect(!controller.handle(key(escapeKey)))
        #expect(!controller.isFinished)
        #expect(box.results.isEmpty)

        controller.isTypingInField = { false }
        #expect(controller.handle(key(escapeKey)))
        #expect(controller.isFinished)
    }

    @Test("Esc during a density drag puts the density back, not the screenshot away")
    func escDuringDensityDrag() {
        let controller = make()
        let box = result(of: controller)
        controller.state.beginWatermarkDensityDrag()
        controller.state.previewWatermarkDensity(.dense)

        #expect(controller.handle(key(escapeKey)))
        #expect(!controller.isFinished)
        #expect(box.results.isEmpty)
        #expect(controller.state.watermark.density == .sparse)
    }

    @Test("the bar has every tool of the editor but the crop")
    func tools() {
        #expect(QuickEditController.tools == EditorTool.allCases.filter { $0 != .crop })
        #expect(!QuickEditController.tools.contains(.crop))
        #expect(QuickEditController.tools.count == 11)
    }

    // MARK: The selection

    @Test(
        "a handle is pulled with any tool: the corner takes two edges, and the mouse keeps its hold"
    )
    func pullingACorner() {
        let controller = make()
        // 3 points off the corner at (700, 500), inside its reach.
        controller.pointerDown(at: CGPoint(x: 703, y: 502))
        #expect(controller.isAdjusting)
        controller.pointerDragged(to: CGPoint(x: 803, y: 602))
        controller.pointerUp(at: CGPoint(x: 803, y: 602))

        // The corner went by the distance the mouse did, not to the mouse.
        #expect(controller.region == CGRect(x: 300, y: 200, width: 500, height: 400))
        #expect(!controller.isAdjusting)
        #expect(controller.state.annotations.isEmpty)
    }

    @Test("an edge is pulled anywhere along it, and only on its own side")
    func pullingAnEdge() {
        let controller = make()

        // On the left edge, a long way from its handle, and 3 points inside it.
        drag(controller, from: CGPoint(x: 303, y: 230), to: CGPoint(x: 253, y: 400))

        #expect(controller.region == CGRect(x: 250, y: 200, width: 450, height: 300))
    }

    @Test("the selection does not leave the display, and a side is never shorter than 8 points")
    func limits() {
        let controller = make()

        drag(controller, from: CGPoint(x: 700, y: 500), to: CGPoint(x: 5000, y: 5000))
        #expect(controller.region == CGRect(x: 300, y: 200, width: 700, height: 500))

        let thin = make()
        drag(thin, from: CGPoint(x: 700, y: 350), to: CGPoint(x: 301, y: 350))
        #expect(thin.region.width >= 8)
    }

    @Test("every size of the selection is on the pixels")
    func alwaysOnThePixels() {
        let controller = make()

        controller.pointerDown(at: CGPoint(x: 700, y: 500))
        for step in 1...20 {
            controller.pointerDragged(to: CGPoint(x: 700 + 7.37 * Double(step), y: 500 + 3.11))
            let r = controller.region
            for value in [r.minX, r.minY, r.maxX, r.maxY] {
                #expect(value * 2 == (value * 2).rounded())
            }
        }
        controller.pointerUp(at: CGPoint(x: 800, y: 503))
    }

    @Test("⌥ carries the selection with any tool, by the distance the mouse goes")
    func carryingWithOption() {
        let controller = make()

        controller.pointerDown(at: CGPoint(x: 500, y: 350), option: true)
        #expect(controller.isAdjusting)
        controller.pointerDragged(to: CGPoint(x: 540, y: 380))
        #expect(controller.region == CGRect(x: 340, y: 230, width: 400, height: 300))
        controller.pointerUp(at: CGPoint(x: 540, y: 380))

        #expect(!controller.isAdjusting)
        #expect(controller.state.annotations.isEmpty)
    }

    @Test("a selection that is carried to the edge of the display stops there, whole")
    func carriedToTheEdge() {
        let controller = make()

        drag(controller, from: CGPoint(x: 500, y: 350), to: CGPoint(x: 2500, y: 2500), option: true)

        #expect(controller.region == CGRect(x: 600, y: 400, width: 400, height: 300))
    }

    @Test("the select tool carries the selection from a place that has nothing of the picture")
    func carryingWithTheSelectTool() {
        let controller = make()
        controller.state.selectTool(.select)

        drag(controller, from: CGPoint(x: 500, y: 350), to: CGPoint(x: 460, y: 330))

        #expect(controller.region == CGRect(x: 260, y: 180, width: 400, height: 300))
    }

    @Test("the select tool takes hold of an annotation instead, and leaves the selection")
    func selectToolOnAnAnnotation() {
        let controller = make()
        controller.state.selectTool(.rectangle)
        drag(controller, from: CGPoint(x: 350, y: 250), to: CGPoint(x: 600, y: 400))
        controller.state.selectTool(.select)

        // On the left side of the rectangle, away from its handles.
        drag(controller, from: CGPoint(x: 350, y: 290), to: CGPoint(x: 380, y: 310))

        #expect(controller.region == selection)
        #expect(controller.state.annotations[0].box.origin == CGPoint(x: 380, y: 270))
    }

    @Test(
        "Esc during a drag of the selection puts it back, and the mouse that is still down does nothing"
    )
    func escapeDuringADrag() {
        let controller = make()
        let box = result(of: controller)

        controller.pointerDown(at: CGPoint(x: 700, y: 500))
        controller.pointerDragged(to: CGPoint(x: 800, y: 600))
        controller.escape()

        #expect(controller.region == selection)
        #expect(!controller.isAdjusting)
        #expect(box.results.isEmpty)

        controller.pointerDragged(to: CGPoint(x: 900, y: 650))
        controller.pointerUp(at: CGPoint(x: 900, y: 650))
        #expect(controller.region == selection)
    }

    // MARK: The picture

    @Test("a tool draws inside the selection, and a point outside it is held on its edge")
    func drawingIsHeldInside() {
        let controller = make()

        drag(controller, from: CGPoint(x: 350, y: 250), to: CGPoint(x: 900, y: 650))

        #expect(controller.region == selection)
        let arrow = controller.state.annotations[0]
        #expect(arrow.kind == .arrow)
        #expect(arrow.end == CGPoint(x: 700, y: 500))
    }

    @Test("a press inside the reach of an edge is the selection's, not the tool's")
    func nearTheEdgeIsTheSelections() {
        let controller = make()

        drag(controller, from: CGPoint(x: 303, y: 400), to: CGPoint(x: 320, y: 400))

        #expect(controller.state.annotations.isEmpty)
        #expect(controller.region == CGRect(x: 317, y: 200, width: 383, height: 300))
    }

    @Test("a press outside the selection does nothing, but ends the text that is being typed")
    func pressOutside() {
        let controller = make()
        controller.state.selectTool(.text)
        controller.pointerDown(at: CGPoint(x: 350, y: 250))
        controller.pointerUp(at: CGPoint(x: 350, y: 250))
        #expect(controller.state.isEditingText)

        controller.pointerDown(at: CGPoint(x: 100, y: 100))
        controller.pointerDragged(to: CGPoint(x: 150, y: 150))
        controller.pointerUp(at: CGPoint(x: 150, y: 150))

        #expect(!controller.state.isEditingText)
        #expect(controller.region == selection)
        #expect(!controller.isAdjusting)
    }

    @Test("Esc ends a text that is being typed, and does not give the screenshot up")
    func escapeEndsTheText() {
        let controller = make()
        let box = result(of: controller)
        controller.state.selectTool(.text)
        controller.pointerDown(at: CGPoint(x: 350, y: 250))
        controller.pointerUp(at: CGPoint(x: 350, y: 250))
        #expect(controller.state.isEditingText)

        controller.escape()

        #expect(!controller.state.isEditingText)
        #expect(box.results.isEmpty)
        controller.escape()
        #expect(box.results == [.cancelled])
    }

    // MARK: Ending

    @Test("✓ gives the selection in the points of the picture, and the annotations as they are")
    func confirming() throws {
        let controller = make()
        let box = result(of: controller)
        drag(controller, from: CGPoint(x: 350, y: 250), to: CGPoint(x: 600, y: 400))

        controller.confirm()

        // Counted from the top left of the picture, which is the display: not the global points
        // that the display is at, which whoever asked for the editing turns them into.
        guard case .confirmed(let rect, let annotations, _)? = box.results.first else {
            Issue.record("no confirmation: \(box.results)")
            return
        }
        #expect(rect == selection)
        #expect(annotations.count == 1)
        #expect(controller.isFinished)
    }

    @Test("✓ keeps a text that is being typed")
    func confirmingKeepsTheText() throws {
        let controller = make()
        let box = result(of: controller)
        controller.state.selectTool(.text)
        controller.pointerDown(at: CGPoint(x: 350, y: 250))
        controller.pointerUp(at: CGPoint(x: 350, y: 250))
        controller.state.textChanged(to: "hello")

        controller.confirm()

        guard case .confirmed(_, let annotations, _)? = box.results.first else {
            Issue.record("no confirmation: \(box.results)")
            return
        }
        #expect(annotations.map(\.text) == ["hello"])
    }

    @Test("✓ with nothing drawn on it gives no annotations")
    func confirmingNothingDrawn() {
        let controller = make()
        let box = result(of: controller)

        controller.confirm()

        guard case .confirmed(_, let annotations, _)? = box.results.first else {
            Issue.record("no confirmation: \(box.results)")
            return
        }
        #expect(annotations.isEmpty)
    }

    // MARK: Pinning (M11.4)

    @Test("pinning gives what ✓ gives, and where the selection is shown on the display")
    func pinning() throws {
        let controller = make()
        let box = result(of: controller)
        drag(controller, from: CGPoint(x: 350, y: 250), to: CGPoint(x: 600, y: 400))

        controller.pin()

        guard case .pinned(let rect, let annotations, let shownAt, _)? = box.results.first else {
            Issue.record("no pin: \(box.results)")
            return
        }
        #expect(rect == selection)
        #expect(annotations.count == 1)
        // The picture of a display is shown where it was, at 100%: the selection is on the
        // display where it is in the picture, counted from the top left of the display.
        #expect(shownAt == selection)
        #expect(controller.isFinished)
    }

    @Test("pinning keeps a text that is being typed")
    func pinningKeepsTheText() {
        let controller = make()
        let box = result(of: controller)
        controller.state.selectTool(.text)
        controller.pointerDown(at: CGPoint(x: 350, y: 250))
        controller.pointerUp(at: CGPoint(x: 350, y: 250))
        controller.state.textChanged(to: "hello")

        controller.pin()

        guard case .pinned(_, let annotations, _, _)? = box.results.first else {
            Issue.record("no pin: \(box.results)")
            return
        }
        #expect(annotations.map(\.text) == ["hello"])
    }

    @Test("pinning waits for the mouse to be let go, as ✓ does")
    func pinningInTheMiddleOfADrag() {
        let controller = make()
        let box = result(of: controller)
        controller.pointerDown(at: CGPoint(x: 350, y: 250))

        controller.pin()
        #expect(box.results.isEmpty)

        controller.pointerUp(at: CGPoint(x: 360, y: 260))
        controller.pin()
        #expect(box.results.count == 1)
    }

    @Test("an ending is told once, whichever of ✕, ✓ and the pin comes first")
    func pinningIsAnEnding() {
        let controller = make()
        let box = result(of: controller)

        controller.pin()
        controller.confirm()
        controller.cancel()
        controller.pin()

        #expect(
            box.results == [
                .pinned(rect: selection, annotations: [], shownAt: selection, watermark: .standard)
            ])
    }

    @Test("✕ gives the screenshot up, and an ending is told once")
    func cancelling() {
        let controller = make()
        let box = result(of: controller)

        controller.cancel()
        controller.confirm()
        controller.cancel()

        #expect(box.results == [.cancelled])
    }

    @Test("✓ waits for the mouse to be let go")
    func confirmingInTheMiddleOfADrag() {
        let controller = make()
        let box = result(of: controller)
        controller.pointerDown(at: CGPoint(x: 350, y: 250))

        controller.confirm()
        #expect(box.results.isEmpty)

        controller.pointerUp(at: CGPoint(x: 360, y: 260))
        controller.confirm()
        #expect(box.results.count == 1)
    }

    @Test("✓ is taken while the bar is held: nothing of that is unfinished, and it must not wait")
    func confirmingWhileTheBarIsHeld() {
        let controller = make()
        let box = result(of: controller)
        controller.setBarSize(bar)
        controller.barDragged(by: CGSize(width: -50, height: 20))
        #expect(controller.isDraggingBar)

        controller.confirm()
        #expect(box.results.count == 1)

        // The mouse that is let go afterwards has nothing to say to anybody.
        controller.barDragEnded()
        #expect(box.results.count == 1)
    }

    @Test("an ending that came after the end is not told, and the mouse does nothing then")
    func afterTheEnd() {
        let controller = make()
        let box = result(of: controller)
        controller.cancel()

        controller.pointerDown(at: CGPoint(x: 350, y: 250))
        controller.pointerDragged(to: CGPoint(x: 400, y: 300))
        controller.pointerUp(at: CGPoint(x: 400, y: 300))

        #expect(box.results == [.cancelled])
        #expect(controller.state.annotations.isEmpty)
    }

    // MARK: The keyboard

    @Test("↩ and Enter give ✓, except in a text, where they are a new line")
    func returnKeys() {
        let first = make()
        let firstBox = result(of: first)
        #expect(first.handle(key(returnKey, "\r")))
        #expect(firstBox.results.count == 1)

        let enter = make()
        let enterBox = result(of: enter)
        #expect(enter.handle(key(76, "\r")))
        #expect(enterBox.results.count == 1)

        let typing = make()
        let typingBox = result(of: typing)
        typing.state.selectTool(.text)
        typing.pointerDown(at: CGPoint(x: 350, y: 250))
        typing.pointerUp(at: CGPoint(x: 350, y: 250))
        #expect(!typing.handle(key(returnKey, "\r")))
        #expect(typingBox.results.isEmpty)
    }

    @Test("↩ is left to an input method that is composing")
    func returnWhileComposing() {
        let controller = make()
        let box = result(of: controller)
        controller.isComposing = { true }

        #expect(!controller.handle(key(returnKey, "\r")))
        #expect(box.results.isEmpty)
    }

    @Test("↩ with a modifier is not ✓")
    func returnWithAModifier() {
        let controller = make()
        let box = result(of: controller)

        #expect(!controller.handle(key(returnKey, "\r", [.shift])))
        #expect(box.results.isEmpty)
    }

    @Test("Esc as a key is the same as Esc as the hot key")
    func escapeKeyPress() {
        let controller = make()
        let box = result(of: controller)

        #expect(controller.handle(key(escapeKey)))

        #expect(box.results == [.cancelled])
    }

    @Test("⌘C is ✓ with nothing selected, and copies the annotation when there is one")
    func copyKey() {
        let plain = make()
        let plainBox = result(of: plain)
        #expect(plain.handle(key(8, "c", [.command])))
        #expect(plainBox.results.count == 1)

        let selected = make()
        let selectedBox = result(of: selected)
        selected.state.selectTool(.rectangle)
        drag(selected, from: CGPoint(x: 350, y: 250), to: CGPoint(x: 600, y: 400))
        #expect(selected.state.selectedAnnotation != nil)
        #expect(selected.handle(key(8, "c", [.command])))
        #expect(selectedBox.results.isEmpty)
    }

    @Test("⌘C is the text's while the text of a card has the keyboard: it is not ✓")
    func copyKeyWhileATextOfACardHasTheKeyboard() {
        let controller = make()
        let box = result(of: controller)
        controller.isTypingInField = { true }

        // Not taken: the window leaves the key to the text, which copies what is selected in it.
        #expect(!controller.handle(key(8, "c", [.command])))
        #expect(box.results.isEmpty, "the screenshot is not copied, and the editing goes on")

        // The text is let go of, and the key is ✓ again.
        controller.isTypingInField = { false }
        #expect(controller.handle(key(8, "c", [.command])))
        #expect(box.results.count == 1)
    }

    @Test("the keys of the picture are not taken while a text of a card has the keyboard")
    func editingKeysWhileATextOfACardHasTheKeyboard() {
        let controller = make()
        let box = result(of: controller)
        drag(controller, from: CGPoint(x: 350, y: 250), to: CGPoint(x: 600, y: 400))
        #expect(controller.state.annotations.count == 1)
        controller.isTypingInField = { true }
        let region = controller.region

        // Undo, Paste, Delete and the arrow keys are the text's: the drawing stays, the selection
        // stays where it is.
        for pressed in [
            key(6, "z", [.command]), key(9, "v", [.command]), key(51), key(123),
            key(126, "", [.shift]),
        ] {
            #expect(!controller.handle(pressed), "\(pressed)")
        }

        #expect(controller.state.annotations.count == 1)
        #expect(controller.region == region)
        #expect(box.results.isEmpty)
    }

    @Test("the arrow keys move the selection again when no text has the keyboard")
    func arrowKeysWhenNoTextHasTheKeyboard() {
        let controller = make()
        let before = controller.region
        controller.isTypingInField = { true }
        #expect(!controller.handle(key(123)))
        #expect(controller.region == before)

        controller.isTypingInField = { false }
        #expect(controller.handle(key(123)))
        #expect(controller.region == before.offsetBy(dx: -1, dy: 0))
    }

    @Test("what the window keeps while a text is typed it keeps for a text of a card: ⌘S ⌘W Esc ↩")
    func windowKeysWhileATextOfACardHasTheKeyboard() {
        for (pressed, ends) in [
            (key(1, "s", [.command]), "confirmed"), (key(13, "w", [.command]), "cancelled"),
            (key(53), "cancelled"), (key(36, "\r"), "confirmed"),
        ] {
            let controller = make()
            let box = result(of: controller)
            controller.isTypingInField = { true }

            #expect(controller.handle(pressed), "\(pressed)")

            switch (box.results.first, ends) {
            case (.confirmed?, "confirmed"), (.cancelled?, "cancelled"): break
            default: Issue.record("\(pressed): \(box.results), not \(ends)")
            }
        }
    }

    @Test("⌘S is ✓, and ⌘W is ✕")
    func saveAndCloseKeys() {
        let save = make()
        let saveBox = result(of: save)
        #expect(save.handle(key(1, "s", [.command])))
        #expect(saveBox.results.count == 1)
        if case .confirmed? = saveBox.results.first {} else { Issue.record("not a confirmation") }

        let close = make()
        let closeBox = result(of: close)
        #expect(close.handle(key(13, "w", [.command])))
        #expect(closeBox.results == [.cancelled])
    }

    @Test("⌘Z takes back a drawing, and the keys of the zoom do nothing")
    func undoAndZoomKeys() {
        let controller = make()
        drag(controller, from: CGPoint(x: 350, y: 250), to: CGPoint(x: 600, y: 400))
        #expect(controller.state.annotations.count == 1)

        #expect(controller.handle(key(6, "z", [.command])))
        #expect(controller.state.annotations.isEmpty)

        for zoom in [key(24, "=", [.command]), key(27, "-", [.command]), key(29, "0", [.command])] {
            #expect(controller.handle(zoom))
            #expect(controller.state.zoom.scale == 1)
        }
    }

    @Test("a key of nobody's is not taken")
    func otherKeys() {
        let controller = make()

        #expect(!controller.handle(key(0, "a")))
        #expect(!controller.handle(key(0, "a", [.command, .option])))
    }

    // MARK: The bar and the card

    @Test("there is no bar until the views have said how large it is")
    func noBarBeforeItIsMeasured() {
        let controller = make()

        #expect(controller.layout.bar == nil)
        controller.setBarSize(bar)
        #expect(controller.layout.bar != nil)
    }

    @Test("the bar is under the selection, with its right edge on the selection's")
    func barUnderTheSelection() {
        let controller = make()
        controller.setBarSize(bar)

        let layout = controller.layout

        #expect(layout.region == selection)
        #expect(layout.bar == CGRect(x: 220, y: 512, width: 480, height: 40))
        #expect(!layout.isAdjusting)
    }

    @Test("the bar and the card go while the selection is changed, and come back after")
    func barGoesWhileAdjusting() {
        let controller = make()
        controller.setBarSize(bar)
        controller.setCardSize(CGSize(width: 300, height: 47))
        controller.setToolFrames([.arrow: CGRect(x: 40, y: 8, width: 28, height: 24)])
        #expect(controller.layout.card != nil)

        controller.pointerDown(at: CGPoint(x: 700, y: 500))
        controller.pointerDragged(to: CGPoint(x: 720, y: 520))
        #expect(controller.layout.bar == nil)
        #expect(controller.layout.card == nil)
        #expect(controller.layout.isAdjusting)
        controller.pointerUp(at: CGPoint(x: 720, y: 520))

        let after = controller.layout
        #expect(after.bar == CGRect(x: 240, y: 532, width: 480, height: 40))
        #expect(after.card != nil)
        #expect(!after.isAdjusting)
    }

    @Test(
        "a bar that is carried stays where it is put, held in the display, while the selection changes"
    )
    func carryingTheBar() {
        let controller = make()
        controller.setBarSize(bar)

        controller.barDragged(by: CGSize(width: -100, height: -300))
        let carried = controller.layout.bar
        #expect(carried == CGRect(x: 120, y: 212, width: 480, height: 40))
        #expect(controller.isDraggingBar)
        #expect(controller.cursor(at: CGPoint(x: 10, y: 10)) == .closedHand)

        // Past the edges of the display it stops at them, 8 points in.
        controller.barDragged(by: CGSize(width: -5000, height: -5000))
        #expect(controller.layout.bar?.origin == CGPoint(x: 8, y: 41))
        controller.barDragEnded()
        #expect(!controller.isDraggingBar)

        // What the selection does now does not move it.
        drag(controller, from: CGPoint(x: 700, y: 500), to: CGPoint(x: 800, y: 600))
        #expect(controller.layout.bar?.origin == CGPoint(x: 8, y: 41))
    }

    @Test("the card is under the bar when the bar is under the selection, with its tool's button")
    func cardUnderTheBar() throws {
        let controller = make()
        controller.state.selectTool(.rectangle)
        controller.setBarSize(bar)
        controller.setCardSize(CGSize(width: 300, height: 47))
        // The button of the rectangle, 100 points from the left of the bar.
        controller.setToolFrames([.rectangle: CGRect(x: 100, y: 8, width: 28, height: 24)])

        let card = try #require(controller.layout.card)

        #expect(card.edge == .below)
        // The button is 520 to 544 down the display, and the tip of the caret is 3 under it.
        #expect(card.frame.minY == 547)
        // The tip of the caret is under the middle of the button: 220 + 100 + 14.
        #expect(card.frame.minX + card.caretX == 334)
    }

    @Test("the card is above the bar when the bar is above the selection")
    func cardAboveTheBar() throws {
        // A selection with no room under it: the bar goes above, above the label. The card is a
        // tall one, which under the bar would be over the selection.
        let controller = make(region: CGRect(x: 300, y: 300, width: 400, height: 380))
        controller.state.selectTool(.rectangle)
        controller.setBarSize(bar)
        controller.setCardSize(CGSize(width: 300, height: 90))
        controller.setToolFrames([.rectangle: CGRect(x: 100, y: 8, width: 28, height: 24)])

        let layout = controller.layout
        let card = try #require(layout.card)
        let bar = try #require(layout.bar)

        #expect(card.edge == .above)
        // The button is 8 points under the top of the bar, and the tip is 3 above it.
        #expect(card.frame.maxY == bar.minY + 8 - 3)
    }

    /// A controller with the rectangle tool on, and the bar, the card and the button measured:
    /// the card is 300 by 47, and the button 100 points from the left of the bar and 8 from its top.
    private func withCard() -> QuickEditController {
        let controller = make()
        controller.state.selectTool(.rectangle)
        controller.setBarSize(bar)
        controller.setCardSize(CGSize(width: 300, height: 47))
        controller.setToolFrames([.rectangle: CGRect(x: 100, y: 8, width: 28, height: 24)])
        return controller
    }

    @Test(
        "a bar that is carried away from the selection has the card under it, where there is room")
    func cardUnderACarriedBar() throws {
        let controller = withCard()

        // From 512 down to 612: its button is 620 to 644, and the card 647 to 694, which is
        // inside the 696 that the display gives, and 147 under the selection.
        controller.barDragged(by: CGSize(width: -100, height: 100))
        let low = try #require(controller.layout.card)
        #expect(low.edge == .below)
        #expect(low.frame.minY == 647)
        controller.barDragEnded()

        // Up to the top of the display, held at 41: there is no room above the button for the
        // card, and under it, 76 to 123, there is, and it is clear of the selection, which starts
        // at 200.
        controller.barDragged(by: CGSize(width: 0, height: -600))
        let high = try #require(controller.layout.card)
        #expect(controller.layout.bar?.minY == 41)
        #expect(high.edge == .below)
        // The button is 49 to 73, and the card is 3 under it.
        #expect(high.frame.minY == 76)
    }

    @Test(
        "a bar at the foot of the display has the card above it, and under it again when carried up"
    )
    func cardFollowsTheBarToTheFootAndBack() throws {
        let controller = withCard()

        // Held 8 points in: at 652. Under its button, at 684, there is no room for 47 and the
        // caret: the display ends at 700 and keeps 4 of it. Above the button, at 660, there is.
        controller.barDragged(by: CGSize(width: 0, height: 5_000))
        let foot = try #require(controller.layout.card)
        #expect(controller.layout.bar?.minY == 652)
        #expect(foot.edge == .above)
        // The tip of the caret is 3 above the button, which is 660 down.
        #expect(foot.frame.maxY == 657)
        controller.barDragEnded()

        // Carried up 100, to 552: the card has room under it, and is under it again, with
        // nothing kept of having been above.
        controller.barDragged(by: CGSize(width: 0, height: -100))
        let carriedUp = try #require(controller.layout.card)
        #expect(controller.layout.bar?.minY == 552)
        #expect(carriedUp.edge == .below)
        // The button is 560 to 584, and the card is 3 under it.
        #expect(carriedUp.frame.minY == 587)
    }

    @Test("a bar just above the selection has the card above it, so that it does not cover it")
    func cardAboveABarThatIsAboveTheSelection() throws {
        let controller = withCard()

        // At 168: the button is 176 to 200, and under it the card would be 203 to 250, over the
        // top of the selection, which starts at 200. Above it, 126 to 173, there is room.
        controller.barDragged(by: CGSize(width: 0, height: -344))
        let card = try #require(controller.layout.card)

        #expect(controller.layout.bar?.minY == 168)
        #expect(card.edge == .above)
        // The button is 176 down, and the tip of the caret is 3 above it.
        #expect(card.frame.maxY == 173)
    }

    @Test(
        "a bar over the middle of the selection has the card under it: it is in the way either way")
    func cardUnderABarOverTheSelection() throws {
        let controller = withCard()

        // At 358: under its button, 393 to 440, and above it, 316 to 363, both over the selection.
        controller.barDragged(by: CGSize(width: 0, height: -154))
        let card = try #require(controller.layout.card)

        #expect(controller.layout.bar?.minY == 358)
        #expect(card.edge == .below)
    }

    @Test(
        "the card goes to the side that is free as the selection is changed, with the bar where it is"
    )
    func cardFollowsTheSelection() throws {
        let controller = withCard()
        // Held at 168, just above the selection that starts at 200: the card is above.
        controller.barDragged(by: CGSize(width: 0, height: -344))
        controller.barDragEnded()
        #expect(try #require(controller.layout.card).edge == .above)

        // The top of the selection is pulled down, to 300: the card under the button, 203 to 250,
        // is not over it any more, and is under the bar again.
        drag(controller, from: CGPoint(x: 500, y: 200), to: CGPoint(x: 500, y: 300))
        #expect(controller.region.minY == 300)
        #expect(try #require(controller.layout.card).edge == .below)
    }

    @Test(
        "there is no card for a tool that has no attributes, or after its button is pressed again")
    func noCard() {
        let controller = make()
        controller.setBarSize(bar)
        controller.setCardSize(CGSize(width: 300, height: 47))
        controller.setToolFrames([
            .select: CGRect(x: 40, y: 8, width: 28, height: 24),
            .rectangle: CGRect(x: 100, y: 8, width: 28, height: 24),
        ])

        controller.state.pressTool(.select)
        #expect(controller.layout.card == nil)

        controller.state.pressTool(.rectangle)
        controller.setCardSize(CGSize(width: 300, height: 47))
        #expect(controller.layout.card != nil)
        // The button of the tool that is on folds the card.
        controller.state.pressTool(.rectangle)
        #expect(controller.layout.card == nil)
    }

    @Test("the card waits for its size and for the place of the button of its tool")
    func cardNeedsMeasures() {
        let controller = make()
        controller.state.selectTool(.rectangle)
        controller.setBarSize(bar)
        #expect(controller.layout.card == nil)

        controller.setCardSize(CGSize(width: 300, height: 47))
        #expect(controller.layout.card == nil)

        controller.setToolFrames([.rectangle: CGRect(x: 100, y: 8, width: 28, height: 24)])
        #expect(controller.layout.card != nil)
    }

    @Test(
        "the views are told of a change of the state once, in the next turn, and of nothing after the end"
    )
    func layoutChanges() {
        let scheduler = ManualScheduler()
        let controller = make(scheduler: scheduler)
        var told = 0
        let subscription = controller.layoutChanged.sink { told += 1 }
        defer { subscription.cancel() }

        controller.state.selectTool(.rectangle)
        controller.state.selectTool(.ellipse)
        controller.state.selectTool(.pen)
        #expect(told == 0)
        #expect(scheduler.pending == 1)
        scheduler.advance(by: 0)
        #expect(told == 1)

        controller.state.selectTool(.text)
        controller.cancel()
        scheduler.advance(by: 0)
        #expect(told == 1)
        #expect(scheduler.pending == 0)
    }

    @Test("measuring again with the same size says nothing")
    func measuringTwice() {
        let controller = make()
        var told = 0
        let subscription = controller.layoutChanged.sink { told += 1 }
        defer { subscription.cancel() }

        controller.setBarSize(bar)
        controller.setBarSize(bar)
        controller.setCardSize(CGSize(width: 300, height: 47))
        controller.setCardSize(CGSize(width: 300, height: 47))
        controller.setToolFrames([.arrow: CGRect(x: 1, y: 1, width: 1, height: 1)])
        controller.setToolFrames([.arrow: CGRect(x: 1, y: 1, width: 1, height: 1)])

        #expect(told == 3)
    }

    // MARK: More of the mouse, and of the bar

    @Test("a press while a copy or a save is under way is not taken")
    func pressWhileBusy() {
        let controller = make()
        controller.state.beginExport()

        controller.pointerDown(at: CGPoint(x: 703, y: 502))
        #expect(!controller.isAdjusting)
        controller.pointerDown(at: CGPoint(x: 450, y: 350))
        #expect(!controller.isDragging)

        controller.state.endExport()
        controller.pointerDown(at: CGPoint(x: 703, y: 502))
        #expect(controller.isAdjusting)
        controller.pointerUp(at: CGPoint(x: 703, y: 502))
    }

    @Test("a point that is dragged out of the selection is held on its edge while the drag goes on")
    func draftIsHeldInside() {
        let controller = make()
        controller.pointerDown(at: CGPoint(x: 350, y: 250))

        controller.pointerDragged(to: CGPoint(x: 900, y: 650))

        #expect(controller.state.draft?.end == CGPoint(x: 700, y: 500))
        controller.pointerUp(at: CGPoint(x: 900, y: 650))
    }

    @Test("a drag that leaves the selection as it is does not say that it changed")
    func unchangedSelectionIsNotTold() {
        let controller = make()
        var told = 0
        let subscription = controller.layoutChanged.sink { told += 1 }
        defer { subscription.cancel() }

        controller.pointerDown(at: CGPoint(x: 700, y: 500))
        let afterThePress = told
        controller.pointerDragged(to: CGPoint(x: 700, y: 500))
        controller.pointerDragged(to: CGPoint(x: 700, y: 500))
        #expect(told == afterThePress)

        controller.pointerDragged(to: CGPoint(x: 720, y: 520))
        #expect(told == afterThePress + 1)
        controller.pointerDragged(to: CGPoint(x: 720, y: 520))
        #expect(told == afterThePress + 1)
        controller.pointerUp(at: CGPoint(x: 720, y: 520))
    }

    @Test(
        "a drag is always from the selection as it was when it began, over the other edge and back")
    func pulledOverAndBack() {
        let controller = make()
        let bounds = CGRect(x: 0, y: 0, width: 1000, height: 700)
        // The left edge, in the middle, which is where its handle is.
        controller.pointerDown(at: CGPoint(x: 300, y: 350))

        for x in [800.0, 850.0, 500.0, 300.0] {
            controller.pointerDragged(to: CGPoint(x: x, y: 350))
            let expected = CropGeometry.aligned(
                CropGeometry.resized(selection, .left, to: CGPoint(x: x, y: 350), within: bounds),
                scale: 2, within: bounds)
            #expect(controller.region == expected, "x = \(x)")
        }
        controller.pointerUp(at: CGPoint(x: 300, y: 350))

        #expect(controller.region == selection)
    }

    @Test(
        "Esc in the middle of a drawing leaves it, and the mouse that is still down draws nothing")
    func escapeInADrawing() {
        let controller = make()
        let box = result(of: controller)
        controller.pointerDown(at: CGPoint(x: 350, y: 250))
        controller.pointerDragged(to: CGPoint(x: 500, y: 400))
        #expect(controller.isDragging)

        controller.escape()

        #expect(!controller.isDragging)
        #expect(box.results.isEmpty)
        controller.pointerDragged(to: CGPoint(x: 600, y: 450))
        controller.pointerUp(at: CGPoint(x: 600, y: 450))
        #expect(controller.state.annotations.isEmpty)
    }

    @Test("a usable area that is not on the display is no area: the bar has the display")
    func visibleAreaOutsideTheDisplay() throws {
        let controller = make(visible: CGRect(x: 5_000, y: 5_000, width: 100, height: 100))
        controller.setBarSize(bar)

        let placed = try #require(controller.layout.bar)

        // Where it goes under the selection when the usable area is the whole display.
        #expect(placed == CGRect(x: 220, y: 512, width: 480, height: 40))
    }

    @Test("a bar that is let go beyond the display stays where the display let it be")
    func barLetGoBeyondTheDisplay() throws {
        let controller = make()
        controller.setBarSize(bar)
        controller.barDragged(by: CGSize(width: 5_000, height: 0))
        controller.barDragEnded()
        let shown = try #require(controller.layout.bar)

        // A narrower bar does not follow the end of the display, which it never was at.
        controller.setBarSize(CGSize(width: 400, height: 40))

        let after = try #require(controller.layout.bar)
        #expect(after.minX == shown.minX)
    }

    // MARK: The cursor

    @Test("outside the selection the cursor is the arrow, and on a handle or an edge it pulls")
    func cursorOnTheSelection() {
        let controller = make()

        #expect(controller.cursor(at: CGPoint(x: 100, y: 100)) == .arrow)
        #expect(controller.cursor(at: CGPoint(x: 700, y: 500)) == .resizeTopLeftBottomRight)
        #expect(controller.cursor(at: CGPoint(x: 700, y: 200)) == .resizeTopRightBottomLeft)
        #expect(controller.cursor(at: CGPoint(x: 700, y: 350)) == .resizeHorizontal)
        #expect(controller.cursor(at: CGPoint(x: 500, y: 200)) == .resizeVertical)
    }

    @Test(
        "inside the selection it is the tool's, an open hand with ⌥, and with the select tool over nothing"
    )
    func cursorInside() {
        let controller = make()
        let inside = CGPoint(x: 450, y: 350)

        #expect(controller.cursor(at: inside) == .crosshair)
        #expect(controller.cursor(at: inside, option: true) == .openHand)

        controller.state.selectTool(.select)
        #expect(controller.cursor(at: inside) == .openHand)
    }

    @Test("the select tool over an annotation has the four arrows, which are the editor's")
    func cursorOverAnAnnotation() {
        let controller = make()
        controller.state.selectTool(.rectangle)
        drag(controller, from: CGPoint(x: 350, y: 250), to: CGPoint(x: 600, y: 400))
        controller.state.selectTool(.select)

        #expect(controller.cursor(at: CGPoint(x: 350, y: 290)) == .move)
    }

    @Test(
        "while the selection is carried the hand is shut, and while it is pulled the cursor stays the handle's"
    )
    func cursorDuringADrag() {
        let carried = make()
        carried.pointerDown(at: CGPoint(x: 450, y: 350), option: true)
        #expect(carried.cursor(at: CGPoint(x: 900, y: 650)) == .closedHand)
        carried.pointerUp(at: CGPoint(x: 450, y: 350))

        let pulled = make()
        pulled.pointerDown(at: CGPoint(x: 700, y: 500))
        // Far from any handle now: it is still the corner's.
        #expect(pulled.cursor(at: CGPoint(x: 900, y: 650)) == .resizeTopLeftBottomRight)
        pulled.pointerUp(at: CGPoint(x: 700, y: 500))
    }
    @Test(
        "the smart card is a card target: opening takes the tool card's place, closing gives it back"
    )
    func smartCardIsACardTarget() throws {
        let controller = make(detector: { _, _ in [] })
        controller.state.selectTool(.rectangle)
        controller.setBarSize(bar)
        controller.setToolFrames([.rectangle: CGRect(x: 100, y: 8, width: 28, height: 24)])
        controller.setSmartButtonFrame(CGRect(x: 200, y: 8, width: 28, height: 24))
        controller.setCardSize(CGSize(width: 219, height: 47))

        let toolCard = try #require(controller.layout.card)
        #expect(controller.state.attributes != .smartMosaic)

        controller.auto.openCard()
        controller.setCardSize(CGSize(width: 272, height: 180))
        let smartCard = try #require(controller.layout.card)
        #expect(controller.state.attributes == .smartMosaic)
        #expect(smartCard.frame.width == 272)
        #expect(smartCard.frame.midX != toolCard.frame.midX)

        controller.auto.closeCard()
        controller.setCardSize(CGSize(width: 219, height: 47))
        let back = try #require(controller.layout.card)
        #expect(controller.state.attributes != .smartMosaic)
        #expect(back.frame.width == 219)
        #expect(back.frame.midX == toolCard.frame.midX)
    }

    @Test("pressing the tool while the smart card is open gives the tool card back unfolded")
    func pressToolClosesTheSmartCard() throws {
        let controller = make(detector: { _, _ in [] })
        controller.state.selectTool(.rectangle)
        controller.setBarSize(bar)
        controller.setToolFrames([.rectangle: CGRect(x: 100, y: 8, width: 28, height: 24)])
        controller.setSmartButtonFrame(CGRect(x: 200, y: 8, width: 28, height: 24))
        controller.setCardSize(CGSize(width: 272, height: 180))
        controller.auto.openCard()
        #expect(controller.state.isSmartCardOpen)

        controller.state.pressTool(.rectangle)
        #expect(!controller.state.isSmartCardOpen)
        #expect(!controller.state.isAttributeLayerFolded)
        controller.setCardSize(CGSize(width: 219, height: 47))
        let card = try #require(controller.layout.card)
        #expect(card.frame.width == 219)
    }

    @Test("the smart card is placed with the measured size, as the tool cards are")
    func smartCardUsesMeasuredSize() throws {
        let controller = make(detector: { _, _ in [] })
        controller.state.selectTool(.rectangle)
        controller.setBarSize(bar)
        controller.setToolFrames([.rectangle: CGRect(x: 100, y: 8, width: 28, height: 24)])
        controller.setSmartButtonFrame(CGRect(x: 200, y: 8, width: 28, height: 24))
        controller.setCardSize(CGSize(width: 219, height: 47))
        controller.auto.openCard()
        controller.setCardSize(CGSize(width: 272, height: 201))
        let card = try #require(controller.layout.card)
        #expect(card.frame.width == 272)
        #expect(card.frame.height == 201)
    }

}

/// What an editing said at its end, in order.
@MainActor
final class QuickEditResultBox {
    var results: [QuickEditResult] = []

}
