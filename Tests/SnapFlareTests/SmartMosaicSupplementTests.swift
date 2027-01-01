import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

@MainActor
@Suite("Smart mosaic supplement")
struct SmartMosaicSupplementTests {
    private func state() -> EditorState {
        EditorState(
            imageSize: CGSize(width: 400, height: 300), viewport: CGSize(width: 400, height: 300))
    }

    private func targets() -> [SmartTarget] {
        [
            SmartTarget(
                id: 1, rect: CGRect(x: 10, y: 10, width: 80, height: 20), categories: [.secret]),
            SmartTarget(
                id: 2, rect: CGRect(x: 10, y: 50, width: 80, height: 20), categories: [.name]),
            SmartTarget(
                id: 3, rect: CGRect(x: 10, y: 90, width: 80, height: 20), categories: [.phoneNumber]
            ),
        ]
    }

    @Test("presets use the categories the detector already knows")
    func presets() {
        #expect(SmartPreset.off.categories(custom: nil).isEmpty)
        #expect(SmartPreset.basic.categories(custom: nil) == [.secret])
        #expect(
            SmartPreset.standard.categories(custom: nil)
                == [.secret, .phoneNumber, .email, .idNumber, .bankCard])
        #expect(SmartPreset.custom.categories(custom: [.name]) == [.name])
        #expect(SmartPreset.custom.categories(custom: nil).isEmpty)
    }

    @Test("counts say what was found; exclusions hide one target without changing the count")
    func countsAndExclusions() {
        var settings = SmartMosaicSettings(preset: .custom, custom: [.secret, .name], excluded: [])
        let found = targets()
        let counts = SmartMosaicModel.counts(found)
        #expect(counts[.secret] == 1)
        #expect(counts[.name] == 1)
        #expect(counts[.phoneNumber] == 1)
        #expect(SmartMosaicModel.selectedTargets(found, settings: settings).map(\.id) == [1, 2])
        settings.excluded = [1]
        #expect(SmartMosaicModel.selectedTargets(found, settings: settings).map(\.id) == [2])
        #expect(SmartMosaicModel.counts(found)[.secret] == 1)
    }

    @Test("memory keeps the last non-off position and a cleared custom combination")
    func memory() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        #expect(memory.smartInitialSettings().preset == .standard)
        memory.rememberSmartPreset(.basic)
        memory.rememberSmartCustom([])
        #expect(memory.smartInitialSettings().preset == .basic)
        #expect(memory.smartCustom() == [])
        memory.rememberSmartCustom([.name])
        memory.rememberSmartPreset(.custom)
        let next = memory.smartInitialSettings()
        #expect(next.preset == .custom)
        #expect(next.custom == [.name])
        memory.rememberSmartPreset(.off)
        #expect(memory.smartInitialSettings().preset == .custom)
    }

    @Test("the lever snaps at the midpoints of the four positions")
    func leverGeometry() {
        let width: CGFloat = 240
        #expect(SmartMosaicLeverGeometry.index(forX: 0, width: width) == 0)
        #expect(SmartMosaicLeverGeometry.index(forX: 59, width: width) == 0)
        #expect(SmartMosaicLeverGeometry.index(forX: 61, width: width) == 1)
        #expect(SmartMosaicLeverGeometry.index(forX: 239, width: width) == 3)
        #expect(SmartMosaicLeverGeometry.index(forX: 999, width: width) == 3)
        #expect(
            SmartMosaicLeverGeometry.draggedIndex(startX: 30, translation: 60, width: width) == 1)
    }

    @Test("choosing a position and toggling a category are steps of the history")
    func history() {
        let state = state()
        state.setSmartTargets(targets())
        #expect(state.autoRegionCount == 2)
        state.selectSmartPreset(.basic, customFallback: [])
        #expect(state.autoRegionCount == 1)
        state.undo()
        #expect(state.autoRegionCount == 2)
        #expect(state.smartSettings.preset == .standard)
        state.selectSmartPreset(.custom, customFallback: [])
        state.toggleSmartCategory(.name)
        #expect(state.smartSelectedCategories.contains(.name))
        state.undo()
        #expect(!state.smartSelectedCategories.contains(.name))
    }

    @Test("a lever drag is one step on release and restores on cancel")
    func leverDragHistory() {
        let state = state()
        state.setSmartTargets(targets())
        state.beginSmartLeverDrag()
        state.previewSmartPreset(.off, customFallback: [])
        state.previewSmartPreset(.basic, customFallback: [])
        #expect(state.autoRegionCount == 1)
        state.endSmartLeverDrag(commit: true)
        #expect(state.smartSettings.preset == .basic)
        state.undo()
        #expect(state.smartSettings.preset == .standard)
        #expect(state.autoRegionCount == 2)

        state.beginSmartLeverDrag()
        state.previewSmartPreset(.off, customFallback: [])
        state.endSmartLeverDrag(commit: false)
        #expect(state.smartSettings.preset == .standard)
        #expect(state.autoRegionCount == 2)
    }

    @Test("deleting an automatic region keeps its target excluded for this picture")
    func deletionExcludes() {
        let state = state()
        state.setSmartTargets(targets())
        state.selectTool(.select)
        state.pointerDown(at: CGPoint(x: 20, y: 20))
        state.pointerUp(at: CGPoint(x: 20, y: 20), constrained: false)
        state.deleteSelection()
        #expect(state.smartSettings.excluded.contains(1))
        state.selectSmartPreset(.off, customFallback: [])
        state.selectSmartPreset(.standard, customFallback: [])
        #expect(state.autoRegionCount == 1)
    }

    @Test("recropping preserves excluded targets and previously hidden redactions")
    func recropKeepsExclusions() {
        let state = state()
        state.setSmartTargets(targets())
        state.selectTool(.select)
        state.pointerDown(at: CGPoint(x: 20, y: 20))
        state.pointerUp(at: CGPoint(x: 20, y: 20), constrained: false)
        state.deleteSelection()
        let redactions = state.annotations
        let cut = CGRect(x: 120, y: 120, width: 220, height: 120)
        state.crop(to: cut)
        state.selectTool(.crop)
        #expect(state.autoRegionCount == 1)
        state.pointerDown(at: cut.origin)
        state.pointerUp(at: .zero, constrained: false)
        state.applyCrop()
        #expect(state.crop == CGRect(x: 0, y: 0, width: 340, height: 240))
        #expect(state.annotations == redactions)
        #expect(state.smartSettings.excluded.contains(1))
        state.undo()
        #expect(state.crop == cut)
        state.redo()
        #expect(state.annotations == redactions)
        #expect(state.smartSettings.excluded.contains(1))
    }

    @Test("the button opens the card and detects once; off cancels and does not hold output")
    func cardAndDetection() async throws {
        let state = state()
        let auto = AutoMosaic(
            state: state,
            detect: {
                [
                    SensitiveRegion(
                        rect: CGRect(x: 10, y: 10, width: 80, height: 20), categories: [.secret])
                ]
            })
        auto.buttonTapped()
        #expect(auto.isCardOpen)
        #expect(auto.isDetecting)
        await auto.detection?.value
        #expect(state.autoRegionCount == 1)
        #expect(auto.buttonState == .hasRegions(1))

        auto.selectPreset(.off)
        #expect(state.autoRegionCount == 0)
        #expect(!auto.isDetecting)
        #expect(!auto.blocksOutput)

        auto.selectPreset(.standard)
        #expect(state.autoRegionCount == 1)
        auto.closeCard()
        #expect(!auto.isCardOpen)
        #expect(state.autoRegionCount == 1)
    }

    @Test("a custom combination with nothing selected does not hold output")
    func emptyCustomDoesNotHoldOutput() async throws {
        let state = state()
        let auto = AutoMosaic(
            state: state,
            detect: {
                try await Task.sleep(for: .seconds(3600))
                return []
            })
        defer { auto.cancel() }
        state.selectSmartPreset(.off, customFallback: [])
        state.selectSmartPreset(.custom, customFallback: [])
        auto.openCard()
        #expect(auto.isDetecting)
        #expect(!auto.blocksOutput)
    }

    @Test("undo makes a late detection result useless")
    func undoInvalidatesDetection() async throws {
        let state = state()
        let auto = AutoMosaic(
            state: state,
            detect: {
                try await Task.sleep(for: .milliseconds(50))
                return [
                    SensitiveRegion(
                        rect: CGRect(x: 10, y: 10, width: 80, height: 20), categories: [.secret])
                ]
            })
        auto.openCard()
        state.selectSmartPreset(.off, customFallback: [])
        state.undo()
        await auto.detection?.value
        #expect(state.autoRegionCount == 0)
    }
    @Test("a canvas press closes the smart card, again after it was closed and reopened")
    func canvasPressClosesTheCard() {
        let state = state()
        let auto = AutoMosaic(state: state, detect: { [] })
        auto.openCard()
        #expect(auto.isCardOpen)
        state.pointerDown(at: CGPoint(x: 5, y: 5))
        state.pointerUp(at: CGPoint(x: 5, y: 5), constrained: false)
        #expect(!auto.isCardOpen)

        auto.openCard()
        #expect(auto.isCardOpen)
        state.pointerDown(at: CGPoint(x: 5, y: 5))
        state.pointerUp(at: CGPoint(x: 5, y: 5), constrained: false)
        #expect(!auto.isCardOpen)
    }

    @Test("a result that waits for the typing is dropped when undo moves the picture")
    func queuedResultDroppedAfterUndo() async throws {
        let state = state()
        let auto = AutoMosaic(
            state: state,
            detect: {
                try await Task.sleep(for: .milliseconds(20))
                return [
                    SensitiveRegion(
                        rect: CGRect(x: 10, y: 10, width: 80, height: 20), categories: [.secret])
                ]
            })
        auto.openCard()
        state.selectTool(.text)
        state.pointerDown(at: CGPoint(x: 200, y: 200))
        state.textChanged(to: "Hi")
        #expect(state.isEditingText)
        await auto.detection?.value
        // The result waits for the typing; undo ends the typing and moves the picture first.
        state.undo()
        #expect(state.autoRegionCount == 0)
        #expect(state.smartTargets.isEmpty)
    }

}
