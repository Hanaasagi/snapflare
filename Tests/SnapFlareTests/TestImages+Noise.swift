import CoreGraphics

extension TestImages {
    /// An image of pseudo-random pixels. It does not compress, so encoding it is as slow as it
    /// gets, which makes it the worst case for anything that has to wait for an encoder. The same
    /// size always produces the same pixels.
    static func noise(width: Int, height: Int) -> CGImage {
        let bytesPerRow = width * 4
        var generator = SplitMix64(state: 0x5EED)
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
        pixels.withUnsafeMutableBytes { raw in
            let words = raw.bindMemory(to: UInt64.self)
            for index in words.indices {
                words[index] = generator.next()
            }
        }
        return pixels.withUnsafeMutableBytes { raw in
            CGContext(
                data: raw.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                // The fourth byte is ignored, so random bytes are valid pixels.
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            )!.makeImage()!
        }
    }
}

/// A small deterministic random number generator (SplitMix64), so test images are reproducible.
private struct SplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
