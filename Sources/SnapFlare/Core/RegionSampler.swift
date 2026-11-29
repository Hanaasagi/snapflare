import CoreGraphics
import ScreenCaptureKit

/// Takes pictures of one area of a display, one after the other, for a scrolling capture
/// (F-101).
///
/// A sampler is made once for a capture: what the system has to be asked about the display and
/// about the windows to leave out is asked then, and each picture after that is one call.
struct RegionSampler: Sendable {
    /// One picture of the area, `ScrollSamplingArea.pixelWidth` by `pixelHeight` pixels, taken
    /// now, without the mouse cursor and without any window of this app.
    var sample: @Sendable () async throws -> CGImage
}

extension CaptureEngine {
    /// The sampler of `area` on the real screen, which needs the Screen Recording permission.
    /// It takes a picture of the whole display each time, as the capture of the display does,
    /// and cuts the area out of it (`ScrollSamplingArea`). It has no automated test: it is
    /// verified on a real Mac (F-101).
    static func liveRegionSampler(
        for area: ScrollSamplingArea, keeping: Set<CGWindowID>
    ) async throws -> RegionSampler {
        let filter = try await displayFilter(for: area.displayID, keeping: keeping)
        let configuration = displayConfiguration(
            contentSize: filter.contentRect.size, scale: CGFloat(filter.pointPixelScale))
        let sampling = LiveRegionSampling(filter: filter, configuration: configuration, area: area)
        return RegionSampler { try await sampling.sample() }
    }
}

/// The filter and the configuration of a live sampler, which are made once and used for every
/// picture. An actor, so that they are never used from two places at once, which also keeps the
/// pictures one at a time.
private actor LiveRegionSampling {
    private let filter: SCContentFilter
    private let configuration: SCStreamConfiguration
    private let area: ScrollSamplingArea

    init(
        filter: sending SCContentFilter, configuration: sending SCStreamConfiguration,
        area: ScrollSamplingArea
    ) {
        self.filter = filter
        self.configuration = configuration
        self.area = area
    }

    func sample() async throws -> CGImage {
        let display = try await SCScreenshotManager.captureImage(
            contentFilter: filter, configuration: configuration)
        guard let picture = area.cut(from: display) else {
            throw CaptureEngine.Failure.areaNotInPicture
        }
        return picture
    }
}
