import AppKit
import Testing

@testable import SnapFlare

/// The window of the alert with the icon in the middle, apart from putting it on the screen: that
/// needs a screen and a person, and is L4. A panel that is not ordered in is not seen, so these
/// are the panel's own settings, its size, its place, and the keys it answers.
@MainActor
@Suite("IconAlertPanel")
struct IconAlertPanelTests {
    private let content = CaptureAlert.Content(
        title: "Screen Recording needed",
        message: "SnapFlare needs Screen Recording to capture the screen.",
        buttons: ["Open System Settings…", "Cancel"], centersIcon: true)

    private func panel(onChoose: @escaping (Int) -> Void = { _ in }) -> IconAlertPanel {
        IconAlertPanel(content: content, icon: IconAlertViewTests.icon(), onChoose: onChoose)
    }

    @Test("it can take the keyboard, which a borderless window does not do by itself")
    func takesTheKeyboard() {
        let panel = panel()

        #expect(panel.canBecomeKey)
        #expect(!panel.canBecomeMain)
        #expect(panel.styleMask.contains(.borderless))
    }

    @Test("it is transparent: what is seen is the card, and the shadow is the card's")
    func transparent() {
        let panel = panel()

        #expect(!panel.isOpaque)
        #expect(panel.backgroundColor == .clear)
        #expect(panel.hasShadow)
    }

    @Test("it is over the windows of other apps, and where the user is: every space, full screen")
    func level() {
        let panel = panel()

        #expect(panel.level == .modalPanel)
        #expect(panel.collectionBehavior.contains(.canJoinAllSpaces))
        #expect(panel.collectionBehavior.contains(.fullScreenAuxiliary))
        #expect(!panel.hidesOnDeactivate)
        #expect(!panel.isReleasedWhenClosed)
    }

    @Test("it is as large as the card, on whole points, and the card fills it")
    func size() throws {
        let panel = panel()

        let host = try #require(panel.contentView)
        #expect(panel.frame.size == host.frame.size)
        #expect(panel.frame.width == IconAlertView.width)
        #expect(panel.frame.height == panel.frame.height.rounded())
        #expect(panel.frame.height > 150)
    }

    @Test("VoiceOver reads it as a dialog that is named by its title")
    func dialog() {
        let panel = panel()

        #expect(panel.title == content.title)
        #expect(panel.accessibilitySubrole() == .dialog)
    }

    @Test("Return chooses the first button and Escape the last one")
    func keys() {
        var chosen: [Int] = []
        let panel = panel { chosen.append($0) }

        #expect(
            panel.performKeyEquivalent(
                with: IconAlertViewTests.key(36, characters: "\r", in: panel)))
        #expect(
            panel.performKeyEquivalent(
                with: IconAlertViewTests.key(53, characters: "\u{1b}", in: panel)))

        #expect(chosen == [0, 1])
    }

    @Test("it is put on the display the mouse is on, and nowhere when there is none")
    func placing() throws {
        let first = (
            frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visible: CGRect(x: 0, y: 0, width: 1440, height: 875)
        )
        let second = (
            frame: CGRect(x: 1440, y: 0, width: 1920, height: 1080),
            visible: CGRect(x: 1520, y: 0, width: 1840, height: 1055)
        )
        let panel = panel()
        let size = panel.frame.size

        panel.place(mouse: CGPoint(x: 2000, y: 500), displays: [first, second])

        // Where the card is put goes by its own size, and the window keeps it.
        #expect(panel.frame.size == size)
        #expect(panel.frame == IconAlertGeometry.frame(of: size, in: second.visible))
        #expect(second.visible.contains(panel.frame))
        #expect(panel.frame.midX == second.visible.midX)

        panel.place(mouse: CGPoint(x: 100, y: 100), displays: [first, second])

        #expect(panel.frame.size == size)
        #expect(panel.frame == IconAlertGeometry.frame(of: size, in: first.visible))
        #expect(first.visible.contains(panel.frame))
    }
}
