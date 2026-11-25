import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

/// What of the picture is drawn again when the annotation that is being drawn changes (F-005).
/// The regions are checked against the pictures: the same drag is drawn before and after each
/// move of the mouse, and the pixels that differ have to be inside the region. A region that is
/// too small leaves a piece of the old line on the screen.
@Suite("AnnotationRedraw")
struct AnnotationRedrawTests {
    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func stroke(
        _ points: [CGPoint], kind: AnnotationKind = .pen, id: Annotation.ID = 1,
        style: AnnotationStyle = AnnotationStyle()
    ) -> Annotation {
        Annotation(
            id: id, kind: kind, start: points.first ?? .zero, end: points.last ?? .zero,
            points: points, style: style)
    }

    private func arrow(_ from: CGPoint, _ to: CGPoint) -> Annotation {
        Annotation(id: 1, kind: .arrow, start: from, end: to, style: AnnotationStyle())
    }

    // MARK: The regions

    @Test("with no draft before and none after there is nothing to draw again")
    func nothing() {
        #expect(AnnotationRedraw.region(from: nil, to: nil).isNull)
    }

    @Test("a draft that appears is drawn where it is, and one that goes away where it was")
    func appearsAndGoes() {
        let line = stroke([point(10, 10), point(30, 20), point(50, 10)])
        #expect(AnnotationRedraw.region(from: nil, to: line) == line.paintedBounds)
        #expect(AnnotationRedraw.region(from: line, to: nil) == line.paintedBounds)
    }

    @Test("a draft that has not changed needs nothing")
    func unchanged() {
        let line = stroke([point(10, 10), point(30, 20), point(50, 10)])
        #expect(AnnotationRedraw.region(from: line, to: line).isNull)
        let shape = arrow(point(10, 10), point(60, 40))
        #expect(AnnotationRedraw.region(from: shape, to: shape).isNull)
    }

    @Test("a shape that is dragged is drawn again where it was and where it is now")
    func shape() {
        let before = arrow(point(10, 10), point(60, 40))
        let after = arrow(point(10, 10), point(90, 80))
        #expect(
            AnnotationRedraw.region(from: before, to: after)
                == before.paintedBounds.union(after.paintedBounds))
    }

    @Test("a stroke that goes on is drawn again at its end: the last two points and what is new")
    func tail() {
        // A medium line is 4 points wide, so 2 to each side.
        let old = stroke([point(0, 0), point(10, 0), point(20, 0)])
        let new = stroke([point(0, 0), point(10, 0), point(20, 0), point(30, 5)])
        #expect(
            AnnotationRedraw.region(from: old, to: new)
                == CGRect(x: 8, y: -2, width: 24, height: 9))

        // Several points at once, as when the mouse was faster than the events.
        let faster = stroke([
            point(0, 0), point(10, 0), point(20, 0), point(30, 5), point(40, 20),
        ])
        #expect(
            AnnotationRedraw.region(from: old, to: faster)
                == CGRect(x: 8, y: -2, width: 34, height: 24))
    }

    @Test("a brush draws with the width of the brush")
    func brushWidth() {
        let style = AnnotationStyle(width: .thick)
        // A thick brush of a mosaic is 48 points, so 24 to each side.
        let old = stroke([point(0, 0), point(10, 0), point(20, 0)], kind: .mosaic, style: style)
        let new = stroke(
            [point(0, 0), point(10, 0), point(20, 0), point(30, 0)], kind: .mosaic, style: style)
        #expect(
            AnnotationRedraw.region(from: old, to: new)
                == CGRect(x: -14, y: -24, width: 68, height: 48))
    }

    @Test("a stroke of one point or two is drawn again from its first")
    func start() {
        let dot = stroke([point(5, 5)])
        let line = stroke([point(5, 5), point(15, 5)])
        let bent = stroke([point(5, 5), point(15, 5), point(25, 15)])
        #expect(
            AnnotationRedraw.region(from: dot, to: line) == CGRect(x: 3, y: 3, width: 14, height: 4)
        )
        #expect(
            AnnotationRedraw.region(from: line, to: bent)
                == CGRect(x: 3, y: 3, width: 24, height: 14))
    }

    @Test("the end of a long stroke is a small part of it")
    func small() {
        var points: [CGPoint] = []
        for index in 0..<500 {
            points.append(point(CGFloat(index) * 1.5, 100 + 40 * sin(CGFloat(index) / 9)))
        }
        let old = stroke(Array(points[..<499]))
        let new = stroke(points)
        let region = AnnotationRedraw.region(from: old, to: new)
        #expect(!region.isNull)
        #expect(region.width < 12)
        #expect(region.height < 20)
        #expect(new.paintedBounds.width > 700)
    }

    @Test("a stroke that is not the old one gone on is drawn again as a whole")
    func notGrown() {
        let old = stroke([point(0, 0), point(10, 0), point(20, 0)])
        let wider = stroke(
            [point(0, 0), point(10, 0), point(20, 0), point(30, 5)],
            style: AnnotationStyle(width: .thick))
        let other = stroke(
            [point(0, 0), point(10, 0), point(20, 0), point(30, 5)], id: 2)
        let moved = stroke([point(0, 4), point(10, 4), point(20, 4), point(30, 9)])
        let shorter = stroke([point(0, 0), point(10, 0)])
        let mosaic = stroke(
            [point(0, 0), point(10, 0), point(20, 0), point(30, 5)], kind: .mosaic)
        for new in [wider, other, moved, shorter, mosaic] {
            #expect(
                AnnotationRedraw.region(from: old, to: new)
                    == old.paintedBounds.union(new.paintedBounds))
        }
    }

    // MARK: The pictures agree

    private static let imageWidth = 128
    private static let imageHeight = 80

    /// Pseudo-random numbers from a seed, so that a failure can be run again.
    private struct Numbers {
        var state: UInt64

        mutating func next(_ upperBound: CGFloat) -> CGFloat {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return CGFloat((state >> 33) % 10_000) / 10_000 * upperBound
        }
    }

    /// What was found in the pictures of one drag.
    private struct Outcome {
        /// How many times the draft changed.
        var changes = 0
        /// How many of them changed a pixel.
        var changed = 0
        /// How many changed a pixel outside the region.
        var outside = 0

        mutating func add(_ other: Outcome) {
            changes += other.changes
            changed += other.changed
            outside += other.outside
        }
    }

    /// The pixels of `image`, four bytes to the pixel, in rows from the top.
    private func pixels(of image: CGImage) -> [UInt8] {
        let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let data = context.data!.assumingMemoryBound(to: UInt8.self)
        return Array(UnsafeBufferPointer(start: data, count: image.width * image.height * 4))
    }

    /// The columns and rows that hold the pixels that are not the same in two pictures, or nil
    /// when they are. A level or two is not a difference: when a line grows, the soft edge of
    /// the part that was there already comes out a level off in a pixel here and there, which is
    /// not what a region that is too small would leave behind.
    private func differing(
        _ first: [UInt8], _ second: [UInt8], width: Int, height: Int, tolerance: Int = 3
    ) -> (columns: ClosedRange<Int>, rows: ClosedRange<Int>)? {
        var firstColumn = Int.max
        var lastColumn = -1
        var firstRow = Int.max
        var lastRow = -1
        first.withUnsafeBufferPointer { one in
            second.withUnsafeBufferPointer { other in
                for row in 0..<height {
                    let start = row * width * 4
                    if memcmp(one.baseAddress! + start, other.baseAddress! + start, width * 4) == 0
                    {
                        continue
                    }
                    for column in 0..<width {
                        let offset = start + column * 4
                        guard
                            abs(Int(one[offset]) - Int(other[offset])) > tolerance
                                || abs(Int(one[offset + 1]) - Int(other[offset + 1])) > tolerance
                                || abs(Int(one[offset + 2]) - Int(other[offset + 2])) > tolerance
                                || abs(Int(one[offset + 3]) - Int(other[offset + 3])) > tolerance
                        else { continue }
                        firstColumn = min(firstColumn, column)
                        lastColumn = max(lastColumn, column)
                        firstRow = min(firstRow, row)
                        lastRow = max(lastRow, row)
                    }
                }
            }
        }
        return lastColumn >= 0 ? (firstColumn...lastColumn, firstRow...lastRow) : nil
    }

    /// A made-up path of the mouse: down somewhere, then 45 moves of up to 6 points each way.
    private func walk(seed: UInt64) -> [CGPoint] {
        let size = CGSize(width: Self.imageWidth, height: Self.imageHeight)
        var numbers = Numbers(state: seed)
        var current = point(numbers.next(size.width), numbers.next(size.height))
        var route = [current]
        for _ in 0..<45 {
            current = point(
                min(max(current.x + numbers.next(12) - 6, 0), size.width),
                min(max(current.y + numbers.next(12) - 6, 0), size.height))
            route.append(current)
        }
        return route
    }

    /// Paths in which the stroke runs over itself: over its own beginning, over its own middle,
    /// and over the lap before. The pieces that the line is made of overlap there, and the mosaic's
    /// clip has to count them once.
    private func crossingRoutes() -> [[CGPoint]] {
        let center = point(CGFloat(Self.imageWidth) / 2, CGFloat(Self.imageHeight) / 2)
        // A lap and a quarter of a circle: the end goes over the beginning.
        let circle = (0...40).map { step -> CGPoint in
            let angle = CGFloat(step) / 32 * 2 * .pi
            return point(center.x + 30 * cos(angle), center.y + 26 * sin(angle))
        }
        // An eight, and a little more: the line crosses itself in the middle, and again at the
        // start.
        let eight = (0...48).map { step -> CGPoint in
            let angle = CGFloat(step) / 40 * 2 * .pi
            return point(center.x + 40 * sin(angle), center.y + 24 * sin(2 * angle))
        }
        // A spiral that closes in: each lap runs inside the one before, close enough for the
        // thicker lines to lie over it.
        let spiral = (0...70).map { step -> CGPoint in
            let angle = CGFloat(step) / 14 * 2 * .pi
            let radius = 34 - CGFloat(step) * 0.4
            return point(center.x + radius * cos(angle), center.y + radius * sin(angle))
        }
        return [circle, eight, spiral]
    }

    /// The changes of the draft that a drag with `tool` along `route` makes, as the state sends
    /// them. The mouse is never let go: that change is the canvas's to draw whole.
    @MainActor
    private static func draftChanges(
        _ tool: EditorTool, width: AnnotationWidth, filled: Bool, route: [CGPoint]
    ) -> [EditorState.DraftChange] {
        let state = EditorState(imageSize: CGSize(width: imageWidth, height: imageHeight))
        state.selectTool(tool)
        state.setWidth(width)
        state.setFilled(filled)
        var changes: [EditorState.DraftChange] = []
        let subscription = state.draftChanges.sink { changes.append($0) }
        defer { subscription.cancel() }

        state.pointerDown(at: route[0])
        for next in route.dropFirst() {
            state.pointerDragged(to: next, constrained: false)
        }
        return changes
    }

    /// Draws a screenshot of noise with the draft as it was and as it is, for each of `changes`,
    /// and finds out whether the pixels that differ are inside the region. This is the part that
    /// takes the time, and it has no use for the main actor, which the state alone needs: the
    /// tests that wait for the main actor would be held up by it.
    private func compare(_ changes: [EditorState.DraftChange], scale: CGFloat) -> Outcome {
        let pixelWidth = Int(CGFloat(Self.imageWidth) * scale)
        let pixelHeight = Int(CGFloat(Self.imageHeight) * scale)
        let shot = Shot(
            image: TestImages.noise(width: pixelWidth, height: pixelHeight), scale: scale)
        let effects = MosaicEffects(shot: shot)
        func picture(_ draft: Annotation?) -> [UInt8] {
            let shown = draft.map { [$0] } ?? []
            guard let rendered = Renderer.render(shot, annotations: shown, mosaics: effects) else {
                return []
            }
            return pixels(of: rendered.image)
        }

        var outcome = Outcome()
        var before = picture(nil)
        let margin = 1
        for change in changes {
            let after = picture(change.after)
            let region = AnnotationRedraw.region(from: change.before, to: change.after)
            outcome.changes += 1
            if let box = differing(before, after, width: pixelWidth, height: pixelHeight) {
                outcome.changed += 1
                // The pixels the region covers, with a pixel to spare for the soft edge.
                let columns =
                    Int((region.minX * scale).rounded(.down)) - margin...Int(
                        (region.maxX * scale).rounded(.up)) - 1 + margin
                let rows =
                    Int((region.minY * scale).rounded(.down)) - margin...Int(
                        (region.maxY * scale).rounded(.up)) - 1 + margin
                if region.isNull || !columns.contains(box.columns.lowerBound)
                    || !columns.contains(box.columns.upperBound)
                    || !rows.contains(box.rows.lowerBound) || !rows.contains(box.rows.upperBound)
                {
                    outcome.outside += 1
                }
            }
            before = after
        }
        return outcome
    }

    private static let widths = AnnotationWidth.allCases
    private static let scales: [CGFloat] = [1, 2]

    @Test(
        "whatever the pen does between two events is inside the region",
        arguments: [EditorTool.pen, .mosaic], [1, 2] as [UInt64])
    func strokesAgree(tool: EditorTool, seed: UInt64) async {
        var total = Outcome()
        let route = walk(seed: seed)
        for width in Self.widths {
            let changes = await Self.draftChanges(
                tool, width: width, filled: false, route: route)
            for scale in Self.scales {
                total.add(compare(changes, scale: scale))
            }
        }
        #expect(total.changes > 200)
        #expect(total.changed > 120)
        #expect(total.outside == 0)
    }

    @Test(
        "a stroke that runs over itself is drawn again inside the region too",
        arguments: [EditorTool.pen, .mosaic])
    func crossingsAgree(tool: EditorTool) async {
        var total = Outcome()
        for route in crossingRoutes() {
            for width in Self.widths {
                let changes = await Self.draftChanges(
                    tool, width: width, filled: false, route: route)
                total.add(compare(changes, scale: 1))
            }
        }
        #expect(total.changes > 400)
        #expect(total.changed > 200)
        #expect(total.outside == 0)
    }

    @Test(
        "whatever a shape does between two events is inside the region",
        arguments: [EditorTool.arrow, .rectangle, .ellipse], [1] as [UInt64])
    func shapesAgree(tool: EditorTool, seed: UInt64) async {
        var total = Outcome()
        let route = walk(seed: seed)
        for width in Self.widths {
            for filled in tool == .arrow ? [false] : [false, true] {
                let changes = await Self.draftChanges(
                    tool, width: width, filled: filled, route: route)
                for scale in Self.scales {
                    total.add(compare(changes, scale: scale))
                }
            }
        }
        #expect(total.changed > 120)
        #expect(total.outside == 0)
    }
}
