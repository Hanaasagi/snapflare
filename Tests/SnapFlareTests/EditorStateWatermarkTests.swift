import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

@MainActor
@Suite("EditorState watermark")
struct EditorStateWatermarkTests {
    private func defaults() -> UserDefaults {
        let d = UserDefaults(
            suiteName: "io.github.hanaasagi.snapflare.tests.watermark.\(UUID().uuidString)")!
        d.removePersistentDomain(forName: d.volatileDomainNames.first ?? "")
        return d
    }

    @Test("a new picture has no watermark; the text alone decides it")
    func presence() {
        let state = EditorState(imageSize: CGSize(width: 100, height: 80))
        #expect(!state.isWatermarkPresent)
        state.watermarkTextLive("  ")
        #expect(!state.isWatermarkPresent)
        state.watermarkTextLive(" 内部 ")
        #expect(state.isWatermarkPresent)
        #expect(state.watermark.renderedText == "内部")
        #expect(state.watermark.text == " 内部 ")
    }

    @Test("the first click applies the memory once; undo takes it off; reopening does not reapply")
    func history() {
        let d = defaults()
        let memory = EditorStyleMemory(defaults: d)
        memory.setWatermark(WatermarkSettings(text: "仅供张三审核", color: .blue, opacity: 40))
        let state = EditorState(imageSize: CGSize(width: 100, height: 80), memory: memory)
        state.selectTool(.watermark)
        #expect(state.watermark.text == "仅供张三审核")
        #expect(state.canUndo)
        state.undo()
        #expect(!state.isWatermarkPresent)
        state.selectTool(.select)
        state.selectTool(.watermark)
        #expect(!state.isWatermarkPresent)
        state.redo()
        #expect(state.watermark.text == "仅供张三审核")
        d.removePersistentDomain(forName: d.volatileDomainNames.first ?? "")
    }

    @Test("typing is one step when it ends, and is remembered; undo does not roll the memory back")
    func typing() {
        let d = defaults()
        let memory = EditorStyleMemory(defaults: d)
        let state = EditorState(imageSize: CGSize(width: 100, height: 80), memory: memory)
        state.selectTool(.watermark)
        state.watermarkTextLive("abc")
        #expect(!state.canUndo)
        state.endWatermarkText()
        #expect(state.canUndo)
        #expect(memory.watermark().text == "abc")
        state.undo()
        #expect(!state.isWatermarkPresent)
        #expect(memory.watermark().text == "abc")
        d.removePersistentDomain(forName: d.volatileDomainNames.first ?? "")
    }

    @Test("clearing keeps the color and opacity, and remembers the empty text")
    func clear() {
        let d = defaults()
        let memory = EditorStyleMemory(defaults: d)
        let state = EditorState(imageSize: CGSize(width: 100, height: 80), memory: memory)
        state.selectTool(.watermark)
        state.watermarkTextLive("abc")
        state.endWatermarkText()
        state.setWatermarkColor(.green)
        state.setWatermarkOpacity(60)
        // Deleting all the words in the field: live empty, then the typing ends.
        state.watermarkTextLive("")
        state.endWatermarkText()
        #expect(!state.isWatermarkPresent)
        #expect(state.watermark.color == .green)
        #expect(state.watermark.opacity == 60)
        #expect(memory.watermark().text == "")
        state.undo()
        #expect(state.watermark.text == "abc")
        d.removePersistentDomain(forName: d.volatileDomainNames.first ?? "")
    }

    @Test("a whole drag of the opacity slider is one step")
    func slider() {
        let state = EditorState(imageSize: CGSize(width: 100, height: 80))
        state.selectTool(.watermark)
        state.watermarkTextLive("x")
        state.endWatermarkText()
        state.beginAdjusting()
        state.setWatermarkOpacity(30)
        state.setWatermarkOpacity(50)
        state.setWatermarkOpacity(70)
        state.endAdjusting()
        #expect(state.watermark.opacity == 70)
        state.undo()
        #expect(state.watermark.opacity == 20)
    }

    @Test("the watermark tool is not remembered as the last tool, and draws nothing on the canvas")
    func tool() {
        let d = defaults()
        let memory = EditorStyleMemory(defaults: d)
        let state = EditorState(imageSize: CGSize(width: 100, height: 80), memory: memory)
        state.selectTool(.rectangle)
        state.selectTool(.watermark)
        #expect(memory.lastTool() == .rectangle)
        state.pointerDown(at: CGPoint(x: 10, y: 10))
        state.pointerUp(at: CGPoint(x: 40, y: 40), constrained: false)
        #expect(state.annotations.isEmpty)
        d.removePersistentDomain(forName: d.volatileDomainNames.first ?? "")
    }

    @Test("the field takes at most 16 characters")
    func textLimit() {
        let state = EditorState(imageSize: CGSize(width: 100, height: 80))
        state.watermarkTextLive(String(repeating: "字", count: 20))
        #expect(state.watermark.text.count == 16)
        #expect(
            WatermarkSettings(text: String(repeating: "a", count: 30), color: .red, opacity: 20)
                .text.count == 16)
    }

    @Test("the density lever is one step and is remembered; a drag is one step")
    func density() {
        let d = defaults()
        let memory = EditorStyleMemory(defaults: d)
        let state = EditorState(imageSize: CGSize(width: 100, height: 80), memory: memory)
        state.setWatermarkDensity(.dense)
        #expect(state.watermark.density == .dense)
        #expect(memory.watermark().density == .dense)
        #expect(state.canUndo)
        state.undo()
        #expect(state.watermark.density == .sparse)
        state.beginWatermarkDensityDrag()
        state.previewWatermarkDensity(.dense)
        state.previewWatermarkDensity(.sparse)
        state.previewWatermarkDensity(.dense)
        state.endWatermarkDensityDrag()
        #expect(state.watermark.density == .dense)
        d.removePersistentDomain(forName: d.volatileDomainNames.first ?? "")
    }

    @Test("a watermark is an edit that asks before closing")
    func hasEdits() {
        let state = EditorState(imageSize: CGSize(width: 100, height: 80))
        #expect(!state.hasEdits)
        state.watermarkTextLive("x")
        state.endWatermarkText()
        #expect(state.hasEdits)
    }
}
