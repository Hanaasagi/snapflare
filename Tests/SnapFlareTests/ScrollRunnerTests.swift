import CoreGraphics
import Foundation
import Testing
import os

@testable import SnapFlare

/// The part of the live scroll runner that a test can reach: the ways it ends before it shows
/// anything. The frame, the bar and the Esc key need a real screen and a real hot key, which a
/// test does not take; they are for the L4 steps of F-101.
@MainActor
@Suite("ScrollRunner")
struct ScrollRunnerTests {
    private struct Boom: Error {}

    private static let display = DisplayInfo(
        id: 7, frame: CGRect(x: 0, y: 0, width: 400, height: 300))

    private func request(region: CGRect) -> ScrollRequest {
        ScrollRequest(
            display: Self.display, region: region,
            first: Shot(image: TestImages.redBlue(width: 800, height: 600), scale: 2),
            keeping: [])
    }

    /// An engine whose sampler cannot be made: it counts how often it was asked, and fails with
    /// `error`.
    private func engine(asked: OSAllocatedUnfairLock<Int>, failingWith error: Error)
        -> CaptureEngine
    {
        CaptureEngine(
            prewarm: {},
            captureDisplay: { _, _ in throw Boom() },
            captureWindow: { _ in throw Boom() },
            regionSampler: { _, _ in
                asked.withLock { $0 += 1 }
                throw error
            })
    }

    @Test("an area with no pixel to take pictures of ends at once, and the system is not asked")
    func emptyArea() async {
        let asked = OSAllocatedUnfairLock(initialState: 0)
        let runner = ScrollRunner.live(engine: engine(asked: asked, failingWith: Boom()))

        let outcome = await runner.run(request(region: CGRect(x: 10, y: 10, width: 0, height: 80)))

        guard case .failed(let error) = outcome else {
            Issue.record("expected a failure, got \(outcome)")
            return
        }
        #expect(error as? ScrollFailure == .areaUnusable)
        #expect(asked.withLock { $0 } == 0)
    }

    @Test("an engine that cannot make the sampler ends the capture with what it reported")
    func samplerFails() async {
        let asked = OSAllocatedUnfairLock(initialState: 0)
        let runner = ScrollRunner.live(
            engine: engine(asked: asked, failingWith: CaptureEngine.Failure.displayNotFound))

        let outcome = await runner.run(
            request(region: CGRect(x: 20, y: 20, width: 200, height: 150)))

        guard case .failed(let error) = outcome else {
            Issue.record("expected a failure, got \(outcome)")
            return
        }
        #expect(error as? CaptureEngine.Failure == .displayNotFound)
        #expect(asked.withLock { $0 } == 1)
    }

    @Test("the sampler is asked for the area the user chose, and for the windows to keep")
    func samplerGetsTheArea() async {
        let seen = OSAllocatedUnfairLock<[(ScrollSamplingArea, Set<CGWindowID>)]>(
            initialState: [])
        let engine = CaptureEngine(
            prewarm: {},
            captureDisplay: { _, _ in throw Boom() },
            captureWindow: { _ in throw Boom() },
            regionSampler: { area, kept in
                seen.withLock { $0.append((area, kept)) }
                throw Boom()
            })
        var ask = request(region: CGRect(x: 20, y: 30, width: 200, height: 150))
        ask = ScrollRequest(
            display: ask.display, region: ask.region, first: ask.first, keeping: [5, 6])

        _ = await ScrollRunner.live(engine: engine).run(ask)

        let calls = seen.withLock { $0 }
        #expect(calls.count == 1)
        #expect(calls.first?.0.displayID == 7)
        // The area counts from the top of the display, as a picture of it does: the region is
        // 30 points above the bottom of a display that is 300 points high.
        #expect(calls.first?.0.sourceRect == CGRect(x: 20, y: 120, width: 200, height: 150))
        #expect(calls.first?.0.pixelRect == CGRect(x: 40, y: 240, width: 400, height: 300))
        #expect(calls.first?.1 == [5, 6])
    }
}
