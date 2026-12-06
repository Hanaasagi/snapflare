import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("DrawerScreen")
struct DrawerScreenTests {
    /// A laptop screen, and an external display to its right and a little higher, as the system
    /// lays them out.
    private static let left = DrawerScreen(
        frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        visible: CGRect(x: 0, y: 0, width: 1512, height: 958))
    private static let right = DrawerScreen(
        frame: CGRect(x: 1512, y: 100, width: 1920, height: 1080),
        visible: CGRect(x: 1512, y: 100, width: 1920, height: 1055))
    private static let both = [left, right]

    @Test("the screen that the pointer is on is the one")
    func pointerInside() {
        #expect(DrawerScreen.containing(CGPoint(x: 100, y: 100), in: Self.both) == Self.left)
        #expect(DrawerScreen.containing(CGPoint(x: 2000, y: 500), in: Self.both) == Self.right)
    }

    @Test("a pointer on the seam between two screens is on the one it is entering")
    func pointerOnTheSeam() {
        #expect(DrawerScreen.containing(CGPoint(x: 1511, y: 500), in: Self.both) == Self.left)
        #expect(DrawerScreen.containing(CGPoint(x: 1512, y: 500), in: Self.both) == Self.right)
    }

    @Test("a pointer on the top edge, where the system can put it, is on that screen")
    func pointerOnTheTopEdge() {
        // A rectangle does not contain its own top edge, and the pointer can rest on it.
        #expect(DrawerScreen.containing(CGPoint(x: 100, y: 982), in: Self.both) == Self.left)
        #expect(DrawerScreen.containing(CGPoint(x: 3000, y: 1180), in: Self.both) == Self.right)
    }

    @Test("a pointer that is on no screen belongs to the nearest one")
    func pointerOnNoScreen() {
        // Above the laptop screen and left of the display: nearer the display.
        #expect(DrawerScreen.containing(CGPoint(x: 1500, y: 1050), in: Self.both) == Self.right)
        #expect(DrawerScreen.containing(CGPoint(x: -50, y: 300), in: Self.both) == Self.left)
    }

    @Test("without a screen there is none")
    func noScreens() {
        #expect(DrawerScreen.containing(.zero, in: []) == nil)
    }
}
