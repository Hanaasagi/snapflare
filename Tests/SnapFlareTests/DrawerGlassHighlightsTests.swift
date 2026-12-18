import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The light on the edge of the glass of the drawer, drawn with no window: the glass itself is
/// drawn by the window server over what is behind the window and cannot be read from pixels
/// here, but the light is a plain shape, and a render of it over a flat gray shows where it is
/// drawn and how much. What the whole looks like is for the render probe and for L3 and L4.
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

        // Three or four points outside each corner, where a line that was not cut to the shape
        // would show. The gray is what is seen there, to the last step.
        for (column, row) in [(5, 5), (394, 5), (5, 130), (394, 130)] {
            #expect(sheet.lift(column, row) == 0, "(\(column), \(row)): \(sheet.lift(column, row))")
        }
    }

    @Test("the edge is lit, and at the top left it is lit strongly")
    func edgeIsLit() throws {
        let sheet = try render()

        #expect(sheet.lift(50, 0) > 40, "the top edge, near the left: \(sheet.lift(50, 0))")
        #expect(sheet.lift(0, 68) > 50, "the left edge: \(sheet.lift(0, 68))")
    }

    @Test(
        "the inside of the sheet is left exactly as it is: nothing is drawn over the glass",
        arguments: [ColorScheme.light, .dark])
    func insideIsUntouched(scheme: ColorScheme) throws {
        let sheet = try render(scheme)

        // The glass is clear, and every layer over it makes it less so: a sheen, a shade or a
        // glow would show here as a step from the gray.
        for column in stride(from: 3, to: Int(Self.size.width) - 3, by: 11) {
            for row in stride(from: 3, to: Int(Self.size.height) - 3, by: 7) {
                // The corners are rounded: keep three points clear of the edge there too.
                let isCorner =
                    (column < 29 || column > 370) && (row < 29 || row > 106)
                if isCorner { continue }
                #expect(
                    sheet.lift(column, row) == 0, "(\(column), \(row)): \(sheet.lift(column, row))")
            }
        }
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
        #expect(bottomMiddle < 15, "the bottom edge, in the middle: \(bottomMiddle)")
    }

    @Test("the rim is a line a point wide: a step at the edge, and nothing after it")
    func rimIsALine() throws {
        for scheme in [ColorScheme.light, .dark] {
            let sheet = try render(scheme)

            #expect(sheet.lift(0, 68) > 40, "\(scheme): the edge: \(sheet.lift(0, 68))")
            #expect(sheet.lift(1, 68) == 0, "\(scheme): the next point: \(sheet.lift(1, 68))")
            #expect(sheet.lift(2, 68) == 0, "\(scheme): the one after: \(sheet.lift(2, 68))")
        }
    }

    @Test("the rim is on the far edges too: at the right and at the bottom, less than at the left")
    func rimIsOnTheFarEdgesToo() throws {
        for scheme in [ColorScheme.light, .dark] {
            let sheet = try render(scheme)

            let right = sheet.lift(399, 68) - sheet.lift(398, 68)
            let bottom = sheet.lift(350, 135) - sheet.lift(350, 134)
            let left = sheet.lift(0, 68) - sheet.lift(1, 68)

            #expect(right > 20, "\(scheme): the step at the right edge: \(right)")
            #expect(bottom > 20, "\(scheme): the step at the bottom edge: \(bottom)")
            #expect(left > right, "\(scheme): \(left) \(right)")
        }
    }

    // MARK: - The dark

    @Test("in the dark the rim is quieter than in the light, and it is not nothing")
    func darkIsQuieter() throws {
        let light = try render(.light)
        let dark = try render(.dark)

        #expect(dark.lift(0, 68) < light.lift(0, 68), "the rim on the left")
        #expect(dark.lift(50, 0) < light.lift(50, 0), "the rim at the top left")
        // The dark glass is the one that needs the light on its edge.
        #expect(dark.lift(50, 0) > 30, "\(dark.lift(50, 0))")
    }

    @Test("the rim is a fraction of white, a little less in the dark than in the light")
    func strengths() {
        let light = DrawerGlassHighlights.rim(for: .light)
        let dark = DrawerGlassHighlights.rim(for: .dark)

        #expect(dark < light)
        for value in [light, dark] {
            #expect(value > 0 && value < 1)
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

    #if compiler(>=6.2)
        /// How the system writes the glass that a view was given by `glassEffect` ("_Glass(clear)"),
        /// found by walking what the view is made of: the modifier that holds the glass is not
        /// public, and the glass is not something that can be read from pixels.
        @available(macOS 26.0, *)
        private func glassGiven(to value: Any, depth: Int = 0) -> String? {
            if String(reflecting: type(of: value)) == "SwiftUI._Glass" {
                return String(describing: value)
            }
            guard depth < 10 else { return nil }
            for child in Mirror(reflecting: value).children {
                if let found = glassGiven(to: child.value, depth: depth + 1) { return found }
            }
            return nil
        }

        /// The same of a `Glass`, which holds the one that the walk finds as its first child.
        @available(macOS 26.0, *)
        private func written(_ glass: Glass) -> String {
            guard let base = Mirror(reflecting: glass).children.first?.value else { return "" }
            return String(describing: base)
        }
    #endif

    @Test(
        "the sheet is the glass that its style is: Clear for clear, and Regular for regular",
        .enabled(if: DrawerGlass.isAvailable))
    func shellIsOfItsStyle() throws {
        #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                #expect(Glass.clear != Glass.regular)
                #expect(DrawerGlass.Style.clear.glass == .clear)
                #expect(DrawerGlass.Style.regular.glass == .regular)
                // The walk tells the two apart, or the checks below would say nothing.
                #expect(written(.clear) != written(.regular))
                #expect(!written(.clear).isEmpty)

                for style in [DrawerGlass.Style.clear, .regular] {
                    let body = DrawerGlassShell(cornerRadius: 26, style: style).body
                    #expect(glassGiven(to: body) == written(style.glass), "\(style)")
                }
                // Clear is what a sheet is when it is not told.
                #expect(DrawerGlassShell(cornerRadius: 26).style == .clear)
            }
        #endif
    }

    @Test(
        "the view of the sheet is the glass that it is set to, and changes with it",
        .enabled(if: DrawerGlass.isAvailable))
    @MainActor
    func viewChangesItsGlass() throws {
        #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                let view = DrawerGlassView.make(cornerRadius: 26, style: .regular)
                #expect(view.style == .regular)
                #expect(glassGiven(to: view.rootView.body) == written(.regular))

                view.style = .clear
                #expect(view.style == .clear)
                #expect(view.rootView.style == .clear)
                #expect(glassGiven(to: view.rootView.body) == written(.clear))
                // Setting what it is changes nothing.
                view.style = .clear
                #expect(view.style == .clear)
            }
        #endif
    }
}
