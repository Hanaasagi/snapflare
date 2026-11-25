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
    }

    /// An exporter that fails as it is told, for the failures that cannot be made to happen to
    /// the real one.
    private struct FailingExporter: EditorExporting {
        let error: any Error
        var suggestedFileName: String { "Failing.png" }
        var suggestedFolder: URL { URL(fileURLWithPath: "/nonexistent/snapflare-tests") }
        func copy(_ shot: Shot, annotations: [Annotation]) async throws { throw error }
        func save(_ shot: Shot, annotations: [Annotation], to url: URL) async throws {
            throw error
        }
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
            imageSize: CGSize(width: 100, height: 60), viewport: CGSize(width: 900, height: 600))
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
            hasSheet: { window.hasSheet }, isComposing: { window.isComposing })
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
        String(localized: String.LocalizationValue(key), bundle: .snapflare)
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

        #expect(h.window.alerts.map(\.content) == [CaptureAlert.renderFailed.content])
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

        let content = try #require(h.window.alerts.first?.content)
        #expect(content == CaptureAlert.captureFailed(ClipboardWriter.Failure.writeFailed).content)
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

        let content = try #require(h.window.alerts.first?.content)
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

        #expect(h.window.alerts.map(\.content) == [CaptureAlert.renderFailed.content])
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
