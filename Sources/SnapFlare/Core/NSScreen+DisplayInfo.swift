import AppKit

extension NSScreen {
    /// The Core Graphics display ID of this screen, which ScreenCaptureKit uses as well.
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    /// All connected screens as plain values for `CaptureGeometry`.
    static var displayInfos: [DisplayInfo] {
        screens.compactMap { screen in
            screen.displayID.map { DisplayInfo(id: $0, frame: screen.frame) }
        }
    }
}
