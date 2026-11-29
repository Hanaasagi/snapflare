import CoreGraphics
import Foundation
import ScreenCaptureKit

/// Captures a display or a window, or samples one area of a display over and over.
///
/// A struct of closures, so the capture flow can be tested with a stand-in. `live` talks to
/// ScreenCaptureKit and needs the Screen Recording permission; it has no automated tests and is
/// verified on a real Mac.
struct CaptureEngine: Sendable {
    enum Failure: Error, Equatable {
        /// The display was unplugged or changed between choosing it and capturing it.
        case displayNotFound
        /// The window was closed or hidden between choosing it and capturing it.
        case windowNotFound
        /// The picture of the display has not the pixels that the area of a scrolling capture
        /// was chosen on: the display changed its mode while the capture went on.
        case areaNotInPicture
    }

    /// Wakes ScreenCaptureKit up so the first real capture is not the slow one. Only call this
    /// when access is already granted, because it may otherwise provoke the permission prompt.
    var prewarm: @Sendable () async -> Void

    /// Captures the whole display in native pixels, without the mouse cursor and without any
    /// window of this app, except those in `keeping`: the editor windows, which the user may want
    /// a picture of. The flash, the thumbnail and the overlay are never in the picture.
    var captureDisplay:
        @Sendable (_ displayID: CGDirectDisplayID, _ keeping: Set<CGWindowID>) async throws -> Shot

    /// Captures one window by itself in native pixels: what is on top of it and behind it is not
    /// in the picture, nor is its shadow or the mouse cursor, and its rounded corners stay
    /// transparent.
    var captureWindow: @Sendable (_ windowID: CGWindowID) async throws -> Shot

    /// Makes the sampler of one area of a display, for a scrolling capture (F-101). Its pictures
    /// are as the pictures of `captureDisplay` are: without the mouse cursor and without any
    /// window of this app, except those in `keeping`.
    ///
    /// A default that finds no display, so that a test that does not scroll need not pass one.
    var regionSampler:
        @Sendable (_ area: ScrollSamplingArea, _ keeping: Set<CGWindowID>) async throws ->
            RegionSampler = { _, _ in throw Failure.displayNotFound }
}

extension CaptureEngine {
    static let live = CaptureEngine(
        prewarm: {
            _ = try? await SCShareableContent.excludingDesktopWindows(
                true, onScreenWindowsOnly: true)
        },
        captureDisplay: { displayID, keeping in
            let filter = try await displayFilter(for: displayID, keeping: keeping)

            let scale = CGFloat(filter.pointPixelScale)
            let configuration = displayConfiguration(
                contentSize: filter.contentRect.size, scale: scale)

            let image = try await SCScreenshotManager.captureImage(
                contentFilter: filter, configuration: configuration)
            return Shot(image: image, scale: scale)
        },
        captureWindow: { windowID in
            // Only windows that are on screen: one that was minimized or closed since the
            // selection is gone, whatever else the system still knows about it.
            let content = try await SCShareableContent.excludingDesktopWindows(
                true, onScreenWindowsOnly: true)
            guard let window = content.windows.first(where: { $0.windowID == windowID }) else {
                throw Failure.windowNotFound
            }
            let filter = SCContentFilter(desktopIndependentWindow: window)

            let scale = CGFloat(filter.pointPixelScale)
            let configuration = windowConfiguration(
                contentSize: filter.contentRect.size, scale: scale)

            let image = try await SCScreenshotManager.captureImage(
                contentFilter: filter, configuration: configuration)
            return Shot(image: image, scale: scale)
        },
        regionSampler: { area, keeping in
            try await liveRegionSampler(for: area, keeping: keeping)
        }
    )

    /// The filter of the whole display `displayID`, without the windows of this app, except those
    /// in `keeping`. The display is looked up now, so a display that is gone is an error.
    static func displayFilter(
        for displayID: CGDirectDisplayID, keeping: Set<CGWindowID>
    ) async throws -> SCContentFilter {
        let content = try await SCShareableContent.excludingDesktopWindows(
            true, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
            throw Failure.displayNotFound
        }
        let ownApps = content.applications.filter {
            $0.processID == ProcessInfo.processInfo.processIdentifier
        }
        // The windows of an excluded app that are in the picture all the same.
        let kept = content.windows.filter { keeping.contains($0.windowID) }
        return SCContentFilter(
            display: display, excludingApplications: ownApps, exceptingWindows: kept)
    }

    /// What a capture of a whole display asks of the system, for a display of `contentSize`
    /// points with `scale` pixels per point: the pixels of the display, and nothing else. No part
    /// of the display is asked for: the system resamples a part, so that its picture is not made
    /// of the pixels of the display, and two pictures of a page that moved by whole rows are not
    /// made of the same rows, which a scrolling capture cannot put together (F-101).
    static func displayConfiguration(contentSize: CGSize, scale: CGFloat) -> SCStreamConfiguration {
        let pixels = CaptureGeometry.pixelSize(of: contentSize, scale: scale)
        let configuration = SCStreamConfiguration()
        configuration.width = pixels.width
        configuration.height = pixels.height
        configuration.showsCursor = false
        return configuration
    }

    /// What a window capture asks of the system, for a window of `contentSize` points on a
    /// display with `scale` pixels per point.
    static func windowConfiguration(contentSize: CGSize, scale: CGFloat) -> SCStreamConfiguration {
        let pixels = CaptureGeometry.pixelSize(of: contentSize, scale: scale)
        let configuration = SCStreamConfiguration()
        configuration.width = pixels.width
        configuration.height = pixels.height
        configuration.showsCursor = false
        // The window alone: without its shadow, with the corners left transparent instead of
        // filled in, and whole even where it reaches past the edge of the screen.
        configuration.ignoreShadowsSingleWindow = true
        configuration.shouldBeOpaque = false
        configuration.ignoreGlobalClipSingleWindow = true
        return configuration
    }
}
