import CoreGraphics
import ScreenCaptureKit
import Testing

@testable import SnapFlare

/// What can be tried of the sampler without the screen and the permission: the parameters it gives
/// the system, and what the engine does when nobody gave it a sampler. What the system makes of
/// them, whether the origin of the source rectangle is where it is taken to be, how fast a picture
/// comes, and that no window of this app is in the pictures, is for the L4 steps of F-101.
@Suite("RegionSampler")
struct RegionSamplerTests {
    private let display = DisplayInfo(id: 7, frame: CGRect(x: 0, y: 0, width: 1_512, height: 982))

    private func area(_ region: CGRect, scale: CGFloat = 2) throws -> ScrollSamplingArea {
        try #require(ScrollSamplingArea(region: region, in: display, scale: scale))
    }

    @Test("the configuration asks for the area alone, in the pixels it has, and no cursor")
    func configuration() throws {
        let area = try area(CGRect(x: 100, y: 200, width: 300, height: 400))
        let configuration = CaptureEngine.regionConfiguration(for: area)

        #expect(configuration.sourceRect == CGRect(x: 100, y: 382, width: 300, height: 400))
        #expect(configuration.width == 600)
        #expect(configuration.height == 800)
        #expect(!configuration.showsCursor)
    }

    @Test("the pictures are as many pixels as the area says, whatever the scale")
    func pixelsFollowTheArea() throws {
        for scale in [1, 1.5, 2, 3] as [CGFloat] {
            let area = try area(CGRect(x: 10.4, y: 20.4, width: 333.3, height: 222.2), scale: scale)
            let configuration = CaptureEngine.regionConfiguration(for: area)

            #expect(configuration.width == area.pixelWidth, "scale \(scale)")
            #expect(configuration.height == area.pixelHeight, "scale \(scale)")
            // The system has nothing to resample: the points are as many pixels as it is asked for.
            #expect(
                abs(configuration.sourceRect.width * scale - CGFloat(configuration.width)) < 1e-6,
                "scale \(scale)")
            #expect(
                abs(configuration.sourceRect.height * scale - CGFloat(configuration.height)) < 1e-6,
                "scale \(scale)")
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
