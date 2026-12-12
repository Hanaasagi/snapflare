import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The mouse in the panel of the decoration (F-005, M10.3, after the acceptance): the swatches
/// and the wallpaper take a press in press areas, an area for each, laid so that together they
/// fill the grid, and a press chooses at once.
///
/// What the acceptance build did was measured first, with synthetic presses in a window that was
/// on the screen and not seen: a swatch answered to 60 of every 100 points of its cell, the 12 and
/// 10 points of the gaps took nothing, and a press that slid out of the swatch before it was let
/// go chose nothing. These tests keep the answers of the new panel: every point answers, to the
/// swatch it is nearest to. A real mouse, and a window on the screen, are for the L4 steps.
@MainActor
@Suite("DecorationPanel presses")
struct DecorationPanelPressTests {
    private static let sample = PreviewEditor.wallpaper(width: 756, height: 204)
    private static let languages = ["en", "zh-Hans"]

    /// What each swatch chooses, in reading order: nothing, the plain ones, then the gradients.
    /// The swatch after them, the sixteenth, is the custom color's.
    private static let choices: [DecorationBackground] =
        [.transparent] + DecorationSolid.allCases.map { .solid($0) }
        + DecorationGradient.allCases.map { .gradient($0) }

    /// How many swatches there are: the choices and the custom color.
    private static let swatchCount = choices.count + 1

    /// The panel in a window that is never shown, and the press areas that SwiftUI made of it.
    @MainActor
    private struct Rig {
        let state: EditorState
        let window: NSWindow
        let host: NSHostingView<AnyView>
        /// In reading order: top to bottom, and left to right in a row.
        let areas: [PressAreaView]

        /// The frame of `area` in the panel, from its top left.
        func frame(_ area: PressAreaView) -> CGRect {
            host.convert(area.bounds, from: area)
        }

        /// What a press at `point` of the panel, from its top left, reaches.
        func hit(_ point: CGPoint) -> NSView? {
            host.hitTest(host.convert(point, to: host.superview))
        }

        /// A press on `view`, and the button let go.
        func press(_ view: NSView) {
            view.mouseDown(with: mouse(.leftMouseDown))
            view.mouseUp(with: mouse(.leftMouseUp))
        }

        /// A press at `point` of the panel: what is under it takes it, if anything does.
        func press(at point: CGPoint) {
            if let view = hit(point) { press(view) }
        }

        private func mouse(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(
                with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
    }

    /// Runs the run loop until `done` holds, for at most three seconds.
    private static func spin(until done: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(3)
        while !done(), Date() < deadline {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
        return done()
    }

    /// A panel for the style given, with the decoration on unless `decorated` says it is not.
    private func rig(
        decorated: Bool = true, wallpaper: WallpaperState = .unavailable,
        background: DecorationBackground = .wallpaper, customColor: DecorationColor? = nil,
        language: String = "en", pickCustomColor: @escaping () -> Void = {}
    ) throws -> Rig {
        _ = NSApplication.shared
        let state = PreviewEditor.state(
            decoration: DecorationStyle(background: background, customColor: customColor),
            decorated: decorated, panel: true, wallpaper: wallpaper)
        let host = NSHostingView(
            rootView: AnyView(
                DecorationPanel(state: state, pickCustomColor: pickCustomColor)
                    .environment(\.locale, Locale(identifier: language))))
        host.frame = CGRect(x: 0, y: 0, width: EditorGeometry.decorationPanelWidth, height: 720)
        let window = NSWindow(
            contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = host
        let wanted = Self.swatchCount + (wallpaper.image == nil ? 0 : 1)
        let found = Self.spin {
            host.layoutSubtreeIfNeeded()
            return PressAreaTests.areas(in: host).count == wanted
        }
        try #require(
            found, "\(PressAreaTests.areas(in: host).count) press areas, \(wanted) wanted")
        #expect(host.isFlipped)
        let areas = PressAreaTests.areas(in: host).sorted {
            let a = host.convert($0.bounds, from: $0)
            let b = host.convert($1.bounds, from: $1)
            return (a.minY, a.minX) < (b.minY, b.minX)
        }
        return Rig(state: state, window: window, host: host, areas: areas)
    }

    /// The areas of the swatches, which are the first sixteen of the sorted areas.
    private func swatchAreas(_ rig: Rig) -> [PressAreaView] {
        Array(rig.areas.prefix(Self.swatchCount))
    }

    // MARK: Where the areas are

    @Test("there is an area for each swatch, and one for the wallpaper when there is a picture")
    func howManyAreas() throws {
        #expect(try rig(wallpaper: .unavailable).areas.count == 16)
        #expect(try rig(wallpaper: .fetching(previous: nil)).areas.count == 16)
        #expect(try rig(wallpaper: .ready(Self.sample)).areas.count == 17)
    }

    @Test("the areas of a row meet, the rows meet, and no gap is left between two swatches")
    func areasMeet() throws {
        let rig = try rig()
        let frames = swatchAreas(rig).map { rig.frame($0) }
        // One group of sixteen: four rows of four.
        let rows = (0..<4).map { Array(frames[$0 * 4..<$0 * 4 + 4]) }

        for row in rows {
            for (index, frame) in row.enumerated() {
                #expect(frame.size == CGSize(width: 62, height: 40), "\(frame)")
                // The padding of 14 less the 6 that the area reaches over the gap.
                #expect(frame.minX == 8 + 62 * CGFloat(index), "\(frame)")
                #expect(frame.minY == row[0].minY, "\(frame)")
            }
        }
        // The next row starts where the one above ends, in the whole grid.
        for row in 1..<4 { #expect(rows[row][0].minY == rows[row - 1][0].maxY) }
        // The last of a full row ends as far from the right edge as the first is from the left.
        #expect(rows[0][3].maxX == EditorGeometry.decorationPanelWidth - 8)
    }

    /// A point in every `step`, from a quarter point inside the edge to a quarter point inside
    /// the other: the edges and the middles of the gaps are in it.
    private static func lattice(_ low: CGFloat, _ high: CGFloat, step: CGFloat) -> [CGFloat] {
        Array(stride(from: low + 0.25, to: high - 0.25, by: step)) + [high - 0.25]
    }

    /// The points of the areas of `rig` that do not reach their own area: a press there goes
    /// to something else, or to nothing. Each is told as the area's index and the point. Every
    /// point that is tried takes the time of a hit test of SwiftUI, a tenth of a millisecond, so
    /// a test that tries many rigs takes a point in every few.
    private func unreached(in rig: Rig, step: CGFloat = 2) -> [(area: Int, point: CGPoint)] {
        var missed: [(area: Int, point: CGPoint)] = []
        for (index, area) in rig.areas.enumerated() {
            let frame = rig.frame(area)
            for y in Self.lattice(frame.minY, frame.maxY, step: step) {
                for x in Self.lattice(frame.minX, frame.maxX, step: step)
                where rig.hit(CGPoint(x: x, y: y)) !== area {
                    missed.append((index, CGPoint(x: x, y: y)))
                }
            }
        }
        return missed
    }

    @Test("every point of every swatch's cell, in the gaps too, is that swatch's area")
    func everyPointIsAnArea() throws {
        let missed = unreached(in: try rig())

        #expect(missed.isEmpty, "\(missed.count) points, from \(String(describing: missed.first))")
    }

    /// Shapes of the screens, as the width over the height: the screen of a laptop, which the
    /// acceptance had, an older one, a wide one, and one that is taller than it is wide, whose
    /// picture reaches over the whole grid.
    private static let wallpaperShapes: [(name: String, ratio: Double)] = [
        ("16:10", 16.0 / 10), ("4:3", 4.0 / 3), ("21:9", 21.0 / 9), ("9:16", 9.0 / 16),
    ]

    @Test("a wallpaper of any shape leaves every point of the cells to the swatches")
    func wallpaperTakesNothingBeyondItsTile() throws {
        for shape in Self.wallpaperShapes {
            // The tile scales the picture to its own size, so what counts is the shape.
            let picture = PreviewEditor.wallpaper(
                width: 640, height: Int((640 / shape.ratio).rounded()))
            // What the picture takes is a band of some points, and not a point: every fifth
            // point finds it.
            let missed = unreached(in: try rig(wallpaper: .ready(picture)), step: 5)

            #expect(
                missed.isEmpty,
                "\(shape.name): \(missed.count) points, from \(String(describing: missed.first))")
        }
    }

    @Test("the points just outside the grid are no area: the margins of the panel and the title")
    func outsideTheGrid() throws {
        let rig = try rig()
        let frames = swatchAreas(rig).map { rig.frame($0) }
        let first = frames[0]
        let last = frames[15]
        let outside: [(String, CGPoint)] = [
            ("left of the first column", CGPoint(x: first.minX - 0.5, y: first.midY)),
            ("right of the last column", CGPoint(x: frames[3].maxX + 0.5, y: first.midY)),
            ("above the first row", CGPoint(x: first.midX, y: first.minY - 0.5)),
            ("under the last row", CGPoint(x: last.midX, y: last.maxY + 0.5)),
        ]
        for (name, point) in outside {
            let hit = rig.hit(point)
            #expect(!(hit is PressAreaView), "\(name): \(String(describing: hit))")
        }
    }

    @Test(
        "a press low in a swatch of the last row chooses it, with the wallpaper of a laptop below")
    func lowInTheLastRow() throws {
        // The shape the acceptance had: the screen of a laptop is 16 to 10.
        let picture = PreviewEditor.wallpaper(width: 640, height: 400)
        let rig = try rig(wallpaper: .ready(picture), background: .solid(.white))

        // From the middle of every swatch of the last row to its lower edge, a point at a time:
        // the lower part is what the wallpaper took.
        for index in 12..<15 {
            let frame = rig.frame(rig.areas[index])
            for y in stride(from: frame.midY, through: frame.maxY - 5, by: 1) {
                rig.state.setDecorationBackground(.solid(.white))
                rig.press(at: CGPoint(x: frame.midX, y: y))
                #expect(
                    rig.state.decorationStyle.background == Self.choices[index],
                    "swatch \(index), \(y - frame.minY) points from its top")
            }
        }
    }

    @Test(
        "a press low in the custom swatch, the last one, asks for a color, with that wallpaper too")
    func lowInTheCustomSwatch() throws {
        var asked = 0
        let picture = PreviewEditor.wallpaper(width: 640, height: 400)
        let rig = try rig(
            wallpaper: .ready(picture), background: .solid(.white),
            pickCustomColor: { asked += 1 })
        let frame = rig.frame(rig.areas[15])

        var presses = 0
        for y in stride(from: frame.midY, through: frame.maxY - 5, by: 1) {
            rig.press(at: CGPoint(x: frame.midX, y: y))
            presses += 1
            #expect(asked == presses, "\(y - frame.minY) points from its top")
        }
    }

    // MARK: What a press chooses

    @Test("a press on a swatch chooses it at once, whichever it is")
    func pressChooses() throws {
        let rig = try rig()
        for (index, area) in swatchAreas(rig).prefix(Self.choices.count).enumerated() {
            rig.state.setDecorationBackground(.wallpaper)
            let frame = rig.frame(area)

            rig.press(at: CGPoint(x: frame.midX, y: frame.midY))

            #expect(rig.state.decorationStyle.background == Self.choices[index], "swatch \(index)")
        }
    }

    @Test("a press on the very edge of a cell, or in a gap, chooses the swatch it belongs to")
    func pressInTheGaps() throws {
        let rig = try rig()
        let areas = swatchAreas(rig)
        let frames = areas.map { rig.frame($0) }
        func chosen(at point: CGPoint) -> DecorationBackground {
            rig.state.setDecorationBackground(.wallpaper)
            rig.press(at: point)
            return rig.state.decorationStyle.background
        }
        // The two sides of the middle of the gap between the first and the second of a row, and
        // between the third and the fourth.
        let first = frames[0]
        let second = frames[1]
        #expect(first.maxX == second.minX)
        #expect(chosen(at: CGPoint(x: first.maxX - 0.25, y: first.midY)) == Self.choices[0])
        #expect(chosen(at: CGPoint(x: second.minX + 0.25, y: first.midY)) == Self.choices[1])
        // The same across the gap between two rows, in the first column of the second and third.
        let upper = frames[4]
        let lower = frames[8]
        #expect(upper.maxY == lower.minY)
        #expect(chosen(at: CGPoint(x: upper.midX, y: upper.maxY - 0.25)) == Self.choices[4])
        #expect(chosen(at: CGPoint(x: upper.midX, y: lower.minY + 0.25)) == Self.choices[8])
        // The corners of a cell, which are in the gaps both ways.
        #expect(chosen(at: CGPoint(x: upper.minX + 0.25, y: upper.minY + 0.25)) == Self.choices[4])
        #expect(chosen(at: CGPoint(x: upper.maxX - 0.25, y: upper.maxY - 0.25)) == Self.choices[4])
    }

    @Test("a press chooses wherever the button is let go: the press is what counts")
    func pressThatSlidesOut() throws {
        let rig = try rig()
        let area = swatchAreas(rig)[8]
        let down = NSEvent.mouseEvent(
            with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        let up = NSEvent.mouseEvent(
            with: .leftMouseUp, location: CGPoint(x: 500, y: 500), modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        rig.state.setDecorationBackground(.wallpaper)

        area.mouseDown(with: down)
        #expect(rig.state.decorationStyle.background == Self.choices[8], "chosen at the press")
        area.mouseUp(with: up)

        #expect(rig.state.decorationStyle.background == Self.choices[8])
    }

    @Test("presses that come one after the other all land, whichever swatch is pressed next")
    func quickPresses() throws {
        let rig = try rig()
        // The first fifteen: the sixteenth is not a choice but a question.
        let areas = Array(swatchAreas(rig).prefix(Self.choices.count))
        var seed: UInt64 = 0x5EED_5EED
        func next(_ bound: Int) -> Int {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((seed >> 33) % UInt64(bound))
        }
        // Back and forth between two, as the acceptance did, and then a random walk over all.
        var order: [Int] = []
        for _ in 0..<150 { order += [8, 9] }
        for _ in 0..<600 { order.append(next(areas.count)) }

        for (step, index) in order.enumerated() {
            let frame = rig.frame(areas[index])
            let point = CGPoint(
                x: frame.minX + 0.5 + CGFloat(next(61)), y: frame.minY + 0.5 + CGFloat(next(39)))
            rig.press(at: point)
            #expect(
                rig.state.decorationStyle.background == Self.choices[index],
                "press \(step) on swatch \(index) at \(point)")
            if rig.state.decorationStyle.background != Self.choices[index] { break }
        }
    }

    @Test("the wallpaper is an area as large as its picture, and a press on it chooses it")
    func wallpaperTile() throws {
        let rig = try rig(wallpaper: .ready(Self.sample), background: .solid(.white))
        let tile = try #require(rig.areas.last)
        let frame = rig.frame(tile)

        #expect(frame == CGRect(x: 14, y: frame.minY, width: 236, height: 64))
        #expect(frame.minY > rig.frame(rig.areas[15]).maxY, "the tile is under the swatches")
        for point in [
            CGPoint(x: frame.minX + 0.5, y: frame.minY + 0.5),
            CGPoint(x: frame.maxX - 0.5, y: frame.maxY - 0.5),
            CGPoint(x: frame.midX, y: frame.midY),
        ] {
            rig.state.setDecorationBackground(.solid(.white))
            rig.press(at: point)
            #expect(rig.state.decorationStyle.background == .wallpaper, "\(point)")
        }
    }

    // MARK: When nothing can be chosen

    @Test("the areas are off while the decoration is off, and a press then chooses nothing")
    func offWhileUndecorated() throws {
        let rig = try rig(decorated: false, background: .solid(.white))
        #expect(Self.spin { rig.areas.allSatisfy { !$0.isEnabled } })

        for area in rig.areas {
            let frame = rig.frame(area)
            rig.press(at: CGPoint(x: frame.midX, y: frame.midY))
        }
        #expect(rig.state.decorationStyle.background == .solid(.white))

        rig.state.setDecorated(true)
        #expect(Self.spin { rig.areas.allSatisfy(\.isEnabled) })
        let frame = rig.frame(rig.areas[8])
        rig.press(at: CGPoint(x: frame.midX, y: frame.midY))
        #expect(rig.state.decorationStyle.background == Self.choices[8])
    }

    @Test("the areas are off while Copy or Save is going on")
    func offWhileBusy() throws {
        let rig = try rig(background: .solid(.white))
        #expect(Self.spin { rig.areas.allSatisfy(\.isEnabled) })

        rig.state.beginExport()
        #expect(Self.spin { rig.areas.allSatisfy { !$0.isEnabled } })
        let frame = rig.frame(rig.areas[8])
        rig.press(at: CGPoint(x: frame.midX, y: frame.midY))

        #expect(rig.state.decorationStyle.background == .solid(.white))
    }

    // MARK: Tooltips and rows

    @Test("the tooltip of a swatch is its name, in the language of the panel")
    func tooltips() throws {
        var seen: [String: [String]] = [:]
        for language in Self.languages {
            let locale = Locale(identifier: language)
            let rig = try rig(wallpaper: .ready(Self.sample), language: language)
            let keys =
                Self.choices.map { "editor.decorate.\($0.name)" } + ["editor.decorate.custom"]
                + ["editor.decorate.wallpaper"]
            for (area, key) in zip(rig.areas, keys) {
                let name = RecentsText.string(key, locale: locale)
                #expect(name != key && !name.isEmpty, "\(language): no text for \(key)")
                #expect(area.toolTip == name, "\(language) \(key)")
                seen[language, default: []].append(name)
            }
        }
        #expect(seen["en"] != seen["zh-Hans"], "the two languages say the same")
    }

    @Test("the custom swatch with a color says which, with its digits, in both languages")
    func customTooltip() throws {
        for (language, text) in [("en", "Custom color #14B8A6"), ("zh-Hans", "自定义颜色 #14B8A6")] {
            let rig = try rig(customColor: .standard, language: language)

            #expect(rig.areas[15].toolTip == text, "\(language)")
        }
    }

    // MARK: The custom color

    @Test("a press on the custom swatch with no color of the user's asks for one, and chooses none")
    func customAsks() throws {
        var asked = 0
        let rig = try rig(background: .solid(.white), pickCustomColor: { asked += 1 })
        let frame = rig.frame(rig.areas[15])

        rig.press(at: CGPoint(x: frame.midX, y: frame.midY))

        #expect(asked == 1)
        #expect(rig.state.decorationStyle.background == .solid(.white))
        #expect(rig.state.decorationStyle.customColor == nil)
    }

    @Test(
        "with a color of the user's, the first press brings it back, and the next asks for another")
    func customBringsItsColorBack() throws {
        var asked = 0
        let color = DecorationColor(20, 184, 166)
        let rig = try rig(
            background: .solid(.white), customColor: color, pickCustomColor: { asked += 1 })
        let frame = rig.frame(rig.areas[15])
        let middle = CGPoint(x: frame.midX, y: frame.midY)

        rig.press(at: middle)
        #expect(rig.state.decorationStyle.background == .custom(color))
        #expect(asked == 0)

        rig.press(at: middle)
        #expect(rig.state.decorationStyle.background == .custom(color))
        #expect(asked == 1)

        // Another background, and the swatch brings the color back without asking.
        let other = rig.frame(rig.areas[3])
        rig.press(at: CGPoint(x: other.midX, y: other.midY))
        #expect(rig.state.decorationStyle.background == Self.choices[3])
        rig.press(at: middle)
        #expect(rig.state.decorationStyle.background == .custom(color))
        #expect(asked == 1)
    }

    @Test("the custom swatch is off while the decoration is off, and while Copy or Save goes on")
    func customOff() throws {
        var asked = 0
        let rig = try rig(decorated: false, pickCustomColor: { asked += 1 })
        let frame = rig.frame(rig.areas[15])
        let middle = CGPoint(x: frame.midX, y: frame.midY)
        #expect(Self.spin { rig.areas.allSatisfy { !$0.isEnabled } })
        rig.press(at: middle)
        #expect(asked == 0)

        rig.state.setDecorated(true)
        rig.state.beginExport()
        #expect(Self.spin { rig.areas.allSatisfy { !$0.isEnabled } })
        rig.press(at: middle)
        #expect(asked == 0)
    }

    @Test("the sixteen cells are one group in four rows of four: no heading between them")
    func oneGroup() {
        #expect(DecorationPanel.cells.count == 16)
        #expect(DecorationPanel.rows(of: DecorationPanel.cells).map(\.count) == [4, 4, 4, 4])
        #expect(
            DecorationPanel.cells.prefix(15)
                == Self.choices.map { DecorationPanel.Cell.background($0) }[...])
        #expect(DecorationPanel.cells.last == .custom)
    }

    @Test("the choices are laid in rows of four, the last with what is left")
    func rowsOfFour() {
        func lengths(_ count: Int) -> [Int] {
            DecorationPanel.rows(of: Array(Self.choices.prefix(count))).map(\.count)
        }

        #expect(lengths(0) == [])
        #expect(lengths(1) == [1])
        #expect(lengths(4) == [4])
        #expect(lengths(5) == [4, 1])
        #expect(lengths(7) == [4, 3])
        #expect(lengths(8) == [4, 4])
        #expect(DecorationPanel.rows(of: Self.choices).flatMap { $0 } == Self.choices)
    }

    // MARK: Which swatch is marked

    /// What the panel of `rig` looks like, a pixel to the point.
    private func picture(of rig: Rig) throws -> RenderedImage {
        let host = rig.host
        let rep = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(host.bounds.width),
                pixelsHigh: Int(host.bounds.height), bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
                bitsPerPixel: 0))
        rep.size = host.bounds.size
        host.cacheDisplay(in: host.bounds, to: rep)
        return RenderedImage(try #require(rep.cgImage))
    }

    /// The swatch `index` in reading order as a rectangle of AppKit's geometry: its own 50 × 30
    /// points, without the half of the gaps that its press area has besides.
    private func swatchRect(_ index: Int, in rig: Rig) -> CGRect {
        let inner = rig.frame(swatchAreas(rig)[index]).insetBy(dx: 6, dy: 5)
        return CGRect(
            x: inner.minX, y: rig.host.bounds.height - inner.maxY, width: inner.width,
            height: inner.height)
    }

    @Test("the ring is on the custom swatch while its color is the background, and on that one")
    func customRing() throws {
        let color = DecorationColor(120, 40, 140)
        let custom = try rig(background: .custom(color))
        let white = try rig(background: .solid(.white), customColor: color)
        let customChosen = try picture(of: custom)
        let whiteChosen = try picture(of: white)

        // A ring is a line two and a half points thick round a swatch: some hundreds of pixels.
        let customSwatch = swatchRect(15, in: custom)
        let whiteSwatch = swatchRect(1, in: custom)
        let sunsetSwatch = swatchRect(10, in: custom)
        #expect(customChosen.differences(from: whiteChosen, in: customSwatch, tolerance: 24) > 100)
        #expect(customChosen.differences(from: whiteChosen, in: whiteSwatch, tolerance: 24) > 100)
        #expect(customChosen.differences(from: whiteChosen, in: sunsetSwatch, tolerance: 24) == 0)
    }
}
