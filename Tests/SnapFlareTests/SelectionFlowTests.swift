import CoreGraphics
import Testing

@testable import SnapFlare

/// The pure geometry and color of the selection flow (F-024): the clockwise path, the comet
/// modulo math, the gradient. No clock and no drawing here.
@Suite("SelectionFlow")
struct SelectionFlowTests {
    let flow = SelectionFlow()
    /// 100 wide, 50 tall: perimeter 300. Top 0…100, right 100…150, bottom 150…250, left 250…300.
    let rect = CGRect(x: 0, y: 0, width: 100, height: 50)

    private func near(_ a: CGFloat, _ b: CGFloat, _ eps: CGFloat = 1e-6) -> Bool {
        abs(a - b) < eps
    }

    @Test("a perimeter only when the rect can carry a flow")
    func perimeter() {
        #expect(SelectionFlow.perimeter(of: rect) == 300)
        #expect(SelectionFlow.perimeter(of: CGRect(x: 0, y: 0, width: 0, height: 50)) == nil)
        #expect(SelectionFlow.perimeter(of: CGRect(x: 0, y: 0, width: 100, height: 0)) == nil)
        #expect(
            SelectionFlow.perimeter(of: CGRect(x: 0, y: 0, width: CGFloat.infinity, height: 50))
                == nil)
        #expect(
            SelectionFlow.perimeter(of: CGRect(x: 0, y: 0, width: CGFloat.nan, height: 50)) == nil)
    }

    @Test("modulo is never negative")
    func mod() {
        #expect(SelectionFlow.mod(-1, 300) == 299)
        #expect(SelectionFlow.mod(301, 300) == 1)
        #expect(SelectionFlow.mod(0, 300) == 0)
        #expect(SelectionFlow.mod(5, 0) == 0)
    }

    @Test("the path goes clockwise from the top left, corners continuous")
    func path() {
        let p = { SelectionFlow.point(at: $0, of: self.rect) }
        #expect(p(0) == CGPoint(x: 0, y: 0))
        #expect(p(100) == CGPoint(x: 100, y: 0))
        #expect(p(150) == CGPoint(x: 100, y: 50))
        #expect(p(250) == CGPoint(x: 0, y: 50))
        #expect(p(300) == CGPoint(x: 0, y: 0))  // wraps
        // Across the top-right corner the two sides meet.
        let before = p(100 - 0.01)
        let after = p(100 + 0.01)
        #expect(near(before.x, 99.99) && near(before.y, 0))
        #expect(near(after.x, 100) && near(after.y, 0.01))
    }

    @Test("long and short edges move at the same speed")
    func equalSpeed() {
        // Top (long) edge: 10 pt of distance is 10 pt of x.
        let a = SelectionFlow.point(at: 10, of: rect)
        let b = SelectionFlow.point(at: 20, of: rect)
        #expect(near(b.x - a.x, 10) && near(b.y - a.y, 0))
        // Right (short) edge: 10 pt of distance is 10 pt of y.
        let c = SelectionFlow.point(at: 110, of: rect)
        let d = SelectionFlow.point(at: 120, of: rect)
        #expect(near(d.x - c.x, 0) && near(d.y - c.y, 10))
    }

    @Test("the comet is capped, or a share of a small perimeter")
    func length() {
        #expect(flow.length(perimeter: 1000) == 128)
        #expect(near(flow.length(perimeter: 100), 39))
    }

    @Test("the gradient fades at both ends and peaks ice-blue at 79%")
    func gradient() {
        #expect(flow.color(at: 0).opacity == 0)
        #expect(flow.color(at: 1).opacity == 0)
        let peak = flow.color(at: 0.79)
        #expect(near(peak.red, 194.0 / 255) && near(peak.green, 246.0 / 255))
        #expect(near(peak.blue, 1) && peak.opacity == 1)
        let base = flow.color(at: 0.63)
        #expect(near(base.red, 0) && near(base.green, 127.0 / 255) && near(base.blue, 1))
        #expect(base.opacity == 1)
        // Opacity rises to the head then falls; clamped outside 0…1.
        #expect(flow.color(at: -1).opacity == 0)
        #expect(flow.color(at: 2).opacity == 0)
        #expect(flow.color(at: 0.46).opacity > flow.color(at: 0.18).opacity)
        #expect(flow.color(at: 0.94).opacity < flow.color(at: 0.87).opacity)
    }

    @Test("the tail sits 79% of a length behind the head, modulo the perimeter")
    func tail() {
        let a = flow.tailStart(head: 200, perimeter: 300, length: 100)
        #expect(near(a, 121))  // 200 - 79
        // A head near the start wraps its tail to the end of the path.
        let wrapped = flow.tailStart(head: 10, perimeter: 300, length: 100)
        #expect(near(wrapped, 231))  // 10 - 79 + 300
    }

    @Test("progress runs 0…1 within a comet and is nil outside")
    func progress() {
        let a: CGFloat = 121
        #expect(near(flow.progress(at: 121, tail: a, perimeter: 300, length: 100) ?? -1, 0))
        #expect(near(flow.progress(at: 221, tail: a, perimeter: 300, length: 100) ?? -1, 1))
        #expect(near(flow.progress(at: 200, tail: a, perimeter: 300, length: 100) ?? -1, 0.79))
        #expect(flow.progress(at: 222, tail: a, perimeter: 300, length: 100) == nil)
        // Wrapping across the start of the path.
        #expect(near(flow.progress(at: 5, tail: 250, perimeter: 300, length: 100) ?? -1, 0.55))
        #expect(flow.progress(at: 0, tail: 0, perimeter: 300, length: 0) == nil)
    }

    @Test("the comets are half a perimeter apart")
    func heads() {
        let hs = flow.heads(first: 0, perimeter: 300)
        #expect(hs.count == 2)
        #expect(near(hs[0], 0) && near(hs[1], 150))
        let shifted = flow.heads(first: 200, perimeter: 300)
        #expect(near(shifted[0], 200) && near(shifted[1], 50))  // 200 + 150 wraps
    }
}

/// Resizing keeps the flow on its edge at the same fraction (F-024), not sliding by the perimeter
/// ratio.
@Suite("SelectionFlowRemap")
struct SelectionFlowRemapTests {
    private func near(_ a: CGFloat, _ b: CGFloat, _ eps: CGFloat = 1e-6) -> Bool {
        abs(a - b) < eps
    }

    @Test("widening keeps a top-edge comet at the same fraction of the top edge")
    func topEdgeFraction() {
        let old = CGRect(x: 0, y: 0, width: 200, height: 100)  // P 600, top edge 0…200
        let new = CGRect(x: 0, y: 0, width: 400, height: 100)  // P 1000, top edge 0…400
        // A comet at 60% of the top edge (120) stays at 60% of the new top edge (240), not 200
        // (which the perimeter ratio 120 * 1000/600 would give).
        #expect(near(SelectionFlow.remap(120, from: old, to: new), 240))
    }

    @Test("each edge keeps its fraction; corners stay corners")
    func edgesAndCorners() {
        let old = CGRect(x: 0, y: 0, width: 200, height: 100)
        let new = CGRect(x: 0, y: 0, width: 300, height: 200)
        #expect(near(SelectionFlow.remap(0, from: old, to: new), 0))  // top-left
        #expect(near(SelectionFlow.remap(200, from: old, to: new), 300))  // top-right
        #expect(near(SelectionFlow.remap(300, from: old, to: new), 500))  // bottom-right
        #expect(near(SelectionFlow.remap(500, from: old, to: new), 800))  // bottom-left
        // Right edge middle (250 = 200 + 50) stays middle of the new right edge (300 + 100).
        #expect(near(SelectionFlow.remap(250, from: old, to: new), 400))
    }
}

/// The editor zoom keeps the flow constant in screen points by dividing point quantities (F-024).
@Suite("SelectionFlowScale")
struct SelectionFlowScaleTests {
    @Test("scale halves the capped length; the perimeter share is scale-invariant")
    func scaleLength() {
        var flow = SelectionFlow()
        flow.parameters.scale = 2
        #expect(flow.length(perimeter: 1000) == 64)  // 128 / 2
        #expect(flow.length(perimeter: 100) == 39)  // 0.39 * 100, unchanged by scale
    }
}
