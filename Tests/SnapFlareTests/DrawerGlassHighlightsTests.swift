import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The light that is put over the glass of the drawer, drawn with no window: the glass itself is
/// drawn by the window server over what is behind the window and cannot be read from pixels
/// here, but these layers are plain shapes, and a render of them over a flat gray shows where
/// they are drawn and how much. What the whole looks like is for the render probe and for L3 and
/// L4.
///
/// The gray is there because a render that draws nothing opaque at a point may show what an
/// earlier render of the same size left there (`RenderedImage`).
@MainActor
@Suite("DrawerGlassHighlights")
struct DrawerGlassHighlightsTests {
    /// The size of the card of an empty drawer, the smallest sheet there is.
    private static let size = CGSize(width: 400, height: 136)

    /// A render of the highlights over a gray, and what each point is against it.
    private struct Sheet {
        let image: RenderedImage
        /// The gray, as a pixel is where nothing is drawn over it.
        let background: Int

        /// How much lighter (above 0) or darker (below 0) a point is than what is behind it.
        func lift(_ column: Int, _ row: Int) -> Int {
            Int(image.pixel(column: column, row: row).red) - background
        }
    }

    private func render(_ scheme: ColorScheme = .light, quiet: Bool = false) throws -> Sheet {
        let gray = Color(white: 0.5)
        let frame = Self.size
        // The gray alone, to know what it is to the last step.
        let flat = try #require(RenderedImage(gray.frame(width: frame.width, height: frame.height)))
        let view = DrawerGlassHighlights(cornerRadius: 26, quiet: quiet)
            .frame(width: frame.width, height: frame.height)
            .background(gray)
        return Sheet(
            image: try #require(RenderedImage(view, colorScheme: scheme)),
            background: Int(flat.pixel(column: 200, row: 68).red))
    }

    // MARK: - Where it is drawn

    @Test("nothing is drawn outside the corners of the sheet")
    func nothingOutsideTheCorners() throws {
        let sheet = try render()

        // Three or four points outside each corner, where the soft glow would show if it were not
        // cut to the shape. The gray is what is seen there, to the last step.
        for (column, row) in [(5, 5), (394, 5), (5, 130), (394, 130)] {
            #expect(sheet.lift(column, row) == 0, "(\(column), \(row)): \(sheet.lift(column, row))")
        }
    }

    @Test("the edge is lit and the inside of the sheet is left alone")
    func edgeIsLit() throws {
        let sheet = try render()

        #expect(sheet.lift(50, 0) > 60, "the rim and the glow at the top left")
        #expect(abs(sheet.lift(200, 68)) < 6, "the middle of the sheet: \(sheet.lift(200, 68))")
    }

    @Test("the rim is brightest at the top left, and is on every edge")
    func rimFollowsTheLight() throws {
        let sheet = try render()

        let topLeft = sheet.lift(50, 0)
        let bottomRight = sheet.lift(350, 135)
        let left = sheet.lift(0, 68)
        let right = sheet.lift(399, 68)

        #expect(topLeft > bottomRight, "\(topLeft) \(bottomRight)")
        #expect(left > right, "\(left) \(right)")
        // The other edges are lit too, only less.
        #expect(bottomRight > 20, "\(bottomRight)")
        #expect(right > 20, "\(right)")
        // It is a light and not a border: along the bottom edge, in the middle, it is almost gone.
        let bottomMiddle = sheet.lift(225, 135)
        #expect(bottomMiddle < 25, "the bottom edge, in the middle: \(bottomMiddle)")
    }

    @Test(
        "the rim is a line a point wide, a step at the edge where the glow falls off smoothly",
        arguments: [ColorScheme.light, .dark])
    func rimIsALine(scheme: ColorScheme) throws {
        let sheet = try render(scheme)

        let step = sheet.lift(0, 68) - sheet.lift(1, 68)
        let slope = sheet.lift(1, 68) - sheet.lift(2, 68)

        #expect(step > 30, "from the edge to the next point: \(step)")
        #expect(slope < 10, "from the next point to the one after: \(slope)")
    }

    @Test(
        "the rim is on the far edges too: a step at the right and at the bottom, less than at the left",
        arguments: [ColorScheme.light, .dark])
    func rimIsOnTheFarEdgesToo(scheme: ColorScheme) throws {
        let sheet = try render(scheme)

        // The glow is smooth, so what is left of a step at the edge is the line of the rim.
        let right = sheet.lift(399, 68) - sheet.lift(398, 68)
        let bottom = sheet.lift(350, 135) - sheet.lift(350, 134)
        let left = sheet.lift(0, 68) - sheet.lift(1, 68)

        #expect(right > 20, "the step at the right edge: \(right)")
        #expect(bottom > 20, "the step at the bottom edge: \(bottom)")
        #expect(left > right, "\(left) \(right)")
    }

    @Test("the glow is inside the edge and fades towards the middle")
    func glowFades() throws {
        let sheet = try render()

        // On the left edge, away from the corners and from the sheen and the shade, the rim is
        // a point wide; the glow is what is wider.
        let atTheEdge = sheet.lift(0, 68)
        let nearTheEdge = sheet.lift(4, 68)
        let farFromIt = sheet.lift(30, 68)

        #expect(atTheEdge > nearTheEdge, "\(atTheEdge) \(nearTheEdge)")
        #expect(nearTheEdge > 20, "the glow 4 points in: \(nearTheEdge)")
        #expect(abs(farFromIt) < 6, "the glow 30 points in: \(farFromIt)")

        // It is soft: where a band with an edge would drop by all its strength between two
        // points, this one goes down a few steps at a time.
        for column in 1..<30 {
            let step = abs(sheet.lift(column, 68) - sheet.lift(column + 1, 68))
            #expect(step <= 15, "from \(column) to \(column + 1) points in: \(step)")
        }
    }

    @Test("the top has a sheen, which fades before the middle, and the bottom a shade")
    func sheenAndShade() throws {
        let sheet = try render()

        let top = sheet.lift(200, 14)
        let middle = sheet.lift(200, 68)
        let bottom = sheet.lift(200, 122)

        #expect(top > 15, "the sheen near the top: \(top)")
        #expect(top > middle + 10, "\(top) \(middle)")
        // The shade is black, so it is darker than what is behind it.
        #expect(bottom < -4, "the shade near the bottom: \(bottom)")
    }

    // MARK: - The dark

    @Test("in the dark the sheen, the glow and the rim are quieter than in the light")
    func darkIsQuieter() throws {
        let light = try render(.light)
        let dark = try render(.dark)

        #expect(dark.lift(200, 14) < light.lift(200, 14), "the sheen")
        #expect(dark.lift(0, 68) < light.lift(0, 68), "the glow and the rim")
        #expect(dark.lift(50, 0) < light.lift(50, 0), "the rim at the top left")
        // It is not nothing: the dark glass is the one that needs the light on its edge.
        #expect(dark.lift(50, 0) > 40, "\(dark.lift(50, 0))")
    }

    @Test("the look of the dark is no stronger than that of the light, layer by layer")
    func looks() {
        let light = DrawerGlassLook.light
        let dark = DrawerGlassLook.dark

        #expect(dark.rim <= light.rim)
        #expect(dark.glow <= light.glow)
        #expect(dark.sheen <= light.sheen)
        // What the scheme asks for is what is got.
        #expect(DrawerGlassLook.look(for: .light) == light)
        #expect(DrawerGlassLook.look(for: .dark) == dark)
        // The rim is the strongest layer and the sheen the quietest, and all are a fraction.
        for look in [light, dark] {
            #expect(look.rim > look.glow)
            #expect(look.glow > look.sheen)
            for value in [look.rim, look.glow, look.sheen, look.shade] {
                #expect(value > 0 && value < 1)
            }
        }
    }

    // MARK: - Reduce Transparency

    @Test(
        "a quiet sheet draws nothing, for people who asked the system for less transparency",
        arguments: [ColorScheme.light, .dark])
    func quietDrawsNothing(scheme: ColorScheme) throws {
        let sheet = try render(scheme, quiet: true)

        for column in stride(from: 0, to: Int(Self.size.width), by: 20) {
            for row in stride(from: 0, to: Int(Self.size.height), by: 8) {
                #expect(
                    sheet.lift(column, row) == 0, "(\(column), \(row)): \(sheet.lift(column, row))")
            }
        }
    }

    // MARK: - The glass is under it

    @Test(
        "the sheet of glass has the highlights over it, and nothing else",
        .enabled(if: DrawerGlass.isAvailable))
    func shellHasTheHighlights() throws {
        #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                let body = DrawerGlassShell(cornerRadius: 26).body
                let name = String(reflecting: type(of: body))

                #expect(name.contains("DrawerGlassHighlights"), "\(name)")
            }
        #endif
    }
}
