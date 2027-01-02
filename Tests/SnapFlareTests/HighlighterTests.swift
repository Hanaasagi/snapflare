import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

/// The highlighter (F-005, M12.7): a band of ink dragged along a line of writing. It is a stroke,
/// its width is a size in points of its own, its ends are flat like a chisel tip, and its ink is
/// yellow to begin with. Everything here is plain geometry and values, without a window.
@MainActor
@Suite("Highlighter")
struct HighlighterTests {
    private let bounds = CGRect(x: 0, y: 0, width: 400, height: 300)

    private func band(
        _ points: [(CGFloat, CGFloat)], width: HighlightWidth = .medium
    ) -> Annotation {
        var style = AnnotationStyle()
        style.highlightWidth = width
        return Annotation(
            id: 1, kind: .highlight, start: CGPoint(x: points[0].0, y: points[0].1),
            end: CGPoint(x: points[points.count - 1].0, y: points[points.count - 1].1),
            points: points.map { CGPoint(x: $0.0, y: $0.1) }, style: style)
    }

    // MARK: The size of the band

    @Test("the band is 8 to 64 points across, 20 to begin with, with three named presets")
    func width() {
        #expect(HighlightWidth.range == 8...64)
        #expect(HighlightWidth.medium.points == 20)
        #expect(HighlightWidth.presets.map(\.points) == [14, 20, 32])
        #expect(HighlightWidth(points: 0).points == 8)
        #expect(HighlightWidth(points: 500).points == 64)
        #expect(HighlightWidth(points: 24).height == 24)
    }

    // MARK: What the kind is

    @Test("the highlighter is a stroke that uses a color and a band width, and nothing else")
    func kind() {
        let kind = AnnotationKind.highlight
        #expect(kind.isStroke)
        #expect(kind.usesColor)
        #expect(kind.usesHighlightWidth)
        #expect(!kind.usesWidth)
        #expect(!kind.usesTextSize)
        #expect(!kind.canFill)
        #expect(!kind.hasBackground)
        #expect(!kind.usesEffect)
        #expect(!kind.usesDim)
        #expect(!kind.usesStepSize)
        #expect(!kind.usesArrowStyle)
        #expect(AnnotationKind.allCases.filter(\.isStroke) == [.pen, .highlight, .mosaic])
        #expect(AnnotationKind.allCases.filter(\.usesHighlightWidth) == [.highlight])
        #expect(EditorTool.highlight.kind == .highlight)
    }

    @Test("the ink is one of six colors, yellow to begin with; the other kinds keep all eight")
    func palette() {
        #expect(
            AnnotationKind.highlight.palette == [.red, .orange, .yellow, .green, .blue, .purple])
        #expect(AnnotationKind.highlight.standardStyle.color == .yellow)
        for kind in AnnotationKind.allCases where kind != .highlight {
            #expect(kind.palette == AnnotationColor.allCases, "\(kind)")
            #expect(kind.standardStyle.color == .red, "\(kind)")
        }
    }

    @Test("the line of a band is its width across, not the width of a line")
    func lineWidth() {
        #expect(band([(10, 50), (110, 50)]).lineWidth == 20)
        #expect(band([(10, 50), (110, 50)], width: HighlightWidth(points: 32)).lineWidth == 32)
    }

    // MARK: Where it is and what the mouse hits

    @Test("the box of a band is the box of its points with half its width to each side")
    func paintedBox() {
        let painted = band([(10, 50), (110, 50)]).paintedBounds
        #expect(painted == CGRect(x: 0, y: 40, width: 120, height: 20))
    }

    @Test("a press inside the band hits it, one just outside does not")
    func hitInsideAndOutside() {
        let annotation = band([(10, 50), (110, 50)])
        #expect(annotation.distance(to: CGPoint(x: 60, y: 55)) == 0)
        #expect(annotation.distance(to: CGPoint(x: 60, y: 60)) == 0)
        #expect(annotation.distance(to: CGPoint(x: 60, y: 65)) == 5)
        #expect(annotation.isHit(at: CGPoint(x: 60, y: 65), tolerance: 6))
        #expect(!annotation.isHit(at: CGPoint(x: 60, y: 70), tolerance: 6))
    }

    @Test("the ends are flat: just past the end is outside, however wide the band is")
    func hitAtTheEnds() {
        let annotation = band([(10, 50), (110, 50)])
        // A round end would reach ten points past the last point; a flat one stops there.
        #expect(annotation.distance(to: CGPoint(x: 115, y: 50)) == 5)
        #expect(annotation.distance(to: CGPoint(x: 5, y: 50)) == 5)
        let corner = annotation.distance(to: CGPoint(x: 115, y: 65))
        #expect(abs(corner - 5 * (2.0).squareRoot()) < 0.001)
    }

    @Test("where two segments meet the join is round, so the outside of the turn is covered")
    func hitAtAJoint() {
        let annotation = band([(10, 50), (60, 50), (60, 100)])
        #expect(annotation.distance(to: CGPoint(x: 65, y: 45)) == 0)
        #expect(annotation.distance(to: CGPoint(x: 71, y: 39)) > 0)
    }

    @Test("a band moves as a whole and stays inside the picture")
    func move() {
        let annotation = band([(10, 50), (110, 50)])
        let moved = annotation.moved(by: CGSize(width: 20, height: -10), within: bounds)
        #expect(moved.points == [CGPoint(x: 30, y: 40), CGPoint(x: 130, y: 40)])
        let far = annotation.moved(by: CGSize(width: 1000, height: 0), within: bounds)
        #expect(far.points.allSatisfy { $0.x <= bounds.maxX })
    }

    @Test("a band has no handles: it is carried as a whole, its width is set on the card")
    func chrome() {
        let annotation = band([(10, 50), (110, 50)])
        let chrome = ObjectChrome(of: annotation, unit: 1)
        #expect(chrome.handles.isEmpty)
        #expect(chrome.frame == nil)
        #expect(chrome.path == annotation.points)
        #expect(annotation.resized(.end, to: CGPoint(x: 200, y: 90), within: bounds) == annotation)
    }

    // MARK: Making one

    @Test("a drag shorter than three points makes nothing, a longer one makes a band")
    func creation() {
        let style = AnnotationKind.highlight.standardStyle
        let click = AnnotationCreation.stroke(
            id: 1, kind: .highlight, style: style,
            through: [CGPoint(x: 10, y: 10), CGPoint(x: 11, y: 10)])
        #expect(click == nil)
        let made = AnnotationCreation.stroke(
            id: 1, kind: .highlight, style: style,
            through: [CGPoint(x: 10, y: 10), CGPoint(x: 14, y: 10)])
        #expect(made?.kind == .highlight)
        #expect(made?.points.count == 2)
        // A shape is not made from two corners with this kind.
        #expect(
            AnnotationCreation.make(
                id: 1, kind: .highlight, style: style, from: CGPoint(x: 10, y: 10),
                to: CGPoint(x: 100, y: 60), constrained: false, within: bounds) == nil)
    }

    @Test("with shift the band is straight, snapped to a multiple of 45 degrees and kept inside")
    func straight() {
        let points = AnnotationCreation.straightStroke(
            from: CGPoint(x: 10, y: 10), to: CGPoint(x: 100, y: 40), within: bounds)
        #expect(points.count == 2)
        #expect(points[0] == CGPoint(x: 10, y: 10))
        #expect(points[1].y == 10, "the nearest of the eight directions is straight right")
        #expect(points[1].x > 100)

        let up = AnnotationCreation.straightStroke(
            from: CGPoint(x: 100, y: 100), to: CGPoint(x: 140, y: 20), within: bounds)
        #expect(abs(up[1].x - up[0].x - (up[0].y - up[1].y)) < 0.001, "45 degrees")

        let out = AnnotationCreation.straightStroke(
            from: CGPoint(x: 380, y: 10), to: CGPoint(x: 900, y: 12), within: bounds)
        #expect(out[1].x == bounds.maxX)
    }

    // MARK: What is remembered

    @Test("the color and the band width are remembered for the highlighter alone")
    func memory() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        #expect(memory.style(for: .highlight).color == .yellow)
        #expect(memory.style(for: .highlight).highlightWidth == .medium)

        var style = AnnotationKind.highlight.standardStyle
        style.color = .green
        style.highlightWidth = HighlightWidth(points: 32)
        memory.setStyle(style, for: .highlight)

        let read = EditorStyleMemory(defaults: temporary.defaults)
        #expect(read.style(for: .highlight) == style)
        #expect(read.style(for: .pen).color == .red, "the pen keeps its own color")

        temporary.defaults.set(["highlightWidth": 900], forKey: "editor.style.highlight")
        let broken = EditorStyleMemory(defaults: temporary.defaults)
        #expect(broken.style(for: .highlight).highlightWidth == .medium)
        #expect(broken.style(for: .highlight).color == .yellow)
    }
}
