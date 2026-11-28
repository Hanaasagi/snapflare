import CoreGraphics

/// A small deterministic random number generator (SplitMix64), so the pages are reproducible.
struct ScrollRandom: RandomNumberGenerator {
    var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}

/// Pictures as bytes and back, in the layout the screen capture gives: 8 bits per channel, blue
/// first, premultiplied alpha, sRGB.
enum ScrollPicture {
    static let bitmapInfo =
        CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue

    /// An image of `bytes`, which hold `height` rows of `width * 4` bytes, the top row first.
    static func image(bytes: [UInt8], width: Int, height: Int) -> CGImage {
        var copy = bytes
        return copy.withUnsafeMutableBytes { raw in
            CGContext(
                data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: bitmapInfo
            )!.makeImage()!
        }
    }

    /// The pixels of `image` in the same layout, the top row first.
    static func bytes(of image: CGImage) -> [UInt8] {
        let width = image.width
        let height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { raw in
            let context = CGContext(
                data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: bitmapInfo)!
            context.setBlendMode(.copy)
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return bytes
    }
}

/// A synthetic page for the tests of the scroll stitching. Every row of it has a pattern of its
/// own, so the rows of a stitched picture say which rows of the page they came from, and a wrong
/// alignment shows up as wrong pixels instead of as a picture that looks plausible.
struct ScrollDocument {
    enum Style: Equatable {
        /// Runs of dark and light, like lines of text; every row is different.
        case text
        /// Lines of text: 12 rows of ink, which change three times in the line like the parts of
        /// letters do, and 6 white rows between the lines. Rows next to each other are alike, so a
        /// distance that is one or two rows off is almost as good as the right one.
        case lines
        /// The same `period` rows over and over, so that a shift of one period cannot be told
        /// from no shift.
        case repeating(period: Int)
        /// Plain white.
        case blank
    }

    let width: Int
    let height: Int
    /// The rows at the top of the page that are a bar, which a scene can keep fixed on the screen.
    let headerRows: Int
    /// The rows at the bottom of the page that are a bar.
    let footerRows: Int
    private let rows: [[UInt8]]

    /// A page of `height` rows. The first `headerRows` and the last `footerRows` are the pattern
    /// of a bar that a scene can keep fixed on the screen, which is why they are part of the page:
    /// at the very top and the very bottom of the page the bar is simply there.
    init(
        width: Int, height: Int, style: Style = .text, seed: UInt64 = 1, headerRows: Int = 0,
        footerRows: Int = 0
    ) {
        self.width = width
        self.height = height
        self.headerRows = headerRows
        self.footerRows = footerRows
        rows = (0..<height).map { y in
            if y < headerRows {
                return Self.row(width: width, seed: seed ^ 0xAAAA, y: y)
            }
            if y >= height - footerRows {
                return Self.row(width: width, seed: seed ^ 0x5555, y: height - y)
            }
            switch style {
            case .text: return Self.row(width: width, seed: seed, y: y)
            case .lines:
                let part = y % 18 / 4
                if y % 18 >= 12 { return [UInt8](repeating: 255, count: width * 4) }
                return Self.row(width: width, seed: seed, y: y / 18 * 3 + part)
            case .repeating(let period): return Self.row(width: width, seed: seed, y: y % period)
            case .blank: return [UInt8](repeating: 255, count: width * 4)
            }
        }
    }

    /// A page made of the rows of `bytes`, which hold `width * 4` bytes for every row.
    init(width: Int, bytes: [UInt8]) {
        self.width = width
        height = bytes.count / (width * 4)
        headerRows = 0
        footerRows = 0
        rows = (0..<height).map { Array(bytes[$0 * width * 4..<($0 + 1) * width * 4]) }
    }

    /// The bytes of one row of the page.
    func row(_ y: Int) -> [UInt8] {
        rows[y]
    }

    /// The bytes of the rows in `range`, one after the other.
    func bytes(_ range: Range<Int>) -> [UInt8] {
        rows[range].flatMap { $0 }
    }

    /// The part of the page in `range`, as a picture.
    func image(_ range: Range<Int>) -> CGImage {
        ScrollPicture.image(bytes: bytes(range), width: width, height: range.count)
    }

    /// Dark and light runs of two to eight pixels, gray, different from row to row.
    private static func row(width: Int, seed: UInt64, y: Int) -> [UInt8] {
        var random = ScrollRandom(seed: seed &* 0x9E37_79B9_7F4A_7C15 &+ UInt64(y) &+ 1)
        var row = [UInt8](repeating: 255, count: width * 4)
        var dark = Bool.random(using: &random)
        var x = 0
        while x < width {
            let run = Int.random(in: 2...8, using: &random)
            let value: UInt8 =
                dark
                ? UInt8.random(in: 20...90, using: &random)
                : UInt8.random(in: 200...255, using: &random)
            for column in x..<min(width, x + run) {
                let offset = column * 4
                row[offset] = value
                row[offset + 1] = value
                row[offset + 2] = value
            }
            x += run
            dark.toggle()
        }
        return row
    }
}
