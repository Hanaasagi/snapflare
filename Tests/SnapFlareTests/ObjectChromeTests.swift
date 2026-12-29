import CoreGraphics
import Testing

@testable import SnapFlare

/// What the selection of an annotation looks like and where the mouse takes hold of it (M10.7,
/// the object family): a frame with a gap round a shape, round handles at its corners, two ends
/// and a thin line for a line, a thin line along a stroke, one handle for the size of a text.
/// All of it is in points of the screen, so every number here is multiplied by the size of a
/// screen point in image points (`unit`), which is 1 at 100% and 0.5 at 200%.
@Suite("ObjectChrome")
struct ObjectChromeTests {
    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func annotation(
        _ kind: AnnotationKind, from start: CGPoint, to end: CGPoint,
        width: AnnotationWidth = .medium
    ) -> Annotation {
        Annotation(
            id: 1, kind: kind, start: start, end: end,
            style: AnnotationStyle(color: .red, width: width))
    }

    /// 100 × 50 at (10, 10). A medium line is 4 points wide, so what is painted is (8, 8) to
    /// (112, 62), and the frame, 4 points further out, is (4, 4) to (116, 66).
    private func rectangle(_ kind: AnnotationKind = .rectangle) -> Annotation {
        annotation(kind, from: point(10, 10), to: point(110, 60))
    }

    private func stroke(_ kind: AnnotationKind, _ points: [CGPoint]) -> Annotation {
        Annotation(
            id: 1, kind: kind, start: points.first ?? .zero, end: points.last ?? .zero,
            points: points, style: AnnotationStyle(color: .red, width: .medium))
    }

    // MARK: The frame of a shape

    @Test("a rectangle, an ellipse and a region have a frame 4 points outside what is painted")
    func frameOfAShape() {
        for kind in [AnnotationKind.rectangle, .ellipse] {
            let chrome = ObjectChrome(of: rectangle(kind), unit: 1)
            #expect(chrome.frame == CGRect(x: 4, y: 4, width: 112, height: 62), "\(kind)")
        }
        // A region has no line: it is its box, and the frame is 4 points outside the box.
        let region = ObjectChrome(of: rectangle(.region), unit: 1)
        #expect(region.frame == CGRect(x: 6, y: 6, width: 108, height: 58))
    }

    @Test("a spotlight and a text have a tighter frame, 2 points outside their box")
    func tighterFrame() {
        let spotlight = ObjectChrome(of: rectangle(.spotlight), unit: 1)
        #expect(spotlight.frame == CGRect(x: 8, y: 8, width: 104, height: 54))

        let text = annotation(.text, from: point(10, 10), to: point(110, 40))
        #expect(
            ObjectChrome(of: text, unit: 1).frame == CGRect(x: 8, y: 8, width: 104, height: 34))
    }

    @Test("the gap is 4 points of the screen: it is half as many image points at 200%")
    func gapFollowsTheZoom() {
        let chrome = ObjectChrome(of: rectangle(), unit: 0.5)
        // What is painted is (8, 8) to (112, 62); 4 points of the screen are 2 image points.
        #expect(chrome.frame == CGRect(x: 6, y: 6, width: 108, height: 58))
    }

    @Test(
        "a frame is not smaller than 28 points a side: a small shape gets a frame round its middle")
    func smallShapes() {
        // 6 × 6 with a thin line: painted 8 × 8, with the gap 16 × 16, so 28 × 28 round (13, 13).
        let small = annotation(.rectangle, from: point(10, 10), to: point(16, 16), width: .thin)
        let frame = ObjectChrome(of: small, unit: 1).frame
        #expect(frame == CGRect(x: -1, y: -1, width: 28, height: 28))

        // Each side on its own: a thread keeps its length and gets the height.
        let thread = annotation(
            .rectangle, from: point(10, 10), to: point(210, 13), width: .thin)
        let wide = ObjectChrome(of: thread, unit: 1).frame
        #expect(wide?.width == 210)
        #expect(wide?.height == 28)
        #expect(wide?.midY == 11.5)

        // 28 points of the screen are 14 image points at 200%.
        let zoomed = ObjectChrome(of: small, unit: 0.5).frame
        #expect(zoomed?.width == 14)
        #expect(zoomed?.height == 14)
    }

    // MARK: The handles of a shape

    @Test(
        "a shape has four round handles on the corners of the frame, 8 points across and taken in 16"
    )
    func cornerHandles() {
        let chrome = ObjectChrome(of: rectangle(), unit: 1)
        #expect(
            chrome.handles.map(\.handle) == [.topLeft, .topRight, .bottomRight, .bottomLeft])
        #expect(
            chrome.handles.map(\.center) == [
                point(4, 4), point(116, 4), point(116, 66), point(4, 66),
            ])
        #expect(chrome.handles.allSatisfy { $0.diameter == 8 && $0.reach == 8 })
    }

    @Test("the handles are as large as a screen point, not as an image point")
    func handlesFollowTheZoom() {
        let chrome = ObjectChrome(of: rectangle(), unit: 0.5)
        #expect(chrome.handles.allSatisfy { $0.diameter == 4 && $0.reach == 4 })
        #expect(chrome.handles.first?.center == point(6, 6))
    }

    @Test("the corners are taken in a square 16 points across, and not outside it")
    func takingACorner() {
        let chrome = ObjectChrome(of: rectangle(), unit: 1)
        #expect(chrome.grab(at: point(4, 4)) == .handle(.topLeft))
        // 8 points to each side is the edge of the square.
        #expect(chrome.grab(at: point(116 + 8, 66 + 8)) == .handle(.bottomRight))
        #expect(chrome.grab(at: point(116 - 8, 66 - 8)) == .handle(.bottomRight))
        #expect(chrome.grab(at: point(116 + 8.5, 66 + 8.5)) == nil)
        // The same square at 200% is half as many image points.
        let zoomed = ObjectChrome(of: rectangle(), unit: 0.5)
        #expect(zoomed.grab(at: point(114 + 4, 64 + 4)) == .handle(.bottomRight))
        #expect(zoomed.grab(at: point(114 + 4.5, 64)) != .handle(.bottomRight))
    }

    @Test("the corner of the shape itself is taken as well: pressing where it was before is fine")
    func cornerOfTheShape() {
        // The corner of the box is (10, 10), 6 points inside the handle in each direction.
        let chrome = ObjectChrome(of: rectangle(), unit: 1)
        #expect(chrome.grab(at: point(10, 10)) == .handle(.topLeft))
        #expect(chrome.grab(at: point(110, 60)) == .handle(.bottomRight))
    }

    // MARK: The edges of a shape

    @Test(
        "an edge is taken in a strip 8 points wide outside what is painted, the length of the frame"
    )
    func edgeStrips() {
        let chrome = ObjectChrome(of: rectangle(), unit: 1)
        #expect(chrome.edges.map(\.handle) == [.top, .right, .bottom, .left])
        #expect(chrome.edges[0].band == CGRect(x: 4, y: 0, width: 112, height: 8))
        #expect(chrome.edges[1].band == CGRect(x: 112, y: 4, width: 8, height: 62))
        #expect(chrome.edges[2].band == CGRect(x: 4, y: 62, width: 112, height: 8))
        #expect(chrome.edges[3].band == CGRect(x: 0, y: 4, width: 8, height: 62))
    }

    @Test("the strip takes the edge from outside, and the inside of the shape is not an edge")
    func takingAnEdge() {
        let chrome = ObjectChrome(of: rectangle(), unit: 1)
        #expect(chrome.grab(at: point(60, 4)) == .edge(.top))
        #expect(chrome.grab(at: point(60, 0.5)) == .edge(.top))
        #expect(chrome.grab(at: point(60, 66)) == .edge(.bottom))
        #expect(chrome.grab(at: point(4, 35)) == .edge(.left))
        #expect(chrome.grab(at: point(116, 35)) == .edge(.right))
        // On the line of the shape, and inside it: that is the shape, which moves.
        #expect(chrome.grab(at: point(60, 7.9)) == .edge(.top))
        #expect(chrome.grab(at: point(60, 8.5)) == nil)
        #expect(chrome.grab(at: point(60, 35)) == nil)
        // Away from it.
        #expect(chrome.grab(at: point(60, -1)) == nil)
    }

    @Test("an edge of 44 points or more can be taken, a shorter one cannot")
    func shortEdges() {
        // 36 × 36 and 4 wide: the frame is 48 × 48: all four.
        let big = ObjectChrome(
            of: annotation(.rectangle, from: point(100, 100), to: point(136, 136)), unit: 1)
        #expect(big.edges.count == 4)
        // 28 × 28: the frame is 40 × 40: none.
        let small = ObjectChrome(
            of: annotation(.rectangle, from: point(100, 100), to: point(128, 128)), unit: 1)
        #expect(small.edges.isEmpty)
        // 30 wide and 100 high: only the long sides, the left and the right.
        let tall = ObjectChrome(
            of: annotation(.rectangle, from: point(100, 100), to: point(130, 200)), unit: 1)
        #expect(tall.edges.map(\.handle) == [.right, .left])
        // The length is the one on the screen: at 50% the frame is 56 image points but 28 on the
        // screen, so none is long enough, and at 200% a shape of 20 has one of 28 image points,
        // which are 56 on the screen.
        #expect(
            ObjectChrome(
                of: annotation(.rectangle, from: point(100, 100), to: point(136, 136)), unit: 2
            )
            .edges.isEmpty)
        #expect(
            ObjectChrome(
                of: annotation(.rectangle, from: point(100, 100), to: point(120, 120)), unit: 0.5
            )
            .edges.count == 4)
    }

    @Test("a small shape gets no strip on the sides of its frame that were made longer")
    func edgesOfAThinShape() {
        // 200 long and 3 high: the frame is 208 × 28: only the strips on top and bottom.
        let thread = annotation(
            .rectangle, from: point(10, 10), to: point(210, 13), width: .thin)
        let chrome = ObjectChrome(of: thread, unit: 1)
        #expect(chrome.edges.map(\.handle) == [.top, .bottom])
        // The strip reaches from what is painted to 4 points beyond the frame, which is
        // further out for a frame made larger: here the frame is 28 high round the thread.
        let top = chrome.edges[0].band
        #expect(top.maxY == 9)
        #expect(top.minY == chrome.frame!.minY - 4)
    }

    @Test("a text and a spotlight: the strip is 4 points beyond the frame, which is 2 from the box")
    func edgesOfATighterFrame() {
        let spotlight = ObjectChrome(of: rectangle(.spotlight), unit: 1)
        #expect(spotlight.edges.count == 4)
        #expect(spotlight.edges[0].band == CGRect(x: 8, y: 4, width: 104, height: 6))
        #expect(spotlight.edges[3].band == CGRect(x: 4, y: 8, width: 6, height: 54))
        // A text is not pulled by its edges: its box is its words.
        let text = annotation(.text, from: point(10, 10), to: point(110, 40))
        #expect(ObjectChrome(of: text, unit: 1).edges.isEmpty)
    }

    // MARK: A line

    @Test("a line has two round ends, an arrow a middle one as well, 10 across and taken in 20")
    func lineEnds() {
        for kind in [AnnotationKind.arrow, .line] {
            let chrome = ObjectChrome(
                of: annotation(kind, from: point(10, 10), to: point(110, 40)), unit: 1)
            #expect(chrome.frame == nil, "\(kind)")
            #expect(chrome.edges.isEmpty)
            // Only an arrow bends (M11.11): while it is straight its middle handle is on the
            // middle of the line, and a line has none at all.
            let handles: [AnnotationHandle] =
                kind == .arrow ? [.end, .start, .bend] : [.end, .start]
            #expect(chrome.handles.map(\.handle) == handles, "\(kind)")
            var centers = [point(110, 40), point(10, 10)]
            if kind == .arrow { centers.append(point(60, 25)) }
            #expect(chrome.handles.map(\.center) == centers, "\(kind)")
            #expect(chrome.handles.allSatisfy { $0.diameter == 10 && $0.reach == 10 })
            #expect(chrome.path == [point(10, 10), point(110, 40)])
            #expect(chrome.tether == nil, "\(kind)")
        }
    }

    @Test("the ends of a line are taken in a square 20 points across, the tip first")
    func takingAnEnd() {
        let chrome = ObjectChrome(
            of: annotation(.arrow, from: point(10, 10), to: point(110, 40)), unit: 1)
        #expect(chrome.grab(at: point(110, 40)) == .handle(.end))
        #expect(chrome.grab(at: point(118, 48)) == .handle(.end))
        #expect(chrome.grab(at: point(10, 10)) == .handle(.start))
        #expect(chrome.grab(at: point(0, 0)) == .handle(.start))
        #expect(chrome.grab(at: point(-0.5, 10)) == nil)
        // The line between them is not a handle: it moves the arrow, and that is the body. Its
        // middle is the bend handle now (M11.11), so a quarter along it is the body.
        #expect(chrome.grab(at: point(35, 17.5)) == nil)
        #expect(chrome.grab(at: point(60, 25)) == .handle(.bend))
        // At 200% the squares are 10 image points across.
        let zoomed = ObjectChrome(
            of: annotation(.arrow, from: point(10, 10), to: point(110, 40)), unit: 0.5)
        #expect(zoomed.handles.allSatisfy { $0.diameter == 5 && $0.reach == 5 })
        #expect(zoomed.grab(at: point(115, 45)) == .handle(.end))
        #expect(zoomed.grab(at: point(115.5, 45)) == nil)
    }

    @Test("where the squares of the two ends of a short line meet, the nearer end is taken")
    func nearerEndOfAShortLine() {
        // A diagonal of 14 points is drawn 24 long, the ends 17 apart in x and in y: the
        // squares of 20 overlap round the middle, which is (105, 105).
        let chrome = ObjectChrome(
            of: annotation(.line, from: point(100, 100), to: point(110, 110)), unit: 1)
        #expect(chrome.grab(at: point(104, 104)) == .handle(.start))
        #expect(chrome.grab(at: point(106, 106)) == .handle(.end))
        // Further from the middle only one square has the point.
        #expect(chrome.grab(at: point(97, 97)) == .handle(.start))
        #expect(chrome.grab(at: point(113, 113)) == .handle(.end))
    }

    @Test("a line shorter than 24 points has its ends drawn apart along it, 24 from each other")
    func shortLine() {
        let chrome = ObjectChrome(
            of: annotation(.line, from: point(50, 50), to: point(60, 50)), unit: 1)
        #expect(chrome.handles.map(\.center) == [point(67, 50), point(43, 50)])
        #expect(chrome.path == [point(43, 50), point(67, 50)])

        // A diagonal one keeps its direction.
        let diagonal = ObjectChrome(
            of: annotation(.line, from: point(50, 50), to: point(53, 54)), unit: 1)
        let tip = diagonal.handles[0].center
        let tail = diagonal.handles[1].center
        #expect(abs(hypot(tip.x - tail.x, tip.y - tail.y) - 24) < 1e-9)
        #expect(abs((tip.x - tail.x) / (tip.y - tail.y) - 3.0 / 4.0) < 1e-9)
        #expect(abs((tip.x + tail.x) / 2 - 51.5) < 1e-9)

        // No length at all: along the x axis, since it has no direction.
        let nothing = ObjectChrome(
            of: annotation(.arrow, from: point(50, 50), to: point(50, 50)), unit: 1)
        #expect(nothing.handles.map(\.center) == [point(62, 50), point(38, 50)])

        // 24 points of the screen: 12 image points at 200%.
        let zoomed = ObjectChrome(
            of: annotation(.line, from: point(50, 50), to: point(52, 50)), unit: 0.5)
        #expect(zoomed.handles.map(\.center) == [point(57, 50), point(45, 50)])
    }

    @Test("a line of 24 points or more is drawn where it is")
    func longEnoughLine() {
        let chrome = ObjectChrome(
            of: annotation(.line, from: point(50, 50), to: point(74, 50)), unit: 1)
        #expect(chrome.handles.map(\.center) == [point(74, 50), point(50, 50)])
    }

    // MARK: A stroke and a text

    @Test("a pen and a mosaic have the thin line along the stroke and nothing to take hold of")
    func strokes() {
        let points = [point(10, 10), point(60, 40), point(110, 10)]
        for kind in [AnnotationKind.pen, .mosaic] {
            let chrome = ObjectChrome(of: stroke(kind, points), unit: 1)
            #expect(chrome.path == points, "\(kind)")
            #expect(chrome.frame == nil)
            #expect(chrome.handles.isEmpty)
            #expect(chrome.edges.isEmpty)
            #expect(chrome.grab(at: point(10, 10)) == nil)
            #expect(chrome.grab(at: point(60, 40)) == nil)
        }
    }

    @Test("a text has the one handle at the bottom right corner of its frame, for its size")
    func textSizeHandle() {
        let text = annotation(.text, from: point(10, 10), to: point(110, 40))
        let chrome = ObjectChrome(of: text, unit: 1)
        #expect(chrome.handles.map(\.handle) == [.textSize])
        #expect(chrome.handles.map(\.center) == [point(112, 42)])
        #expect(chrome.handles.allSatisfy { $0.diameter == 8 && $0.reach == 8 })
        #expect(chrome.path.isEmpty)
        #expect(chrome.grab(at: point(112, 42)) == .handle(.textSize))
        #expect(chrome.grab(at: point(118, 48)) == .handle(.textSize))
        // The other corners are only corners of the frame.
        #expect(chrome.grab(at: point(8, 8)) == nil)
        #expect(chrome.grab(at: point(112, 8)) == nil)
        #expect(chrome.grab(at: point(8, 42)) == nil)
    }

    @Test("a small text has the frame of at least 28 points too, and the handle on its corner")
    func smallText() {
        let text = annotation(.text, from: point(10, 10), to: point(20, 20))
        let chrome = ObjectChrome(of: text, unit: 1)
        #expect(chrome.frame == CGRect(x: 1, y: 1, width: 28, height: 28))
        #expect(chrome.handles.map(\.center) == [point(29, 29)])
    }

    // MARK: The bend of an arrow (M11.11)

    private func arrow(
        from start: CGPoint, to end: CGPoint, bend: CGPoint?, kind: AnnotationKind = .arrow
    ) -> Annotation {
        var made = annotation(kind, from: start, to: end)
        made.bend = bend
        return made
    }

    @Test("a bent arrow has its middle handle on the control point and a guide to it")
    func bendHandle() throws {
        let bent = arrow(from: point(20, 50), to: point(220, 50), bend: point(120, 110))
        let chrome = ObjectChrome(of: bent, unit: 1)
        #expect(chrome.frame == nil)
        #expect(chrome.handles.map(\.handle) == [.end, .start, .bend])
        #expect(chrome.handles.map(\.center) == [point(220, 50), point(20, 50), point(120, 110)])
        #expect(chrome.handles.allSatisfy { $0.diameter == 10 && $0.reach == 10 })
        // The guide goes from the middle of the chord to the handle, which is off the curve.
        let tether = try #require(chrome.tether)
        #expect(tether.from == point(120, 50))
        #expect(tether.to == point(120, 110))
        // The thin line follows the curve: it reaches halfway to the handle, no further.
        #expect(chrome.path.first == point(20, 50))
        #expect(chrome.path.last == point(220, 50))
        #expect(chrome.path.count > 2)
        let apex = try #require(chrome.path.map(\.y).max())
        #expect(abs(apex - 80) <= 0.25)
        #expect(chrome.grab(at: point(120, 110)) == .handle(.bend))
    }

    @Test("a straight arrow shorter than 44 points of the screen has no middle handle")
    func shortArrowHasNoBend() {
        for span in [CGFloat(43), 20, 4] {
            let straight = arrow(from: point(20, 50), to: point(20 + span, 50), bend: nil)
            let chrome = ObjectChrome(of: straight, unit: 1)
            #expect(chrome.handles.map(\.handle) == [.end, .start], "\(span)")
            #expect(chrome.tether == nil, "\(span)")
        }
        // 44 is enough: the middle is 22 from each end, clear of both their squares of 20.
        let enough = arrow(from: point(20, 50), to: point(64, 50), bend: nil)
        let chrome = ObjectChrome(of: enough, unit: 1)
        #expect(chrome.handles.map(\.handle) == [.end, .start, .bend])
        #expect(chrome.tether == nil)
    }

    @Test("a bent arrow keeps its middle handle and its guide however short its chord is")
    func shortBentArrowKeepsItsHandle() {
        // Dragging an end in towards the other must not take the handle and the guide away: the
        // handle is off the line, so it crowds nothing (L4, 2026-12-29).
        for span in [CGFloat(43), 20, 4] {
            let bent = arrow(
                from: point(20, 50), to: point(20 + span, 50), bend: point(20 + span / 2, 90))
            let chrome = ObjectChrome(of: bent, unit: 1)
            #expect(chrome.handles.map(\.handle) == [.end, .start, .bend], "\(span)")
            #expect(chrome.tether != nil, "\(span)")
            #expect(chrome.path.count > 2, "\(span)")
            #expect(chrome.grab(at: point(20 + span / 2, 90)) == .handle(.bend), "\(span)")
        }
    }

    @Test("the 44 points are of the screen: at 200% they are 22 of the image")
    func bendThresholdAtZoom() {
        let shown = arrow(from: point(20, 50), to: point(50, 50), bend: nil)
        let chrome = ObjectChrome(of: shown, unit: 0.5)
        #expect(chrome.handles.map(\.handle) == [.end, .start, .bend])
        #expect(chrome.handles.allSatisfy { $0.diameter == 5 && $0.reach == 5 })
        let hidden = arrow(from: point(20, 50), to: point(40, 50), bend: nil)
        #expect(ObjectChrome(of: hidden, unit: 0.5).handles.count == 2)
        // Bent, it is there at any length and any zoom.
        let bent = arrow(from: point(20, 50), to: point(24, 50), bend: point(22, 90))
        #expect(ObjectChrome(of: bent, unit: 0.5).handles.count == 3)
    }

    @Test("a line has no middle handle and no guide, whatever it holds")
    func lineHasNoBend() {
        let line = arrow(
            from: point(20, 50), to: point(220, 50), bend: point(120, 110), kind: .line)
        let chrome = ObjectChrome(of: line, unit: 1)
        #expect(chrome.handles.map(\.handle) == [.end, .start])
        #expect(chrome.tether == nil)
        #expect(chrome.path == [point(20, 50), point(220, 50)])
        #expect(chrome.grab(at: point(120, 110)) == nil)
        #expect(chrome.grab(at: point(120, 50)) == nil)
    }

    @Test("where the middle handle and an end overlap, the nearer one is taken")
    func bendAgainstAnEnd() {
        let bent = arrow(from: point(20, 50), to: point(220, 50), bend: point(215, 58))
        let chrome = ObjectChrome(of: bent, unit: 1)
        #expect(chrome.grab(at: point(218, 54)) == .handle(.end))
        #expect(chrome.grab(at: point(215, 58)) == .handle(.bend))
        #expect(chrome.grab(at: point(213, 62)) == .handle(.bend))
    }
}
