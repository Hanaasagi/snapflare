import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// What the alert with the icon in the middle shows: the icon at the top, in the middle, with the
/// words and the buttons under it, in the middle as well. How it looks otherwise (the material,
/// the buttons' fill) is for the Previews (L3), and the click is for L4.
@MainActor
@Suite("IconAlertView")
struct IconAlertViewTests {
    /// The first line is short and is followed by an empty line, so that it is a band of ink of its
    /// own: a line that is as wide as the card says nothing of where its words are put.
    private static let permission = CaptureAlert.Content(
        title: "Screen Recording needed",
        message:
            "Short.\n\nSnapFlare needs Screen Recording to capture the screen. What it captures stays on this Mac.",
        buttons: ["Open System Settings…", "Cancel"], centersIcon: true)

    /// A solid magenta square: nothing else on the alert is that color, so where it is drawn is
    /// where the icon is.
    static func icon() -> NSImage {
        NSImage(size: NSSize(width: 128, height: 128), flipped: false) { rect in
            NSColor(srgbRed: 1, green: 0, blue: 1, alpha: 1).setFill()
            rect.fill()
            return true
        }
    }

    /// The alert as it is drawn off screen, in the light appearance.
    private struct Shown {
        let image: RenderedImage
        let size: CGSize
        let scale: Double

        /// A row of pixels, as points from the top.
        func points(_ pixels: Int) -> Double { Double(pixels) / scale }

        /// The box, in points from the top left, of the pixels that are magenta.
        func iconBox() -> CGRect? {
            var minX = Int.max
            var maxX = -1
            var minY = Int.max
            var maxY = -1
            for row in 0..<image.height {
                for column in 0..<image.width {
                    let pixel = image.pixel(column: column, row: row)
                    guard pixel.alpha == 255, pixel.red > 200, pixel.green < 80, pixel.blue > 200
                    else { continue }
                    minX = min(minX, column)
                    maxX = max(maxX, column)
                    minY = min(minY, row)
                    maxY = max(maxY, row)
                }
            }
            guard maxX >= 0 else { return nil }
            return CGRect(
                x: points(minX), y: points(minY), width: points(maxX + 1 - minX),
                height: points(maxY + 1 - minY))
        }

        /// The columns, in points, that dark ink is in, within the rows `rows` (points from the
        /// top): from the first to the last.
        func inkColumns(rows: Range<Double>) -> ClosedRange<Double> {
            var first = Int.max
            var last = -1
            let from = Int((rows.lowerBound * scale).rounded(.down))
            let to = min(image.height, Int((rows.upperBound * scale).rounded(.up)))
            for row in from..<to {
                for column in 0..<image.width where image.pixel(column: column, row: row).isDark {
                    first = min(first, column)
                    last = max(last, column)
                }
            }
            guard last >= 0 else { return 0...0 }
            return points(first)...points(last + 1)
        }

        /// The bands of dark ink under `top` points, from the top: each is a line or a few lines
        /// that have no empty row between them, as the horizontal extent of its ink, and the rows
        /// that it is in.
        func inkBands(under top: Double) -> [(columns: ClosedRange<Double>, rows: Range<Double>)] {
            var bands: [(columns: ClosedRange<Double>, rows: Range<Double>)] = []
            var first: Int?
            var minColumn = Int.max
            var maxColumn = -1
            func close(at row: Int) {
                guard let begun = first else { return }
                bands.append(
                    (
                        columns: points(minColumn)...points(maxColumn + 1),
                        rows: points(begun)..<points(row)
                    ))
                first = nil
                minColumn = .max
                maxColumn = -1
            }
            for row in Int((top * scale).rounded(.up))..<image.height {
                var inked = false
                for column in 0..<image.width where image.pixel(column: column, row: row).isDark {
                    inked = true
                    minColumn = min(minColumn, column)
                    maxColumn = max(maxColumn, column)
                }
                if inked {
                    if first == nil { first = row }
                } else {
                    close(at: row)
                }
            }
            close(at: image.height)
            return bands
        }
    }

    private func host(_ content: CaptureAlert.Content) -> NSHostingView<AnyView> {
        let host = NSHostingView(
            rootView: AnyView(
                IconAlertView(content: content, icon: Self.icon())
                    .environment(\.colorScheme, .light)))
        host.appearance = NSAppearance(named: .aqua)
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        host.layoutSubtreeIfNeeded()
        return host
    }

    private func shown(_ content: CaptureAlert.Content) throws -> Shown {
        let host = host(content)
        let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let image = try #require(rep.cgImage)
        return Shown(
            image: RenderedImage(image), size: host.bounds.size,
            scale: Double(rep.pixelsWide) / Double(host.bounds.width))
    }

    @Test("the icon is at the top, in the middle, as large as the system's is")
    func iconAtTheTopInTheMiddle() throws {
        let shown = try shown(Self.permission)

        let box = try #require(shown.iconBox(), "the icon is not drawn")
        #expect(abs(box.midX - shown.size.width / 2) <= 1, "the icon is at \(box)")
        #expect(box.minY < 40, "the icon is at \(box)")
        // 64 points, which is the icon of a system alert: every alert of the app shows it as large.
        #expect(abs(box.width - 64) <= 1)
        #expect(abs(box.height - 64) <= 1)
    }

    @Test("the title and the words are under the icon, and in the middle too")
    func wordsInTheMiddle() throws {
        let shown = try shown(Self.permission)
        let icon = try #require(shown.iconBox())

        let bands = shown.inkBands(under: icon.maxY)

        // The title, the short line, and the paragraph; the button that is not the default one
        // has dark words too, which is the last.
        #expect(bands.count >= 3, "\(bands)")
        for band in bands.prefix(2) {
            let middle = (band.columns.lowerBound + band.columns.upperBound) / 2
            #expect(abs(middle - shown.size.width / 2) <= 1.5, "a band of ink is at \(band)")
        }
        #expect(bands[0].rows.lowerBound > icon.maxY)
    }

    @Test("a title of two lines is in the middle line by line: the short first line is too")
    func titleOfTwoLines() throws {
        let content = CaptureAlert.Content(
            title: "Short\nA much longer second line of the title",
            message: "Words.", buttons: ["OK"], centersIcon: true)
        let shown = try shown(content)
        let icon = try #require(shown.iconBox())

        let title = try #require(shown.inkBands(under: icon.maxY).first)

        // The top of the band is the first line: the second begins a line height lower.
        let first = shown.inkColumns(rows: title.rows.lowerBound..<(title.rows.lowerBound + 9))
        let middle = (first.lowerBound + first.upperBound) / 2
        #expect(abs(middle - shown.size.width / 2) <= 1.5, "the first line is at \(first)")
        #expect(first.upperBound - first.lowerBound < 80, "the first line is at \(first)")
    }

    @Test("it is as wide as it says, so that the buttons are the width of the words")
    func width() {
        #expect(host(Self.permission).fittingSize.width == IconAlertView.width)
    }

    @Test("a longer text makes a higher alert: it is not cut short")
    func longText() {
        let long = CaptureAlert.Content(
            title: Self.permission.title,
            message: Array(repeating: "A sentence of the text, one of many.", count: 40)
                .joined(separator: " "),
            buttons: Self.permission.buttons, centersIcon: true)

        #expect(host(long).fittingSize.height > host(Self.permission).fittingSize.height + 200)
    }

    @Test("every button is there, one under the other, 28 points high with 8 between them")
    func buttonsAreThere() {
        func content(_ buttons: [String]) -> CaptureAlert.Content {
            CaptureAlert.Content(
                title: "T", message: "M", buttons: buttons, centersIcon: true)
        }

        let one = host(content(["One"])).fittingSize.height
        let two = host(content(["One", "Two"])).fittingSize.height
        let three = host(content(["One", "Two", "Three"])).fittingSize.height

        #expect(two - one == 36)
        #expect(three - two == 36)
    }

    // MARK: Keys

    /// A key press, as the window gets it.
    static func key(_ code: UInt16, characters: String, in window: NSWindow) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: characters,
            charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!
    }

    private func window(
        for content: CaptureAlert.Content, onChoose: @escaping (Int) -> Void
    ) -> NSWindow {
        let window = NSWindow(
            contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: true)
        let host = NSHostingView(
            rootView: IconAlertView(content: content, icon: Self.icon(), onChoose: onChoose))
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        return window
    }

    @Test("Return presses the first button, and Escape the last one")
    func returnAndEscape() {
        var chosen: [Int] = []
        let window = window(for: Self.permission) { chosen.append($0) }

        #expect(window.performKeyEquivalent(with: Self.key(36, characters: "\r", in: window)))
        #expect(window.performKeyEquivalent(with: Self.key(53, characters: "\u{1b}", in: window)))

        #expect(chosen == [0, 1])
    }

    @Test("with one button, Return presses it and Escape presses nothing")
    func oneButton() {
        var chosen: [Int] = []
        let single = CaptureAlert.Content(
            title: "T", message: "M", buttons: ["OK"], centersIcon: true)
        let window = window(for: single) { chosen.append($0) }

        _ = window.performKeyEquivalent(with: Self.key(53, characters: "\u{1b}", in: window))
        #expect(chosen.isEmpty)
        #expect(window.performKeyEquivalent(with: Self.key(36, characters: "\r", in: window)))

        #expect(chosen == [0])
    }
}
