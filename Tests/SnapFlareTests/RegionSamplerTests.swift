import CoreGraphics
import ScreenCaptureKit
import Testing

@testable import SnapFlare

/// What can be tried of the sampler without the screen and the permission: the parameters it gives
/// the system, and what the engine does when nobody gave it a sampler. What the system makes of
/// them, how fast a picture comes, and that no window of this app is in the pictures, is for the
/// L4 steps of F-101; that the pictures of an area are the pixels of the area exactly is tried by
/// `ScrollSamplingAreaTests` on a picture that is made up, and, on a real Mac, by the log of a
/// dev build, which sets the first picture of every capture against the cut of the frozen
/// picture.
@Suite("RegionSampler")
struct RegionSamplerTests {
    private let display = DisplayInfo(id: 7, frame: CGRect(x: 0, y: 0, width: 1_512, height: 982))

    private func area(_ region: CGRect, scale: CGFloat = 2) throws -> ScrollSamplingArea {
        try #require(ScrollSamplingArea(region: region, in: display, scale: scale))
    }

    @Test("the configuration asks for the whole display, in its own pixels, and no cursor")
    func configuration() {
        let configuration = CaptureEngine.displayConfiguration(
            contentSize: CGSize(width: 1_512, height: 982), scale: 2)

        #expect(configuration.width == 3_024)
        #expect(configuration.height == 1_964)
        #expect(!configuration.showsCursor)
        // No part of the display is asked for: the system resamples a part of a display, which
        // the pictures of a scrolling capture cannot have.
        #expect(configuration.sourceRect == SCStreamConfiguration().sourceRect)
    }

    @Test("the pixels of the configuration are those of the display, whatever the scale")
    func pixelsFollowTheDisplay() {
        for scale in [1, 1.5, 2, 3] as [CGFloat] {
            let configuration = CaptureEngine.displayConfiguration(
                contentSize: CGSize(width: 1_470, height: 956), scale: scale)

            #expect(configuration.width == Int((1_470 * scale).rounded()), "scale \(scale)")
            #expect(configuration.height == Int((956 * scale).rounded()), "scale \(scale)")
        }
    }

    @Test("an engine that was not given a sampler finds no display")
    func defaultSampler() async throws {
        let engine = CaptureEngine(
            prewarm: {}, captureDisplay: { _, _ in throw CaptureEngine.Failure.displayNotFound },
            captureWindow: { _ in throw CaptureEngine.Failure.windowNotFound })
        let area = try area(CGRect(x: 0, y: 0, width: 100, height: 100))

        await #expect(throws: CaptureEngine.Failure.displayNotFound) {
            _ = try await engine.regionSampler(area, [])
        }
    }
}
