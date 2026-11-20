import AppKit
import ImageIO
import Testing

/// Reads image bytes the way another app would, through ImageIO.
enum TestPNG {
    static func decode(_ data: Data) throws -> CGImage {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    static func properties(of data: Data) throws -> [CFString: Any] {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    /// The raw stored samples of one pixel, which do not depend on color management.
    static func samples(of image: CGImage, x: Int, y: Int) -> [Int] {
        var pixel = [Int](repeating: 0, count: 5)
        NSBitmapImageRep(cgImage: image).getPixel(&pixel, atX: x, y: y)
        return Array(pixel.prefix(4))
    }
}
