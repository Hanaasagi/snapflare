import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// What the drawer's window holds, with no window: the strip or the empty card, the glass or the
/// material and its border. The strip itself is `DrawerStripViewTests`'s. What the glass looks
/// like cannot be read from pixels here (it is drawn by the window server over what is behind
/// the window); that is for the render probe and for L3 and L4 of the review.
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

    /// `glass` is what the app does by default: glass where there is glass.
    private func harness(count: Int, glass: Bool = DrawerGlass.isAvailable) -> Harness {
        let rig = DrawerRig(count: count)
        let shortcut = Shortcut()
        let content = DrawerContentView(
            controller: rig.controller,
            thumbnails: RecentThumbnails { id in PreviewDrawer.picture(for: id) },
            shortcut: { shortcut.text }, locale: Locale(identifier: "en"),
            now: { RecentFixtures.now }, glass: glass)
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

    // MARK: - The glass

    @Test(
        "a drawer of glass is a sheet of glass under the strip and the card, and has no border",
        .enabled(if: DrawerGlass.isAvailable))
    func glassSheet() throws {
        let h = harness(count: 3, glass: true)
        let made = try #require(DrawerGlass.makeView(cornerRadius: 26))

        #expect(h.content.usesGlass)
        #expect(made.style == .clear)
        #expect(h.content.subviews.count == 3)
        #expect(type(of: h.content.subviews[0]) == type(of: made))
        #expect(h.content.subviews[1] === h.content.strip)
        #expect(h.content.subviews[2] is NSHostingView<LanguageRoot<DrawerEmptyCard>>)
        #expect(background(of: h.content) == nil)
        // The sheet is cut to the corner of the drawer, as the material is.
        #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                let sheet = try #require(h.content.subviews[0] as? DrawerGlassView)
                #expect(sheet.rootView.cornerRadius == DrawerContentView.cornerRadius)
            }
        #endif
    }

    @Test(
        "the glass takes no event, so a hit lands on the strip, and VoiceOver finds nothing in it",
        .enabled(if: DrawerGlass.isAvailable))
    func glassIsOnlyASurface() throws {
        let h = harness(count: 3, glass: true)
        h.controller.toggle()
        let sheet = try #require(h.content.subviews.first)

        for point in [CGPoint(x: 1, y: 1), CGPoint(x: 300, y: 95), CGPoint(x: 590, y: 165)] {
            #expect(sheet.hitTest(point) == nil)
            #expect(h.content.hitTest(point) === h.content.strip)
        }
        #expect(!sheet.isAccessibilityElement())
        #expect(sheet.accessibilityChildren()?.isEmpty ?? true)
    }

    @Test("the strip of pictures is on Clear glass, and the card of an empty drawer on Regular")
    func glassFollowsWhatIsShown() {
        #expect(DrawerGlass.style(isEmpty: false) == .clear)
        #expect(DrawerGlass.style(isEmpty: true) == .regular)

        let strip = harness(count: 3)
        let card = harness(count: 0)
        strip.controller.toggle()
        card.controller.toggle()

        #expect(strip.content.glassStyle == (DrawerGlass.isAvailable ? .clear : nil))
        #expect(card.content.glassStyle == (DrawerGlass.isAvailable ? .regular : nil))
    }

    @Test(
        "deleting the last tile turns the Clear glass into the Regular glass of the card",
        .enabled(if: DrawerGlass.isAvailable))
    func lastTileGoneChangesTheGlass() {
        let h = harness(count: 1, glass: true)
        h.controller.toggle()
        #expect(h.content.glassStyle == .clear)

        h.rig.backend.press(HotKeyBinding(keyCode: DrawerKeys.delete, modifiers: []))

        #expect(h.content.isShowingEmptyCard)
        #expect(h.content.glassStyle == .regular)
    }

    @Test("a drawer of the material has no glass to give a style to")
    func materialHasNoStyle() {
        #expect(harness(count: 3, glass: false).content.glassStyle == nil)
        #expect(harness(count: 0, glass: false).content.glassStyle == nil)
    }

    @Test("there is glass on macOS 26 with a toolchain that knows it, and nowhere else")
    func glassIsAvailable() {
        var expected = false
        #if compiler(>=6.2)
            if #available(macOS 26.0, *) { expected = true }
        #endif

        #expect(DrawerGlass.isAvailable == expected)
    }

    @Test("the drawer that the app makes, which is asked nothing, is of glass where there is glass")
    func glassByDefault() {
        let rig = DrawerRig(count: 3)
        let content = DrawerContentView(
            controller: rig.controller,
            thumbnails: RecentThumbnails { id in PreviewDrawer.picture(for: id) },
            shortcut: { nil })

        #expect(content.usesGlass == DrawerGlass.isAvailable)
    }

    @Test("glass is asked for and given only where there is glass")
    func glassOnlyWhereItExists() {
        #expect(harness(count: 3, glass: true).content.usesGlass == DrawerGlass.isAvailable)
        #expect(!harness(count: 3, glass: false).content.usesGlass)
        #expect((DrawerGlass.makeView(cornerRadius: 26) != nil) == DrawerGlass.isAvailable)
    }

    @Test("the corner of the drawer is concentric with the corner of a picture at the top")
    func concentricCorners() {
        // The room between the two is least at the top; at the sides it is more.
        let top = DrawerGeometry.topInset + DrawerGeometry.rowInset
        let side = DrawerGeometry.sideInset + DrawerGeometry.rowInset

        #expect(top < side)
        #expect(DrawerContentView.cornerRadius == DrawerGeometry.pictureRadius + top)
        #expect(DrawerContentView.cornerRadius == 26)
        #expect(DrawerGeometry.pictureRadius == 10)
    }

    // MARK: - The material and the border

    @Test("the material is the popover's, behind the window, active in an app that is not front")
    func material() throws {
        let h = harness(count: 3, glass: false)
        let effect = try #require(background(of: h.content))

        #expect(effect.material == .popover)
        #expect(effect.blendingMode == .behindWindow)
        #expect(effect.state == .active)
    }

    @Test("the material is cut to a rounded rectangle whose corners keep their radius")
    func maskKeepsTheCorners() throws {
        let h = harness(count: 3, glass: false)
        let mask = try #require(background(of: h.content)?.maskImage)
        let radius = DrawerContentView.cornerRadius

        #expect(radius == 26)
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

    @Test("the material has the border, over everything, and nothing else is over the material")
    func materialHasABorder() {
        let h = harness(count: 3, glass: false)

        #expect(h.content.subviews.count == 4)
        #expect(h.content.subviews[0] === background(of: h.content))
        #expect(h.content.subviews[1] === h.content.strip)
    }

    @Test("everything in the window follows its size, glass or material", arguments: [true, false])
    func followsTheWindow(glass: Bool) {
        let h = harness(count: 3, glass: glass)

        h.content.setFrameSize(NSSize(width: 800, height: 200))

        for view in h.content.subviews {
            #expect(view.frame.size == NSSize(width: 800, height: 200))
        }
    }

    @Test(
        "nothing over the strip takes an event: a hit lands on it, and the first press counts",
        arguments: [true, false])
    func borderTakesNoEvent(glass: Bool) {
        let h = harness(count: 3, glass: glass)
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
