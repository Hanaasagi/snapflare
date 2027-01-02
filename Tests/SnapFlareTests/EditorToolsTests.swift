import AppKit
import CoreGraphics
import Testing

@testable import SnapFlare

/// The tools of the main bar (F-005): thirteen of them in the order of the bar, each with
/// a name and a picture in both languages, and the line, which is drawn, selected, changed and
/// remembered as the arrow is, without the head.
@MainActor
@Suite("EditorTools")
struct EditorToolsTests {
    private func makeState() -> EditorState {
        EditorState(
            imageSize: CGSize(width: 400, height: 300), viewport: CGSize(width: 800, height: 600))
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func drag(
        _ state: EditorState, from start: CGPoint, to end: CGPoint, constrained: Bool = false
    ) {
        state.pointerDown(at: start)
        state.pointerDragged(to: end, constrained: constrained)
        state.pointerUp(at: end, constrained: constrained)
    }

    // MARK: The tools

    @Test("the tools are the thirteen of the bar, in its order, the crop last")
    func order() {
        #expect(
            EditorTool.allCases == [
                .select, .arrow, .line, .rectangle, .ellipse, .pen, .highlight, .spotlight,
                .text, .step, .mosaic, .watermark, .crop,
            ])
        #expect(
            EditorTool.allCases.map(\.rawValue) == [
                "select", "arrow", "line", "rectangle", "ellipse", "pen", "highlight",
                "spotlight", "text", "step", "mosaic", "watermark", "crop",
            ])
    }

    @Test("every tool but the select, the watermark and the crop draws a kind of its own")
    func kinds() {
        #expect(
            EditorTool.allCases.map(\.kind) == [
                nil, .arrow, .line, .rectangle, .ellipse, .pen, .highlight, .spotlight, .text,
                .step, .mosaic, nil, nil,
            ])
        let drawn = EditorTool.allCases.compactMap(\.kind)
        #expect(Set(drawn).count == drawn.count)
    }

    @Test("every tool has a name in the catalog and a picture, in both languages")
    func namesAndPictures() throws {
        for language in ["en", "zh-Hans"] {
            let path = try #require(Bundle.snapflare.path(forResource: language, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            var keys = EditorTool.allCases.map { "editor.tool.\($0.rawValue)" }
            keys.append("editor.attr.dim")
            for key in keys {
                let text = bundle.localizedString(forKey: key, value: "<missing>", table: nil)
                #expect(text != "<missing>", "\(key) is missing for \(language)")
            }
        }
        for tool in EditorTool.allCases {
            let name = EditorIcon.tool(tool).assetName
            #expect(Bundle.snapflare.image(forResource: NSImage.Name(name)) != nil, "\(name)")
        }
    }

    // MARK: The line

    @Test("with the line tool a drag draws a line, which is selected, with the look of the tool")
    func drawing() throws {
        let state = makeState()
        state.selectTool(.line)
        state.setColor(.blue)
        state.setWidth(.thick)
        drag(state, from: point(50, 40), to: point(250, 160))

        let made = try #require(state.annotations.first)
        #expect(state.annotations.count == 1)
        #expect(made.kind == .line)
        #expect(made.start == point(50, 40) && made.end == point(250, 160))
        #expect(made.style.color == .blue && made.style.width == .thick)
        #expect(state.selection == made.id)
        #expect(state.attributes == .controls(kind: .line, style: made.style))
    }

    @Test("a click makes no line, and a drag with shift makes one at a multiple of 45 degrees")
    func clickAndShift() throws {
        let state = makeState()
        state.selectTool(.line)
        drag(state, from: point(50, 40), to: point(51, 41))
        #expect(state.annotations.isEmpty)

        drag(state, from: point(50, 40), to: point(250, 70), constrained: true)
        let made = try #require(state.annotations.first)
        #expect(made.start == point(50, 40))
        #expect(made.end.y == 40 && made.end.x > 50)
    }

    @Test("a line and an arrow each remember the look they were given")
    func eachRemembersItsLook() {
        let state = makeState()
        state.selectTool(.arrow)
        state.setColor(.green)
        state.setWidth(.thin)
        state.selectTool(.line)
        #expect(state.toolStyle(of: .line).color == .red)
        #expect(state.toolStyle(of: .line).width == .medium)
        state.setColor(.purple)
        #expect(state.toolStyle(of: .arrow).color == .green)
        #expect(state.toolStyle(of: .line).color == .purple)
    }

    @Test("the line is picked on its length with the select tool, and not away from it")
    func picking() throws {
        let state = makeState()
        state.selectTool(.line)
        drag(state, from: point(50, 40), to: point(250, 40))
        state.selectTool(.select)
        state.pointerDown(at: point(150, 120))
        state.pointerUp(at: point(150, 120), constrained: false)
        #expect(state.selection == nil)

        state.pointerDown(at: point(150, 42))
        state.pointerUp(at: point(150, 42), constrained: false)
        #expect(state.selection == state.annotations.first?.id)
    }

    @Test("dragging an end of the selected line moves that end only, and undo puts it back")
    func draggingAnEnd() throws {
        let state = makeState()
        state.selectTool(.line)
        drag(state, from: point(50, 40), to: point(250, 40))
        // The line is selected, so its handles are live with any tool.
        drag(state, from: point(250, 40), to: point(300, 120))
        let moved = try #require(state.annotations.first)
        #expect(state.annotations.count == 1)
        #expect(moved.start == point(50, 40) && moved.end == point(300, 120))

        state.undo()
        let back = try #require(state.annotations.first)
        #expect(back.end == point(250, 40))
    }

    @Test("a line is moved whole by its middle, copied, pasted and deleted like any annotation")
    func movedCopiedDeleted() throws {
        let state = makeState()
        state.selectTool(.line)
        drag(state, from: point(50, 40), to: point(250, 40))
        state.selectTool(.select)
        drag(state, from: point(150, 41), to: point(170, 91))
        let moved = try #require(state.annotations.first)
        #expect(moved.start == point(70, 90) && moved.end == point(270, 90))

        state.copySelection()
        state.paste()
        #expect(state.annotations.map(\.kind) == [.line, .line])
        state.deleteSelection()
        #expect(state.annotations.count == 1)
    }

    @Test("the line is drawn over what comes before it and under what comes after")
    func stacking() {
        let state = makeState()
        state.selectTool(.rectangle)
        drag(state, from: point(40, 40), to: point(120, 100))
        state.selectTool(.line)
        drag(state, from: point(30, 70), to: point(200, 70))
        state.selectTool(.ellipse)
        drag(state, from: point(60, 50), to: point(160, 120))
        #expect(state.annotations.map(\.kind) == [.rectangle, .line, .ellipse])
    }
}
