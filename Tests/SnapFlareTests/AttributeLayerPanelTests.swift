import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The window of the layer of the attributes (M10.4): what kind of window it is, how large it
/// wants to be, that it goes where it is told and goes with the editor window, and that it is part
/// of the editor on the screen. The windows are made and never shown.
@MainActor
@Suite("AttributeLayerPanel")
struct AttributeLayerPanelTests {
    private func state(tool: EditorTool = .arrow) -> EditorState {
        let state = EditorState(
            imageSize: CGSize(width: 800, height: 500), viewport: CGSize(width: 900, height: 600))
        state.selectTool(tool)
        return state
    }

    private func editorWindow() -> EditorWindow {
        _ = NSApplication.shared
        let window = EditorWindow(
            contentRect: CGRect(x: 0, y: 0, width: 900, height: 600),
            styleMask: EditorWindowChrome.styleMask, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        return window
    }

    private func placement(
        edge: AttributeLayerGeometry.Edge = .above, x: CGFloat = 300, y: CGFloat = 700
    ) -> AttributeLayerGeometry.Placement {
        AttributeLayerGeometry.Placement(
            frame: CGRect(x: x, y: y, width: 451, height: 47), caretX: 80, edge: edge)
    }

    /// What the card asks for on its own, in a hosting view.
    private func cardSize(_ state: EditorState) -> CGSize {
        NSHostingView(rootView: AttributeLayerCard(state: state)).fittingSize
    }

    // MARK: What it is

    @Test("it is a borderless panel that never takes the keyboard and does not activate the app")
    func kind() {
        let panel = AttributeLayerPanel(
            editor: editorWindow(), state: state(), auto: AutoMosaic(state: state(), detect: { [] })
        )
        #expect(panel.styleMask.contains(.borderless))
        #expect(panel.styleMask.contains(.nonactivatingPanel))
        #expect(!panel.canBecomeKey)
        #expect(!panel.canBecomeMain)
        #expect(!panel.isOpaque)
        #expect(panel.backgroundColor == .clear)
        #expect(panel.hasShadow)
        #expect(!panel.hidesOnDeactivate)
        #expect(!panel.isMovable)
        #expect(!panel.isReleasedWhenClosed)
    }

    @Test("its window number is there from the start, which a capture that keeps it goes by")
    func hasANumber() {
        let panel = AttributeLayerPanel(
            editor: editorWindow(), state: state(), auto: AutoMosaic(state: state(), detect: { [] })
        )
        #expect(panel.windowNumber > 0)
    }

    @Test("it has a title for VoiceOver and the window list, in both languages")
    func title() {
        for language in ["en", "zh-Hans"] {
            let locale = Locale(identifier: language)
            let panel = AttributeLayerPanel(
                editor: editorWindow(), state: state(),
                auto: AutoMosaic(state: state(), detect: { [] }), locale: locale)
            #expect(!panel.title.isEmpty)
            #expect(panel.title == RecentsText.string("editor.layer.title", locale: locale))
        }
    }

    // MARK: How large

    @Test("it asks for the size of the card of the state it shows: 47 high and as wide as its row")
    func fittingSizeIsTheCard() {
        let state = state()
        let panel = AttributeLayerPanel(
            editor: editorWindow(), state: state, auto: AutoMosaic(state: state, detect: { [] }))
        let size = panel.fittingSize()
        #expect(size == cardSize(state))
        #expect(size.height == AttributeLayerGeometry.layerHeight)
        #expect(size.width > 100)
    }

    @Test("another tool is another width, and the panel follows once the main loop has turned")
    func fittingSizeFollowsTheTool() {
        let state = state()
        let panel = AttributeLayerPanel(
            editor: editorWindow(), state: state, auto: AutoMosaic(state: state, detect: { [] }))
        var told = 0
        panel.onSizeChange = { told += 1 }
        let arrow = panel.fittingSize()

        // The pen has no style group, so its card is narrower than the arrow's (M11.12: the arrow
        // and a shape are now as wide as each other, both having one group of two pictures).
        state.selectTool(.pen)
        let pen = cardSize(state)
        #expect(pen.width < arrow.width)

        // SwiftUI updates the hosting view in a turn of the run loop; the panel tells that it did.
        var size = arrow
        let deadline = Date().addingTimeInterval(20)
        while size != pen, Date() < deadline {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.005))
            size = panel.fittingSize()
        }
        #expect(size == pen)
        #expect(told > 0)
    }

    // MARK: Where it is

    @Test("it goes where it is told, and is a child of the editor window, above it")
    func showAndHide() {
        let editor = editorWindow()
        let panel = AttributeLayerPanel(
            editor: editor, state: state(), auto: AutoMosaic(state: state(), detect: { [] }))
        let target = placement()

        panel.show(target)
        #expect(panel.frame == target.frame)
        #expect(panel.parent === editor)
        #expect(editor.childWindows?.contains(panel) == true)

        panel.hide()
        #expect(panel.parent == nil)
        #expect(editor.childWindows?.contains(panel) != true)
        #expect(!panel.isVisible)
    }

    @Test("the card is told on which edge the caret is and where its tip is")
    func caretIsPassedOn() {
        let panel = AttributeLayerPanel(
            editor: editorWindow(), state: state(), auto: AutoMosaic(state: state(), detect: { [] })
        )
        panel.show(placement(edge: .above, x: 300, y: 700))
        #expect(panel.look.edge == .above)
        #expect(panel.look.caretX == 80)

        var turned = placement(edge: .below, x: 340, y: 650)
        turned.caretX = 120
        panel.show(turned)
        #expect(panel.look.edge == .below)
        #expect(panel.look.caretX == 120)
    }

    @Test("the caret is on the lower edge of a card above the button, on the upper one under it")
    func cardCaretSide() throws {
        let band = Int(AttributeLayerGeometry.caretHeight)
        let tip = 300
        for edge in [AttributeLayerGeometry.Edge.above, .below] {
            let card = AttributeLayerCard(state: state(), edge: edge, caretX: CGFloat(tip))
            let picture = try #require(RenderedImage(card))
            #expect(picture.height == Int(AttributeLayerGeometry.layerHeight), "\(edge)")
            let bandRows = edge == .above ? (picture.height - band)..<picture.height : 0..<band
            let bodyRows = edge == .above ? 0..<(picture.height - band) : band..<picture.height

            // Beside the caret the band is clear: the card is not in it, nor is its row.
            for row in bandRows {
                let drawn = picture.runs(inRow: row) { !$0.isEmpty }
                    .filter { $0.upperBound < tip - 8 || $0.lowerBound > tip + 8 }
                #expect(drawn.isEmpty, "\(edge), row \(row): \(drawn)")
            }
            // The caret is in it, where its tip is, and the card is in the rest.
            let caretRow = edge == .above ? bandRows.lowerBound : bandRows.upperBound - 1
            #expect(!picture.pixel(column: tip, row: caretRow).isEmpty, "\(edge)")
            #expect(!picture.pixel(column: 200, row: bodyRows.lowerBound + 20).isEmpty, "\(edge)")

            // The row of the attributes is in the middle of the card, not of the card and its
            // caret: what is dark in it (the text and the icons) is as far from the one end of
            // the card as from the other.
            let dark = (0..<picture.height).filter { row in
                !picture.runs(inRow: row) { $0.isDark }.isEmpty
            }
            let first = try #require(dark.first, "\(edge)")
            let last = try #require(dark.last, "\(edge)")
            let middle = Double(first + last + 1) / 2
            let bodyMiddle = Double(bodyRows.lowerBound + bodyRows.upperBound) / 2
            #expect(abs(middle - bodyMiddle) < 2, "\(edge): \(middle) and \(bodyMiddle)")
        }
    }

    @Test("it is put somewhere else without being made a child again")
    func showAgain() {
        let editor = editorWindow()
        let panel = AttributeLayerPanel(
            editor: editor, state: state(), auto: AutoMosaic(state: state(), detect: { [] }))
        panel.show(placement(x: 300, y: 700))
        panel.show(placement(edge: .below, x: 340, y: 650))

        #expect(panel.frame == CGRect(x: 340, y: 650, width: 451, height: 47))
        #expect(editor.childWindows?.filter { $0 === panel }.count == 1)
    }

    @Test("hiding a panel that was never shown does no harm")
    func hideFirst() {
        let panel = AttributeLayerPanel(
            editor: editorWindow(), state: state(), auto: AutoMosaic(state: state(), detect: { [] })
        )
        panel.hide()
        #expect(panel.parent == nil)
    }

    // MARK: Part of the editor on the screen

    @Test("a capture keeps the layer as it keeps the editor: both are in the numbers, others not")
    func capturedWithTheEditor() {
        let editor = editorWindow()
        let panel = AttributeLayerPanel(
            editor: editor, state: state(), auto: AutoMosaic(state: state(), detect: { [] }))
        let other = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled],
            backing: .buffered, defer: false)
        other.isReleasedWhenClosed = false

        let all = EditorWindow.windowIDs(of: [editor, panel, other], isVisible: { _ in true })
        #expect(all == [CGWindowID(editor.windowNumber), CGWindowID(panel.windowNumber)])

        // A layer that is not on the screen is not in it, and neither is an editor that is not.
        let editorOnly = EditorWindow.windowIDs(
            of: [editor, panel, other], isVisible: { $0 === editor })
        #expect(editorOnly == [CGWindowID(editor.windowNumber)])
        let layerOnly = EditorWindow.windowIDs(
            of: [editor, panel, other], isVisible: { $0 === panel })
        #expect(layerOnly == [CGWindowID(panel.windowNumber)])
        #expect(EditorWindow.windowIDs(of: [editor, panel], isVisible: { _ in false }).isEmpty)
    }
}
