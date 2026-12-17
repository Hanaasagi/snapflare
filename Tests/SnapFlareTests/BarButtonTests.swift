import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The buttons of the editor's bars (F-005, M10.1), measured and drawn in no window: that each
/// is as big as the others whatever picture it has, that the picture is drawn, in the middle, in
/// the color of the button, and that a button that is on or cannot be used looks like it. What it
/// says is in the strings tests, and how it looks is for the Previews.
@MainActor
@Suite("BarButton")
struct BarButtonTests {
    private func button(
        _ icon: EditorIcon, selected: Bool = false, enabled: Bool = true, prominent: Bool = false,
        quiet: Bool = false
    ) -> BarButton {
        BarButton(
            icon: icon, title: "editor.action.undo", isSelected: selected, isProminent: prominent,
            isQuiet: quiet, isEnabled: enabled, action: {})
    }

    /// What the view asks for when nothing limits it.
    private func ideal(_ view: some View) -> CGSize {
        NSHostingView(rootView: view.environment(\.locale, Locale(identifier: "en"))).fittingSize
    }

    private func rendered(
        _ icon: EditorIcon, selected: Bool = false, enabled: Bool = true, prominent: Bool = false,
        quiet: Bool = false, colorScheme: ColorScheme = .light
    ) throws -> RenderedImage {
        try #require(
            RenderedImage(
                button(
                    icon, selected: selected, enabled: enabled, prominent: prominent, quiet: quiet),
                colorScheme: colorScheme))
    }

    /// The pixels of `image` that are drawn with at least `alpha` of 255, from the top left.
    private func drawn(_ image: RenderedImage, alpha: Int = 128) -> [(column: Int, row: Int)] {
        var found: [(column: Int, row: Int)] = []
        for row in 0..<image.height {
            for column in 0..<image.width
            where Int(image.pixel(column: column, row: row).alpha) >= alpha {
                found.append((column, row))
            }
        }
        return found
    }

    @Test("every button is 28 by 24 points, whatever its picture is")
    func size() {
        for icon in EditorIcon.all {
            #expect(ideal(button(icon)) == CGSize(width: 28, height: 24), "\(icon)")
        }
    }

    @Test("the picture is drawn, inside the 18 points in the middle of the button")
    func drawnInTheMiddle() throws {
        for icon in EditorIcon.all {
            let image = try rendered(icon)
            #expect(image.width == 28 && image.height == 24, "\(icon)")
            let pixels = drawn(image, alpha: 64)
            #expect(pixels.count > 12, "\(icon) has nothing on it")
            // 18 points in 28 by 24 leave 5 on each side and 3 above and below, and a line is
            // soft at its edge by a pixel.
            let outside = pixels.filter {
                $0.column < 4 || $0.column > 23 || $0.row < 2 || $0.row > 21
            }
            #expect(outside.isEmpty, "\(icon) reaches \(outside)")
        }
    }

    @Test("no two pictures look alike")
    func eachIsItsOwn() throws {
        let icons = EditorIcon.all
        let images = try icons.map { try rendered($0) }
        let frame = CGRect(x: 0, y: 0, width: 28, height: 24)
        for first in icons.indices {
            for second in icons.indices where second > first {
                #expect(
                    images[first].differences(from: images[second], in: frame) > 0,
                    "\(icons[first]) and \(icons[second]) look alike")
            }
        }
    }

    @Test("the picture takes the color of the bar: dark on a light one and light on a dark one")
    func takesTheColor() throws {
        for icon in EditorIcon.all {
            let light = try rendered(icon, colorScheme: .light)
            let dark = try rendered(icon, colorScheme: .dark)
            let strong = { (image: RenderedImage) in
                drawn(image, alpha: 150).map { image.pixel(column: $0.column, row: $0.row) }
            }
            let onLight = strong(light)
            let onDark = strong(dark)
            #expect(!onLight.isEmpty && !onDark.isEmpty, "\(icon)")
            #expect(
                onLight.allSatisfy { $0.red < 110 && $0.green < 110 && $0.blue < 110 }, "\(icon)")
            #expect(
                onDark.allSatisfy { $0.red > 150 && $0.green > 150 && $0.blue > 150 }, "\(icon)")
        }
    }

    @Test("a quiet button has its picture gray until it is on, and is the same as another when on")
    func quiet() throws {
        /// The most opaque pixel of the picture: the color of the text is the most of it, and gray
        /// is what is left of it at about two thirds or less.
        func strongest(_ image: RenderedImage) -> Int {
            drawn(image, alpha: 1).map { Int(image.pixel(column: $0.column, row: $0.row).alpha) }
                .max() ?? 0
        }
        let frame = CGRect(x: 0, y: 0, width: 28, height: 24)
        for icon in [EditorIcon.tool(.rectangle), .solidEllipse, .boxedText, .pixelate, .blur] {
            for scheme in [ColorScheme.light, .dark] {
                let plain = strongest(try rendered(icon, colorScheme: scheme))
                let quiet = strongest(try rendered(icon, quiet: true, colorScheme: scheme))
                #expect(plain > 150, "\(icon) in \(scheme) is not in the color of the text")
                #expect(quiet > 60, "\(icon) in \(scheme) is not to be seen: \(quiet)")
                #expect(
                    quiet * 10 < plain * 8, "\(icon) in \(scheme) is not gray: \(quiet), \(plain)")
            }
            // When it is on, the picture is in the accent color, as with any other button.
            let on = try rendered(icon, selected: true)
            let quietOn = try rendered(icon, selected: true, quiet: true)
            #expect(on.differences(from: quietOn, in: frame, tolerance: 2) == 0, "\(icon) on")
        }
    }

    @Test(
        "a button that is on looks different, with a tint behind the picture; one at rest has none")
    func selected() throws {
        for icon in EditorIcon.all {
            let rest = try rendered(icon)
            let on = try rendered(icon, selected: true)
            let frame = CGRect(x: 0, y: 0, width: 28, height: 24)
            #expect(rest.differences(from: on, in: frame, tolerance: 10) > 0, "\(icon)")
            // Left of the picture, inside the rounded corner of the button.
            #expect(rest.pixel(column: 2, row: 12).isEmpty, "\(icon) at rest")
            #expect(!on.pixel(column: 2, row: 12).isEmpty, "\(icon) on")
        }
    }

    @Test(
        "a prominent button is as big as the others, and has its picture in another color, with no tint"
    )
    func prominent() throws {
        let frame = CGRect(x: 0, y: 0, width: 28, height: 24)
        for icon in [EditorIcon.confirm, .cancel] {
            #expect(
                ideal(button(icon, prominent: true)) == CGSize(width: 28, height: 24), "\(icon)")

            for scheme in [ColorScheme.light, .dark] {
                let rest = try rendered(icon, colorScheme: scheme)
                let prominent = try rendered(icon, prominent: true, colorScheme: scheme)

                // The same picture in the same place, drawn in another color: the soft edge of a
                // line is not as strong in a color that is less opaque, so the extent is what is
                // compared, give or take a pixel.
                let extent = { (image: RenderedImage) -> [Int] in
                    let pixels = drawn(image, alpha: 64)
                    return [
                        pixels.map(\.column).min() ?? -1, pixels.map(\.column).max() ?? -1,
                        pixels.map(\.row).min() ?? -1, pixels.map(\.row).max() ?? -1,
                    ]
                }
                #expect(
                    zip(extent(prominent), extent(rest)).allSatisfy { abs($0 - $1) <= 1 },
                    "\(icon), \(scheme): \(extent(prominent)) and \(extent(rest))")
                #expect(
                    rest.differences(from: prominent, in: frame, tolerance: 10) > 0,
                    "\(icon), \(scheme)")
                // Nothing behind it: where a button that is on has its tint, left of the picture
                // and inside the rounded corner, there is nothing.
                #expect(prominent.pixel(column: 2, row: 12).isEmpty, "\(icon), \(scheme)")
            }
        }
    }

    @Test("a button that cannot be used draws the same picture, only dimmer")
    func dimmed() throws {
        for icon in EditorIcon.all {
            let normal = try rendered(icon)
            let dimmed = try rendered(icon, enabled: false)
            let strongest = { (image: RenderedImage) in
                (0..<image.height).flatMap { row in
                    (0..<image.width).map { Int(image.pixel(column: $0, row: row).alpha) }
                }.max() ?? 0
            }
            #expect(strongest(normal) > 150, "\(icon)")
            #expect(strongest(dimmed) < 128, "\(icon) is not dimmed")
            // Where there was nothing there is nothing, and what there was is still there. A
            // pixel that was a very little there (an alpha of 1 or 2 on a soft edge) is lost in
            // the dimming, which is no loss of the picture; a solid shape has a long edge of
            // them, so those are not counted among what there was.
            #expect(drawn(dimmed, alpha: 1).count >= drawn(normal, alpha: 3).count, "\(icon)")
            #expect(drawn(dimmed, alpha: 1).count <= drawn(normal, alpha: 1).count + 2, "\(icon)")
        }
    }

    @Test("the spotlight is the one picture that is drawn differently in the dark")
    func theDarkSpotlight() throws {
        for icon in EditorIcon.all {
            let light = try rendered(icon, colorScheme: .light)
            let dark = try rendered(icon, colorScheme: .dark)
            // The color changes, so compare the shapes: where something is drawn.
            let lightShape = Set(drawn(light, alpha: 64).map { "\($0.column),\($0.row)" })
            let darkShape = Set(drawn(dark, alpha: 64).map { "\($0.column),\($0.row)" })
            if icon.assetName == "tool.spotlight" {
                #expect(lightShape != darkShape, "the spotlight is drawn once")
            } else {
                #expect(lightShape == darkShape, "\(icon) changes shape in the dark")
            }
        }
    }
}
