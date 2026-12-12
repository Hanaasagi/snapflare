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

    /// What each swatch chooses, in reading order: the plain ones, then the gradients.
    private static let choices: [DecorationBackground] =
        [.transparent] + DecorationSolid.allCases.map { .solid($0) }
        + DecorationGradient.allCases.map { .gradient($0) }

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
        background: DecorationBackground = .wallpaper, language: String = "en"
    ) throws -> Rig {
        _ = NSApplication.shared
        let state = PreviewEditor.state(
            decoration: DecorationStyle(background: background), decorated: decorated, panel: true,
            wallpaper: wallpaper)
        let host = NSHostingView(
            rootView: AnyView(
                DecorationPanel(state: state).environment(\.locale, Locale(identifier: language))))
        host.frame = CGRect(x: 0, y: 0, width: EditorGeometry.decorationPanelWidth, height: 720)
        let window = NSWindow(
            contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = host
        let wanted = Self.choices.count + (wallpaper.image == nil ? 0 : 1)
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

    /// The areas of the swatches, which are the first fifteen less one of the sorted areas.
    private func swatchAreas(_ rig: Rig) -> [PressAreaView] {
        Array(rig.areas.prefix(Self.choices.count))
    }

    // MARK: Where the areas are

    @Test("there is an area for each swatch, and one for the wallpaper when there is a picture")
    func howManyAreas() throws {
        #expect(try rig(wallpaper: .unavailable).areas.count == 15)
        #expect(try rig(wallpaper: .fetching(previous: nil)).areas.count == 15)
        #expect(try rig(wallpaper: .ready(Self.sample)).areas.count == 16)
    }

    @Test("the areas of a row meet, the rows meet, and no gap is left between two swatches")
    func areasMeet() throws {
        let rig = try rig()
        let frames = swatchAreas(rig).map { rig.frame($0) }
        // The plain ones are a row of four and a row of three, the gradients two rows of four.
        let rows = [
            Array(frames[0..<4]), Array(frames[4..<7]), Array(frames[7..<11]),
            Array(frames[11..<15]),
        ]

        for row in rows {
            for (index, frame) in row.enumerated() {
                #expect(frame.size == CGSize(width: 62, height: 40), "\(frame)")
                // The padding of 14 less the 6 that the area reaches over the gap.
                #expect(frame.minX == 8 + 62 * CGFloat(index), "\(frame)")
                #expect(frame.minY == row[0].minY, "\(frame)")
            }
        }
        // Within a group the next row starts where the one above ends.
        #expect(rows[1][0].minY == rows[0][0].maxY)
        #expect(rows[3][0].minY == rows[2][0].maxY)
        // The last of a full row ends as far from the right edge as the first is from the left.
        #expect(rows[0][3].maxX == EditorGeometry.decorationPanelWidth - 8)
    }

    @Test("every point of every swatch's cell, in the gaps too, is that swatch's area")
    func everyPointIsAnArea() throws {
        let rig = try rig()
        /// A point in every two, from a quarter point inside the edge to a quarter point inside
        /// the other: the edges and the middles of the gaps are in it.
        func lattice(_ low: CGFloat, _ high: CGFloat) -> [CGFloat] {
            Array(stride(from: low + 0.25, to: high - 0.25, by: 2)) + [high - 0.25]
        }
        for (index, area) in swatchAreas(rig).enumerated() {
            let frame = rig.frame(area)
            var missed: [CGPoint] = []
            for y in lattice(frame.minY, frame.maxY) {
                for x in lattice(frame.minX, frame.maxX)
                where rig.hit(CGPoint(x: x, y: y)) !== area {
                    missed.append(CGPoint(x: x, y: y))
                }
            }
            #expect(
                missed.isEmpty, "swatch \(index): \(missed.count) points, from \(missed.first!)")
        }
    }

    @Test("the points just outside the grid are no area: the margins of the panel and the titles")
    func outsideTheGrid() throws {
        let rig = try rig()
        let frames = swatchAreas(rig).map { rig.frame($0) }
        let first = frames[0]
        let lastGradientRow = frames[14]
        let lastPlainRow = frames[6]
        let outside: [(String, CGPoint)] = [
            ("left of the first column", CGPoint(x: first.minX - 0.5, y: first.midY)),
            ("right of the last column", CGPoint(x: frames[3].maxX + 0.5, y: first.midY)),
            ("above the first row", CGPoint(x: first.midX, y: first.minY - 0.5)),
            ("under the last row", CGPoint(x: lastGradientRow.midX, y: lastGradientRow.maxY + 0.5)),
            ("between the groups", CGPoint(x: first.midX, y: lastPlainRow.maxY + 2)),
            ("the empty end of the short row", CGPoint(x: frames[3].midX, y: frames[4].midY)),
        ]
        for (name, point) in outside {
            let hit = rig.hit(point)
            #expect(!(hit is PressAreaView), "\(name): \(String(describing: hit))")
        }
    }

    // MARK: What a press chooses

    @Test("a press on a swatch chooses it at once, whichever it is")
    func pressChooses() throws {
        let rig = try rig()
        for (index, area) in swatchAreas(rig).enumerated() {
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
        // The same across the gap between two rows, in the first column of the gradients.
        let upper = frames[7]
        let lower = frames[11]
        #expect(upper.maxY == lower.minY)
        #expect(chosen(at: CGPoint(x: upper.midX, y: upper.maxY - 0.25)) == Self.choices[7])
        #expect(chosen(at: CGPoint(x: upper.midX, y: lower.minY + 0.25)) == Self.choices[11])
        // The corners of a cell, which are in the gaps both ways.
        #expect(chosen(at: CGPoint(x: upper.minX + 0.25, y: upper.minY + 0.25)) == Self.choices[7])
        #expect(chosen(at: CGPoint(x: upper.maxX - 0.25, y: upper.maxY - 0.25)) == Self.choices[7])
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
        let areas = swatchAreas(rig)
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
        #expect(frame.minY > rig.frame(rig.areas[14]).maxY, "the tile is under the swatches")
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
            let names =
                Self.choices.map { "editor.decorate.\($0.name)" } + ["editor.decorate.wallpaper"]
            for (area, key) in zip(rig.areas, names) {
                let name = RecentsText.string(key, locale: locale)
                #expect(name != key && !name.isEmpty, "\(language): no text for \(key)")
                #expect(area.toolTip == name, "\(language) \(key)")
                seen[language, default: []].append(name)
            }
        }
        #expect(seen["en"] != seen["zh-Hans"], "the two languages say the same")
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
}
