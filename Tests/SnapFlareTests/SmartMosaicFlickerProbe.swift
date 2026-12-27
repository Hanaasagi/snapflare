import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// Regressions for the card placement flicker: a finishing detection must not move the card, and
/// an apply that races ahead of the settle must still place the new card at its new size.
@MainActor
@Suite("Smart mosaic flicker probe")
struct SmartMosaicFlickerProbe {
    @Test("a finishing detection does not flip the card across the bar")
    func detectionCompletionKeepsEdge() throws {
        let size = CGSize(width: 1000, height: 700)
        let state = EditorState(imageSize: size, viewport: size)
        let controller = QuickEditController(
            display: DisplayInfo(id: 1, frame: CGRect(origin: .zero, size: size)),
            shot: Shot(image: TestImages.redBlue(width: 2000, height: 1400), scale: 2),
            region: CGRect(x: 300, y: 200, width: 400, height: 300),
            visibleFrame: CGRect(x: 0, y: 24, width: 1000, height: 676),
            memory: nil, state: state,
            detector: { _, _ in
                try await Task.sleep(for: .milliseconds(150))
                return [
                    SensitiveRegion(
                        rect: CGRect(x: 320, y: 220, width: 80, height: 20), categories: [.secret])
                ]
            })
        let layer = QuickEditLayerView(controller: controller)
        let window = NSWindow(
            contentRect: CGRect(x: -20000, y: -20000, width: 1000, height: 700),
            styleMask: [.borderless], backing: .buffered, defer: false)
        layer.frame = CGRect(origin: .zero, size: size)
        window.contentView = layer
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        controller.setBarSize(CGSize(width: 480, height: 40))
        controller.setToolFrames([.rectangle: CGRect(x: 100, y: 8, width: 28, height: 24)])
        controller.setSmartButtonFrame(CGRect(x: 200, y: 8, width: 28, height: 24))
        state.selectTool(.rectangle)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        state.setSmartCardOpen(true)
        state.selectSmartPreset(.custom, customFallback: [])
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        let during = controller.layout.card
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        let after = controller.layout.card
        let d = try #require(during)
        let a = try #require(after)
        print(
            "PROBE edge during=\(d.edge) after=\(a.edge) duringFrame=\(d.frame) afterFrame=\(a.frame)"
        )
        #expect(d.edge == a.edge)
        if d.edge == .below {
            #expect(d.frame.minY == a.frame.minY)
        } else {
            #expect(d.frame.maxY == a.frame.maxY)
        }
    }

    @Test("switching the lever places the new card size in the card's own layout pass")
    func presetSwitchPlacesBeforeLayout() throws {
        let size = CGSize(width: 1000, height: 700)
        let state = EditorState(imageSize: size, viewport: size)
        let controller = QuickEditController(
            display: DisplayInfo(id: 1, frame: CGRect(origin: .zero, size: size)),
            shot: Shot(image: TestImages.redBlue(width: 2000, height: 1400), scale: 2),
            region: CGRect(x: 300, y: 200, width: 400, height: 300),
            visibleFrame: CGRect(x: 0, y: 24, width: 1000, height: 676),
            memory: nil, state: state, detector: { _, _ in [] })
        let layer = QuickEditLayerView(controller: controller)
        let window = NSWindow(
            contentRect: CGRect(x: -20000, y: -20000, width: 1000, height: 700),
            styleMask: [.borderless], backing: .buffered, defer: false)
        layer.frame = CGRect(origin: .zero, size: size)
        window.contentView = layer
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        controller.setBarSize(CGSize(width: 480, height: 40))
        controller.setToolFrames([.rectangle: CGRect(x: 100, y: 8, width: 28, height: 24)])
        controller.setSmartButtonFrame(CGRect(x: 200, y: 8, width: 28, height: 24))
        state.selectTool(.rectangle)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        state.setSmartCardOpen(true)
        state.selectSmartPreset(.standard, customFallback: [])
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        #expect(
            layer.debugCardFrame.size
                == SmartMosaicCardGeometry.size(preset: .standard, hasFooter: true))
        // Lever to custom: the card's own layout pass must place the taller frame before it lays
        // the new content out, not a turn later (the flicker).
        state.selectSmartPreset(.custom, customFallback: [.secret, .phoneNumber])
        layer.layoutSubtreeIfNeeded()
        #expect(
            layer.debugCardFrame.size
                == SmartMosaicCardGeometry.size(preset: .custom, hasFooter: true))
    }

    @Test("an apply that races ahead of the settle still places the new card at its new size")
    func staleWindowApply() throws {
        let size = CGSize(width: 1000, height: 700)
        let state = EditorState(imageSize: size, viewport: size)
        let controller = QuickEditController(
            display: DisplayInfo(id: 1, frame: CGRect(origin: .zero, size: size)),
            shot: Shot(image: TestImages.redBlue(width: 2000, height: 1400), scale: 2),
            region: CGRect(x: 300, y: 200, width: 400, height: 300),
            visibleFrame: CGRect(x: 0, y: 24, width: 1000, height: 676),
            memory: nil, state: state, detector: { _, _ in [] })
        let layer = QuickEditLayerView(controller: controller)
        let window = NSWindow(
            contentRect: CGRect(x: -20000, y: -20000, width: 1000, height: 700),
            styleMask: [.borderless], backing: .buffered, defer: false)
        layer.frame = CGRect(origin: .zero, size: size)
        window.contentView = layer
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        controller.setBarSize(CGSize(width: 480, height: 40))
        controller.setToolFrames([.rectangle: CGRect(x: 100, y: 8, width: 28, height: 24)])
        controller.setSmartButtonFrame(CGRect(x: 200, y: 8, width: 28, height: 24))
        state.selectTool(.rectangle)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        state.setSmartCardOpen(true)
        state.selectSmartPreset(.custom, customFallback: [])
        // A notification that applies before any settle: the frame must already be the new card's.
        controller.setSmartButtonFrame(CGRect(x: 201, y: 8, width: 28, height: 24))
        let expected = SmartMosaicCardGeometry.size(
            preset: .custom,
            hasFooter: SmartMosaicCardGeometry.hasFooter(
                preset: .custom, isDetecting: controller.auto.isDetecting,
                didFail: controller.auto.didFail, targets: state.smartTargets,
                settings: state.smartSettings))
        #expect(layer.debugCardFrame.size == expected)
        #expect(!layer.debugCardHidden)
    }

}
