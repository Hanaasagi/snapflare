import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The bar of the editing of a selection in place (M10.5, F-014), drawn in no window: that the
/// pin (M11.4), the ✕ and the ✓ at its end are buttons like the tools, with the same room above
/// and below, and with nothing behind them or round them that the tools do not have, and that
/// each of them does what it is for when it is clicked. How the bar looks as a whole is for its
/// Previews and the L3 steps of F-014 and F-020.
@MainActor
@Suite("QuickEditBar", MainActorWorkload())
struct QuickEditBarTests {
    private func bar() -> QuickEditBar {
        let state = PreviewEditor.state()
        return QuickEditBar(
            state: state, auto: PreviewEditor.auto(for: state),
            onPin: {}, onCancel: {}, onConfirm: {})
    }

    private func rendered(_ scheme: ColorScheme) throws -> RenderedImage {
        try #require(RenderedImage(bar(), colorScheme: scheme))
    }

    /// Whether two pixels are of one color: two renderings are not always the same to the last
    /// bit, and the edge of a line is soft.
    private func same(_ first: RenderedImage.Pixel, _ second: RenderedImage.Pixel) -> Bool {
        abs(Int(first.red) - Int(second.red)) <= 2 && abs(Int(first.green) - Int(second.green)) <= 2
            && abs(Int(first.blue) - Int(second.blue)) <= 2
            && abs(Int(first.alpha) - Int(second.alpha)) <= 2
    }

    /// The columns of the left edge of the cell of each of the three buttons at the end, from the
    /// right edge of the bar: 8 points of padding, the ✓ of 28, a gap of 4, the ✕ of 28, a gap of
    /// 4, the pin of 28. The pin is first.
    private func cells(of image: RenderedImage) -> [Int] {
        [
            image.width - 8 - 28 - 4 - 28 - 4 - 28, image.width - 8 - 28 - 4 - 28,
            image.width - 8 - 28,
        ]
    }

    @Test("the bar is 40 points high, with the three buttons at its end as high as the tools: 24")
    func height() {
        let fitting = NSHostingView(
            rootView: bar().environment(\.locale, Locale(identifier: "en"))
        ).fittingSize

        #expect(fitting.height == 40)
    }

    @Test("above and below the pin, the ✕ and the ✓ nothing is drawn, as above and below the tools")
    func nothingAboveOrBelowTheEnds() throws {
        for scheme in [ColorScheme.light, .dark] {
            let image = try rendered(scheme)
            // The fill of the bar, away from every picture.
            let fill = image.pixel(column: image.width / 2, row: 4)
            let ends = (image.width - 100)..<(image.width - 8)

            // The buttons are in rows 8 to 31 of the 40; the line round the bar is at row 0 and 39.
            for row in [3, 4, 5, 6, 33, 34, 35, 36] {
                for column in ends {
                    #expect(
                        same(image.pixel(column: column, row: row), fill),
                        "\(scheme) at row \(row), column \(column)")
                }
            }
        }
    }

    @Test("behind the pin, the ✕ and the ✓ at rest there is no fill and no frame: only the picture")
    func nothingBehindTheEnds() throws {
        for scheme in [ColorScheme.light, .dark] {
            let image = try rendered(scheme)
            let fill = image.pixel(column: image.width / 2, row: 4)

            for left in cells(of: image) {
                // The edges of the cell of the button, inside its rounded corners.
                for (column, row) in [(1, 12), (1, 20), (1, 28), (26, 12), (26, 20), (26, 28)] {
                    #expect(
                        same(image.pixel(column: left + column, row: row), fill),
                        "\(scheme), cell at \(left), column \(column), row \(row)")
                }
            }
        }
    }

    @Test("only the ✓ has its picture in the accent color, with no fill: the pin is as the ✕ is")
    func confirmIsInTheAccentColor() throws {
        for scheme in [ColorScheme.light, .dark] {
            let image = try rendered(scheme)
            let fill = image.pixel(column: image.width / 2, row: 4)

            /// The color in the cell that is farthest from the fill: the middle of a line.
            func strongest(_ left: Int) -> RenderedImage.Pixel {
                var found = fill
                var farthest = -1
                for row in 8..<32 {
                    for column in left..<(left + 28) {
                        let pixel = image.pixel(column: column, row: row)
                        let distance =
                            abs(Int(pixel.red) - Int(fill.red))
                            + abs(Int(pixel.green) - Int(fill.green))
                            + abs(Int(pixel.blue) - Int(fill.blue))
                        if distance > farthest {
                            found = pixel
                            farthest = distance
                        }
                    }
                }
                return found
            }
            let lefts = cells(of: image)
            let pin = strongest(lefts[0])
            let cancel = strongest(lefts[1])
            let confirm = strongest(lefts[2])

            func apart(_ first: RenderedImage.Pixel, _ second: RenderedImage.Pixel) -> Int {
                abs(Int(first.red) - Int(second.red)) + abs(Int(first.green) - Int(second.green))
                    + abs(Int(first.blue) - Int(second.blue))
            }
            #expect(apart(cancel, confirm) > 60, "\(scheme): \(cancel) and \(confirm)")
            // The pin is of the color of the text, as the ✕ is: nearer to it than to the ✓.
            #expect(apart(pin, confirm) > 60, "\(scheme): \(pin) and \(confirm)")
            #expect(apart(pin, cancel) < apart(pin, confirm), "\(scheme): \(pin) and \(cancel)")
        }
    }

    @Test(
        "the pin, the ✕ and the ✓ are pictures of 18 points in the middle of their cells, as the tools are"
    )
    func picturesInTheMiddle() throws {
        for scheme in [ColorScheme.light, .dark] {
            let image = try rendered(scheme)
            let fill = image.pixel(column: image.width / 2, row: 4)

            for left in cells(of: image) {
                var inside = 0
                var outside: [String] = []
                for row in 8..<32 {
                    for column in left..<(left + 28)
                    where !same(image.pixel(column: column, row: row), fill) {
                        // 18 points in 28 by 24 leave 5 on each side, and 3 above and below.
                        if (left + 4)...(left + 23) ~= column && 10...29 ~= row {
                            inside += 1
                        } else {
                            outside.append("\(column - left),\(row)")
                        }
                    }
                }
                #expect(inside > 12, "\(scheme), cell at \(left) has no picture")
                #expect(outside.isEmpty, "\(scheme), cell at \(left) draws \(outside)")
            }
        }
    }

    @Test("the pin is next to the ✕, with no divider between them")
    func noDividerBetweenThePinAndTheCancel() throws {
        for scheme in [ColorScheme.light, .dark] {
            let image = try rendered(scheme)
            let fill = image.pixel(column: image.width / 2, row: 4)
            let lefts = cells(of: image)

            // The room between the cells is the gap of 4 and nothing else, from the top of the bar
            // to its foot inside the line round it: a divider would take 13 more, with its line.
            #expect(lefts[1] - (lefts[0] + 28) == 4)
            for column in (lefts[0] + 28)..<lefts[1] {
                for row in 2..<38 {
                    #expect(
                        same(image.pixel(column: column, row: row), fill),
                        "\(scheme), column \(column), row \(row)")
                }
            }
        }
    }

    // MARK: What the buttons do

    /// A controller of the editing of a selection, for a bar to tell what the user does.
    private func controller() -> QuickEditController {
        QuickEditController(
            display: DisplayInfo(id: 7, frame: CGRect(x: -1000, y: 50, width: 1000, height: 700)),
            shot: Shot(image: TestImages.redBlue(width: 2000, height: 1400), scale: 2),
            region: CGRect(x: 300, y: 200, width: 400, height: 300),
            visibleFrame: CGRect(x: 0, y: 33, width: 1000, height: 667), memory: nil,
            scheduler: ManualScheduler())
    }

    /// A click, with the events of the system, on the middle of the `index`th of the three buttons
    /// at the end of the bar of `controller` (0 is the pin, 1 the ✕, 2 the ✓), which is in a
    /// window that is out of sight and as large as the bar.
    private func click(_ index: Int, on controller: QuickEditController) throws {
        _ = NSApplication.shared
        let host = NSHostingView(
            rootView: QuickEditBar(controller: controller)
                .environment(\.locale, Locale(identifier: "en")))
        let size = host.fittingSize
        let window = NSWindow(
            contentRect: CGRect(x: -30000, y: -30000, width: size.width, height: size.height),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        for _ in 0..<10 {
            host.layoutSubtreeIfNeeded()
            RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.02))
        }
        // The cell of the pin begins 100 from the right edge, and the others 32 after each.
        let spot = host.convert(
            CGPoint(x: size.width - 100 + 32 * CGFloat(index) + 14, y: size.height / 2), to: nil)

        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try #require(
                NSEvent.mouseEvent(
                    with: type, location: spot, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0,
                    clickCount: 1, pressure: 1))
            NSApp.sendEvent(event)
            for _ in 0..<3 {
                host.layoutSubtreeIfNeeded()
                RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.02))
            }
        }
    }

    @Test("a click on the pin pins the selection, on the ✕ gives it up, and on the ✓ keeps it")
    func theButtonsDoWhatTheyAreFor() throws {
        let selection = CGRect(x: 300, y: 200, width: 400, height: 300)
        let expected: [QuickEditResult] = [
            .pinned(rect: selection, annotations: [], shownAt: selection, watermark: .standard),
            .cancelled,
            .confirmed(rect: selection, annotations: [], watermark: .standard),
        ]
        for (index, result) in expected.enumerated() {
            let editing = controller()
            let box = QuickEditResultBox()
            editing.onFinish = { box.results.append($0) }

            try click(index, on: editing)

            #expect(box.results == [result], "button \(index)")
        }
    }

    @Test("the bar of a controller tells it where the tools are, so that the card is under one")
    func theToolsTellWhereTheyAre() {
        _ = NSApplication.shared
        let editing = controller()
        editing.setBarSize(CGSize(width: 565, height: 40))
        editing.setCardSize(CGSize(width: 300, height: 47))
        // Until the bar has told where the tool that is on has its button, there is no place for a
        // card to be under it.
        #expect(editing.layout.card == nil)

        let host = NSHostingView(
            rootView: QuickEditBar(controller: editing)
                .environment(\.locale, Locale(identifier: "en")))
        let size = host.fittingSize
        let window = NSWindow(
            contentRect: CGRect(x: -30000, y: -30000, width: size.width, height: size.height),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        for _ in 0..<10 {
            host.layoutSubtreeIfNeeded()
            RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.02))
        }

        #expect(editing.layout.card != nil)
    }

    // MARK: Where the pin is

    private func packageRoot(file: StaticString = #filePath) -> URL {
        URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent()  // SnapFlareTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // package root
    }

    @Test("no other bar of the app has a pin button: it is on this bar, a thumbnail and a tile")
    func thePinIsOnThisBarOnly() throws {
        let sources = packageRoot().appendingPathComponent("Sources")
        let files = try #require(
            FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        var using: [String] = []
        for case let file as URL in files where file.pathExtension == "swift" {
            // A button is made with `icon: .pin`; the picture itself is `EditorIcon.pin`, which
            // the file of the pictures has.
            if try String(contentsOf: file, encoding: .utf8).contains("icon: .pin") {
                using.append(file.lastPathComponent)
            }
        }

        #expect(using.contains("QuickEditBar.swift"), "\(using)")
        // The Previews of the buttons show it too, in the file of the buttons. The thumbnail and
        // the tile of the drawer have the pin in the same picture as the bar (F-020); they are not
        // bars.
        #expect(
            Set(using).isSubset(of: [
                "BarButton.swift", "QuickEditBar.swift", "ThumbnailView.swift",
                "DrawerTileContent.swift",
            ]), "\(using)")
    }
}
