import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("Text callout")
struct CalloutTests {
    private let box = CGRect(x: 100, y: 100, width: 200, height: 40)
    private let picture = CGRect(x: 0, y: 0, width: 500, height: 400)

    @Test func contour() throws {
        let cases: [(CGPoint, CalloutTarget.Side)] = [
            (CGPoint(x: 200, y: 10), .top), (CGPoint(x: 400, y: 120), .right),
            (CGPoint(x: 160, y: 300), .bottom), (CGPoint(x: 0, y: 110), .left),
        ]
        for (point, side) in cases {
            let shape = try #require(
                CalloutGeometry(box: box, size: .pt24, target: CalloutTarget(point: point)))
            #expect(shape.side == side)
            #expect(shape.path.contains(CGPoint(x: box.midX, y: box.midY)))
            let base = shape.triangle
            let middle = CGPoint(
                x: (base[0].x + base[2].x + 2 * point.x) / 4,
                y: (base[0].y + base[2].y + 2 * point.y) / 4)
            #expect(shape.path.contains(middle))
            #expect(Plane.distance(from: middle, toPolygon: base) == 0)
            let bounds = shape.path.boundingBoxOfPath
            let expected = box.union(CGRect(origin: point, size: .zero))
            // CoreGraphics' circular arcs can extend by a few ulps.
            #expect(abs(bounds.minX - expected.minX) < 1e-10)
            #expect(abs(bounds.minY - expected.minY) < 1e-10)
            #expect(abs(bounds.maxX - expected.maxX) < 1e-10)
            #expect(abs(bounds.maxY - expected.maxY) < 1e-10)
        }
    }

    @Test func cornerAndFold() throws {
        let tip = CGPoint(x: 405, y: 160)
        let tail = try #require(
            CalloutGeometry(
                box: box, size: .pt24,
                target: CalloutTarget(point: tip, side: .bottom)))
        #expect(tail.side == .bottom)
        #expect(tail.triangle[0].x <= box.maxX - tail.radius)
        #expect(
            CalloutGeometry(box: box, size: .pt24, target: CalloutTarget(point: tip))?.side
                == .right)
        #expect(
            CalloutGeometry(
                box: box, size: .pt24,
                target: CalloutTarget(point: CGPoint(x: 200, y: 142))) == nil)
        for x: CGFloat in [0, 300] {
            for y: CGFloat in [0, 360] {
                let body = CGRect(origin: CGPoint(x: x, y: y), size: box.size)
                let point = CalloutGeometry.initialTip(for: body, within: picture)
                #expect(picture.contains(point))
                #expect(Plane.signedDistance(from: point, toRectangle: body) >= 26)
            }
        }
    }

    @MainActor
    private func typing() -> EditorState {
        let state = EditorState(imageSize: picture.size, viewport: picture.size)
        state.actualSize()
        state.selectTool(.text)
        state.setTextBackground(.callout)
        state.pointerDown(at: box.origin)
        state.textChanged(to: "这里集合")
        return state
    }

    @MainActor
    @Test func directDragAndHistory() throws {
        let s = typing()
        let draft = try #require(s.chromeAnnotation)
        let tip = try #require(draft.callout?.point)
        #expect(s.chromeGrab(at: tip) == .handle(.calloutTip))
        #expect(EditorCursor.at(tip, in: s) == .crosshair)
        let destination = CGPoint(x: 385, y: 290)
        s.pointerDown(at: tip)
        #expect(!s.isEditingText)
        s.pointerDragged(to: box.origin, constrained: false)
        #expect(s.selectedAnnotation?.calloutGeometry == nil)
        s.pointerDragged(to: destination, constrained: false)
        s.pointerUp(at: destination, constrained: false)
        let done = try #require(s.selectedAnnotation)
        #expect(done.box == draft.box)
        #expect(done.callout?.point == destination)
        #expect(s.annotations.count == 1)
        s.pointerDown(at: destination)
        s.pointerDragged(to: tip, constrained: false)
        s.escape()
        #expect(s.annotations == [done])
        s.undo()
        #expect(s.annotations.first?.callout?.point == tip)
        s.redo()
        #expect(s.annotations == [done])
        s.undo()
        s.undo()
        #expect(s.annotations.isEmpty)
    }

    @MainActor
    @Test func editMoveAndPaste() throws {
        let s = typing()
        s.endTextEditing()
        let original = try #require(s.selectedAnnotation)
        let tip = try #require(original.callout?.point)
        let hit = CGPoint(x: 118, y: 114)
        s.pointerDown(at: hit)
        s.textChanged(to: "From here\n到这里")
        s.setTextSize(.pt36)
        s.endTextEditing()
        let covered = try #require(s.selectedAnnotation)
        #expect(covered.callout?.point == tip)
        #expect(covered.calloutGeometry == nil)
        let proxy = try #require(ObjectChrome(of: covered, unit: 1).handles.first)
        #expect(proxy.handle == .calloutTip && proxy.center != tip)
        s.pointerDown(at: proxy.center)
        s.pointerUp(at: proxy.center, constrained: false)
        #expect(s.selectedAnnotation == covered)
        s.selectTool(.select)
        s.pointerDown(at: hit)
        s.pointerUp(at: CGPoint(x: 268, y: 214), constrained: false)
        let moved = try #require(s.selectedAnnotation)
        #expect(moved.start == CGPoint(x: 250, y: 200))
        #expect(moved.callout?.point == tip)
        #expect(moved.calloutGeometry != nil)
        for background in [TextBackground.solid, .none, .callout] {
            s.setTextBackground(background)
            #expect(s.selectedAnnotation?.box == moved.box)
            #expect(s.selectedAnnotation?.callout?.point == tip)
            #expect((s.selectedAnnotation?.calloutGeometry != nil) == (background == .callout))
        }
        s.copySelection()
        s.paste()
        let copy = try #require(s.selectedAnnotation)
        #expect(copy.id != moved.id)
        let target = try #require(copy.callout?.point)
        #expect(target.x - tip.x == copy.start.x - moved.start.x)
        #expect(target.y - tip.y == copy.start.y - moved.start.y)
        #expect(s.nudge(by: CGSize(width: 1, height: 0)))
        #expect(s.selectedAnnotation?.callout?.point == target)
        #expect(s.annotations.first?.callout?.point == tip)
    }

    @MainActor
    @Test func grabBeforeTrimming() throws {
        let s = typing()
        s.endTextEditing()
        s.pointerDown(at: CGPoint(x: 110, y: 108))
        s.textChanged(to: "这里集合\n")
        let draft = try #require(s.chromeAnnotation)
        #expect(draft.calloutGeometry == nil)
        let proxy = try #require(
            ObjectChrome(of: draft, unit: 1, typing: true, visible: picture).handles.first)
        let newTip = CGPoint(x: 300, y: 325)
        s.pointerDown(at: proxy.center)
        s.pointerUp(at: newTip, constrained: false)
        #expect(!s.isEditingText)
        #expect(s.selectedAnnotation?.text == "这里集合")
        #expect(s.selectedAnnotation?.callout?.point == newTip)
    }

    @MainActor
    @Test func selectionAndHit() throws {
        let s = typing()
        s.endTextEditing()
        let original = try #require(s.selectedAnnotation)
        let tip = try #require(original.callout?.point)
        let end = CGPoint(x: 410, y: 320)
        s.pointerDown(at: tip)
        s.pointerUp(at: end, constrained: false)
        let text = try #require(s.selectedAnnotation)
        let tail = try #require(text.calloutGeometry)
        let point = CGPoint(
            x: (tail.triangle[0].x + tail.triangle[2].x + end.x) / 3,
            y: (tail.triangle[0].y + tail.triangle[2].y + end.y) / 3)
        #expect(text.isHit(at: point, tolerance: 0))
        #expect(!text.isHit(at: CGPoint(x: 110, y: 310), tolerance: 5))
        #expect(text.paintedBounds.maxX == end.x)
        for scale: CGFloat in [0.5, 1, 2] {
            let chrome = ObjectChrome(of: text, unit: 1 / scale)
            var plain = text
            plain.style.textBackground = .none
            #expect(chrome.frame == ObjectChrome(of: plain, unit: 1 / scale).frame)
            #expect(chrome.frame?.height == max(text.box.height + 4 / scale, 28 / scale))
            #expect(chrome.handles.map(\.handle) == [.calloutTip, .textSize])
            #expect(chrome.handles[0].diameter * scale == 10)
            #expect(
                chrome.grab(at: CGPoint(x: end.x + 9 / scale, y: end.y)) == .handle(.calloutTip))
        }
        s.escape()
        #expect(EditorCursor.at(point, in: s) == .arrow)
        s.selectTool(.select)
        #expect(EditorCursor.at(point, in: s) == .arrow)
        s.selectTool(.text)
        s.pointerDown(at: point)
        #expect(s.selectedAnnotation == text)
        #expect(!s.isEditingText)
        let size = try #require(ObjectChrome(of: text, unit: 1).handles.last)
        s.pointerDown(at: size.center)
        s.pointerUp(at: end, constrained: false)
        #expect(s.selectedAnnotation?.style.textSize != .pt24)
        #expect(s.selectedAnnotation?.callout?.point == end)
    }

    @MainActor
    @Test func longTextInNarrowCrop() throws {
        let s = typing()
        s.textChanged(to: String(repeating: "Very long text", count: 5))
        s.endTextEditing()
        let text = try #require(s.selectedAnnotation)
        let crop = CGRect(x: 100, y: 90, width: 120, height: 110)
        let chrome = ObjectChrome(of: text, unit: 1, visible: crop)
        let proxy = try #require(chrome.handles.first)
        #expect(proxy.handle == .calloutTip && crop.contains(proxy.center))
        #expect(!text.box.contains(proxy.center))
        #expect(chrome.grab(at: proxy.center) == .handle(.calloutTip))
    }

    @MainActor
    @Test func defaultsAndEmpty() throws {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        for background in TextBackground.allCases {
            let s = EditorState(imageSize: picture.size, viewport: picture.size, memory: memory)
            s.selectTool(.text)
            s.setTextBackground(background)
            #expect(memory.style(for: .text).textBackground == background)
            #expect(!memory.style(for: .text).isFilled)
            s.pointerDown(at: box.origin)
            s.textChanged(to: "  \n")
            #expect(s.chromeAnnotation == nil)
            s.endTextEditing()
            #expect(!s.canUndo && s.annotations.isEmpty)
        }
    }
}
