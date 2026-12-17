import AppKit
import Testing

@testable import SnapFlare

/// The settings of the drawer's window that what it is made of depends on. How it moves is
/// `DrawerWindowControllerTests`'s.
@MainActor
@Suite("DrawerPanel")
struct DrawerPanelTests {
    @Test("the window is transparent, so that the drawer is what is seen, and it keeps its shadow")
    func transparentWithAShadow() {
        let panel = DrawerPanel()

        // The shadow follows the shape of what is drawn, and a glass has no other edge: a light
        // one over a light window would have none to be seen by (ADR-047).
        #expect(!panel.isOpaque)
        #expect(panel.backgroundColor == .clear)
        #expect(panel.hasShadow)
    }
}
