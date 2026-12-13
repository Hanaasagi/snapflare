import CoreGraphics
import Testing

@testable import SnapFlare

/// What the editor window takes of its top for the bar (M10.4): the numbers the system gives are
/// believed when they can be right, and not when they cannot.
@Suite("EditorChrome")
struct EditorChromeTests {
    @Test("the standard chrome is what macOS 26 gives: a bar of 52 and the lights ending at 73")
    func standard() {
        #expect(EditorChrome.standard == EditorChrome(barHeight: 52, leadingInset: 85))
        // The inset is where the last of the lights ends, and a little more.
        #expect(EditorChrome.standard.leadingInset == 73 + EditorChrome.lightsGap)
        #expect(EditorChrome.lightsGap == 12)
    }

    @Test("a bar and lights that were measured are used, with the gap after the lights")
    func measuredValues() {
        #expect(
            EditorChrome.measured(barHeight: 52, lightsRight: 73)
                == EditorChrome(barHeight: 52, leadingInset: 85))
        // The compact style of the toolbar, as the probe in F-005 saw it: 38 points, the lights
        // ending at 52.
        #expect(
            EditorChrome.measured(barHeight: 38, lightsRight: 52)
                == EditorChrome(barHeight: 38, leadingInset: 64))
    }

    @Test("what was measured is rounded up to whole points")
    func roundedUp() {
        #expect(
            EditorChrome.measured(barHeight: 52.4, lightsRight: 73.2)
                == EditorChrome(barHeight: 53, leadingInset: 86))
        #expect(
            EditorChrome.measured(barHeight: 52, lightsRight: 73.0)
                == EditorChrome(barHeight: 52, leadingInset: 85))
    }

    @Test(
        "a height that cannot be a bar is the standard one, and the lights are still believed",
        arguments: [0, 1, 29, 100.5, 101, 612, -5] as [CGFloat])
    func implausibleHeight(height: CGFloat) {
        let chrome = EditorChrome.measured(barHeight: height, lightsRight: 80)
        #expect(chrome.barHeight == EditorChrome.standard.barHeight)
        #expect(chrome.leadingInset == 92)
    }

    @Test(
        "lights that end where they cannot are the standard inset, and the height is still believed",
        arguments: [nil, 0, 1, 47, 129, 400, -3] as [CGFloat?])
    func implausibleLights(lightsRight: CGFloat?) {
        let chrome = EditorChrome.measured(barHeight: 60, lightsRight: lightsRight)
        #expect(chrome.barHeight == 60)
        #expect(chrome.leadingInset == EditorChrome.standard.leadingInset)
    }

    @Test("the edges of what is believed are believed: a bar of 30 to 100, an inset of 60 to 140")
    func edges() {
        #expect(EditorChrome.measured(barHeight: 30, lightsRight: 48).barHeight == 30)
        #expect(EditorChrome.measured(barHeight: 30, lightsRight: 48).leadingInset == 60)
        #expect(EditorChrome.measured(barHeight: 100, lightsRight: 128).barHeight == 100)
        #expect(EditorChrome.measured(barHeight: 100, lightsRight: 128).leadingInset == 140)
        // A half point over is a whole point over, which is past the edge.
        #expect(EditorChrome.measured(barHeight: 100.5, lightsRight: 128.5) == .standard)
        // And a half point under is rounded up onto it.
        #expect(EditorChrome.measured(barHeight: 29.5, lightsRight: 47.5).barHeight == 30)
        #expect(EditorChrome.measured(barHeight: 29.5, lightsRight: 47.5).leadingInset == 60)
    }
}
