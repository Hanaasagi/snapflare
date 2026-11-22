import CoreGraphics
import ScreenCaptureKit
import Testing

@testable import SnapFlare

/// What can be tried of the engine without the screen and the permission: the parameters it gives
/// the system. What the system makes of them, the corners, the shadow and what covers the window,
/// is for the L4 steps of F-002.
@Suite("CaptureEngine")
struct CaptureEngineTests {
    @Test("the window configuration asks for the window alone, in native pixels, and no cursor")
    func windowConfiguration() {
        let configuration = CaptureEngine.windowConfiguration(
            contentSize: CGSize(width: 1186.5, height: 527.25), scale: 2)

        #expect(configuration.width == 2373)
        #expect(configuration.height == 1055)
        #expect(!configuration.showsCursor)
    }

    @Test(
        "the window configuration leaves out the shadow, keeps the transparent corners and does not clip"
    )
    func windowConfigurationLook() {
        let configuration = CaptureEngine.windowConfiguration(
            contentSize: CGSize(width: 600, height: 400), scale: 2)

        #expect(configuration.ignoreShadowsSingleWindow)
        #expect(!configuration.shouldBeOpaque)
        // A window that sticks out of the screen is captured whole.
        #expect(configuration.ignoreGlobalClipSingleWindow)
    }

    @Test("the pixel size follows the scale of the display the window is on")
    func windowPixelSize() {
        let size = CGSize(width: 600, height: 400)

        let single = CaptureEngine.windowConfiguration(contentSize: size, scale: 1)
        let triple = CaptureEngine.windowConfiguration(contentSize: size, scale: 3)

        #expect(single.width == 600 && single.height == 400)
        #expect(triple.width == 1800 && triple.height == 1200)
    }
}
