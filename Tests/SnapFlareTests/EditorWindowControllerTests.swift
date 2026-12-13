import AppKit
import Testing

@testable import SnapFlare

/// The window itself needs a real screen, so the L4 steps of F-005 cover what it does. What can be
/// asked without opening one is how it is dressed.
@MainActor
@Suite("EditorWindowController")
struct EditorWindowControllerTests {
    @Test("the window has all three traffic lights: close, minimize and zoom")
    func trafficLights() {
        let mask = EditorWindowController.styleMask

        #expect(mask.contains(.titled))
        #expect(mask.contains(.closable))
        // Without this the yellow light is drawn grey and does nothing.
        #expect(mask.contains(.miniaturizable))
        // The zoom light is the one `.resizable` turns on.
        #expect(mask.contains(.resizable))
    }

    @Test("the window is made with the style of the window chrome: one bar, content under it")
    func takesTheStyleMaskOfTheChrome() {
        #expect(EditorWindowController.styleMask == EditorWindowChrome.styleMask)
    }

    @Test("the green light takes the window full screen, which is what it does in other apps")
    func fullScreen() {
        let behavior = EditorWindowController.collectionBehavior

        // A window that can go full screen has the full screen glyph on its green light; one that
        // cannot has a plus, which no other window on the screen has.
        #expect(behavior.contains(.fullScreenPrimary))
        // These two of the same group take the full screen away from the window again.
        #expect(!behavior.contains(.fullScreenAuxiliary))
        #expect(!behavior.contains(.fullScreenNone))
    }
}
