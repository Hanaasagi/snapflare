import CoreGraphics
import Testing

@testable import SnapFlare

/// Where a step marker is, what the mouse hits, what it takes hold of and how it changes (M12.3,
/// F-005): the circle and its optional arrow reuse the arrow family's curve and figure.
@Suite("StepGeometry")
struct StepGeometryTests {
    private let bounds = CGRect(x: 0, y: 0, width: 300, height: 300)

    private func marker(
        size: StepSize = .medium, tip: CGPoint? = nil, bend: CGPoint? = nil
    ) -> Annotation {
        let center = CGPoint(x: 100, y: 100)
        return Annotation(
            id: 1, kind: .step, start: center, end: tip ?? center,
            style: AnnotationStyle(color: .red, stepSize: size), bend: bend, number: 1)
    }

    @Test("a plain marker is its circle; its line is the shaft width, not the diameter")
    func plain() {
        let made = marker()
        #expect(made.box == CGRect(x: 86, y: 86, width: 28, height: 28))
        #expect(made.paintedBounds == made.box)
        #expect(made.arrowFigure == nil)
        #expect(made.curve == nil)
        #expect(abs(made.lineWidth - 2.8) < 0.001)
    }

    @Test("the circle is filled, so its inside hits too")
    func hit() {
        let made = marker()
        #expect(made.isHit(at: CGPoint(x: 100, y: 100), tolerance: 0))
        #expect(made.isHit(at: CGPoint(x: 110, y: 100), tolerance: 0))
        #expect(!made.isHit(at: CGPoint(x: 130, y: 100), tolerance: 0))
    }

    @Test("with an arrow the box and the paint grow to the tip, and the shaft hits")
    func arrow() {
        let made = marker(tip: CGPoint(x: 160, y: 100))
        #expect(made.arrowFigure != nil)
        #expect(made.box.maxX >= 160)
        #expect(made.paintedBounds.maxX >= 160)
        #expect(made.isHit(at: CGPoint(x: 140, y: 100), tolerance: 1))
    }

    @Test("a bent marker has a curve, as a bent arrow does")
    func bent() {
        let made = marker(tip: CGPoint(x: 160, y: 100), bend: CGPoint(x: 130, y: 60))
        #expect(made.curve != nil)
    }

    @Test("the chrome frames the circle and rests the tip handle above it, with no size handle")
    func chromePlain() {
        let chrome = ObjectChrome(of: marker(), unit: 1)
        #expect(chrome.frame != nil)
        #expect(chrome.edges.isEmpty)
        // One handle: the tip, resting above the circle, ready to drag out an arrow.
        let tip = chrome.handles.first
        #expect(chrome.handles.count == 1)
        #expect(tip?.handle == .end)
        #expect((tip?.center.y ?? 100) < 86)
        #expect(tip?.center.x == 100)
    }

    @Test("dragging the resting tip handle out of a plain marker makes an arrow")
    func arrowFromPlain() {
        let plain = marker()
        let changed = plain.resized(.end, to: CGPoint(x: 100, y: 40), within: bounds)
        #expect(changed.end != changed.start)
        #expect(changed.end == CGPoint(x: 100, y: 40))
    }

    @Test("with an arrow the chrome adds the tip and bend handles, and the tip is taken")
    func chromeArrow() {
        let chrome = ObjectChrome(of: marker(tip: CGPoint(x: 180, y: 100)), unit: 1)
        #expect(chrome.handles.contains { $0.handle == .end })
        #expect(chrome.handles.contains { $0.handle == .bend })
        #expect(chrome.grab(at: CGPoint(x: 180, y: 100)) == .handle(.end))
    }

    @Test("dragging the tip back into the circle takes the arrow away")
    func resizeRemove() {
        let made = marker(tip: CGPoint(x: 160, y: 100), bend: CGPoint(x: 130, y: 80))
        let changed = made.resized(.end, to: CGPoint(x: 105, y: 100), within: bounds)
        #expect(changed.end == changed.start)
        #expect(changed.bend == nil)
    }

    @Test("dragging the tip out keeps the arrow")
    func resizeTip() {
        let made = marker(tip: CGPoint(x: 160, y: 100))
        let changed = made.resized(.end, to: CGPoint(x: 200, y: 100), within: bounds)
        #expect(changed.end == CGPoint(x: 200, y: 100))
    }

    @Test("the bend handle bends the arrow")
    func resizeBend() {
        let made = marker(tip: CGPoint(x: 180, y: 100))
        let changed = made.resized(.bend, to: CGPoint(x: 140, y: 60), within: bounds, unit: 1)
        #expect(changed.bend != nil)
    }

    @Test("the circle has no size handle: a corner does nothing")
    func noSizeHandle() {
        let made = marker()
        #expect(made.resized(.textSize, to: CGPoint(x: 200, y: 200), within: bounds) == made)
    }

    @Test("moving keeps the whole marker in the image")
    func move() {
        let made = marker(tip: CGPoint(x: 160, y: 100))
        let moved = made.moved(by: CGSize(width: 500, height: 0), within: bounds)
        #expect(moved.box.maxX <= 300)
        #expect(moved.number == 1)
    }
}
