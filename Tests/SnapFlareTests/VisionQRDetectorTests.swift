import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

/// The QR codes of a picture (F-019, M11.3): the detector's answer turned into codes with places
/// in the points of the picture from its top left, and the system's detector at work on codes
/// made by the system's generator. The second part is the real thing: nothing is mocked, since
/// what the detector does with a picture is what the feature is.
@Suite("VisionQRDetector")
struct VisionQRDetectorTests {
    // MARK: What the detector's answer becomes

    @Test(
        "a place from the bottom left, in fractions of the picture, is a place in points from the top left"
    )
    func placesAreFlippedAndScaled() throws {
        // A picture of 1000 × 500 pixels at two pixels to the point is 500 × 250 points.
        let found = VisionQRDetector.Found(
            payload: "https://example.com", box: CGRect(x: 0.1, y: 0.6, width: 0.2, height: 0.2))

        let codes = VisionQRDetector.codes(
            from: [found], pixelSize: CGSize(width: 1_000, height: 500), scale: 2)

        let code = try #require(codes.first)
        #expect(codes.count == 1)
        #expect(abs(code.rect.minX - 50) < 0.001)
        #expect(abs(code.rect.minY - 50) < 0.001, "0.6 + 0.2 from the bottom is 0.2 from the top")
        #expect(abs(code.rect.width - 100) < 0.001)
        #expect(abs(code.rect.height - 50) < 0.001)
        #expect(code.payload == QRPayload(decoded: "https://example.com"))
    }

    @Test("a picture with no scale is read as one pixel to the point")
    func noScale() throws {
        let found = VisionQRDetector.Found(
            payload: "x", box: CGRect(x: 0.5, y: 0.5, width: 0.25, height: 0.25))

        let code = try #require(
            VisionQRDetector.codes(
                from: [found], pixelSize: CGSize(width: 400, height: 200), scale: 0
            ).first)

        #expect(code.rect == CGRect(x: 200, y: 50, width: 100, height: 50))
    }

    @Test("a code that says nothing that can be read is kept, with its place")
    func unreadableIsKept() throws {
        let found = VisionQRDetector.Found(
            payload: nil, box: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.2))

        let codes = VisionQRDetector.codes(
            from: [found], pixelSize: CGSize(width: 100, height: 100), scale: 1)

        #expect(codes.map(\.payload) == [.unreadable])
    }

    @Test("the codes come in reading order, whatever the order of the answer")
    func readingOrder() {
        let boxes = [
            CGRect(x: 0.6, y: 0.1, width: 0.2, height: 0.2),  // low right
            CGRect(x: 0.1, y: 0.7, width: 0.2, height: 0.2),  // high left
            CGRect(x: 0.6, y: 0.7, width: 0.2, height: 0.2),  // high right
            CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.2),  // low left
        ]
        let names = ["low right", "high left", "high right", "low left"]
        let found = zip(names, boxes).map { VisionQRDetector.Found(payload: $0, box: $1) }

        let codes = VisionQRDetector.codes(
            from: found, pixelSize: CGSize(width: 1_000, height: 1_000), scale: 1)

        #expect(
            codes.map { $0.payload.copyText } == [
                "high left", "high right", "low left", "low right",
            ])
    }

    @Test("a code seen twice is one")
    func duplicates() {
        let box = CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.2)
        let found = [
            VisionQRDetector.Found(payload: "same", box: box),
            VisionQRDetector.Found(payload: "same", box: box.offsetBy(dx: 0.002, dy: 0.001)),
        ]

        let codes = VisionQRDetector.codes(
            from: found, pixelSize: CGSize(width: 1_000, height: 1_000), scale: 1)

        #expect(codes.count == 1)
    }

    @Test("no more than the limit are kept, the first ones in reading order")
    func limit() {
        // Forty codes in five rows of eight.
        let found = (0..<40).map { index in
            let column = Double(index % 8)
            let row = Double(index / 8)
            return VisionQRDetector.Found(
                payload: "code \(index)",
                box: CGRect(
                    x: 0.01 + column * 0.12, y: 0.99 - 0.15 - row * 0.19, width: 0.1, height: 0.15))
        }

        let codes = VisionQRDetector.codes(
            from: found.reversed(), pixelSize: CGSize(width: 1_000, height: 1_000), scale: 1)

        #expect(VisionQRDetector.limit == 32)
        #expect(codes.count == 32)
        #expect(codes.first?.payload.copyText == "code 0")
        #expect(codes.last?.payload.copyText == "code 31")
    }

    @Test("no codes found is no codes")
    func nothingFound() {
        #expect(
            VisionQRDetector.codes(
                from: [], pixelSize: CGSize(width: 100, height: 100), scale: 1
            ).isEmpty)
    }

    // MARK: The system's detector

    /// Whether `rect` is where `expected` is, as far as a detector that reports the box of the
    /// modules to within a module or two can tell.
    private func expectPlace(
        _ rect: CGRect, near expected: CGRect, scale: CGFloat = 1, _ note: Comment = "",
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let want = CGRect(
            x: expected.minX / scale, y: expected.minY / scale, width: expected.width / scale,
            height: expected.height / scale)
        let slack = max(8, want.width * 0.1)
        #expect(
            abs(rect.midX - want.midX) < slack && abs(rect.midY - want.midY) < slack,
            "centre \(rect) is not near \(want). \(note)", sourceLocation: sourceLocation)
        #expect(
            abs(rect.width - want.width) < slack * 2 && abs(rect.height - want.height) < slack * 2,
            "size \(rect) is not near \(want). \(note)", sourceLocation: sourceLocation)
    }

    @Test("a link in a picture is found, as a link, where it is")
    func realLink() throws {
        let picture = QRTestImages.picture(
            size: CGSize(width: 400, height: 300),
            codes: [.init("https://example.com/hello", at: CGPoint(x: 100, y: 60))])

        let codes = try VisionQRDetector.detect(in: picture.image, scale: 1)

        let code = try #require(codes.first)
        #expect(codes.count == 1)
        #expect(code.payload == QRPayload(decoded: "https://example.com/hello"))
        #expect(code.payload.url == URL(string: "https://example.com/hello"))
        expectPlace(code.rect, near: picture.boxes[0])
    }

    @Test("a text in a picture is found, as a text")
    func realText() throws {
        let picture = QRTestImages.picture(
            size: CGSize(width: 400, height: 300),
            codes: [.init("Hello, SnapFlare!", at: CGPoint(x: 120, y: 80))])

        let codes = try VisionQRDetector.detect(in: picture.image, scale: 1)

        #expect(codes.count == 1)
        #expect(codes.first?.payload == .text("Hello, SnapFlare!"))
        if let code = codes.first { expectPlace(code.rect, near: picture.boxes[0]) }
    }

    @Test("two codes are two, each where it is, the one on the left first")
    func realTwoCodes() throws {
        // The second is lower and to the right; the places are told from the top left.
        let picture = QRTestImages.picture(
            size: CGSize(width: 640, height: 400),
            codes: [
                .init("https://example.com/second", at: CGPoint(x: 400, y: 200)),
                .init("first", at: CGPoint(x: 60, y: 40)),
            ])

        let codes = try VisionQRDetector.detect(in: picture.image, scale: 1)

        #expect(codes.count == 2)
        guard codes.count == 2 else { return }
        #expect(codes[0].payload == .text("first"))
        #expect(codes[1].payload == QRPayload(decoded: "https://example.com/second"))
        expectPlace(codes[0].rect, near: picture.boxes[1], "first")
        expectPlace(codes[1].rect, near: picture.boxes[0], "second")
    }

    @Test("on a picture of two pixels to the point the places are in points")
    func realRetina() throws {
        let picture = QRTestImages.picture(
            size: CGSize(width: 800, height: 600),
            codes: [.init("retina", at: CGPoint(x: 200, y: 120), module: 8)])

        let codes = try VisionQRDetector.detect(in: picture.image, scale: 2)

        #expect(codes.count == 1)
        if let code = codes.first { expectPlace(code.rect, near: picture.boxes[0], scale: 2) }
    }

    @Test("a code that is light on dark, as a dark theme draws it, is found")
    func realInverted() throws {
        let picture = QRTestImages.picture(
            size: CGSize(width: 400, height: 300),
            codes: [.init("night", at: CGPoint(x: 100, y: 60), isInverted: true)],
            ground: CGColor(gray: 0, alpha: 1))

        let codes = try VisionQRDetector.detect(in: picture.image, scale: 1)

        #expect(codes.first?.payload == .text("night"))
    }

    @Test("a code of bytes that are not text is found, and is unreadable")
    func realBinary() throws {
        let bytes = Data([0x00, 0xFF, 0xFE, 0x80, 0x81, 0xC0, 0xC1, 0xF5, 0x02, 0x03, 0x9F, 0xA0])
        let picture = QRTestImages.picture(
            size: CGSize(width: 400, height: 300),
            codes: [.init(data: bytes, at: CGPoint(x: 100, y: 60))])

        let codes = try VisionQRDetector.detect(in: picture.image, scale: 1)

        #expect(codes.map(\.payload) == [.unreadable])
        if let code = codes.first { expectPlace(code.rect, near: picture.boxes[0]) }
    }

    @Test("a picture with no code has none")
    func realNone() throws {
        let picture = QRTestImages.picture(size: CGSize(width: 400, height: 300), codes: [])

        #expect(try VisionQRDetector.detect(in: picture.image, scale: 1).isEmpty)
    }
}
