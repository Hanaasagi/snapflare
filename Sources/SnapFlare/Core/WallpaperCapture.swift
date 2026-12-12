import CoreGraphics
import ScreenCaptureKit

/// Takes the picture of the wallpaper of a display (F-005, M10.3): what is behind every window,
/// as it looks now.
///
/// A struct of closures, so the editor can be tested with a stand-in. `live` talks to
/// ScreenCaptureKit and needs the Screen Recording permission, which it only checks and never
/// asks for; it has no automated tests of the capture itself and is verified on a real Mac. The
/// picture is not kept anywhere by this: whoever asks holds it, and lets it go.
struct WallpaperCapture: Sendable {
    /// The wallpaper of the display `displayID`, in the native pixels of the display, or of the
    /// main display for nil and for one that is gone. Nil when there is none to be had: no
    /// permission, no window that holds it, or a capture that failed. It is not an error, and
    /// nothing is shown to the user for it but a line in the panel.
    var capture: @Sendable (_ displayID: CGDirectDisplayID?) async -> CGImage?
}

extension WallpaperCapture {
    /// - Parameter hasAccess: Whether the Screen Recording permission is granted, which is looked
    ///   at without asking: a capture without it makes the system show its prompt, and a
    ///   decoration is no reason for that.
    static func live(
        hasAccess: @escaping @Sendable () -> Bool = { CGPreflightScreenCaptureAccess() }
    ) -> WallpaperCapture {
        WallpaperCapture { displayID in
            guard hasAccess() else { return nil }
            return try? await captureWallpaper(of: displayID)
        }
    }

    private static func captureWallpaper(of displayID: CGDirectDisplayID?) async throws -> CGImage?
    {
        // The windows of the desktop are asked for, which `CaptureEngine` leaves out.
        let content = try await SCShareableContent.excludingDesktopWindows(
            false, onScreenWindowsOnly: true)
        let wanted = displayID ?? CGMainDisplayID()
        guard
            let display = content.displays.first(where: { $0.displayID == wanted })
                ?? content.displays.first(where: { $0.displayID == CGMainDisplayID() })
                ?? content.displays.first
        else { return nil }

        let windows = content.windows.map {
            WallpaperWindow(
                id: $0.windowID, ownerBundleID: $0.owningApplication?.bundleIdentifier,
                title: $0.title, frame: $0.frame, layer: $0.windowLayer,
                isOnScreen: $0.isOnScreen)
        }
        let iconLevel = Int(CGWindowLevelForKey(.desktopIconWindow))
        guard
            let chosen = WallpaperWindowChoice.choose(
                from: windows, on: display.frame, highestLayer: iconLevel),
            let window = content.windows.first(where: { $0.windowID == chosen.id })
        else { return nil }

        let filter = SCContentFilter(desktopIndependentWindow: window)
        let scale = CGFloat(filter.pointPixelScale)
        let configuration = CaptureEngine.displayConfiguration(
            contentSize: filter.contentRect.size, scale: scale)
        return try await SCScreenshotManager.captureImage(
            contentFilter: filter, configuration: configuration)
    }
}
