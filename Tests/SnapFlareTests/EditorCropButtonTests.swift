import AppKit
import Testing

@testable import SnapFlare

/// The two buttons that end a crop (F-005, M10.2): ✕ gives up what the crop tool has chosen, ✓
/// keeps it. Each is a square of 28 points with round corners, in the colors of the buttons at
/// the top right of the bar: the ✕ gray, as Save is, which is nearly white in the light
/// appearance and a middle gray in the dark one, and the ✓ in the accent color, as Copy is. What
/// is checked is what they are called, what a click does, that they leave the keyboard to the
/// picture, and how they look; how they sit on a picture is for the Previews (L3) and the real
/// screen (L4).
@MainActor
@Suite("EditorCropButton")
struct EditorCropButtonTests {
    private let english = Locale(identifier: "en")
    private let chinese = Locale(identifier: "zh-Hans")

    private func button(
        _ role: EditorCropButton.Role, locale: Locale? = nil,
        appearance: NSAppearance.Name = .aqua, onClick: @escaping () -> Void = {}
    ) -> EditorCropButton {
        // A control sends its action through the shared application. Without one a click does
        // nothing, and a suite that is run alone has none until something makes it.
        _ = NSApplication.shared
        let button = EditorCropButton(role: role, locale: locale ?? english, onClick: onClick)
        button.appearance = NSAppearance(named: appearance)
        return button
    }

    /// The button as it draws itself, on nothing, at `scale` pixels to a point.
    private func render(_ button: NSView, scale: Int = 1) throws -> RenderedImage {
        let rep = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(button.bounds.width) * scale,
                pixelsHigh: Int(button.bounds.height) * scale, bitsPerSample: 8,
                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = button.bounds.size
        button.cacheDisplay(in: button.bounds, to: rep)
        return RenderedImage(try #require(rep.cgImage))
    }

    /// Where there is no picture on the button, and no corner: on the left, in the middle.
    private let bare = (column: 5, row: 14)

    /// How many pixels of `image` are of the kind `test` says.
    private func count(
        in image: RenderedImage, where test: (RenderedImage.Pixel) -> Bool
    ) -> Int {
        var count = 0
        for row in 0..<image.height {
            for column in 0..<image.width where test(image.pixel(column: column, row: row)) {
                count += 1
            }
        }
        return count
    }

    private func whitePixels(_ image: RenderedImage) -> Int {
        count(in: image, where: \.isWhite)
    }

    /// The accent color as `appearance` makes it, in the sRGB of the rendered pixels.
    private func accent(in appearance: NSAppearance.Name) throws -> NSColor {
        let named = try #require(NSAppearance(named: appearance))
        var resolved: NSColor?
        named.performAsCurrentDrawingAppearance {
            resolved = NSColor.controlAccentColor.usingColorSpace(.sRGB)
        }
        return try #require(resolved)
    }

    /// Whether `pixel` is `gray` of 255 on every channel, give or take what 8 bits round off.
    private func isGray(_ pixel: RenderedImage.Pixel, _ gray: Int) -> Bool {
        pixel.alpha == 255 && abs(Int(pixel.red) - gray) <= 2 && abs(Int(pixel.green) - gray) <= 2
            && abs(Int(pixel.blue) - gray) <= 2
    }

    // MARK: What they are

    @Test("each is a square of 28 points, whatever it is asked to be")
    func size() {
        for role in EditorCropButton.Role.allCases {
            let button = button(role)
            #expect(EditorCropButton.side == 28)
            #expect(button.frame.size == CGSize(width: 28, height: 28))
            #expect(button.intrinsicContentSize == CGSize(width: 28, height: 28))
        }
    }

    @Test("the ✕ is called Cancel and the ✓ Apply, in the words of the language")
    func names() {
        #expect(button(.cancel).toolTip == "Cancel")
        #expect(button(.apply).toolTip == "Apply")
        #expect(button(.cancel, locale: chinese).toolTip == "取消")
        #expect(button(.apply, locale: chinese).toolTip == "应用")
    }

    @Test("the name is what VoiceOver says, and each is a button")
    func voiceOver() {
        for role in EditorCropButton.Role.allCases {
            let button = button(role)
            #expect(button.accessibilityLabel() == button.toolTip)
            #expect(button.accessibilityRole() == .button)
            #expect(button.isAccessibilityElement())
        }
    }

    @Test("the pictures are the ✕ and the ✓ of the editor's own set")
    func pictures() {
        #expect(EditorCropButton.Role.cancel.icon == .cancel)
        #expect(EditorCropButton.Role.apply.icon == .confirm)
        for role in EditorCropButton.Role.allCases {
            #expect(role.image?.isTemplate == true, "\(role)")
        }
    }

    @Test("a click does what the button was given, once, and the other button does not")
    func click() {
        var cancels = 0
        var applies = 0
        let cancel = button(.cancel, onClick: { cancels += 1 })
        let apply = button(.apply, onClick: { applies += 1 })

        cancel.performClick(nil)
        #expect(cancels == 1 && applies == 0)
        apply.performClick(nil)
        #expect(cancels == 1 && applies == 1)
    }

    @Test("a button that cannot be used does nothing when it is clicked")
    func disabled() {
        var clicks = 0
        let button = button(.apply, onClick: { clicks += 1 })
        button.isEnabled = false
        button.performClick(nil)
        #expect(clicks == 0)
    }

    @Test("the buttons are for the mouse and VoiceOver: the keys stay with the picture")
    func leavesTheKeyboard() {
        for role in EditorCropButton.Role.allCases {
            let button = button(role)
            #expect(button.refusesFirstResponder)
            #expect(!button.canBecomeKeyView)
        }
    }

    // MARK: How they look

    @Test("the ✕ is the light gray of Save in the light appearance, with a dark picture on it")
    func cancelLookInLight() throws {
        let image = try render(button(.cancel))
        // Nearly white, as Save is, and a little grayer, so that it has an edge on a white page.
        #expect(isGray(image.pixel(column: bare.column, row: bare.row), 235))
        // The corners are round, with a radius of 8: the very corner is not on the button, and
        // a point 5 in from both sides is.
        #expect(image.pixel(column: 0, row: 0).isEmpty)
        #expect(image.pixel(column: 1, row: 1).isEmpty)
        #expect(image.pixel(column: 27, row: 27).isEmpty)
        #expect(image.pixel(column: 5, row: 5).alpha > 200)
        #expect(image.pixel(column: 22, row: 22).alpha > 200)
        // The picture is dark, and there is a good deal of it: the lines are 1.5 points wide.
        #expect(count(in: try render(button(.cancel), scale: 2), where: \.isDark) >= 40)
    }

    @Test("the ✕ is the middle gray of Save in the dark appearance, with a light picture on it")
    func cancelLookInDark() throws {
        let image = try render(button(.cancel, appearance: .darkAqua))
        #expect(isGray(image.pixel(column: bare.column, row: bare.row), 101))
        #expect(image.pixel(column: 0, row: 0).isEmpty)
        #expect(image.pixel(column: 5, row: 5).alpha > 200)
        // The picture is white, a little dimmed as the label of Save is.
        let light = count(in: try render(button(.cancel, appearance: .darkAqua), scale: 2)) {
            $0.alpha == 255 && $0.red > 200 && $0.green > 200 && $0.blue > 200
        }
        #expect(light >= 40)
    }

    @Test("the ✓ has the accent color, in either appearance, and a white picture on it")
    func applyLook() throws {
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let accent = try accent(in: appearance)
            let image = try render(button(.apply, appearance: appearance))
            let pixel = image.pixel(column: bare.column, row: bare.row)
            #expect(pixel.alpha == 255, "\(appearance)")
            #expect(
                abs(Int(pixel.red) - Int((accent.redComponent * 255).rounded())) <= 3,
                "\(appearance)")
            #expect(
                abs(Int(pixel.green) - Int((accent.greenComponent * 255).rounded())) <= 3,
                "\(appearance)")
            #expect(
                abs(Int(pixel.blue) - Int((accent.blueComponent * 255).rounded())) <= 3,
                "\(appearance)")
            #expect(image.pixel(column: 0, row: 0).isEmpty)
            let scaled = try render(button(.apply, appearance: appearance), scale: 2)
            #expect(whitePixels(scaled) >= 40, "\(appearance)")
        }
    }

    @Test("the ✓ is the right way up: where it meets is at the bottom, left of the middle")
    func applyIsTheRightWayUp() throws {
        // A button is flipped, which the views that draw in it plainly are not, so a picture drawn
        // the plain way comes out upside down, and a ✓ that is turned over is a caret.
        let image = try render(button(.apply), scale: 2)
        var top: (column: Int, row: Int)?
        var bottom: (column: Int, row: Int)?
        for row in 0..<image.height {
            for column in 0..<image.width where image.pixel(column: column, row: row).isWhite {
                if top == nil { top = (column, row) }
                bottom = (column, row)
            }
        }
        let high = try #require(top)
        let low = try #require(bottom)
        // The lowest point of a ✓ is where its two strokes meet, left of the middle; the highest
        // is the end of the long stroke, right of the middle.
        #expect(low.column < image.width / 2)
        #expect(high.column > image.width / 2)
    }

    @Test("the ✕ follows the appearance, as Save does: it is lighter in the light one")
    func followsTheAppearance() throws {
        let light = try render(button(.cancel)).pixel(column: bare.column, row: bare.row)
        let dark = try render(button(.cancel, appearance: .darkAqua)).pixel(
            column: bare.column, row: bare.row)
        #expect(Int(light.red) > Int(dark.red) + 100)
    }

    @Test("a button that cannot be used is dimmed, and one that is pressed has a veil on it")
    func states() throws {
        let rest = try render(button(.cancel)).pixel(column: bare.column, row: bare.row)

        let off = button(.cancel)
        off.isEnabled = false
        let dimmed = try render(off).pixel(column: bare.column, row: bare.row)
        #expect(dimmed.alpha < rest.alpha / 2)
        #expect(dimmed.alpha > 30)

        // The veil is the color of the picture: darker on the light gray of the light
        // appearance, lighter on the middle gray of the dark one.
        let down = button(.cancel)
        down.isHighlighted = true
        let pressed = try render(down).pixel(column: bare.column, row: bare.row)
        #expect(Int(pressed.red) < Int(rest.red) - 15)
        #expect(Int(pressed.alpha) >= Int(rest.alpha))

        let restDark = try render(button(.cancel, appearance: .darkAqua)).pixel(
            column: bare.column, row: bare.row)
        let downDark = button(.cancel, appearance: .darkAqua)
        downDark.isHighlighted = true
        let pressedDark = try render(downDark).pixel(column: bare.column, row: bare.row)
        #expect(Int(pressedDark.red) > Int(restDark.red) + 10)

        // The ✓ gets lighter when it is pressed, in the way the accent does.
        let apply = try render(button(.apply)).pixel(column: bare.column, row: bare.row)
        let applyDown = button(.apply)
        applyDown.isHighlighted = true
        let applyPressed = try render(applyDown).pixel(column: bare.column, row: bare.row)
        #expect(Int(applyPressed.red) > Int(apply.red) + 20)
    }
}
