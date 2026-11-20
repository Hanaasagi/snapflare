import CoreGraphics
import Foundation
import ScreenCaptureKit

/// Captures one display.
///
/// A struct of closures, so the capture flow can be tested with a stand-in. `live` talks to
/// ScreenCaptureKit and needs the Screen Recording permission; it has no automated tests and is
/// verified on a real Mac.
struct CaptureEngine: Sendable {
    enum Failure: Error, Equatable {
        /// The display was unplugged or changed between choosing it and capturing it.
        case displayNotFound
    }

    /// Wakes ScreenCaptureKit up so the first real capture is not the slow one. Only call this
    /// when access is already granted, because it may otherwise provoke the permission prompt.
    var prewarm: @Sendable () async -> Void

    /// Captures the whole display in native pixels, without the mouse cursor and without any
    /// window of this app.
    var captureDisplay: @Sendable (_ displayID: CGDirectDisplayID) async throws -> Shot
}

extension CaptureEngine {
    static let live = CaptureEngine(
        prewarm: {
            _ = try? await SCShareableContent.excludingDesktopWindows(
                true, onScreenWindowsOnly: true)
        },
        captureDisplay: { displayID in
            let content = try await SCShareableContent.excludingDesktopWindows(
                true, onScreenWindowsOnly: true)
            guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
                throw Failure.displayNotFound
            }
            let ownApps = content.applications.filter {
                $0.processID == ProcessInfo.processInfo.processIdentifier
            }
            let filter = SCContentFilter(
                display: display, excludingApplications: ownApps, exceptingWindows: [])

            let scale = CGFloat(filter.pointPixelScale)
            let pixels = CaptureGeometry.pixelSize(of: filter.contentRect.size, scale: scale)
            let configuration = SCStreamConfiguration()
            configuration.width = pixels.width
            configuration.height = pixels.height
            configuration.showsCursor = false

            let image = try await SCScreenshotManager.captureImage(
                contentFilter: filter, configuration: configuration)
            return Shot(image: image, scale: scale)
        }
    )
}
