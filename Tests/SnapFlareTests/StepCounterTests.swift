import CoreGraphics
import Testing

@testable import SnapFlare

/// The numbers of a step marker and what a press makes (M12.3, F-005): the diameter is a continuous
/// size in points, the digit is half of it, and an arrow only leaves the circle when the head
/// clears it.
@Suite("StepCounter")
struct StepCounterTests {
    private let bounds = CGRect(x: 0, y: 0, width: 200, height: 200)

    @Test("the diameter is the size in points, clamped to its range")
    func diameters() {
        #expect(StepCounter.diameter(for: .small) == 20)
        #expect(StepCounter.diameter(for: .medium) == 28)
        #expect(StepCounter.diameter(for: .large) == 40)
        #expect(StepSize(points: 5).points == StepSize.range.lowerBound)
        #expect(StepSize(points: 500).points == StepSize.range.upperBound)
        #expect(StepSize(points: 33).diameter == 33)
    }

    @Test("the box is the square centred on the marker")
    func box() {
        let box = StepCounter.box(center: CGPoint(x: 100, y: 80), size: .medium)
        #expect(box == CGRect(x: 86, y: 66, width: 28, height: 28))
        #expect(StepCounter.radius(for: .medium) == 14)
    }

    @Test("the shaft is a tenth of the diameter, never under 2 points")
    func shaft() {
        #expect(abs(StepCounter.shaftWidth(diameter: 28) - 2.8) < 0.001)
        #expect(StepCounter.shaftWidth(diameter: 10) == 2)
    }

    @Test("the arrow starts only when the head clears the circle")
    func minDistance() {
        // medium: radius 14 + tapered head max(22, 6.5 × 2.8 = 18.2) = 22 → 36
        #expect(abs(StepCounter.arrowMinDistance(size: .medium) - 36) < 0.001)
    }

    @Test("the digit is half the diameter, and wide numbers shrink to 72% of it")
    func digit() {
        #expect(StepCounter.digitFontSize(diameter: 28) == 14)
        #expect(StepCounter.digitMaxWidth(diameter: 28) == 20.16)
    }

    @Test("a press that did not move makes a plain marker with the number it was given")
    func click() {
        let made = AnnotationCreation.step(
            id: 1, number: 3, style: AnnotationStyle(), at: CGPoint(x: 50, y: 50),
            to: CGPoint(x: 50, y: 50), constrained: false, within: bounds)
        #expect(made.kind == .step)
        #expect(made.number == 3)
        #expect(made.start == made.end)
        #expect(made.bend == nil)
    }

    @Test("a drag past the threshold pulls an arrow out; a short one does not")
    func drag() {
        let style = AnnotationStyle()
        let far = AnnotationCreation.step(
            id: 1, number: 1, style: style, at: CGPoint(x: 50, y: 50),
            to: CGPoint(x: 100, y: 50), constrained: false, within: bounds)
        #expect(far.end == CGPoint(x: 100, y: 50))
        let near = AnnotationCreation.step(
            id: 1, number: 1, style: style, at: CGPoint(x: 50, y: 50),
            to: CGPoint(x: 60, y: 50), constrained: false, within: bounds)
        #expect(near.start == near.end)
    }

    @Test("shift snaps the arrow to a multiple of 45 degrees")
    func constrained() {
        let made = AnnotationCreation.step(
            id: 1, number: 1, style: AnnotationStyle(), at: CGPoint(x: 50, y: 50),
            to: CGPoint(x: 120, y: 70), constrained: true, within: bounds)
        #expect(made.end.y == 50)
        #expect(made.end.x > 50)
    }

    @Test("both points are kept inside the image")
    func clamped() {
        let made = AnnotationCreation.step(
            id: 1, number: 1, style: AnnotationStyle(), at: CGPoint(x: -10, y: 50),
            to: CGPoint(x: 400, y: 50), constrained: false, within: bounds)
        #expect(made.start.x == 0)
        #expect(made.end.x <= 200)
    }
}
