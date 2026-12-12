import AppKit
import Testing

@testable import SnapFlare

/// How a color that the color panel gives becomes the color of a custom background (F-005, M10.3,
/// after the acceptance). The panel itself is not shown here: it needs a screen, and the L4 steps
/// of F-005 cover it. What is tried is the way from the panel's `NSColor` to the eight-bit color
/// that is stored and drawn, and back.
@Suite("CustomColorPicker")
struct CustomColorPickerTests {
    @Test("a color of sRGB is the nearest eight-bit color, and alpha is not part of it")
    func fromSRGB() {
        let color = NSColor(srgbRed: 0.2, green: 0.4, blue: 0.6, alpha: 1)
        #expect(DecorationColor(nsColor: color) == DecorationColor(51, 102, 153))
        let faint = NSColor(srgbRed: 0.2, green: 0.4, blue: 0.6, alpha: 0.3)
        #expect(DecorationColor(nsColor: faint) == DecorationColor(51, 102, 153))
        #expect(DecorationColor(nsColor: .black) == DecorationColor(0, 0, 0))
        #expect(DecorationColor(nsColor: .white) == DecorationColor(255, 255, 255))
    }

    @Test("a color of another space is the same color in sRGB, with what sRGB lacks cut off")
    func fromAnotherSpace() {
        // The reddest red of Display P3 is further out than sRGB goes: the nearest end of sRGB.
        let outside = NSColor(displayP3Red: 1, green: 0, blue: 0, alpha: 1)
        #expect(DecorationColor(nsColor: outside) == DecorationColor(255, 0, 0))
        // A color that both have is the same number in either.
        let gray = NSColor(displayP3Red: 0.5, green: 0.5, blue: 0.5, alpha: 1)
        let converted = DecorationColor(nsColor: gray)
        #expect(converted != nil)
        #expect(converted?.red == converted?.green && converted?.green == converted?.blue)
        #expect(abs(Int(converted?.red ?? 0) - 128) <= 2)
        // A gray that is not made of red, green and blue is red, green and blue all the same.
        let white = NSColor(white: 0.5, alpha: 1)
        let mid = DecorationColor(nsColor: white)
        #expect(mid?.red == mid?.green && mid?.green == mid?.blue)
    }

    @Test("a color that is a picture and not a color is none")
    func pattern() {
        let picture = NSImage(size: NSSize(width: 2, height: 2))
        #expect(DecorationColor(nsColor: NSColor(patternImage: picture)) == nil)
    }

    @Test("a color that the panel is given comes back from it as the same color, all 256 of each")
    func roundTrip() {
        for value in 0...255 {
            let color = DecorationColor(value, 255 - value, (value * 7) % 256)
            #expect(DecorationColor(nsColor: color.nsColor) == color, "\(value)")
        }
        #expect(DecorationColor.standard.nsColor.alphaComponent == 1)
    }
}
