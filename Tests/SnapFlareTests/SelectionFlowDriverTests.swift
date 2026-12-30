import AppKit
import Testing

@testable import SnapFlare

/// The flow driver (F-024): it reconciles the host's normalized state via `update`, runs the
/// ticker only while the flow is active, edge-triggers annotation pause and resume, and stops
/// when hidden. A fake ticker and clock let the test fire frames by hand.
@MainActor
@Suite("SelectionFlowDriver")
struct SelectionFlowDriverTests {
    final class FakeTicker: FrameTicker {
        var handler: (@MainActor () -> Void)?
        var starts = 0
        var stops = 0
        func start(_ handler: @escaping @MainActor () -> Void) {
            self.handler = handler
            starts += 1
        }
        func stop() {
            handler = nil
            stops += 1
        }
        func fire() { handler?() }
    }

    final class Clock {
        var t: TimeInterval = 0
        func now() -> TimeInterval { t }
    }

    private func make() -> (SelectionFlowDriver, FakeTicker, Clock) {
        let ticker = FakeTicker()
        let clock = Clock()
        let driver = SelectionFlowDriver(ticker: ticker, now: { clock.now() })
        return (driver, ticker, clock)
    }

    private let rect = CGRect(x: 10, y: 20, width: 200, height: 100)

    @Test("a visible selection starts the ticker and a frame lights the layer")
    func appearAndFrame() {
        let (driver, ticker, clock) = make()
        driver.update(rect: rect, visible: true)
        #expect(ticker.starts == 1)
        clock.t = 0.2
        ticker.fire()
        #expect(driver.layer.flowOpacity == 1)
        #expect(driver.layer.head > 0)
    }

    @Test("hiding stops the ticker and clears the layer and the phase")
    func disappearStops() {
        let (driver, ticker, _) = make()
        driver.update(rect: rect, visible: true)
        #expect(driver.phase != nil)
        driver.update(rect: rect, visible: false)
        #expect(ticker.stops >= 1)
        #expect(driver.layer.flowOpacity == 0)
        #expect(driver.phase == nil)
    }

    @Test("reduced motion never starts the ticker")
    func reduceMotion() {
        let (driver, ticker, _) = make()
        driver.reduceMotion = true
        driver.update(rect: rect, visible: true)
        #expect(ticker.starts == 0)
    }

    @Test("the phase hands off to the next surface, which skips the fade")
    func handoffPhase() {
        let (driver, ticker, clock) = make()
        driver.update(rect: rect, visible: true)
        clock.t = 1
        ticker.fire()
        let phase = driver.phase
        #expect(phase != nil && phase! > 0)
        let (next, nextTicker, _) = make()
        next.update(rect: rect, visible: true, handoffPhase: phase)
        nextTicker.fire()
        #expect(next.layer.flowOpacity == 1)
    }

    @Test("the layer follows the rect at once, without waiting for a frame")
    func positionFollowsSynchronously() {
        let (driver, _, _) = make()
        driver.update(rect: rect, visible: true)
        let first = driver.layer.frame
        let moved = rect.offsetBy(dx: 30, dy: 20)
        driver.update(rect: moved, visible: true)  // no ticker.fire()
        let m = SelectionFlowLayer.margin(for: SelectionFlow())
        #expect(driver.layer.frame != first)
        #expect(driver.layer.frame.minX == moved.minX - m)
        #expect(driver.layer.frame.minY == moved.minY - m)
    }

    @Test("the backing scale reaches the layer for Retina crispness")
    func backingScale() {
        let (driver, _, _) = make()
        driver.setBackingScale(2)
        #expect(driver.layer.contentsScale == 2)
    }

    @Test("disappear then a visible update presents again (no permanent death)")
    func disappearThenRevive() {
        let (driver, ticker, clock) = make()
        driver.update(rect: rect, visible: true)
        driver.disappear()
        #expect(driver.phase == nil)
        driver.update(rect: rect, visible: true)
        clock.t = 0.2
        ticker.fire()
        #expect(driver.layer.flowOpacity == 1)
        #expect(ticker.starts >= 2)
    }
}
