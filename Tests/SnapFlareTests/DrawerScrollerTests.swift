import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

/// A scroller that a test drives. `#expect` cannot hold a call that changes a value, so the tests
/// go through this.
private final class Driven {
    private(set) var value = DrawerScroller()

    var offset: CGFloat { value.offset }
    var target: CGFloat { value.target }
    var isMoving: Bool { value.isMoving }

    @discardableResult
    func scroll(by delta: CGFloat, maxOffset: CGFloat) -> Bool {
        value.scroll(by: delta, maxOffset: maxOffset)
    }

    func move(to target: CGFloat, maxOffset: CGFloat, animated: Bool, now: TimeInterval) {
        value.move(to: target, maxOffset: maxOffset, animated: animated, now: now)
    }

    func nudge(_ edge: DrawerModel.Edge, now: TimeInterval) {
        value.nudge(edge, now: now)
    }

    func clamp(maxOffset: CGFloat) {
        value.clamp(maxOffset: maxOffset)
    }

    func reset() {
        value.reset()
    }

    @discardableResult
    func advance(to now: TimeInterval) -> Bool {
        value.advance(to: now)
    }

    func nudgeShift(at now: TimeInterval) -> CGFloat {
        value.nudgeShift(at: now)
    }
}

/// The scroll position of the drawer: the wheel, the glide of a key and the nudge at an end.
@Suite("DrawerScroller")
struct DrawerScrollerTests {
    @Test("the wheel moves the row at once and stops at both ends")
    func wheel() {
        let scroller = Driven()
        #expect(scroller.scroll(by: 120, maxOffset: 300))
        #expect(scroller.offset == 120)
        #expect(scroller.scroll(by: 500, maxOffset: 300))
        #expect(scroller.offset == 300)
        // Already at the end: nothing moved.
        #expect(!scroller.scroll(by: 40, maxOffset: 300))
        #expect(scroller.scroll(by: -1000, maxOffset: 300))
        #expect(scroller.offset == 0)
        #expect(!scroller.scroll(by: -5, maxOffset: 300))
    }

    @Test("a row that fits has nothing to scroll")
    func nothingToScroll() {
        let scroller = Driven()
        #expect(!scroller.scroll(by: 50, maxOffset: 0))
        #expect(scroller.offset == 0)
    }

    @Test("a glide goes from where the row is to the target, slowing down as it comes in")
    func glide() {
        let scroller = Driven()
        scroller.move(to: 200, maxOffset: 1000, animated: true, now: 10)
        #expect(scroller.offset == 0)
        #expect(scroller.target == 200)
        #expect(scroller.isMoving)

        var last: CGFloat = 0
        var previousStep = CGFloat.infinity
        for frame in 1...9 {
            #expect(scroller.advance(to: 10 + 0.02 * Double(frame)))
            let step = scroller.offset - last
            #expect(step > 0)
            // Each step is smaller than the one before.
            #expect(step < previousStep, "frame \(frame)")
            previousStep = step
            last = scroller.offset
        }
        #expect(!scroller.advance(to: 10.25))
        #expect(scroller.offset == 200)
        #expect(!scroller.isMoving)
        #expect(scroller.target == 200)
    }

    @Test("halfway in time the glide is most of the way there")
    func halfway() {
        let scroller = Driven()
        scroller.move(to: 800, maxOffset: 1000, animated: true, now: 0)
        scroller.advance(to: DrawerScroller.glideDuration / 2)
        // 1 − (1 − 0.5)³ = 0.875
        #expect(abs(scroller.offset - 700) < 0.001)
    }

    @Test("a glide ends exactly on its target, also when a frame is late")
    func lateFrame() {
        let scroller = Driven()
        scroller.move(to: 333, maxOffset: 1000, animated: true, now: 5)
        #expect(!scroller.advance(to: 9))
        #expect(scroller.offset == 333)
    }

    @Test("without animation the row is at the target at once")
    func jump() {
        let scroller = Driven()
        scroller.move(to: 250, maxOffset: 1000, animated: false, now: 0)
        #expect(scroller.offset == 250)
        #expect(!scroller.isMoving)
    }

    @Test("a target is kept within the row")
    func targetWithinTheRow() {
        let scroller = Driven()
        scroller.move(to: 5000, maxOffset: 1000, animated: false, now: 0)
        #expect(scroller.offset == 1000)
        scroller.move(to: -50, maxOffset: 1000, animated: true, now: 0)
        #expect(scroller.target == 0)
        scroller.advance(to: 1)
        #expect(scroller.offset == 0)
    }

    @Test("a move of less than half a point does not glide")
    func tinyMove() {
        let scroller = Driven()
        scroller.move(to: 0.3, maxOffset: 1000, animated: true, now: 0)
        #expect(!scroller.isMoving)
        #expect(scroller.offset == 0.3)
    }

    @Test("a new target in the middle of a glide goes on from where the row is")
    func retarget() {
        let scroller = Driven()
        scroller.move(to: 400, maxOffset: 1000, animated: true, now: 0)
        scroller.advance(to: 0.1)
        let middle = scroller.offset
        #expect(middle > 0 && middle < 400)
        scroller.move(to: 600, maxOffset: 1000, animated: true, now: 0.1)
        #expect(scroller.offset == middle)
        #expect(scroller.target == 600)
        scroller.advance(to: 0.5)
        #expect(scroller.offset == 600)
    }

    @Test("the wheel stops a glide where the row is")
    func wheelStopsTheGlide() {
        let scroller = Driven()
        scroller.move(to: 400, maxOffset: 1000, animated: true, now: 0)
        scroller.advance(to: 0.1)
        let middle = scroller.offset
        scroller.scroll(by: 10, maxOffset: 1000)
        #expect(scroller.offset == middle + 10)
        #expect(!scroller.isMoving)
        #expect(scroller.target == middle + 10)
        #expect(!scroller.advance(to: 1))
        #expect(scroller.offset == middle + 10)
    }

    @Test("a row that got shorter is pulled back, glide and all")
    func clamp() {
        let scroller = Driven()
        scroller.scroll(by: 800, maxOffset: 1000)
        scroller.clamp(maxOffset: 300)
        #expect(scroller.offset == 300)
        scroller.move(to: 0, maxOffset: 300, animated: true, now: 0)
        scroller.move(to: 250, maxOffset: 300, animated: true, now: 0)
        scroller.clamp(maxOffset: 100)
        #expect(scroller.target == 100)
        scroller.advance(to: 1)
        #expect(scroller.offset == 100)
    }

    @Test("the nudge at an end goes out 5 points and back in 0.18 seconds, and moves no offset")
    func nudge() {
        let scroller = Driven()
        #expect(scroller.nudgeShift(at: 0) == 0)
        scroller.nudge(.leading, now: 2)
        #expect(scroller.isMoving)
        #expect(scroller.nudgeShift(at: 2) == 0)
        #expect(abs(scroller.nudgeShift(at: 2.09) - 5) < 0.001)
        #expect(scroller.nudgeShift(at: 2.045) > 0)
        #expect(scroller.nudgeShift(at: 2.2) == 0)
        #expect(scroller.advance(to: 2.1))
        #expect(!scroller.advance(to: 2.2))
        #expect(scroller.nudgeShift(at: 2.2) == 0)
        #expect(scroller.offset == 0)
    }

    @Test("at the start the row is pushed to the right, at the end to the left")
    func nudgeDirection() {
        let scroller = Driven()
        scroller.nudge(.leading, now: 0)
        #expect(scroller.nudgeShift(at: 0.09) > 0)
        scroller.nudge(.trailing, now: 0)
        #expect(scroller.nudgeShift(at: 0.09) < 0)
    }

    @Test("a nudge and a glide can run together, and the view is done when both are")
    func both() {
        let scroller = Driven()
        scroller.move(to: 100, maxOffset: 1000, animated: true, now: 0)
        scroller.nudge(.trailing, now: 0)
        #expect(scroller.advance(to: 0.19))
        #expect(!scroller.advance(to: 0.21))
    }

    @Test("reset puts everything back")
    func reset() {
        let scroller = Driven()
        scroller.scroll(by: 400, maxOffset: 1000)
        scroller.nudge(.leading, now: 0)
        scroller.reset()
        #expect(scroller.value == DrawerScroller())
    }

    @Test("the easing starts at 0, ends at 1, and never leaves that range")
    func easing() {
        #expect(DrawerScroller.ease(0) == 0)
        #expect(DrawerScroller.ease(1) == 1)
        #expect(DrawerScroller.ease(-3) == 0)
        #expect(DrawerScroller.ease(7) == 1)
        var last = 0.0
        for step in 0...100 {
            let value = DrawerScroller.ease(Double(step) / 100)
            #expect(value >= last)
            last = value
        }
    }
}
