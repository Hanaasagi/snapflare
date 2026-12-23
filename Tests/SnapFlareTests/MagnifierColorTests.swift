import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("MagnifierColor")
struct MagnifierColorTests {
    // MARK: - MagnifierColor init

    @Test("a sRGB color gives the expected r/g/b values")
    func fromSRGB() {
        let cgColor = CGColor(
            colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [0.2, 0.4, 0.8, 1])!
        let color = MagnifierColor(cgColor)
        #expect(color != nil)
        #expect(color?.r == Int((0.2 * 255).rounded()))  // 51
        #expect(color?.g == Int((0.4 * 255).rounded()))  // 102
        #expect(color?.b == Int((0.8 * 255).rounded()))  // 204
    }

    @Test("black gives r=0 g=0 b=0")
    func fromBlack() {
        let color = MagnifierColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        #expect(color?.r == 0)
        #expect(color?.g == 0)
        #expect(color?.b == 0)
    }

    @Test("white gives r=255 g=255 b=255")
    func fromWhite() {
        let color = MagnifierColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        #expect(color?.r == 255)
        #expect(color?.g == 255)
        #expect(color?.b == 255)
    }

    // MARK: - Hex output

    // Use sRGB explicitly so that the components survive the colorspace conversion unchanged.
    private func sRGB(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGColor {
        CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [r, g, b, 1])!
    }

    @Test("hex string is uppercase #RRGGBB")
    func hexFormat() {
        let color = MagnifierColor(sRGB(0.2, 0.4, 0.8))!
        // 0.2×255=51=0x33, 0.4×255=102=0x66, 0.8×255=204=0xCC
        #expect(color.hex == "#3366CC")
    }

    @Test("hex string for black is #000000")
    func hexBlack() {
        #expect(MagnifierColor(sRGB(0, 0, 0))?.hex == "#000000")
    }

    @Test("hex string for white is #FFFFFF")
    func hexWhite() {
        #expect(MagnifierColor(sRGB(1, 1, 1))?.hex == "#FFFFFF")
    }

    // MARK: - RGB output

    @Test("rgb string is R, G, B without prefix (abbreviated for display)")
    func rgbFormat() {
        let color = MagnifierColor(sRGB(0.2, 0.4, 0.8))!
        #expect(color.rgb == "51, 102, 204")
    }

    @Test("rgbFull is rgb(R, G, B) canonical format for clipboard")
    func rgbFullFormat() {
        let color = MagnifierColor(sRGB(0.2, 0.4, 0.8))!
        #expect(color.rgbFull == "rgb(51, 102, 204)")
    }

    @Test("clipboardString(.rgb) returns canonical rgb(R, G, B)")
    func clipboardStringRGB() {
        let color = MagnifierColor(sRGB(1, 0, 0))!
        #expect(color.clipboardString(for: .rgb) == "rgb(255, 0, 0)")
    }

    @Test("clipboardString(.hex) returns #RRGGBB same as string")
    func clipboardStringHex() {
        let color = MagnifierColor(sRGB(1, 0, 0))!
        #expect(color.clipboardString(for: .hex) == "#FF0000")
        #expect(color.clipboardString(for: .hex) == color.string(for: .hex))
    }

    // MARK: - string(for:)

    @Test("string(for: .hex) returns the hex string")
    func stringHex() {
        let color = MagnifierColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))!
        #expect(color.string(for: .hex) == color.hex)
    }

    @Test("string(for: .rgb) returns the rgb string")
    func stringRGB() {
        let color = MagnifierColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))!
        #expect(color.string(for: .rgb) == color.rgb)
    }

    // MARK: - MagnifierColorFormat

    @Test("hex.next is rgb and rgb.next is hex")
    func formatCycle() {
        #expect(MagnifierColorFormat.hex.next == .rgb)
        #expect(MagnifierColorFormat.rgb.next == .hex)
    }

    @Test("abbreviations are HEX and RGB")
    func abbreviations() {
        #expect(MagnifierColorFormat.hex.abbreviation == "HEX")
        #expect(MagnifierColorFormat.rgb.abbreviation == "RGB")
    }
}
