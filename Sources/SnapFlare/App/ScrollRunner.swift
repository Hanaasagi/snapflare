import AppKit

/// What a scrolling capture starts from (F-101): the area the user chose, and what to take
/// pictures of it from.
struct ScrollRequest: Sendable {
    /// The display the area is on.
    let display: DisplayInfo
    /// The area, in global points.
    let region: CGRect
    /// The area cut from the frozen picture of the display, so it is what the user saw when
    /// choosing it. The capture stands on it until the sampler takes its first picture, which the
    /// capture goes on from (`ScrollSession`). Its scale is the one of the display.
    let first: Shot
    /// The windows of this app that stay in the pictures, which are the editor windows on screen.
    let keeping: Set<CGWindowID>
}

/// Runs one scrolling capture on the real screen and says how it ended (F-101). The capture
/// coordinator calls it with the area the user chose; a test of the coordinator replaces it with
/// one that answers at once.
struct ScrollRunner {
    /// Shows the frame and the bar, takes pictures of the area while the user scrolls, and
    /// returns when the user is done or has given up, or when something went wrong.
    var run: @MainActor (_ request: ScrollRequest) async -> ScrollOutcome
}

extension ScrollRunner {
    /// The real frame and bar, the real Esc key, the real sampler of `engine` and the system's
    /// notifications. A request that cannot be run ends here, with nothing shown.
    static func live(engine: CaptureEngine) -> ScrollRunner {
        ScrollRunner { request in
            guard
                let area = ScrollSamplingArea(
                    region: request.region, in: request.display, scale: request.first.scale)
            else { return .failed(ScrollFailure.areaUnusable) }
            let sampler: RegionSampler
            do {
                sampler = try await engine.regionSampler(area, request.keeping)
            } catch {
                return .failed(error)
            }
            let session = ScrollSession(
                area: area, region: request.region, screen: request.display, first: request.first,
                sampler: sampler, surface: ScrollSurfaceController(), escape: .live,
                triggers: .live)
            return await session.run()
        }
    }
}
