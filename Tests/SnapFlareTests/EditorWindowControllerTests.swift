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
}
