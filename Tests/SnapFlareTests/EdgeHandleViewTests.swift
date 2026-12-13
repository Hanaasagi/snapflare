import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The handle at the edge (F-005, M10.3), as a view: what is the mouse's, what a press does, what
/// the tooltip and VoiceOver say, and the colors it is drawn in. How it sits on a picture is for
/// its previews, how it is placed and when it is up is `EditorContentViewTests`'s, and how the
/// pointer finds it is the reveal's.
@MainActor
@Suite("EdgeHandleView")
struct EdgeHandleViewTests {
    private static let languages = ["en", "zh-Hans"]

    /// A handle as the window lays it: 26 wide and 548 high, with the lens in the one view, as
    /// the window would have it in a view of its own that is in a superview of the same size.
    private func make(
        shown: Bool = true, panelOut: Bool = false, language: String = "en"
    ) -> (superview: NSView, handle: EdgeHandleView) {
        _ = NSApplication.shared
        let superview = NSView(frame: CGRect(x: 0, y: 0, width: 848, height: 548))
        let handle = EdgeHandleView(locale: Locale(identifier: language))
        handle.frame = CGRect(x: 822, y: 0, width: 26, height: 548)
        superview.addSubview(handle)
        handle.isShown = shown
        handle.isPanelOut = panelOut
        return (superview, handle)
    }

    private func mouseDown() -> NSEvent {
        NSEvent.mouseEvent(
            with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    // MARK: What is the handle's

    @Test("a point of the lens is the handle's, and a point of its frame outside the lens is not")
    func lensIsTheHandles() {
        let (superview, handle) = make()

        // The middle of the lens, and a point next to the straight side near the top.
        #expect(superview.hitTest(CGPoint(x: 835, y: 274)) === handle)
        #expect(superview.hitTest(CGPoint(x: 847.5, y: 30)) === handle)
        #expect(superview.hitTest(CGPoint(x: 823, y: 274)) === handle)
        // In the frame, where the lens is not: it is thin at the top.
        #expect(superview.hitTest(CGPoint(x: 823, y: 20)) !== handle)
        #expect(superview.hitTest(CGPoint(x: 830, y: 5)) !== handle)
        #expect(superview.hitTest(CGPoint(x: 830, y: 543)) !== handle)
        // Left of the frame.
        #expect(superview.hitTest(CGPoint(x: 821, y: 274)) !== handle)
    }

    @Test("every point of the lens is the handle's, and no other point of the frame is")
    func everyPointOfTheLens() {
        let (superview, handle) = make()
        let lens = handle.lens
        var inside = 0
        var outside = 0

        for x in stride(from: 0.25, to: 26, by: 0.5) {
            for y in stride(from: 0.25, to: 548, by: 3.0) {
                let local = CGPoint(x: x, y: y)
                let hit = superview.hitTest(handle.convert(local, to: superview))
                if lens.contains(local) {
                    #expect(hit === handle, "\(local)")
                    inside += 1
                } else {
                    #expect(hit !== handle, "\(local)")
                    outside += 1
                }
            }
        }
        // Both kinds of points were tried, a good many of each.
        #expect(inside > 2_000)
        #expect(outside > 2_000)
    }

    @Test("a handle that is down takes nothing, and neither does one that is hidden")
    func downTakesNothing() {
        let (superview, handle) = make(shown: false)
        let middle = CGPoint(x: 835, y: 274)

        #expect(superview.hitTest(middle) !== handle)
        #expect(!handle.covers(windowPoint: middle))

        handle.isShown = true
        #expect(superview.hitTest(middle) === handle)
        #expect(handle.covers(windowPoint: middle))

        handle.isHidden = true
        #expect(superview.hitTest(middle) !== handle)
        #expect(!handle.covers(windowPoint: middle))
    }

    @Test("what the canvas is told the handle covers is the lens too")
    func covers() {
        let (superview, handle) = make()
        _ = superview

        #expect(handle.covers(windowPoint: CGPoint(x: 835, y: 274)))
        #expect(!handle.covers(windowPoint: CGPoint(x: 823, y: 20)))
        #expect(!handle.covers(windowPoint: CGPoint(x: 700, y: 274)))
    }

    // MARK: The press

    @Test("a press acts when the button goes down, once, and the rest of the press does nothing")
    func pressActs() {
        let (_, handle) = make()
        var presses = 0
        handle.onPress = { presses += 1 }

        handle.mouseDown(with: mouseDown())
        #expect(presses == 1)
        handle.mouseDragged(with: mouseDown())
        handle.mouseUp(with: mouseDown())
        #expect(presses == 1)
        #expect(handle.acceptsFirstMouse(for: nil))
        #expect(!handle.mouseDownCanMoveWindow)
    }

    // MARK: What it is drawn as

    @Test(
        "the drawing follows what the handle is told: up or down, the panel out, the pointer on it")
    func drawingFollows() {
        let (_, handle) = make(shown: false)
        func drawn() -> [Bool] {
            let art = handle.host.rootView
            return [art.isShown, art.isPanelOut, art.isHovered]
        }
        #expect(drawn() == [false, false, false])

        // Each is drawn as soon as it is told, and not with the one that is told after it.
        handle.isShown = true
        #expect(drawn() == [true, false, false])
        handle.isPanelOut = true
        #expect(drawn() == [true, true, false])
        handle.isHovered = true
        #expect(drawn() == [true, true, true])

        handle.isShown = false
        #expect(drawn() == [false, true, true])
        handle.isHovered = false
        #expect(drawn() == [false, true, false])
        handle.isPanelOut = false
        #expect(drawn() == [false, false, false])
    }

    @Test(
        "what is drawn fills the view, so that the lens that is drawn is the lens that is measured")
    func drawingFillsTheView() {
        let (_, handle) = make()
        handle.layoutSubtreeIfNeeded()

        #expect(handle.host.frame == handle.bounds)
    }

    // MARK: What it says

    @Test(
        "the tooltip says what a press does, in both languages, and something else with the panel out"
    )
    func tooltips() {
        for language in Self.languages {
            let locale = Locale(identifier: language)
            let (_, handle) = make(language: language)
            let inLens = CGPoint(x: 13, y: 274)
            func tip(_ handle: EdgeHandleView, at point: CGPoint) -> String {
                handle.view(handle, stringForToolTip: 0, point: point, userData: nil)
            }

            let away = tip(handle, at: inLens)
            handle.isPanelOut = true
            let out = tip(handle, at: inLens)

            #expect(away == RecentsText.string("editor.action.decorate.help", locale: locale))
            #expect(out == RecentsText.string("editor.action.decorate.hide.help", locale: locale))
            #expect(!away.isEmpty && !out.isEmpty && away != out, "\(language)")
            #expect(away != "editor.action.decorate.help", "\(language)")
        }
    }

    @Test(
        "the tooltip is the lens's: none outside it in the frame, and none while the handle is down"
    )
    func tooltipOfTheLensOnly() {
        let (_, handle) = make()
        func tip(at point: CGPoint) -> String {
            handle.view(handle, stringForToolTip: 0, point: point, userData: nil)
        }

        #expect(!tip(at: CGPoint(x: 13, y: 274)).isEmpty)
        #expect(tip(at: CGPoint(x: 1, y: 10)).isEmpty)
        #expect(tip(at: CGPoint(x: 1, y: 540)).isEmpty)

        handle.isShown = false
        #expect(tip(at: CGPoint(x: 13, y: 274)).isEmpty)
    }

    @Test("VoiceOver finds a button called Decorate, which is selected while the panel is out")
    func accessibility() {
        for language in Self.languages {
            let locale = Locale(identifier: language)
            let (_, handle) = make(language: language)

            #expect(handle.isAccessibilityElement())
            #expect(handle.accessibilityRole() == .button)
            #expect(
                handle.accessibilityLabel()
                    == RecentsText.string("editor.action.decorate", locale: locale))
            #expect(!handle.isAccessibilitySelected())
            #expect(
                handle.accessibilityHelp()
                    == RecentsText.string("editor.action.decorate.help", locale: locale))

            handle.isPanelOut = true
            #expect(handle.isAccessibilitySelected())
            #expect(
                handle.accessibilityHelp()
                    == RecentsText.string("editor.action.decorate.hide.help", locale: locale))
        }
    }

    @Test("VoiceOver can press the handle when it is down, with no pointer at the edge")
    func voiceOverPresses() {
        let (_, handle) = make(shown: false)
        var presses = 0
        handle.onPress = { presses += 1 }

        #expect(handle.accessibilityPerformPress())

        #expect(presses == 1)
    }

    // MARK: The colors

    private static let schemes: [ColorScheme] = [.light, .dark]
    private static let width = Int(EdgeHandleGeometry.depth)
    private static let height = 548
    /// The middle of the lens, next to its straight side: the lens is as deep as it goes there, and
    /// the chevron is farther in.
    private static let beside = (column: 24, row: 274)

    /// The handle drawn as one pixel to a point, 26 × 548, over `backdrop`.
    private func drawn(
        over backdrop: Color, shown: Bool = true, hovered: Bool = false,
        scheme: ColorScheme = .light
    ) throws -> RenderedImage {
        try #require(
            RenderedImage(
                ZStack {
                    backdrop
                    EdgeHandleArt(isShown: shown, isPanelOut: false, isHovered: hovered)
                }
                .frame(width: CGFloat(Self.width), height: CGFloat(Self.height)),
                colorScheme: scheme))
    }

    /// The accent color as the system has it in `scheme`, in the pixels of a rendering.
    private func accent(in scheme: ColorScheme) throws -> RenderedImage.Pixel {
        let square = try #require(
            RenderedImage(Color.accentColor.frame(width: 4, height: 4), colorScheme: scheme))
        return square.pixel(column: 1, row: 1)
    }

    private func isNear(
        _ pixel: RenderedImage.Pixel, _ other: RenderedImage.Pixel, within tolerance: Int = 2
    ) -> Bool {
        abs(Int(pixel.red) - Int(other.red)) <= tolerance
            && abs(Int(pixel.green) - Int(other.green)) <= tolerance
            && abs(Int(pixel.blue) - Int(other.blue)) <= tolerance
    }

    /// How light a pixel is, as the sum of its three components, from 0 to 765. The tests do not
    /// look at which color the accent is, for that is a setting of the person who runs them: a
    /// lens that is lighter is lighter whatever its hue is.
    private func lightness(_ pixel: RenderedImage.Pixel) -> Int {
        Int(pixel.red) + Int(pixel.green) + Int(pixel.blue)
    }

    @Test("the lens is the accent color, whatever is behind it: it is not a material")
    func lensIsTheAccentColor() throws {
        let backdrops: [(String, Color)] = [
            ("white", .white), ("black", .black), ("gray", Color(white: 0.59)),
            ("red", Color(red: 0.9, green: 0.1, blue: 0.1)),
            ("the gray of the canvas", Color(nsColor: .underPageBackgroundColor)),
        ]
        for scheme in Self.schemes {
            let accent = try accent(in: scheme)
            for (name, backdrop) in backdrops {
                let image = try drawn(over: backdrop, scheme: scheme)
                let pixel = image.pixel(column: Self.beside.column, row: Self.beside.row)

                #expect(pixel.alpha == 255, "\(name), \(scheme)")
                #expect(isNear(pixel, accent), "\(name), \(scheme): \(pixel) is not \(accent)")
            }
        }
    }

    @Test("the chevron is white on the lens, with the pointer on it and with it away")
    func chevronIsWhite() throws {
        for scheme in Self.schemes {
            for hovered in [false, true] {
                let image = try drawn(over: .gray, hovered: hovered, scheme: scheme)
                var white = 0
                for row in 262...286 {
                    for column in 4...22 where image.pixel(column: column, row: row).isWhite {
                        white += 1
                    }
                }

                // A stroke of two points on a screen of one pixel to a point has some pixels that
                // are all the way white, and a chevron of any other color has none.
                #expect(white >= 6, "\(scheme), hovered \(hovered): \(white) white pixels")
                // There is nothing white of the kind away from the middle of the lens.
                var elsewhere = 0
                for row in 150...200 {
                    for column in 4...22 where image.pixel(column: column, row: row).isWhite {
                        elsewhere += 1
                    }
                }
                #expect(elsewhere == 0, "\(scheme), hovered \(hovered)")
            }
        }
    }

    @Test("the pointer on the lens lightens it with a veil of white, and it is the accent still")
    func hoverLightens() throws {
        for scheme in Self.schemes {
            let away = try drawn(over: .gray, scheme: scheme)
                .pixel(column: Self.beside.column, row: Self.beside.row)
            let on = try drawn(over: .gray, hovered: true, scheme: scheme)
                .pixel(column: Self.beside.column, row: Self.beside.row)

            // Lightened by a veil of white: a part of the way to white in each component, and not
            // a different color, which is the accent still, and not white.
            let lift = lightness(on) - lightness(away)
            #expect(lift > 40, "\(scheme): \(away) and \(on)")
            #expect(lift < 200, "\(scheme): \(away) and \(on) is too much")
            #expect(on.red >= away.red && on.green >= away.green && on.blue >= away.blue)
            #expect(on.alpha == 255)
        }
    }

    @Test(
        "the curve has a light edge, which gives the lens an outline on a picture of its own color"
    )
    func curveHasALightEdge() throws {
        for scheme in Self.schemes {
            let image = try drawn(over: Color(red: 0.0, green: 0.48, blue: 1.0), scheme: scheme)
            // Near the top, at row 100, the curve is some 15 points in from the straight side, at
            // about column 10: look along the row for the lightest pixel round it, and compare it
            // with the fill, which is farther in.
            let row = 100
            let fill = lightness(image.pixel(column: 24, row: row))
            var lightest = 0
            for column in 6...14 {
                lightest = max(lightest, lightness(image.pixel(column: column, row: row)))
            }

            #expect(lightest - fill > 60, "\(scheme): the edge is \(lightest), the fill \(fill)")
        }
    }

    @Test("a handle that is down draws nothing, whatever is behind it")
    func downDrawsNothing() throws {
        for scheme in Self.schemes {
            let backdrop = Color(red: 0.2, green: 0.6, blue: 0.4)
            let bare = try drawn(over: backdrop, shown: false, scheme: scheme)
            let none = try #require(
                RenderedImage(
                    backdrop.frame(width: CGFloat(Self.width), height: CGFloat(Self.height)),
                    colorScheme: scheme))

            #expect(
                bare.differences(
                    from: none, in: CGRect(x: 0, y: 0, width: 26, height: 548), tolerance: 2) == 0)
        }
    }
}
