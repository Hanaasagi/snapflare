import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("MosaicPicture")
struct MosaicPictureTests {
    private func make(
        _ image: CGImage, _ effect: MosaicEffect, _ strength: MosaicStrength, scale: CGFloat
    ) throws -> CGImage {
        try #require(
            MosaicPicture.make(from: image, effect: effect, strength: strength, scale: scale))
    }

    private func near(_ value: UInt8, _ expected: Int, by tolerance: Int = 2) -> Bool {
        abs(Int(value) - expected) <= tolerance
    }

    // MARK: The sizes

    @Test("a block is its points times the scale, rounded, and at least one pixel")
    func blockPixels() {
        func blocks(_ scale: CGFloat) -> [Int] {
            MosaicStrength.allCases.map { MosaicPicture.blockPixels(of: $0, scale: scale) }
        }
        #expect(blocks(1) == [8, 12, 20])
        #expect(blocks(2) == [16, 24, 40])
        #expect(blocks(1.5) == [12, 18, 30])
        // Not a whole number of pixels: 10.4, 15.6 and 26 are rounded, not cut off.
        #expect(blocks(1.3) == [10, 16, 26])
        #expect(blocks(0.01) == [1, 1, 1])
    }

    @Test("a blur is shrunk until it is about five pixels wide, and is blurred over an odd width")
    func blurSizes() {
        func radii(_ scale: CGFloat) -> [Int] {
            MosaicStrength.allCases.map { MosaicPicture.radiusPixels(of: $0, scale: scale) }
        }
        func factors(_ scale: CGFloat) -> [Int] {
            radii(scale).map { MosaicPicture.shrinkFactor(radiusPixels: $0) }
        }
        func kernels(_ scale: CGFloat) -> [Int] {
            radii(scale).map {
                MosaicPicture.kernelWidth(
                    radiusPixels: $0, factor: MosaicPicture.shrinkFactor(radiusPixels: $0))
            }
        }
        #expect(radii(1) == [10, 16, 28])
        #expect(radii(2) == [20, 32, 56])
        // Not a whole number of pixels: 13, 20.8 and 36.4 are rounded, not cut off.
        #expect(radii(1.3) == [13, 21, 36])
        #expect(factors(1) == [2, 3, 5])
        #expect(factors(2) == [4, 6, 11])
        #expect(kernels(1) == [11, 11, 13])
        #expect(kernels(2) == [11, 11, 11])
        // The least: a radius of a pixel is not shrunk, and is blurred over three pixels.
        #expect(MosaicPicture.radiusPixels(of: .weak, scale: 0.01) == 1)
        #expect(MosaicPicture.shrinkFactor(radiusPixels: 1) == 1)
        #expect(MosaicPicture.kernelWidth(radiusPixels: 1, factor: 1) == 3)
    }

    @Test("the blocks stay blocks when the picture is drawn big again, and the blur stays smooth")
    func interpolation() {
        #expect(MosaicPicture.interpolation(for: .pixelate) == .none)
        #expect(MosaicPicture.interpolation(for: .blur) == .high)
    }

    @Test("each effect has the size of its own picture")
    func sizes() throws {
        let image = TestImages.flat(width: 301, height: 203, red: 0.2, green: 0.4, blue: 0.6)
        for scale in [1, 2] as [CGFloat] {
            for strength in MosaicStrength.allCases {
                let side = MosaicPicture.blockPixels(of: strength, scale: scale)
                let blocks = try make(image, .pixelate, strength, scale: scale)
                #expect(blocks.width == (301 + side - 1) / side, "\(strength) at \(scale)")
                #expect(blocks.height == (203 + side - 1) / side, "\(strength) at \(scale)")

                let radius = MosaicPicture.radiusPixels(of: strength, scale: scale)
                let factor = MosaicPicture.shrinkFactor(radiusPixels: radius)
                let blur = try make(image, .blur, strength, scale: scale)
                #expect(blur.width == (301 + factor - 1) / factor, "\(strength) at \(scale)")
                #expect(blur.height == (203 + factor - 1) / factor, "\(strength) at \(scale)")
            }
        }
    }

    // MARK: Pixelate

    @Test("a picture has a pixel for each block, and one more for what is left over")
    func pixelatedGrid() throws {
        for (width, height) in [(240, 120), (241, 121), (5, 3), (1, 1), (239, 2234)] {
            let image = TestImages.flat(
                width: width, height: height, red: 0.2, green: 0.4, blue: 0.6)
            for scale in [1, 2] as [CGFloat] {
                for strength in MosaicStrength.allCases {
                    let side = MosaicPicture.blockPixels(of: strength, scale: scale)
                    let result = try make(image, .pixelate, strength, scale: scale)
                    #expect(result.width == (width + side - 1) / side, "\(width) × \(height)")
                    #expect(result.height == (height + side - 1) / side, "\(width) × \(height)")
                }
            }
        }
    }

    @Test("the pixel of a block is its color, where the block is: not flipped, not shifted")
    func pixelatedColors() throws {
        // 10 × 5 blocks of 24 pixels, each of a color of its own.
        let image = TestImages.drawn(width: 240, height: 120) { context in
            for column in 0..<10 {
                for row in 0..<5 {
                    context.setFillColor(
                        red: CGFloat(column) / 10, green: CGFloat(row) / 5, blue: 0.5, alpha: 1)
                    context.fill(CGRect(x: column * 24, y: row * 24, width: 24, height: 24))
                }
            }
        }
        let result = RenderedImage(try make(image, .pixelate, .medium, scale: 2))
        #expect(result.width == 10)
        #expect(result.height == 5)
        for column in 0..<10 {
            for row in 0..<5 {
                let pixel = result.pixel(column: column, row: row)
                #expect(near(pixel.red, column * 255 / 10), "block \(column), \(row)")
                #expect(near(pixel.green, row * 255 / 5), "block \(column), \(row)")
                #expect(near(pixel.blue, 128), "block \(column), \(row)")
                #expect(pixel.alpha == 255)
            }
        }
    }

    @Test("a block that is half one color and half another is the average of the two")
    func pixelatedAverage() throws {
        // One block of 24 pixels.
        let blackAndWhite = TestImages.drawn(width: 24, height: 24) { context in
            context.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 24, height: 24))
            context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
            context.fill(CGRect(x: 12, y: 0, width: 12, height: 24))
        }
        let gray = RenderedImage(try make(blackAndWhite, .pixelate, .medium, scale: 2)).pixel(
            column: 0, row: 0)
        #expect(near(gray.red, 128, by: 8) && near(gray.green, 128, by: 8))
        #expect(near(gray.blue, 128, by: 8))

        let redAndBlue = TestImages.redBlue(width: 24, height: 24)
        let purple = RenderedImage(try make(redAndBlue, .pixelate, .medium, scale: 2)).pixel(
            column: 0, row: 0)
        #expect(near(purple.red, 128, by: 8) && near(purple.blue, 128, by: 8))
        #expect(near(purple.green, 0, by: 8))
        #expect(purple.alpha == 255)
    }

    @Test("a picture smaller than a block is one block, of the average color")
    func pixelatedSmallPicture() throws {
        let image = TestImages.redBlue(width: 6, height: 4)
        let result = try make(image, .pixelate, .strong, scale: 2)
        #expect(result.width == 1)
        #expect(result.height == 1)
        let pixel = RenderedImage(result).pixel(column: 0, row: 0)
        #expect(near(pixel.red, 128, by: 12) && near(pixel.blue, 128, by: 12))
    }

    @Test("the pixels are premultiplied, so a half transparent block is half transparent")
    func pixelatedTransparency() throws {
        // One block of 24 pixels: transparent on the left, opaque green on the right.
        let image = TestImages.drawn(width: 24, height: 24) { context in
            context.setFillColor(red: 0, green: 200.0 / 255, blue: 0, alpha: 1)
            context.fill(CGRect(x: 12, y: 0, width: 12, height: 24))
        }
        let pixel = RenderedImage(try make(image, .pixelate, .medium, scale: 2)).pixel(
            column: 0, row: 0)
        #expect(near(pixel.alpha, 128, by: 8))
        #expect(near(pixel.green, 100, by: 8))
        #expect(pixel.red == 0 && pixel.blue == 0)
    }

    // MARK: Blur

    @Test("a flat picture stays as it is, even one that is smaller than the blur is wide")
    func blurOfAFlatPicture() throws {
        for (width, height) in [(1, 1), (3, 2), (40, 7), (300, 200)] {
            for displayP3 in [false, true] {
                let image = TestImages.flat(
                    width: width, height: height, red: 0.2, green: 0.4, blue: 0.6,
                    displayP3: displayP3)
                let expected = RenderedImage(image).pixel(column: 0, row: 0)
                for scale in [1, 2] as [CGFloat] {
                    for strength in MosaicStrength.allCases {
                        let result = RenderedImage(try make(image, .blur, strength, scale: scale))
                        for column in 0..<result.width {
                            for row in 0..<result.height {
                                let pixel = result.pixel(column: column, row: row)
                                #expect(
                                    near(pixel.red, Int(expected.red), by: 1)
                                        && near(pixel.green, Int(expected.green), by: 1)
                                        && near(pixel.blue, Int(expected.blue), by: 1)
                                        && pixel.alpha == 255,
                                    "\(width) × \(height) \(strength) at \(scale)")
                            }
                        }
                    }
                }
            }
        }
    }

    @Test("a point is smeared evenly to every side, less the farther, and not beyond the tent")
    func blurSpreadsAPoint() throws {
        // Weak at one pixel to the point: shrunk by 2, blurred with a tent 11 wide, which reaches
        // 5 pixels of the small picture to each side. The white square of 10 pixels is the 5 small
        // pixels from 23 to 27, so the middle of it is the pixel 25.
        let image = TestImages.drawn(width: 100, height: 100) { context in
            context.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
            context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
            context.fill(CGRect(x: 46, y: 46, width: 10, height: 10))
        }
        let result = RenderedImage(try make(image, .blur, .weak, scale: 1))
        #expect(result.width == 50)
        #expect(result.height == 50)

        for distance in 1...12 {
            let left = Int(result.pixel(column: 25 - distance, row: 25).red)
            let right = Int(result.pixel(column: 25 + distance, row: 25).red)
            let above = Int(result.pixel(column: 25, row: 25 - distance).red)
            let below = Int(result.pixel(column: 25, row: 25 + distance).red)
            #expect(abs(left - right) <= 1, "left and right at \(distance)")
            #expect(abs(above - below) <= 1, "above and below at \(distance)")
            #expect(abs(left - above) <= 1, "across and down at \(distance)")
        }
        let profile = (0...12).map { Int(result.pixel(column: 25 + $0, row: 25).red) }
        #expect(profile == profile.sorted(by: >), "\(profile)")
        #expect(profile[0] > profile[4] && profile[4] > profile[7], "\(profile)")
        #expect(profile[12] == 0, "\(profile)")
    }

    @Test("a stronger blur smears further, in pixels of the original")
    func blurStrengths() throws {
        // A white line of 2 pixels on black, at one pixel to the point.
        let image = TestImages.drawn(width: 200, height: 40) { context in
            context.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 200, height: 40))
            context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
            context.fill(CGRect(x: 100, y: 0, width: 2, height: 40))
        }
        var spreads: [Int] = []
        for strength in MosaicStrength.allCases {
            let factor = MosaicPicture.shrinkFactor(
                radiusPixels: MosaicPicture.radiusPixels(of: strength, scale: 1))
            let result = RenderedImage(try make(image, .blur, strength, scale: 1))
            let lit = (0..<result.width).filter { result.pixel(column: $0, row: 20).red > 0 }
            spreads.append(lit.count * factor)
        }
        #expect(spreads == spreads.sorted(), "\(spreads)")
        #expect(Set(spreads).count == 3, "\(spreads)")
    }

    @Test("the blur is of premultiplied pixels, so the edge of what is transparent is not darkened")
    func blurOfATransparentEdge() throws {
        // Transparent on the left half, opaque green (0, 153, 0) on the right half.
        let image = TestImages.drawn(width: 100, height: 20) { context in
            context.setFillColor(red: 0, green: 0.6, blue: 0, alpha: 1)
            context.fill(CGRect(x: 50, y: 0, width: 50, height: 20))
        }
        let result = RenderedImage(try make(image, .blur, .weak, scale: 1))
        #expect(result.pixel(column: 0, row: 5).alpha == 0)
        #expect(result.pixel(column: result.width - 1, row: 5).alpha == 255)
        var between = 0
        for column in 0..<result.width {
            let pixel = result.pixel(column: column, row: 5)
            guard pixel.alpha >= 60 else { continue }
            // The green over the alpha stays 0.6 where the edge is smeared.
            let ratio = Double(pixel.green) / Double(pixel.alpha)
            #expect(abs(ratio - 0.6) < 0.03, "column \(column): \(pixel)")
            #expect(pixel.red == 0 && pixel.blue == 0)
            if pixel.alpha < 255 { between += 1 }
        }
        #expect(between > 0)
    }

    // MARK: Color

    @Test("the picture is in the color space of the original, and a gray one is made in sRGB")
    func colorSpaces() throws {
        let gray = CGColorSpaceCreateDeviceGray()
        let grayContext = try #require(
            CGContext(
                data: nil, width: 60, height: 40, bitsPerComponent: 8, bytesPerRow: 0, space: gray,
                bitmapInfo: CGImageAlphaInfo.none.rawValue))
        grayContext.setFillColor(gray: 0.5, alpha: 1)
        grayContext.fill(CGRect(x: 0, y: 0, width: 60, height: 40))
        let grayImage = try #require(grayContext.makeImage())

        let sRGB = TestImages.redBlue(width: 60, height: 40)
        let displayP3 = TestImages.redBlue(width: 60, height: 40, displayP3: true)
        let expectations: [(CGImage, String)] = [
            (sRGB, CGColorSpace.sRGB as String), (displayP3, CGColorSpace.displayP3 as String),
            (grayImage, CGColorSpace.sRGB as String),
        ]
        for (image, name) in expectations {
            for effect in MosaicEffect.allCases {
                let result = try make(image, effect, .medium, scale: 2)
                #expect(result.colorSpace?.name as String? == name, "\(effect) of \(name)")
            }
        }
    }
}
