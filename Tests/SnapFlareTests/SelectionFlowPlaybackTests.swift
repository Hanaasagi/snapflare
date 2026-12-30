import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

/// The playback state machine of the selection flow (F-024), driven by a hand-moved clock:
/// fade-in, phase across a resize (kept on its edge), reduced motion. The flow plays while the
/// selection is visible. No real clock and no drawing.
@MainActor
@Suite("SelectionFlowPlayback")
struct SelectionFlowPlaybackTests {
    final class Clock {
        var t: TimeInterval = 0
        func now() -> TimeInterval { t }
    }

    private let rect = CGRect(x: 0, y: 0, width: 100, height: 50)  // perimeter 300

    private func make() -> (SelectionFlowPlayback, Clock) {
        let clock = Clock()
        return (SelectionFlowPlayback(now: { clock.now() }), clock)
    }

    private func near(_ a: CGFloat, _ b: CGFloat, _ eps: CGFloat = 1e-4) -> Bool {
        abs(a - b) < eps
    }

    @Test("an idle selection fades in over 170 ms while the head already moves")
    func fadeIn() {
        let (pb, clock) = make()
        pb.appear(rect: rect)
        let start = pb.tick(rect: rect)
        #expect(start.opacity == 0 && start.isActive)
        clock.t = 0.085
        let mid = pb.tick(rect: rect)
        #expect(near(mid.opacity, 0.5))
        #expect(near(mid.head, 142 * 0.085))
        clock.t = 0.2
        let full = pb.tick(rect: rect)
        #expect(full.opacity == 1 && pb.state == .playing)
    }

    @Test("a handoff starts at full opacity at the given phase, no fade")
    func handoff() {
        let (pb, _) = make()
        pb.appear(rect: rect, phase: 0.5, animated: false)
        let out = pb.tick(rect: rect)
        #expect(out.opacity == 1 && pb.state == .playing)
        #expect(near(out.head, 150))
    }

    @Test("a resize keeps the head on its edge at the same fraction, not the perimeter ratio")
    func resizeKeepsEdgeFraction() {
        let (pb, _) = make()
        pb.appear(rect: rect, phase: 0.2, animated: false)  // head 60, top edge fraction 0.6
        let wider = CGRect(x: 0, y: 0, width: 200, height: 50)  // perimeter 500
        pb.resize(to: wider)
        // Top edge fraction 0.6 of 200 = 120; the perimeter ratio would give 60 * 500/300 = 100.
        #expect(near(pb.output.head, 120))
    }

    @Test("paused time never moves the head")
    func pausedTime() {
        let (pb, clock) = make()
        pb.appear(rect: rect, animated: false)
        clock.t = 1
        let a = pb.tick(rect: rect).head
        pb.disappear()
        clock.t = 100
        _ = pb.tick(rect: rect)  // hidden: head frozen through the long pause
        pb.appear(rect: rect, animated: false)  // resumes from the kept phase
        let b = pb.tick(rect: rect).head
        #expect(near(a, b, 1))
    }

    @Test("reduced motion leaves only the static border")
    func reduceMotion() {
        let (pb, _) = make()
        pb.reduceMotion = true
        pb.appear(rect: rect)
        let out = pb.tick(rect: rect)
        #expect(out.opacity == 0 && !out.isActive)
    }

    @Test("disappear stops")
    func disappear() {
        let (pb, _) = make()
        pb.appear(rect: rect, animated: false)
        pb.disappear()
        let out = pb.tick(rect: rect)
        #expect(out.opacity == 0 && !out.isActive && pb.state == .hidden)
    }

    @Test("the head advances by elapsed time across ticks, and a resize keeps it flowing")
    func headAdvancesAndResizeKeepsFlowing() {
        let (pb, clock) = make()
        pb.appear(rect: rect, animated: false)
        clock.t = 0.5
        #expect(near(pb.tick(rect: rect).head, 71))
        pb.resize(to: CGRect(x: 0, y: 0, width: 200, height: 50))
        clock.t = 1.0
        let out = pb.tick(rect: CGRect(x: 0, y: 0, width: 200, height: 50))
        #expect(out.head > 71)
    }

    @Test("scale halves the head step (screen-point constant speed)")
    func scaleStep() {
        let (pb, clock) = make()
        pb.parameters.scale = 2
        pb.appear(rect: rect, animated: false)
        clock.t = 0.5
        #expect(near(pb.tick(rect: rect).head, 142 / 2 * 0.5))
    }
}
