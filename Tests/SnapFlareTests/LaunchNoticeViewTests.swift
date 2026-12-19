import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// What the notice shows (F-015): the logo, in the picture that suits the appearance, and the line.
/// Where it is and how it comes are the other suites'; how it looks is for the Previews (L3).
@MainActor
@Suite("LaunchNoticeView")
struct LaunchNoticeViewTests {
    private static let line = "SnapFlare is running"

    private func host(under appearance: NSAppearance.Name) -> NSHostingView<some View> {
        let host = NSHostingView(
            rootView: LaunchNoticeView(text: Self.line)
                .environment(\.colorScheme, appearance == .darkAqua ? .dark : .light))
        host.appearance = NSAppearance(named: appearance)
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        host.layoutSubtreeIfNeeded()
        return host
    }

    /// The luminance, 0 to 1, of each pixel in the box where the logo is, drawn off screen under
    /// `appearance`.
    private func logoPixels(under appearance: NSAppearance.Name) throws -> [Double] {
        let host = host(under: appearance)
        let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        // The picture has a pixel for each point on a 1x display and four on a 2x one.
        let scale = Double(rep.pixelsWide) / Double(host.bounds.width)
        let side = Int(LaunchNoticeView.logoSide * scale)
        let left = Int(16 * scale)
        let top = (rep.pixelsHigh - side) / 2
        var result: [Double] = []
        for row in top..<(top + side) {
            for column in left..<(left + side) {
                let color = try #require(
                    rep.colorAt(x: column, y: row)?.usingColorSpace(.deviceRGB))
                result.append(
                    0.2126 * Double(color.redComponent) + 0.7152 * Double(color.greenComponent)
                        + 0.0722 * Double(color.blueComponent))
            }
        }
        return result
    }

    /// How many points high the ink of the line is when `text` is shown, from the top of its
    /// tallest letters to the foot of its lowest: about the height of one line of letters, and
    /// nearly twice that when the text takes a second line, which the row of the logo is high
    /// enough to hold, so that the size of the notice does not tell.
    private func inkHeight(of text: String, hint: String? = nil) throws -> Double {
        let host = NSHostingView(rootView: LaunchNoticeView(text: text, hint: hint))
        host.appearance = NSAppearance(named: .aqua)
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        host.layoutSubtreeIfNeeded()
        let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)

        // The columns between the logo and the edge, and the rows of the one line.
        let scale = Double(rep.pixelsWide) / Double(host.bounds.width)
        let left = Int((16 + LaunchNoticeView.logoSide + 12 + 4) * scale)
        let right = rep.pixelsWide - Int(26 * scale)
        let top = Int(14 * scale)
        let bottom = rep.pixelsHigh - Int(14 * scale)
        var luminances: [[Double]] = []
        for row in top..<bottom {
            var line: [Double] = []
            for column in left..<right {
                let color = try #require(
                    rep.colorAt(x: column, y: row)?.usingColorSpace(.deviceRGB))
                line.append(
                    0.2126 * Double(color.redComponent) + 0.7152 * Double(color.greenComponent)
                        + 0.0722 * Double(color.blueComponent))
            }
            luminances.append(line)
        }
        let ground = luminances.flatMap { $0 }.sorted()[luminances.count * (right - left) / 2]
        let inked = luminances.indices.filter { row in
            luminances[row].contains { abs($0 - ground) > 0.25 }
        }
        let first = try #require(inked.first)
        let last = try #require(inked.last)
        return Double(last - first + 1) / scale
    }

    @Test("a line that is too long is cut short on its one line, and does not take a second")
    func longLineStaysOnOneLine() throws {
        let short = try inkHeight(of: Self.line)
        let long = try inkHeight(of: String(repeating: "SnapFlare is running. ", count: 30))

        #expect(short > 8)
        #expect(long <= short + 2, "\(long) points against \(short)")
    }

    @Test("it is one line and a logo, and not larger than a screen")
    func size() {
        let size = host(under: .aqua).fittingSize

        #expect(size.height >= LaunchNoticeView.logoSide)
        #expect(size.height < 120)
        #expect(size.width > LaunchNoticeView.logoSide * 2)
        #expect(size.width < LaunchNoticeView.maxTextWidth + 200)
    }

    private static let hint = "Quit it first, then open SnapFlare again."

    @Test("a hint is a second, smaller line under the first")
    func hintIsASecondLine() throws {
        let plain = try inkHeight(of: Self.line)
        let withHint = try inkHeight(of: Self.line, hint: Self.hint)

        #expect(withHint > plain + 10, "\(withHint) points against \(plain)")
    }

    @Test("a hint that is too long is cut short on its one line, and does not take a third")
    func longHintStaysOnOneLine() throws {
        let short = try inkHeight(of: Self.line, hint: Self.hint)
        let long = try inkHeight(
            of: Self.line, hint: String(repeating: "Quit it first. ", count: 30))

        #expect(long <= short + 2, "\(long) points against \(short)")
    }

    @Test("with a hint it is still not larger than a screen, and not lower than its logo")
    func sizeWithHint() {
        let host = NSHostingView(rootView: LaunchNoticeView(text: Self.line, hint: Self.hint))
        let size = host.fittingSize

        #expect(size.height >= LaunchNoticeView.logoSide)
        #expect(size.height < 120)
        #expect(size.width < LaunchNoticeView.maxTextWidth + 200)
    }

    /// How far the darkest pixel of `pixels` is under the ground of the box, which is the middle
    /// one of them (the lines are a small part of the box).
    private func darkness(of pixels: [Double]) -> Double {
        (pixels.sorted()[pixels.count / 2]) - (pixels.min() ?? 1)
    }

    /// How far the lightest pixel of `pixels` is over the ground of the box.
    private func lightness(of pixels: [Double]) -> Double {
        (pixels.max() ?? 0) - (pixels.sorted()[pixels.count / 2])
    }

    @Test(
        "in the light appearance the logo is drawn in dark lines, which stand out from the ground")
    func darkLogoInTheLightAppearance() throws {
        let pixels = try logoPixels(under: .aqua)

        #expect(darkness(of: pixels) > 0.25, "\(darkness(of: pixels))")
        #expect(lightness(of: pixels) < 0.15, "\(lightness(of: pixels))")
    }

    @Test(
        "in the dark appearance the logo is drawn in light lines, which stand out from the ground")
    func lightLogoInTheDarkAppearance() throws {
        let pixels = try logoPixels(under: .darkAqua)

        #expect(lightness(of: pixels) > 0.25, "\(lightness(of: pixels))")
        #expect(darkness(of: pixels) < 0.15, "\(darkness(of: pixels))")
    }
}
