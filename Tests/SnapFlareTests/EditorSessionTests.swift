import AppKit
import ImageIO
import Testing

@testable import SnapFlare

/// What the editor does when the user copies, saves or closes, with a stand-in for the window and
/// the system: the sheets, the alerts and the closing are recorded instead of shown. The copy and
/// the save write to a private pasteboard and to a folder of their own in the temporary
/// directory. How the sheets look and how the window closes is for the L4 steps of F-005.
@MainActor
@Suite("EditorSession")
struct EditorSessionTests {
    private let english = Locale(identifier: "en")
    /// What the session asked of the window, and what the test lets the user answer.
    private final class Window {
        var closed = 0
        var performCloses = 0
        var alerts: [CaptureAlert] = []
        var hasSheet = false
        /// What the save panel was asked for, in order.
        var panels: [(name: String, folder: URL)] = []
        /// The file the user picks in the save panel. Nil is Cancel.
        var chosenFile: URL?
        /// Whether the save panel stays open until the test closes it with `pendingPanel`.
        var holdsPanel = false
        var pendingPanel: ((URL?) -> Void)?
        var discardQuestions = 0
        /// What the user answers when asked whether to discard. Nil leaves the question open.
        var discards: Bool?
        /// Whether a text was being typed each time the save panel was asked for, in order.
        var typingWhenAsked: [Bool] = []
        /// Whether an input method is composing in the text view.
        var isComposing = false
        /// Whether a number is being typed in a field of the panel of the decoration.
        var isTypingInField = false
    }

    /// An exporter that fails as it is told, for the failures that cannot be made to happen to
    /// the real one.
    private struct FailingExporter: EditorExporting {
        let error: any Error
        var suggestedFileName: String { "Failing.png" }
        var suggestedFolder: URL { URL(fileURLWithPath: "/nonexistent/snapflare-tests") }
        func copy(
            _ shot: Shot, annotations: [Annotation], crop: CGRect?, decoration: Decoration?,
            watermark: WatermarkSettings?
        ) async throws {
            throw error
        }
        func save(
            _ shot: Shot, annotations: [Annotation], crop: CGRect?, decoration: Decoration?,
            watermark: WatermarkSettings?, to url: URL
        ) async throws {
            throw error
        }
    }

    /// An exporter that writes down the watermark it was handed, to prove the session passes it.
    private final class WatermarkRecorder: EditorExporting {
        var watermarks: [WatermarkSettings?] = []
        var suggestedFileName: String { "Recorded.png" }
        var suggestedFolder: URL { URL(fileURLWithPath: "/nonexistent/snapflare-tests") }
        func copy(
            _ shot: Shot, annotations: [Annotation], crop: CGRect?, decoration: Decoration?,
            watermark: WatermarkSettings?
        ) async throws {
            watermarks.append(watermark)
        }
        func save(
            _ shot: Shot, annotations: [Annotation], crop: CGRect?, decoration: Decoration?,
            watermark: WatermarkSettings?, to url: URL
        ) async throws {
            watermarks.append(watermark)
        }
    }

    @Test("copy and save hand the exporter the picture's watermark (M11.9)")
    func exporterGetsTheWatermark() async throws {
        let recorder = WatermarkRecorder()
        let harness = try harness(exporter: recorder)
        defer { harness.tearDown() }
        harness.state.watermarkTextLive("内部")
        harness.state.endWatermarkText()

        harness.session.copy()
        await harness.session.exportTask?.value

        #expect(recorder.watermarks == [harness.state.watermark])
    }

    private struct Harness {
        let session: EditorSession
        let state: EditorState
        let window: Window
        let pasteboard: NSPasteboard
        let folder: TemporaryFolder

        func tearDown() {
            pasteboard.releaseGlobally()
            folder.remove()
        }
    }

    /// 200 × 120 pixels at scale 2, so the editor works in 100 × 60 points.
    private func shot() -> Shot {
        Shot(image: TestImages.redBlue(width: 200, height: 120), scale: 2)
    }

    private func harness(
        exporter: (any EditorExporting)? = nil, drawn: Bool = false
    ) throws -> Harness {
        let folder = try TemporaryFolder()
        let pasteboard = NSPasteboard(
            name: NSPasteboard.Name("io.github.hanaasagi.snapflare.tests.\(UUID().uuidString)"))
        let state = EditorState(
            imageSize: CGSize(width: 100, height: 60), viewport: CGSize(width: 900, height: 600),
            pixelScale: 2)
        let window = Window()
        let exporter =
            exporter
            ?? EditorExporter(
                clipboard: ClipboardWriter(pasteboard: pasteboard),
                location: ScreenshotLocation(
                    preference: { nil }, desktop: { folder.url }, isFolder: { _ in true }),
                template: { "Shot %1$@ at %2$@" },
                // 2026-11-23 10:21:55 UTC
                now: { Date(timeIntervalSince1970: 1_795_429_315) },
                timeZone: TimeZone(identifier: "UTC")!)
        let hooks = EditorSession.Hooks(
            closeWindow: { window.closed += 1 },
            performClose: { window.performCloses += 1 },
            showAlert: { window.alerts.append($0) },
            chooseFile: { name, folder, completion in
                window.panels.append((name, folder))
                window.typingWhenAsked.append(state.isEditingText)
                if window.holdsPanel {
                    window.pendingPanel = completion
                } else {
                    completion(window.chosenFile)
                }
            },
            confirmDiscard: { completion in
                window.discardQuestions += 1
                if let discards = window.discards { completion(discards) }
            },
            hasSheet: { window.hasSheet }, isComposing: { window.isComposing },
            isTypingInField: { window.isTypingInField })
        let session = EditorSession(shot: shot(), state: state, exporter: exporter, hooks: hooks)
        if drawn { draw(state) }
        return Harness(
            session: session, state: state, window: window, pasteboard: pasteboard, folder: folder)
    }

    /// A filled green rectangle, which covers the pixel (80, 50) of the screenshot.
    private func draw(_ state: EditorState) {
        state.selectTool(.rectangle)
        state.setColor(.green)
        state.setFilled(true)
        state.pointerDown(at: CGPoint(x: 20, y: 10))
        state.pointerDragged(to: CGPoint(x: 60, y: 40), constrained: false)
        state.pointerUp(at: CGPoint(x: 60, y: 40), constrained: false)
    }

    private func isGreen(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.alpha == 255 && abs(Int(pixel.red) - 52) <= 3 && abs(Int(pixel.green) - 199) <= 3
            && abs(Int(pixel.blue) - 89) <= 3
    }

    private func decoded(_ data: Data) throws -> RenderedImage {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        return RenderedImage(try #require(CGImageSourceCreateImageAtIndex(source, 0, nil)))
    }

    private func localized(_ key: String) -> String {
        String(
            localized: String.LocalizationValue(key), bundle: .snapflare(matching: english),
            locale: english)
    }

    private func key(_ characters: String, code: UInt16, command: Bool = true) -> EditorKeyEvent {
        EditorKeyEvent(
            keyCode: code, characters: characters, modifiers: command ? [.command] : [])
    }

    // MARK: Copy

    @Test("Copy puts the picture with the annotations on the clipboard, and closes the window")
    func copy() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }

        h.session.copy()
        await h.session.exportTask?.value

        let data = try #require(h.pasteboard.data(forType: .png))
        let image = try decoded(data)
        #expect(isGreen(image.pixel(column: 80, row: 50)))
        #expect(h.window.closed == 1)
        // Closing after a copy does not ask.
        #expect(h.window.discardQuestions == 0)
        #expect(h.window.alerts.isEmpty)
        #expect(!h.state.isBusy)
    }

    @Test("while Copy is going on the editor is busy, and a second Copy or Save is ignored")
    func copyIsBusy() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }

        h.session.copy()
        #expect(h.state.isBusy)
        h.session.copy()
        h.session.save()
        await h.session.exportTask?.value

        #expect(h.window.closed == 1)
        #expect(h.window.panels.isEmpty)
    }

    @Test("a picture that cannot be drawn is an alert, and the window and its annotations stay")
    func copyRenderFailure() async throws {
        let h = try harness(
            exporter: FailingExporter(error: EditorExporter.Failure.renderFailed), drawn: true)
        defer { h.tearDown() }

        h.session.copy()
        await h.session.exportTask?.value

        #expect(
            h.window.alerts.map { $0.content(in: english) } == [
                CaptureAlert.renderFailed.content(in: english)
            ])
        #expect(h.window.closed == 0)
        #expect(h.state.annotations.count == 1)
        #expect(!h.state.isBusy)
    }

    @Test(
        "a clipboard that refuses the picture is the alert of a failed copy, and the window stays")
    func copyClipboardFailure() async throws {
        let h = try harness(
            exporter: FailingExporter(error: ClipboardWriter.Failure.writeFailed), drawn: true)
        defer { h.tearDown() }

        h.session.copy()
        await h.session.exportTask?.value

        let content = try #require(h.window.alerts.first?.content(in: english))
        #expect(
            content
                == CaptureAlert.captureFailed(ClipboardWriter.Failure.writeFailed).content(
                    in: english))
        #expect(h.window.closed == 0)
        #expect(h.state.annotations.count == 1)
        #expect(!h.state.isBusy)
    }

    @Test("with a sheet on the window, Copy does nothing")
    func copyWithASheet() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        h.window.hasSheet = true

        h.session.copy()

        #expect(h.session.exportTask == nil)
        #expect(!h.state.isBusy)
    }

    // MARK: Save

    @Test("Save asks for a file in the folder of the screenshots, named as one of them is")
    func saveAsks() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }

        h.session.save()

        let panel = try #require(h.window.panels.first)
        #expect(h.window.panels.count == 1)
        #expect(panel.name == "Shot 2026-11-23 at 10.21.55.png")
        #expect(panel.folder == h.folder.url)
    }

    @Test("Cancel in the save panel changes nothing: no file, the window and its annotations stay")
    func saveCancelled() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        h.window.chosenFile = nil

        h.session.save()
        await h.session.exportTask?.value

        #expect(try h.folder.fileNames().isEmpty)
        #expect(h.window.closed == 0)
        #expect(h.window.alerts.isEmpty)
        #expect(h.state.annotations.count == 1)
        #expect(!h.state.isBusy)
    }

    @Test("a name that is new makes a new PNG file with the annotations on it, and closes")
    func saveNewFile() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        let file = h.folder.url.appendingPathComponent("My shot.png")
        h.window.chosenFile = file

        h.session.save()
        #expect(h.state.isBusy)
        await h.session.exportTask?.value

        let data = try Data(contentsOf: file)
        #expect(Array(data.prefix(4)) == [0x89, 0x50, 0x4E, 0x47])
        let image = try decoded(data)
        #expect(image.width == 200 && image.height == 120)
        #expect(isGreen(image.pixel(column: 80, row: 50)))
        #expect(try h.folder.fileNames() == ["My shot.png"])
        #expect(h.window.closed == 1)
        #expect(h.window.discardQuestions == 0)
        #expect(!h.state.isBusy)
    }

    @Test("a file that was there is replaced, after the panel has asked the user about it")
    func saveReplaces() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        let file = h.folder.url.appendingPathComponent("Old.png")
        try Data("old".utf8).write(to: file)
        h.window.chosenFile = file

        h.session.save()
        await h.session.exportTask?.value

        let data = try Data(contentsOf: file)
        #expect(Array(data.prefix(4)) == [0x89, 0x50, 0x4E, 0x47])
        #expect(try h.folder.fileNames() == ["Old.png"])
        #expect(h.window.closed == 1)
    }

    @Test("a folder that cannot be written is an alert that names it, and the window stays")
    func saveFailure() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        let locked = h.folder.url.appendingPathComponent("Locked", isDirectory: true)
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path)
        h.window.chosenFile = locked.appendingPathComponent("Shot.png")

        h.session.save()
        await h.session.exportTask?.value

        let content = try #require(h.window.alerts.first?.content(in: english))
        #expect(content.title == localized("alert.saveFailed.title"))
        #expect(content.message.contains("Locked"))
        // Not allowed to write there: the alert says how to allow it.
        #expect(content.message.hasSuffix(localized("alert.saveFailed.permissionHint")))
        #expect(try FileManager.default.contentsOfDirectory(atPath: locked.path).isEmpty)
        #expect(h.window.closed == 0)
        #expect(h.state.annotations.count == 1)
        #expect(!h.state.isBusy)
    }

    @Test("a picture that cannot be drawn when saving is the same alert as when copying")
    func saveRenderFailure() async throws {
        let h = try harness(
            exporter: FailingExporter(error: EditorExporter.Failure.renderFailed), drawn: true)
        defer { h.tearDown() }
        h.window.chosenFile = h.folder.url.appendingPathComponent("Shot.png")

        h.session.save()
        await h.session.exportTask?.value

        #expect(
            h.window.alerts.map { $0.content(in: english) } == [
                CaptureAlert.renderFailed.content(in: english)
            ])
        #expect(h.window.closed == 0)
        #expect(!h.state.isBusy)
    }

    @Test("a file chosen after another export began is not written: there is one export at a time")
    func saveAfterAnotherExportBegan() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        h.window.holdsPanel = true
        let file = h.folder.url.appendingPathComponent("Late.png")

        h.session.save()
        // The panel is still open, and the window says no sheet is on it, so a Copy begins.
        h.session.copy()
        #expect(h.state.isBusy)
        let finishPanel = try #require(h.window.pendingPanel)
        finishPanel(file)
        await h.session.exportTask?.value

        #expect(try h.folder.fileNames().isEmpty)
        #expect(h.window.closed == 1)
        #expect(!h.state.isBusy)
    }

    @Test("with a sheet on the window, Save does not ask again")
    func saveWithASheet() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        h.window.hasSheet = true

        h.session.save()

        #expect(h.window.panels.isEmpty)
    }

    // MARK: Cut pictures

    /// The part that is kept in the tests below: 40 × 30 points from (30, 20), which is 80 × 60
    /// pixels from (60, 40). The rectangle that `draw` makes, line and all, covers from -24 to 64
    /// across and from -24 to 44 down in pixels of the part.
    private let crop = CGRect(x: 30, y: 20, width: 40, height: 30)

    /// What `select` chooses: 10 × 10 points from (5, 5), which are 20 × 20 pixels from (10, 10).
    private let chosen = CGRect(x: 5, y: 5, width: 10, height: 10)

    /// A selection of the crop tool that is not applied: `chosen`.
    private func select(_ state: EditorState) {
        state.selectTool(.crop)
        state.pointerDown(at: CGPoint(x: 5, y: 5))
        state.pointerDragged(to: CGPoint(x: 15, y: 15), constrained: false)
        state.pointerUp(at: CGPoint(x: 15, y: 15), constrained: false)
    }

    @Test("Copy puts the part that is kept on the pasteboard")
    func copyCropped() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        h.state.crop(to: crop)

        h.session.copy()
        await h.session.exportTask?.value

        let image = try decoded(try #require(h.pasteboard.data(forType: .png)))
        #expect(image.width == 80 && image.height == 60)
        #expect(isGreen(image.pixel(column: 20, row: 20)))
        #expect(isGreen(image.pixel(column: 55, row: 35)))
        #expect(!isGreen(image.pixel(column: 70, row: 20)))
        #expect(!isGreen(image.pixel(column: 20, row: 50)))
        #expect(h.window.closed == 1)
    }

    @Test("Save writes the part that is kept into the file")
    func saveCropped() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        h.state.crop(to: crop)
        let file = h.folder.url.appendingPathComponent("Cut.png")
        h.window.chosenFile = file

        h.session.save()
        await h.session.exportTask?.value

        let image = try decoded(try Data(contentsOf: file))
        #expect(image.width == 80 && image.height == 60)
        #expect(isGreen(image.pixel(column: 20, row: 20)))
        #expect(!isGreen(image.pixel(column: 70, row: 20)))
        #expect(try h.folder.fileNames() == ["Cut.png"])
        #expect(h.window.closed == 1)
    }

    @Test("a crop that was undone is not in what is copied")
    func copyAfterUndoingTheCrop() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        h.state.crop(to: crop)
        h.state.undo()

        h.session.copy()
        await h.session.exportTask?.value

        let image = try decoded(try #require(h.pasteboard.data(forType: .png)))
        #expect(image.width == 200 && image.height == 120)
    }

    @Test("a copy that fails is told to the user, and the crop is as it was")
    func copyFailsCropped() async throws {
        let h = try harness(
            exporter: FailingExporter(error: EditorExporter.Failure.renderFailed))
        defer { h.tearDown() }
        h.state.crop(to: crop)

        h.session.copy()
        await h.session.exportTask?.value

        #expect(
            h.window.alerts.map { $0.content(in: english) } == [
                CaptureAlert.renderFailed.content(in: english)
            ])
        #expect(h.window.closed == 0)
        #expect(h.state.crop == crop)
    }

    // MARK: A selection that was not applied

    @Test("Copy applies a selection that was not applied, as the check mark does, and copies it")
    func copyWithASelection() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        select(h.state)
        #expect(h.state.cropSelection == chosen)

        h.session.copy()
        await h.session.exportTask?.value

        // None of the green rectangle is in the part, which is red.
        let image = try decoded(try #require(h.pasteboard.data(forType: .png)))
        #expect(image.width == 20 && image.height == 20)
        #expect(!isGreen(image.pixel(column: 10, row: 10)))
        #expect(image.pixel(column: 10, row: 10).red >= 250)
        #expect(h.state.crop == chosen)
        #expect(h.state.cropSelection == nil)
        // The tool from before the crop is back, as it is after the check mark.
        #expect(h.state.tool == .rectangle)
        #expect(h.window.closed == 1)
    }

    @Test("a selection in a picture that is cut is cut out of the screenshot: Copy copies that")
    func copyWithASelectionInACut() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        h.state.crop(to: crop)
        // The lower right of the picture: 15 × 25 points from (55, 25), 30 × 50 pixels.
        h.state.selectTool(.crop)
        h.state.pointerDown(at: CGPoint(x: 55, y: 25))
        h.state.pointerDragged(to: CGPoint(x: 80, y: 60), constrained: false)
        h.state.pointerUp(at: CGPoint(x: 80, y: 60), constrained: false)
        #expect(h.state.cropSelection == CGRect(x: 55, y: 25, width: 15, height: 25))

        h.session.copy()
        await h.session.exportTask?.value

        // The green rectangle ends 14 pixels across and 34 down in this part.
        let image = try decoded(try #require(h.pasteboard.data(forType: .png)))
        #expect(image.width == 30 && image.height == 50)
        #expect(isGreen(image.pixel(column: 5, row: 10)))
        #expect(!isGreen(image.pixel(column: 25, row: 10)))
        #expect(!isGreen(image.pixel(column: 5, row: 45)))
        #expect(h.state.crop == CGRect(x: 55, y: 25, width: 15, height: 25))
    }

    @Test("a selection as large as the picture changes nothing: Copy copies the picture")
    func copyWithASelectionAsLargeAsThePicture() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        h.state.selectTool(.crop)
        h.state.pointerDown(at: CGPoint(x: -5, y: -5))
        h.state.pointerDragged(to: CGPoint(x: 120, y: 80), constrained: false)
        h.state.pointerUp(at: CGPoint(x: 120, y: 80), constrained: false)
        #expect(h.state.cropSelection == CGRect(x: 0, y: 0, width: 100, height: 60))

        h.session.copy()
        await h.session.exportTask?.value

        let image = try decoded(try #require(h.pasteboard.data(forType: .png)))
        #expect(image.width == 200 && image.height == 120)
        #expect(h.state.crop == nil)
        #expect(h.state.tool == .rectangle)
        // It was no step of the history: the undo takes the rectangle away.
        h.state.undo()
        #expect(h.state.annotations.isEmpty)
    }

    @Test("with the crop tool on and nothing chosen, Copy leaves the tool as it is")
    func copyWithNothingChosen() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        h.state.selectTool(.crop)
        #expect(h.state.cropSelection == nil)

        h.session.copy()
        await h.session.exportTask?.value

        let image = try decoded(try #require(h.pasteboard.data(forType: .png)))
        #expect(image.width == 200 && image.height == 120)
        #expect(h.state.tool == .crop)
        #expect(h.state.crop == nil)
        #expect(h.window.closed == 1)
    }

    @Test("Save applies a selection that was not applied once the file is chosen, and writes it")
    func saveWithASelection() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        select(h.state)
        let file = h.folder.url.appendingPathComponent("Part.png")
        h.window.chosenFile = file

        h.session.save()
        await h.session.exportTask?.value

        let image = try decoded(try Data(contentsOf: file))
        #expect(image.width == 20 && image.height == 20)
        #expect(h.state.crop == chosen)
        #expect(h.state.tool == .rectangle)
        #expect(h.window.closed == 1)
    }

    @Test("Cancel in the save panel leaves a selection that was not applied as it was")
    func saveCancelledWithASelection() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        select(h.state)
        h.window.chosenFile = nil

        h.session.save()
        await h.session.exportTask?.value

        #expect(try h.folder.fileNames().isEmpty)
        #expect(h.state.crop == nil)
        #expect(h.state.cropSelection == chosen)
        #expect(h.state.tool == .crop)
        #expect(h.window.closed == 0)
    }

    @Test("a copy that fails after the selection was applied is told, and an undo gives it back")
    func copyFailsWithASelection() async throws {
        let h = try harness(
            exporter: FailingExporter(error: EditorExporter.Failure.renderFailed), drawn: true)
        defer { h.tearDown() }
        select(h.state)

        h.session.copy()
        await h.session.exportTask?.value

        #expect(
            h.window.alerts.map { $0.content(in: english) } == [
                CaptureAlert.renderFailed.content(in: english)
            ])
        #expect(h.window.closed == 0)
        #expect(h.state.crop == chosen)
        h.state.undo()
        #expect(h.state.crop == nil)
        #expect(h.state.annotations.count == 1)
    }

    @Test("a save that fails after the selection was applied is told, and an undo gives it back")
    func saveFailsWithASelection() async throws {
        let h = try harness(
            exporter: FailingExporter(error: EditorExporter.Failure.renderFailed), drawn: true)
        defer { h.tearDown() }
        select(h.state)
        h.window.chosenFile = h.folder.url.appendingPathComponent("Part.png")

        h.session.save()
        await h.session.exportTask?.value

        #expect(
            h.window.alerts.map { $0.content(in: english) } == [
                CaptureAlert.renderFailed.content(in: english)
            ])
        #expect(h.window.closed == 0)
        #expect(h.state.crop == chosen)
        h.state.undo()
        #expect(h.state.crop == nil)
        #expect(h.state.annotations.count == 1)
    }

    // MARK: Decoration

    /// The decoration that the tests of the export use: white, 10 points of margin all round, no
    /// corners and no shadow, so that every pixel of the picture is known.
    private func decorate(_ state: EditorState) {
        state.setDecorated(true)
        state.setDecorationBackground(.solid(.white))
        state.setDecorationMargin(10)
        state.setDecorationCornerRadius(0)
        state.setDecorationShadow(0)
    }

    private func isWhite(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.alpha == 255 && pixel.red >= 253 && pixel.green >= 253 && pixel.blue >= 253
    }

    @Test("Copy puts the decorated picture on the clipboard when the decoration is on")
    func copyDecorated() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        decorate(h.state)

        h.session.copy()
        await h.session.exportTask?.value

        // 100 × 60 points at scale 2, and 10 points of margin each side: 240 × 160 pixels, with
        // the picture 20 pixels in.
        let image = try decoded(try #require(h.pasteboard.data(forType: .png)))
        #expect(image.width == 240 && image.height == 160)
        #expect(isWhite(image.pixel(column: 5, row: 5)))
        #expect(isWhite(image.pixel(column: 235, row: 155)))
        #expect(isGreen(image.pixel(column: 100, row: 70)))
        #expect(h.window.closed == 1)
        #expect(h.window.alerts.isEmpty)
    }

    @Test("Save writes the decorated picture into the file when the decoration is on")
    func saveDecorated() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        decorate(h.state)
        let file = h.folder.url.appendingPathComponent("Decorated.png")
        h.window.chosenFile = file

        h.session.save()
        await h.session.exportTask?.value

        let image = try decoded(try Data(contentsOf: file))
        #expect(image.width == 240 && image.height == 160)
        #expect(isWhite(image.pixel(column: 5, row: 5)))
        #expect(isGreen(image.pixel(column: 100, row: 70)))
        #expect(try h.folder.fileNames() == ["Decorated.png"])
        #expect(h.window.closed == 1)
    }

    @Test("with the decoration off, what is set in the panel is not in the picture")
    func copyUndecorated() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        decorate(h.state)
        h.state.setDecorated(false)

        h.session.copy()
        await h.session.exportTask?.value

        let image = try decoded(try #require(h.pasteboard.data(forType: .png)))
        #expect(image.width == 200 && image.height == 120)
        #expect(isGreen(image.pixel(column: 80, row: 50)))
    }

    @Test("the part that is kept is what is decorated, and a selection that was not applied counts")
    func copyCroppedAndDecorated() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        decorate(h.state)
        h.state.selectTool(.crop)
        h.state.pointerDown(at: CGPoint(x: 10, y: 10))
        h.state.pointerDragged(to: CGPoint(x: 50, y: 40), constrained: false)
        h.state.pointerUp(at: CGPoint(x: 50, y: 40), constrained: false)

        h.session.copy()
        await h.session.exportTask?.value

        // 40 × 30 points, with the margin: 60 × 50 points, 120 × 100 pixels.
        let image = try decoded(try #require(h.pasteboard.data(forType: .png)))
        #expect(image.width == 120 && image.height == 100)
        #expect(isWhite(image.pixel(column: 5, row: 5)))
        #expect(isGreen(image.pixel(column: 60, row: 50)))
    }

    @Test(
        "the decoration is not a change that would be lost: a window with only that closes at once"
    )
    func closeWithOnlyADecoration() throws {
        let h = try harness()
        defer { h.tearDown() }
        decorate(h.state)

        #expect(h.session.windowShouldClose())
        #expect(h.window.discardQuestions == 0)
    }

    @Test("a decorated export that fails is told, and the decoration is as it was")
    func decoratedFailure() async throws {
        let h = try harness(
            exporter: FailingExporter(error: EditorExporter.Failure.renderFailed), drawn: true)
        defer { h.tearDown() }
        decorate(h.state)
        let style = h.state.decorationStyle

        h.session.copy()
        await h.session.exportTask?.value

        #expect(
            h.window.alerts.map { $0.content(in: english) } == [
                CaptureAlert.renderFailed.content(in: english)
            ])
        #expect(h.window.closed == 0)
        #expect(h.state.isDecorated)
        #expect(h.state.decorationStyle == style)
        #expect(!h.state.isBusy)
    }

    @Test(
        "while a number is typed in the panel, the keys of editing are the field's, and ⌘S is the window's"
    )
    func shortcutsWhileTypingANumber() throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        h.window.isTypingInField = true

        #expect(!h.session.commands.handle(key("z", code: 6)))
        #expect(h.state.annotations.count == 1)
        #expect(h.session.commands.handle(key("s", code: 1)))
        #expect(h.window.panels.count == 1)
    }

    // MARK: Closing

    @Test("a window with nothing drawn closes at once")
    func closeNothingDrawn() throws {
        let h = try harness()
        defer { h.tearDown() }

        #expect(h.session.windowShouldClose())
        #expect(h.window.discardQuestions == 0)
    }

    @Test("a window with annotations asks first, and does not close while it waits")
    func closeAsks() throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }

        #expect(!h.session.windowShouldClose())
        #expect(h.window.discardQuestions == 1)
        #expect(h.window.closed == 0)
    }

    @Test("Keep Editing leaves the window and the annotations as they were")
    func closeKeep() throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        h.window.discards = false

        #expect(!h.session.windowShouldClose())

        #expect(h.window.closed == 0)
        #expect(h.state.annotations.count == 1)
    }

    @Test("Discard closes the window")
    func closeDiscard() throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        h.window.discards = true

        #expect(!h.session.windowShouldClose())

        #expect(h.window.closed == 1)
    }

    @Test("annotations that were undone are nothing to lose: the window closes at once")
    func closeAfterUndo() throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        h.state.undo()

        #expect(h.session.windowShouldClose())
        #expect(h.window.discardQuestions == 0)
    }

    @Test("a window with only a crop asks first: the crop is a change that would be lost")
    func closeCropped() throws {
        let h = try harness()
        defer { h.tearDown() }
        h.state.crop(to: CGRect(x: 30, y: 20, width: 40, height: 30))

        #expect(!h.session.windowShouldClose())
        #expect(h.window.discardQuestions == 1)
        #expect(h.window.closed == 0)
    }

    @Test("a crop that was undone is nothing to lose: the window closes at once")
    func closeAfterUndoingTheCrop() throws {
        let h = try harness()
        defer { h.tearDown() }
        h.state.crop(to: CGRect(x: 30, y: 20, width: 40, height: 30))
        h.state.undo()

        #expect(h.session.windowShouldClose())
        #expect(h.window.discardQuestions == 0)
    }

    @Test("a selection that was not applied is nothing to lose: the window closes at once")
    func closeWithASelection() throws {
        let h = try harness()
        defer { h.tearDown() }
        select(h.state)

        #expect(h.state.cropSelection != nil)
        #expect(h.session.windowShouldClose())
        #expect(h.window.discardQuestions == 0)
    }

    @Test("while a copy or a save is going on, or a question is open, the window does not close")
    func closeWhileBusy() throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }

        h.state.beginExport()
        #expect(!h.session.windowShouldClose())
        h.state.endExport()

        h.window.hasSheet = true
        #expect(!h.session.windowShouldClose())
        #expect(h.window.discardQuestions == 0)
        #expect(h.window.closed == 0)
    }

    // MARK: The shortcuts

    @Test("the shortcuts reach the session: ⌘C copies, ⌘S asks for a file, ⌘W closes the window")
    func shortcuts() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        // The annotation that was drawn is selected, and ⌘C would copy that; with nothing
        // selected, ⌘C copies the picture.
        h.state.escape()

        #expect(h.session.commands.handle(key("w", code: 13)))
        #expect(h.window.performCloses == 1)

        #expect(h.session.commands.handle(key("s", code: 1)))
        #expect(h.window.panels.count == 1)

        #expect(h.session.commands.handle(key("c", code: 8)))
        await h.session.exportTask?.value
        #expect(h.window.closed == 1)
    }

    @Test("⌘C with an annotation selected copies the annotation: nothing is exported or closed")
    func copyShortcutWithASelection() async throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        #expect(h.state.selection != nil)

        #expect(h.session.commands.handle(key("c", code: 8)))
        await h.session.exportTask?.value

        #expect(h.session.exportTask == nil)
        #expect(h.window.closed == 0)
        #expect(!h.state.isBusy)
        #expect(h.state.canPaste)

        // ⌘V puts it on the canvas, again with nothing exported.
        #expect(h.session.commands.handle(key("v", code: 9)))
        #expect(h.state.annotations.count == 2)
        #expect(h.window.closed == 0)
    }

    @Test("with a sheet on the window the shortcuts do nothing")
    func shortcutsWithASheet() throws {
        let h = try harness(drawn: true)
        defer { h.tearDown() }
        h.window.hasSheet = true

        #expect(h.session.commands.handle(key("w", code: 13)))
        #expect(h.session.commands.handle(key("s", code: 1)))
        #expect(h.session.commands.handle(key("c", code: 8)))

        #expect(h.window.performCloses == 0)
        #expect(h.window.panels.isEmpty)
        #expect(h.session.exportTask == nil)
    }

    // MARK: A text that is being typed

    /// A text of two letters on a green background, with the text tool pressed at (20, 10) and
    /// the letters in the text view still: the typing is not over.
    private func type(_ h: Harness, _ words: String = "Hi") {
        h.state.selectTool(.text)
        h.state.setColor(.green)
        h.state.setFilled(true)
        h.state.pointerDown(at: CGPoint(x: 20, y: 10))
        h.state.textChanged(to: words)
    }

    /// The pixel of the picture that is saved, at scale 2, that is inside the background of the
    /// text and left of its words: the green of the background, if the text is in the picture.
    private func insideTheBackground(_ image: RenderedImage, of box: CGRect) -> RenderedImage.Pixel
    {
        image.pixel(column: Int((box.minX + 4) * 2), row: Int((box.minY + 2) * 2))
    }

    @Test(
        "Copy with a text that is still being typed ends the typing, and the text is in the picture"
    )
    func copyWhileTyping() async throws {
        let h = try harness()
        defer { h.tearDown() }
        type(h)
        let box = try #require(h.state.textEditing).annotation.box

        h.session.copy()
        await h.session.exportTask?.value

        let image = try decoded(try #require(h.pasteboard.data(forType: .png)))
        #expect(isGreen(insideTheBackground(image, of: box)))
        #expect(!h.state.isEditingText)
        #expect(h.window.closed == 1)
        #expect(h.window.alerts.isEmpty)
    }

    @Test("Save with a text that is still being typed ends the typing before the panel is asked")
    func saveWhileTyping() async throws {
        let h = try harness()
        defer { h.tearDown() }
        let file = h.folder.url.appendingPathComponent("Typed.png")
        h.window.chosenFile = file
        type(h)
        let box = try #require(h.state.textEditing).annotation.box

        h.session.save()
        await h.session.exportTask?.value

        #expect(h.window.typingWhenAsked == [false])
        let image = try decoded(try Data(contentsOf: file))
        #expect(isGreen(insideTheBackground(image, of: box)))
        #expect(h.window.closed == 1)
    }

    @Test("a Save that is cancelled leaves the text that was typed: it is kept, and selected")
    func saveCancelledWhileTyping() async throws {
        let h = try harness()
        defer { h.tearDown() }
        h.window.chosenFile = nil
        type(h, "Hi")

        h.session.save()
        await h.session.exportTask?.value

        #expect(h.window.panels.count == 1)
        #expect(h.window.closed == 0)
        #expect(!h.state.isEditingText)
        #expect(h.state.annotations.map(\.text) == ["Hi"])
        #expect(h.state.selection == h.state.annotations.first?.id)
    }

    @Test("with a sheet on the window, Copy and Save leave the typing as it is")
    func exportWithASheetWhileTyping() throws {
        let h = try harness()
        defer { h.tearDown() }
        type(h)
        h.window.hasSheet = true

        h.session.copy()
        h.session.save()

        #expect(h.state.isEditingText)
        #expect(h.window.panels.isEmpty)
        #expect(h.session.exportTask == nil)
    }

    @Test(
        "closing the window ends the typing first: the words that were typed are a loss to ask about"
    )
    func closeWhileTyping() throws {
        let h = try harness()
        defer { h.tearDown() }
        type(h, "Hi")

        #expect(!h.session.windowShouldClose())

        #expect(h.window.discardQuestions == 1)
        #expect(!h.state.isEditingText)
        #expect(h.state.annotations.map(\.text) == ["Hi"])
    }

    @Test("closing the window while nothing is typed yet asks nothing: there is no text to lose")
    func closeWhileTypingNothing() throws {
        let h = try harness()
        defer { h.tearDown() }
        type(h, " \n ")

        #expect(h.session.windowShouldClose())

        #expect(h.window.discardQuestions == 0)
        #expect(!h.state.isEditingText)
        #expect(h.state.annotations.isEmpty)
    }

    @Test("⌘S ends the typing and asks for a file; ⌘Z is left to the text view")
    func shortcutsWhileTyping() throws {
        let h = try harness()
        defer { h.tearDown() }
        type(h)

        #expect(!h.session.commands.handle(key("z", code: 6)))
        #expect(h.state.isEditingText)
        #expect(h.window.panels.isEmpty)

        #expect(h.session.commands.handle(key("s", code: 1)))
        #expect(h.window.panels.count == 1)
        #expect(h.window.typingWhenAsked == [false])
    }

    @Test("while an input method is composing the shortcuts are not taken, ⌘S included")
    func shortcutsWhileComposing() throws {
        let h = try harness()
        defer { h.tearDown() }
        type(h)
        h.window.isComposing = true

        #expect(!h.session.commands.handle(key("s", code: 1)))
        #expect(!h.session.commands.handle(key("w", code: 13)))

        #expect(h.window.panels.isEmpty)
        #expect(h.window.performCloses == 0)
        #expect(h.state.isEditingText)
    }
}
