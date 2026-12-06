import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// What the drawer's window holds, with no window: the strip or the empty card, the material, the
/// border. The strip itself is `DrawerStripViewTests`'s.
@MainActor
@Suite("DrawerContentView")
struct DrawerContentViewTests {
    private final class Shortcut {
        var text: String? = "⌃⌥D"
    }

    @MainActor
    private struct Harness {
        let rig: DrawerRig
        let content: DrawerContentView
        let shortcut: Shortcut

        var controller: DrawerController { rig.controller }
    }

    private func harness(count: Int) -> Harness {
        let rig = DrawerRig(count: count)
        let shortcut = Shortcut()
        let content = DrawerContentView(
            controller: rig.controller,
            thumbnails: RecentThumbnails { id in PreviewDrawer.picture(for: id) },
            shortcut: { shortcut.text }, locale: Locale(identifier: "en"),
            now: { RecentFixtures.now })
        content.frame = CGRect(origin: .zero, size: rig.frame(count: max(count, 1)).size)
        return Harness(rig: rig, content: content, shortcut: shortcut)
    }

    private func background(of content: DrawerContentView) -> NSVisualEffectView? {
        content.subviews.compactMap { $0 as? NSVisualEffectView }.first
    }

    // MARK: - The strip or the card

    @Test("with records the drawer shows the strip, which follows the controller")
    func showsTheStrip() {
        let h = harness(count: 3)

        h.controller.toggle()

        #expect(!h.content.isShowingEmptyCard)
        #expect(!h.content.strip.isHidden)
        #expect(h.content.strip.tileIndexes == [0, 1, 2])
    }

    @Test("with no record the drawer shows the empty card and not the strip")
    func showsTheCard() {
        let h = harness(count: 0)

        h.controller.toggle()

        #expect(h.content.isShowingEmptyCard)
        #expect(h.content.strip.isHidden)
    }

    @Test("deleting the last tile turns the strip into the empty card")
    func lastTileGone() {
        let h = harness(count: 1)
        h.controller.toggle()
        #expect(!h.content.isShowingEmptyCard)

        h.rig.backend.press(HotKeyBinding(keyCode: DrawerKeys.delete, modifiers: []))

        #expect(h.content.isShowingEmptyCard)
    }

    @Test("the empty card names the shortcut the user has now, each time the drawer opens")
    func cardNamesTheShortcut() {
        let h = harness(count: 0)
        h.controller.toggle()
        #expect(h.content.emptyCardShortcut == "⌃⌥D")

        h.shortcut.text = nil
        h.controller.collapse()
        h.controller.toggle()
        #expect(h.content.emptyCardShortcut == nil)

        h.shortcut.text = "⌃⌥S"
        h.controller.collapse()
        h.controller.toggle()
        #expect(h.content.emptyCardShortcut == "⌃⌥S")
    }

    // MARK: - The material and the border

    @Test("the material is the popover's, behind the window, active in an app that is not front")
    func material() throws {
        let h = harness(count: 3)
        let effect = try #require(background(of: h.content))

        #expect(effect.material == .popover)
        #expect(effect.blendingMode == .behindWindow)
        #expect(effect.state == .active)
    }

    @Test("the material is cut to a rounded rectangle whose corners keep their radius")
    func maskKeepsTheCorners() throws {
        let h = harness(count: 3)
        let mask = try #require(background(of: h.content)?.maskImage)
        let radius = DrawerContentView.cornerRadius

        #expect(radius == 22)
        #expect(mask.capInsets.top == radius)
        #expect(mask.capInsets.left == radius)
        #expect(mask.capInsets.bottom == radius)
        #expect(mask.capInsets.right == radius)
        #expect(mask.resizingMode == .stretch)

        var rect = CGRect(origin: .zero, size: mask.size)
        let cg = try #require(mask.cgImage(forProposedRect: &rect, context: nil, hints: nil))
        let pixels = RenderedImage(cg)
        #expect(pixels.pixel(column: 0, row: 0).isEmpty)
        #expect(pixels.pixel(column: pixels.width / 2, row: pixels.height / 2).alpha == 255)
    }

    @Test("everything in the window follows its size")
    func followsTheWindow() {
        let h = harness(count: 3)

        h.content.setFrameSize(NSSize(width: 800, height: 200))

        for view in h.content.subviews {
            #expect(view.frame.size == NSSize(width: 800, height: 200))
        }
    }

    @Test("the border takes no event: a hit lands on the strip, and the first press counts")
    func borderTakesNoEvent() {
        let h = harness(count: 3)
        h.controller.toggle()

        #expect(h.content.hitTest(CGPoint(x: 300, y: 95)) === h.content.strip)
        #expect(h.content.hitTest(CGPoint(x: 1, y: 1)) === h.content.strip)
        #expect(h.content.acceptsFirstMouse(for: nil))
        #expect(!h.content.mouseDownCanMoveWindow)
    }

    // MARK: - The empty card

    @Test("the empty card fills the empty drawer, and says something")
    func emptyCardDrawsText() throws {
        let card = try #require(RenderedImage(DrawerEmptyCard(shortcut: "⌃⌥D")))
        var drawn = 0
        for row in 0..<card.height {
            for column in 0..<card.width where card.pixel(column: column, row: row).alpha > 20 {
                drawn += 1
            }
        }

        #expect(card.width == Int(DrawerGeometry.emptySize.width))
        #expect(card.height == Int(DrawerGeometry.emptySize.height))
        // The icon and the two lines of text: nothing else is on the card, and it has no
        // background of its own. (A blank rendering is no reference: a view that draws nothing
        // can come back with what the renderer drew last.)
        #expect(drawn > 500)
    }

    @Test("the card says something else when there is no shortcut to name")
    func emptyCardWithoutShortcut() throws {
        let named = try #require(RenderedImage(DrawerEmptyCard(shortcut: "⌃⌥D")))
        let unset = try #require(RenderedImage(DrawerEmptyCard(shortcut: nil)))
        let all = CGRect(x: 0, y: 0, width: named.width, height: named.height)

        #expect(named.differences(from: unset, in: all) > 50)
    }
}
