import AppKit
import Testing

@testable import SnapFlare

/// The marks over the picture of the editing of a selection (M10.7, F-014): the brackets and the
/// bars round the selection, and the frame, the handles and the thin line of the annotation that
/// is selected. The layers are rendered to pixels in a view that is in no window, on a mid gray
/// picture with an accent color that is not in it, so that a pixel of that color can only be the
/// selection of the annotation.
///
/// The points are those of the display, with the origin at the top left, and are probed at four
/// pixels to the point so that a line of one point is four pixels wide and anti-aliasing is no
/// part of the question.
@MainActor
@Suite("QuickEditHandlesView", MainActorWorkload())
struct QuickEditHandlesViewTests {
    private let size = CGSize(width: 240, height: 180)
    private let accent = CGColor(srgbRed: 0, green: 1, blue: 0, alpha: 1)
    private let region = CGRect(x: 80.5, y: 30.5, width: 100, height: 60)
    private let scale = 4

    private func makeView(contrast: Bool = false) -> QuickEditHandlesView {
        let view = QuickEditHandlesView(frame: CGRect(origin: .zero, size: size))
        view.style = ChromePainter.Style(accent: accent, increasesContrast: contrast)
        return view
    }

    private func layout(
        region: CGRect? = nil, marks: Bool = true, active: AnnotationHandle? = nil,
        pressed: Bool = false, object: QuickEditObject? = nil
    ) -> QuickEditLayout {
        let shown = region ?? self.region
        var layout = QuickEditLayout(
            region: shown, pictureRegion: shown, bar: nil, card: nil, isAdjusting: false)
        layout.showsFrameMarks = marks
        layout.activeMark = active
        layout.isPressingMark = pressed
        layout.object = object
        return layout
    }

    private func show(
        _ view: QuickEditHandlesView, _ layout: QuickEditLayout, pictureFrame: CGRect? = nil,
        zoom: CGFloat = 1
    ) {
        view.show(
            layout, pictureFrame: pictureFrame ?? CGRect(origin: .zero, size: size), zoom: zoom)
    }

    /// The layers of a view over a mid gray, at four pixels to the point.
    private struct Picture {
        let image: RenderedImage
        let scale: Int

        /// The color at the point (`x`, `y`) of the display, counted from its top left.
        func at(_ x: CGFloat, _ y: CGFloat) -> RenderedImage.Pixel {
            image.pixel(
                column: Int((x * CGFloat(scale)).rounded(.down)),
                row: Int((y * CGFloat(scale)).rounded(.down)))
        }

        /// The columns, counted in points from the left, that a run of pixels that `test` takes
        /// covers on the row at `y`.
        func runs(atY y: CGFloat, where test: (RenderedImage.Pixel) -> Bool) -> [ClosedRange<
            CGFloat
        >] {
            image.runs(inRow: Int((y * CGFloat(scale)).rounded(.down)), where: test).map {
                (CGFloat($0.lowerBound) / CGFloat(scale))...(CGFloat($0.upperBound) / CGFloat(scale))
            }
        }
    }

    private func render(_ view: QuickEditHandlesView) -> Picture {
        let width = Int(size.width) * scale
        let height = Int(size.height) * scale
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
        view.layer?.render(in: context)
        return Picture(image: RenderedImage(context.makeImage()!), scale: scale)
    }

    private func isAccent(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.green > 200 && pixel.red < 60 && pixel.blue < 60
    }

    private func isBackground(_ pixel: RenderedImage.Pixel) -> Bool {
        abs(Int(pixel.red) - 128) < 4 && abs(Int(pixel.green) - 128) < 4
            && abs(Int(pixel.blue) - 128) < 4
    }

    /// The white of a halo, which is a little less than all white.
    private func isLight(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.red > 220 && pixel.green > 220 && pixel.blue > 220
    }

    private func isKeyline(_ pixel: RenderedImage.Pixel) -> Bool {
        abs(Int(pixel.red) - 74) < 6 && pixel.red == pixel.green && pixel.green == pixel.blue
    }

    private func rectangle(_ from: CGPoint, _ to: CGPoint) -> Annotation {
        Annotation(
            id: 1, kind: .rectangle, start: from, end: to, points: [],
            style: AnnotationStyle(color: .red, width: .medium))
    }

    private func line(_ from: CGPoint, _ to: CGPoint) -> Annotation {
        Annotation(
            id: 1, kind: .line, start: from, end: to, points: [],
            style: AnnotationStyle(color: .red, width: .medium))
    }

    private func object(
        _ annotation: Annotation, active: AnnotationHandle? = nil, pressed: Bool = false
    ) -> QuickEditObject {
        QuickEditObject(annotation: annotation, activeHandle: active, isPressed: pressed)
    }

    // MARK: The brackets and the bars

    @Test("the brackets are white, on the corners, outside the selection, and not turned over")
    func bracketsAreWhereTheyAre() {
        let view = makeView()
        show(view, layout())
        let picture = render(view)
        let r = region

        // The arm along the top edge is 3 thick above it, 14 long, and the arm down the left
        // side is 3 thick to its left.
        #expect(picture.at(r.minX + 5, r.minY - 1.5).isWhite)
        #expect(picture.at(r.minX - 1.5, r.minY + 5).isWhite)
        #expect(!picture.at(r.minX + 15, r.minY - 1.5).isWhite)
        // The bottom right one is at the bottom and the right.
        #expect(picture.at(r.maxX - 5, r.maxY + 1.5).isWhite)
        #expect(picture.at(r.maxX + 1.5, r.maxY - 5).isWhite)
        // The marks are not on the other side of the display, where a flip would put them.
        #expect(isBackground(picture.at(r.minX + 5, size.height - r.minY + 1.5)))
        // Inside the selection nothing is drawn, not even the dark line of a mark.
        #expect(isBackground(picture.at(r.midX, r.midY)))
        #expect(isBackground(picture.at(r.minX + 5, r.minY + 1)))
        #expect(isBackground(picture.at(r.minX + 1, r.minY + 5)))
    }

    @Test("a dark line is round every mark, outside it and not over the selection")
    func keylineIsOutside() {
        let view = makeView()
        show(view, layout())
        let picture = render(view)
        let r = region

        // Above the arm along the top edge, and to the left of the other: a point wide.
        #expect(isKeyline(picture.at(r.minX + 5, r.minY - 3.5)))
        #expect(isKeyline(picture.at(r.minX - 3.5, r.minY + 5)))
        // Beyond the end of the arm.
        #expect(isKeyline(picture.at(r.minX + 14.5, r.minY - 1.5)))
        // Inside the selection, next to the arm: the picture as it was.
        #expect(isBackground(picture.at(r.minX + 5, r.minY + 1)))
        #expect(isBackground(picture.at(r.minX + 1, r.minY + 5)))
    }

    @Test("a short bar is on the middle of each edge of a selection that is large enough")
    func bars() {
        let view = makeView()
        show(view, layout())
        let picture = render(view)
        let r = region

        // 22 long and 3 thick, outside the edge it is on.
        #expect(picture.at(r.midX, r.minY - 1.5).isWhite)
        #expect(picture.at(r.midX, r.maxY + 1.5).isWhite)
        #expect(picture.at(r.minX - 1.5, r.midY).isWhite)
        #expect(picture.at(r.maxX + 1.5, r.midY).isWhite)
        #expect(picture.at(r.midX + 10, r.minY - 1.5).isWhite)
        #expect(!picture.at(r.midX + 12, r.minY - 1.5).isWhite)
        // Between a bar and the brackets there is the picture.
        #expect(isBackground(picture.at(r.midX - 25, r.minY - 1.5)))
        #expect(isBackground(picture.at(r.midX - 25, r.maxY + 1.5)))
    }

    @Test("a selection that is too small for bars has the brackets only")
    func smallSelection() {
        let view = makeView()
        let small = CGRect(x: 80.5, y: 30.5, width: 100, height: 40)
        show(view, layout(region: small))
        let picture = render(view)

        #expect(isBackground(picture.at(small.midX, small.minY - 1.5)))
        #expect(picture.at(small.minX + 5, small.minY - 1.5).isWhite)
    }

    @Test("the mark that the mouse is on is thicker, and the others are as they were")
    func activeMarkIsThicker() {
        let rest = makeView()
        show(rest, layout())
        let hovered = makeView()
        show(hovered, layout(active: .topLeft))
        let r = region

        let before = render(rest)
        let after = render(hovered)

        // 3 thick at rest, and 4.5 under the mouse: a point and a half more, outward.
        #expect(isKeyline(before.at(r.minX + 5, r.minY - 3.5)))
        #expect(after.at(r.minX + 5, r.minY - 3.5).isWhite)
        #expect(after.at(r.minX + 5, r.minY - 4.2).isWhite)
        // The bottom right one is not touched.
        #expect(before.at(r.maxX - 5, r.maxY + 3.5).red == after.at(r.maxX - 5, r.maxY + 3.5).red)
        #expect(isKeyline(after.at(r.maxX - 5, r.maxY + 3.5)))
    }

    @Test("with Increase Contrast the marks are thicker and the line round them stronger")
    func increasedContrast() {
        let view = makeView(contrast: true)
        show(view, layout())
        let picture = render(view)
        let r = region

        // 4 thick instead of 3, with a line of 80% round it.
        #expect(picture.at(r.minX + 5, r.minY - 3.5).isWhite)
        #expect(picture.at(r.minX + 5, r.minY - 4.5).red < 40)
    }

    @Test("with no marks to show none are seen, and they are back when there are")
    func noMarks() {
        let view = makeView()
        show(view, layout())
        show(view, layout(marks: false))

        #expect(view.marks == nil)
        let marksLayer = { view.layer?.sublayers?.first { $0.name == "marks" } }
        #expect(marksLayer()?.opacity == 0)
        show(view, layout())
        #expect(view.marks != nil)
        #expect(marksLayer()?.opacity == 1)
    }

    @Test("a selection at the edge of the display has its marks inside it, a side at a time")
    func marksAtTheEdge() {
        let view = makeView()
        show(view, layout(region: CGRect(x: 0, y: 40.5, width: 100.5, height: 60)))
        let picture = render(view)

        // The left side has no room outside: the arm is inside, along the left edge, 3 wide.
        #expect(picture.at(1.5, 45).isWhite)
        #expect(picture.at(1.5, 52).isWhite)
        // The top still has its room: the arm is above the edge.
        #expect(picture.at(10, 39).isWhite)
        // A mark that is inside has all of its dark line, which is over the selection.
        #expect(isKeyline(picture.at(3.5, 45)))
    }

    @Test("the marks follow the selection when it changes, and are not drawn where it was")
    func marksMove() {
        let view = makeView()
        show(view, layout())
        let moved = CGRect(x: 20.5, y: 20.5, width: 80, height: 50)
        show(view, layout(region: moved))
        let picture = render(view)

        #expect(picture.at(25, 19).isWhite)
        #expect(isBackground(picture.at(region.minX + 5, region.minY - 1.5 + 40)))
        #expect(view.region == moved)
    }

    // MARK: The annotation

    @Test("the frame of a rectangle is one point of the accent color with a white halo")
    func objectFrame() throws {
        let view = makeView()
        let box = rectangle(CGPoint(x: 100.5, y: 70.5), CGPoint(x: 160.5, y: 110.5))
        show(view, layout(marks: false, object: object(box)))
        let picture = render(view)
        let frame = try #require(ObjectChrome(of: box, unit: 1).frame)

        // The line is on the edge of the frame, and the halo is a point to each side of it.
        #expect(isAccent(picture.at(130, frame.minY)))
        #expect(isLight(picture.at(130, frame.minY - 1)))
        #expect(isLight(picture.at(130, frame.minY + 1)))
        #expect(isAccent(picture.at(frame.minX, 90)))
        #expect(isBackground(picture.at(130, frame.minY - 2)))
        #expect(isBackground(picture.at(130, 90)))
    }

    @Test("the corners of a rectangle have round handles, white with a ring of the accent color")
    func objectHandles() throws {
        let view = makeView()
        let box = rectangle(CGPoint(x: 100.5, y: 70.5), CGPoint(x: 160.5, y: 110.5))
        show(view, layout(marks: false, object: object(box)))
        let picture = render(view)
        let chrome = ObjectChrome(of: box, unit: 1)
        let frame = try #require(chrome.frame)

        #expect(chrome.handles.count == 4)
        for handle in chrome.handles {
            let center = handle.center
            // Away from the frame, whose lines meet at the middle of the disc.
            let outward: CGFloat = center.y < frame.midY ? -1 : 1
            #expect(picture.at(center.x, center.y).isWhite, "\(handle.handle)")
            // The ring is 1.5 wide, inside the edge of a disc of 8.
            #expect(isAccent(picture.at(center.x, center.y + outward * 3.4)), "\(handle.handle)")
            #expect(
                isBackground(picture.at(center.x, center.y + outward * 5.5)), "\(handle.handle)")
        }
    }

    @Test("the handle that the mouse is on is 2 points larger")
    func hoveredHandle() throws {
        let view = makeView()
        let box = rectangle(CGPoint(x: 100.5, y: 70.5), CGPoint(x: 160.5, y: 110.5))
        show(view, layout(marks: false, object: object(box, active: .bottomRight)))
        let picture = render(view)
        let chrome = ObjectChrome(of: box, unit: 1)
        let corner = try #require(chrome.handles.first { $0.handle == .bottomRight }).center
        let other = try #require(chrome.handles.first { $0.handle == .bottomLeft }).center

        // Below a bottom corner, away from the frame: the ring of a disc of 10 is 3.5 to 5
        // from its middle, and that of a disc of 8 is 2.5 to 4.
        #expect(isAccent(picture.at(corner.x, corner.y + 4.4)))
        #expect(isAccent(picture.at(other.x, other.y + 3.4)))
        #expect(!isAccent(picture.at(other.x, other.y + 4.4)))
    }

    @Test("a line has a thin line of the accent color from end to end, and no white edge")
    func objectLine() {
        let view = makeView()
        let drawn = line(CGPoint(x: 40.5, y: 150.5), CGPoint(x: 200.5, y: 150.5))
        show(view, layout(marks: false, object: object(drawn)))
        let picture = render(view)

        // One point wide: the middle of the line is the accent color, the points beside it are
        // the picture, with nothing white round it.
        #expect(isAccent(picture.at(120, 150.5)))
        #expect(isBackground(picture.at(120, 149.2)))
        #expect(isBackground(picture.at(120, 151.8)))
        #expect(!picture.at(120, 149.2).isWhite)
    }

    @Test("the thin line is two points wide with Increase Contrast")
    func objectLineContrast() {
        let view = makeView(contrast: true)
        let drawn = line(CGPoint(x: 40.5, y: 150.5), CGPoint(x: 200.5, y: 150.5))
        show(view, layout(marks: false, object: object(drawn)))
        let picture = render(view)

        #expect(isAccent(picture.at(120, 149.7)))
        #expect(isAccent(picture.at(120, 151.3)))
        #expect(isBackground(picture.at(120, 148.7)))
    }

    @Test("a stroke has the thin line along its path, and no handles or frame")
    func objectStroke() {
        let view = makeView()
        let stroke = Annotation(
            id: 1, kind: .pen, start: CGPoint(x: 40.5, y: 150.5), end: CGPoint(x: 100.5, y: 150.5),
            points: [
                CGPoint(x: 40.5, y: 150.5), CGPoint(x: 70.5, y: 150.5), CGPoint(x: 100.5, y: 150.5),
            ],
            style: AnnotationStyle(color: .red, width: .medium))
        show(view, layout(marks: false, object: object(stroke)))
        let picture = render(view)

        #expect(isAccent(picture.at(70, 150.5)))
        // No handle: the end is a line, not a disc.
        #expect(!picture.at(40.5, 150.5).isWhite)
        #expect(isBackground(picture.at(70, 140)))
    }

    @Test("the handle that the mouse presses is filled with the accent color, with a white ring")
    func pressedHandle() {
        let view = makeView()
        let drawn = line(CGPoint(x: 40.5, y: 150.5), CGPoint(x: 200.5, y: 150.5))
        show(view, layout(marks: false, object: object(drawn, active: .end, pressed: true)))
        let picture = render(view)

        #expect(isAccent(picture.at(200.5, 150.5)))
        #expect(isAccent(picture.at(202, 148)))
        // The ring of a disc of 12 is white, 4.5 to 6 from its middle.
        #expect(picture.at(200.5 + 5.2, 150.5).isWhite)
        // The other end is white inside, as it is at rest, with its ring.
        #expect(picture.at(40.5, 150.5).isWhite)
        #expect(isAccent(picture.at(40.5 + 4.2, 150.5)))
    }

    @Test("the annotation of a picture that is shown smaller has its frame as thin as ever")
    func objectFrameOnAShownPicture() throws {
        let view = makeView()
        // The picture is shown at half its size, from (20, 10): a rectangle of 100 by 80 at
        // (60, 40) is 50 by 40 at (50, 30) on the screen.
        let box = rectangle(CGPoint(x: 60, y: 40), CGPoint(x: 160, y: 120))
        show(
            view, layout(marks: false, object: object(box)),
            pictureFrame: CGRect(x: 20, y: 10, width: 200, height: 160), zoom: 0.5)
        let picture = render(view)
        let frame = try #require(ObjectChrome(of: box, unit: 2).frame)
        let screenLeft = 20 + frame.minX * 0.5

        // The line is one point across, wherever the picture is.
        let line = picture.runs(atY: 60) { isAccent($0) }
        let one = try #require(line.first { $0.contains(screenLeft) })
        #expect(one.upperBound - one.lowerBound < 1.5)
        // The frame is the gap of 4 points of the screen away from what is painted.
        let painted = 20 + box.paintedBounds.minX * 0.5
        #expect(abs((painted - screenLeft) - 4) < 0.6)
    }

    @Test("with no annotation, nothing of one is seen")
    func noObject() {
        let view = makeView()
        let box = rectangle(CGPoint(x: 100.5, y: 70.5), CGPoint(x: 160.5, y: 110.5))
        show(view, layout(marks: false, object: object(box)))
        show(view, layout(marks: false))
        let picture = render(view)

        #expect(view.object == nil)
        #expect(isBackground(picture.at(130, 64.5)))
        #expect(isBackground(picture.at(100.5, 70.5)))
    }

    @Test("the frame of an annotation is drawn over the marks that the selection has not")
    func objectAndMarksAreOneOrTheOther() {
        let view = makeView()
        let box = rectangle(CGPoint(x: 100.5, y: 70.5), CGPoint(x: 160.5, y: 110.5))
        show(view, layout(marks: false, object: object(box)))
        let picture = render(view)

        // The selection has no brackets while the annotation has its frame.
        #expect(isBackground(picture.at(85, 59)))
        #expect(view.marks == nil)
        #expect(view.object != nil)
    }

    // MARK: The same as the painter

    /// What `ChromePainter` draws, in the same picture as `render(_:)`, with the display's
    /// own coordinates (the origin at the top left).
    private func painted(_ draw: (CGContext) -> Void) -> Picture {
        let width = Int(size.width) * scale
        let height = Int(size.height) * scale
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: CGFloat(scale), y: -CGFloat(scale))
        draw(context)
        return Picture(image: RenderedImage(context.makeImage()!), scale: scale)
    }

    /// The share of the pixels that are not alike in the two pictures, by more than a shade
    /// that anti-aliasing and the shadow can be.
    private func share(of left: Picture, differingFrom right: Picture) -> Double {
        let width = Int(size.width) * scale
        let height = Int(size.height) * scale
        var different = 0
        for row in 0..<height {
            for column in 0..<width {
                let one = left.image.pixel(column: column, row: row)
                let two = right.image.pixel(column: column, row: row)
                let gap = max(
                    abs(Int(one.red) - Int(two.red)), abs(Int(one.green) - Int(two.green)),
                    abs(Int(one.blue) - Int(two.blue)))
                if gap > 24 { different += 1 }
            }
        }
        return Double(different) / Double(width * height)
    }

    @Test(
        "the layers draw the marks of a selection as the painter does",
        arguments: [false, true])
    func marksMatchThePainter(contrast: Bool) {
        let view = makeView(contrast: contrast)
        let style = ChromePainter.Style(accent: accent, increasesContrast: contrast)
        show(view, layout(active: .bottomRight))
        let layers = render(view)
        let chrome = FrameChrome(
            region: region, unit: 1, limits: CGRect(origin: .zero, size: size),
            active: .bottomRight, boost: style.markBoost)
        let painter = painted { ChromePainter.draw(chrome, style: style, in: $0) }

        #expect(share(of: layers, differingFrom: painter) < 0.0001)
    }

    @Test("the comparison can tell marks that are not the same apart")
    func comparisonSeesADifference() {
        let view = makeView()
        show(view, layout())
        let layers = render(view)
        let style = ChromePainter.Style(accent: accent)
        let limits = CGRect(origin: .zero, size: size)
        let aside = FrameChrome(
            region: region.offsetBy(dx: 2, dy: 0), unit: 1, limits: limits)
        let missingBar = FrameChrome(
            region: CGRect(x: region.minX, y: region.minY, width: region.width, height: 50),
            unit: 1, limits: limits)
        let wrong = painted { ChromePainter.draw(aside, style: style, in: $0) }
        let shorter = painted { ChromePainter.draw(missingBar, style: style, in: $0) }

        #expect(share(of: layers, differingFrom: wrong) > 0.003)
        #expect(share(of: layers, differingFrom: shorter) > 0.0006)
    }

    @Test(
        "the layers draw a selected rectangle as the painter does, a pressed handle and contrast too",
        arguments: [false, true], [false, true])
    func rectangleMatchesThePainter(pressed: Bool, contrast: Bool) {
        let view = makeView(contrast: contrast)
        let box = rectangle(CGPoint(x: 100.5, y: 70.5), CGPoint(x: 160.5, y: 110.5))
        show(
            view,
            layout(marks: false, object: object(box, active: .topLeft, pressed: pressed)))
        let layers = render(view)
        let painter = painted {
            ChromePainter.draw(
                ObjectChrome(of: box, unit: 1), active: .topLeft, isPressed: pressed, unit: 1,
                style: ChromePainter.Style(accent: accent, increasesContrast: contrast), in: $0)
        }

        #expect(share(of: layers, differingFrom: painter) < 0.0006)
    }

    @Test(
        "with Increase Contrast the frame is two points, its edge is solid, and the ring is thicker"
    )
    func objectWithContrast() throws {
        let view = makeView(contrast: true)
        let box = rectangle(CGPoint(x: 100.5, y: 70.5), CGPoint(x: 160.5, y: 110.5))
        show(view, layout(marks: false, object: object(box)))
        let picture = render(view)
        let chrome = ObjectChrome(of: box, unit: 1)
        let top = try #require(chrome.frame).minY

        // Two points of the accent color, and an edge of a point and a half that is all white,
        // where the usual one lets a little of the picture through.
        #expect(isAccent(picture.at(130, top)))
        #expect(isAccent(picture.at(130, top - 0.75)))
        #expect(isAccent(picture.at(130, top + 0.75)))
        #expect(picture.at(130, top - 1.25).isWhite)
        #expect(picture.at(130, top - 2.25).isWhite)
        #expect(isBackground(picture.at(130, top - 2.75)))
        // The ring of a handle is two points, from 2 to 4 from the middle of its disc: 2.25 away
        // is on the ring, where the usual ring of 1.5 would have the white inside of the disc.
        let center = try #require(chrome.handles.first).center
        #expect(isAccent(picture.at(center.x + 2.25, center.y)))
    }

    @Test("what was selected before is not left on the screen when something else is selected")
    func nothingIsLeftOver() {
        let view = makeView()
        let box = rectangle(CGPoint(x: 100.5, y: 70.5), CGPoint(x: 160.5, y: 110.5))
        let drawn = line(CGPoint(x: 40.5, y: 150.5), CGPoint(x: 200.5, y: 100.5))
        let style = ChromePainter.Style(accent: accent)

        // A line after a rectangle: the line has two handles and no frame, and what the four
        // handles and the frame of the rectangle were is the picture again.
        show(view, layout(marks: false, object: object(box)))
        show(view, layout(marks: false, object: object(drawn)))
        let afterTheRectangle = render(view)
        let theLine = painted {
            ChromePainter.draw(ObjectChrome(of: drawn, unit: 1), unit: 1, style: style, in: $0)
        }
        #expect(share(of: afterTheRectangle, differingFrom: theLine) < 0.0006)

        // A rectangle after the line: no thin line is left over it.
        show(view, layout(marks: false, object: object(box)))
        let afterTheLine = render(view)
        let theRectangle = painted {
            ChromePainter.draw(ObjectChrome(of: box, unit: 1), unit: 1, style: style, in: $0)
        }
        #expect(share(of: afterTheLine, differingFrom: theRectangle) < 0.0006)
    }

    @Test("a click of the pen is a dot of the thin line")
    func dot() {
        let view = makeView()
        let spot = CGPoint(x: 120.5, y: 90.5)
        let click = Annotation(
            id: 1, kind: .pen, start: spot, end: spot, points: [spot],
            style: AnnotationStyle(color: .red, width: .medium))
        show(view, layout(marks: false, object: object(click)))
        let picture = render(view)

        #expect(isAccent(picture.at(spot.x, spot.y)))
        #expect(isBackground(picture.at(spot.x + 2, spot.y)))
    }

    @Test("the layers draw a selected line as the painter does")
    func lineMatchesThePainter() {
        let view = makeView()
        let drawn = line(CGPoint(x: 40.5, y: 150.5), CGPoint(x: 200.5, y: 100.5))
        show(view, layout(marks: false, object: object(drawn)))
        let layers = render(view)
        let painter = painted {
            ChromePainter.draw(
                ObjectChrome(of: drawn, unit: 1), unit: 1,
                style: ChromePainter.Style(accent: accent), in: $0)
        }

        #expect(share(of: layers, differingFrom: painter) < 0.0006)
    }

    @Test(
        "the layers draw a selected pen stroke as the painter does, with and without contrast",
        arguments: [false, true])
    func strokeMatchesThePainter(contrast: Bool) {
        let view = makeView(contrast: contrast)
        let points = [
            CGPoint(x: 40.5, y: 140.5), CGPoint(x: 70.5, y: 90.5), CGPoint(x: 110.5, y: 120.5),
            CGPoint(x: 150.5, y: 60.5), CGPoint(x: 200.5, y: 100.5),
        ]
        let pen = Annotation(
            id: 1, kind: .pen, start: points[0], end: points[4], points: points,
            style: AnnotationStyle(color: .red, width: .medium))
        show(view, layout(marks: false, object: object(pen)))
        let layers = render(view)
        let painter = painted {
            ChromePainter.draw(
                ObjectChrome(of: pen, unit: 1), unit: 1,
                style: ChromePainter.Style(accent: accent, increasesContrast: contrast), in: $0)
        }

        #expect(share(of: layers, differingFrom: painter) < 0.0006)
    }

    @Test(
        "the layers draw a selected text as the painter does, its handle pressed or not",
        arguments: [false, true])
    func textMatchesThePainter(pressed: Bool) {
        let view = makeView()
        let words = Annotation(
            id: 1, kind: .text, start: CGPoint(x: 60.5, y: 50.5), end: CGPoint(x: 150.5, y: 80.5),
            points: [], style: AnnotationStyle(color: .red, textSize: .pt24))
        show(
            view,
            layout(marks: false, object: object(words, active: .textSize, pressed: pressed)))
        let layers = render(view)
        let painter = painted {
            ChromePainter.draw(
                ObjectChrome(of: words, unit: 1), active: .textSize, isPressed: pressed, unit: 1,
                style: ChromePainter.Style(accent: accent), in: $0)
        }

        #expect(share(of: layers, differingFrom: painter) < 0.0006)
    }

    @Test("the layers draw an annotation on a picture that is shown smaller as the painter does")
    func shownSmallerMatchesThePainter() {
        let view = makeView()
        let box = rectangle(CGPoint(x: 60.5, y: 40.5), CGPoint(x: 160.5, y: 120.5))
        // The picture is shown at half its size, 20 points from the left of the display and 10
        // from the top: the frame is as thin as ever, and its sides are further apart in
        // the points of the picture, where a point is two of the screen.
        show(
            view, layout(marks: false, object: object(box, active: .bottomRight)),
            pictureFrame: CGRect(x: 20, y: 10, width: 120, height: 90), zoom: 0.5)
        let layers = render(view)
        let painter = painted {
            $0.translateBy(x: 20, y: 10)
            $0.scaleBy(x: 0.5, y: 0.5)
            ChromePainter.draw(
                ObjectChrome(of: box, unit: 2), active: .bottomRight, isPressed: false, unit: 2,
                style: ChromePainter.Style(accent: accent), in: $0)
        }

        #expect(share(of: layers, differingFrom: painter) < 0.0006)
    }

    // MARK: Where the picture comes from

    @Test("the look that is put in changes what is shown at once")
    func styleChangeShowsAgain() throws {
        let view = makeView()
        let box = rectangle(CGPoint(x: 100.5, y: 70.5), CGPoint(x: 160.5, y: 110.5))
        show(view, layout(marks: false, object: object(box)))
        let top = try #require(ObjectChrome(of: box, unit: 1).frame).minY

        // One point of the accent color, and a white halo that is a little see-through.
        let usual = render(view)
        #expect(isAccent(usual.at(130, top)))
        #expect(isLight(usual.at(130, top - 1)))
        #expect(isBackground(usual.at(130, top - 1.75)))

        view.style = ChromePainter.Style(accent: accent, increasesContrast: true)
        // Two points, and an edge of a point and a half: no new layout was shown.
        let stronger = render(view)
        #expect(isAccent(stronger.at(130, top)))
        #expect(isAccent(stronger.at(130, top + 0.75)))
        #expect(isLight(stronger.at(130, top - 1.25)))
        #expect(isLight(stronger.at(130, top - 1.75)))
    }

    @Test("a view that is made larger or smaller draws again where it is now")
    func resizing() {
        let view = makeView()
        show(view, layout())
        view.setFrameSize(CGSize(width: 240, height: 200))

        let image = CGContext(
            data: nil, width: 240 * scale, height: 200 * scale, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        image.setFillColor(CGColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 1))
        image.fill(CGRect(x: 0, y: 0, width: 240 * scale, height: 200 * scale))
        image.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
        view.layer?.render(in: image)
        let picture = Picture(image: RenderedImage(image.makeImage()!), scale: scale)

        #expect(picture.at(region.minX + 5, region.minY - 1.5).isWhite)
    }

    @Test("the picture of the view does not take the mouse")
    func noMouse() {
        let view = makeView()

        #expect(view.hitTest(CGPoint(x: 100, y: 100)) == nil)
    }

    @Test("the layers draw a bent arrow as the painter does, its dashed guide and all")
    func bentArrowMatchesThePainter() {
        let view = makeView()
        var bent = Annotation(
            id: 1, kind: .arrow, start: CGPoint(x: 40.5, y: 60.5), end: CGPoint(x: 200.5, y: 60.5),
            style: AnnotationStyle(color: .red, width: .medium))
        bent.bend = CGPoint(x: 120.5, y: 140.5)
        show(view, layout(marks: false, object: object(bent)))
        let layers = render(view)
        let painter = painted {
            ChromePainter.draw(
                ObjectChrome(of: bent, unit: 1), unit: 1,
                style: ChromePainter.Style(accent: accent), in: $0)
        }
        #expect(share(of: layers, differingFrom: painter) < 0.0006)

        // Straightening it takes the guide away again: nothing of it is left on the screen.
        var straight = bent
        straight.bend = nil
        show(view, layout(marks: false, object: object(straight)))
        let after = render(view)
        let plain = painted {
            ChromePainter.draw(
                ObjectChrome(of: straight, unit: 1), unit: 1,
                style: ChromePainter.Style(accent: accent), in: $0)
        }
        #expect(share(of: after, differingFrom: plain) < 0.0006)
    }
}
