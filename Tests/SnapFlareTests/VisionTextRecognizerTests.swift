import CoreGraphics
import Testing

@testable import SnapFlare

/// These read synthetic pictures with the real recognizer of the system, which runs here and asks
/// for nothing: they show that what the app does with its answers fits what it really answers
/// (a fake cannot show that), on large clean text that any version of the system should read
/// alike. When an update changes that, these fail first and say so.
struct VisionTextRecognizerTests {
    private let size: CGFloat = 64

    @Test("The lines of a picture are read from the top, and a range of one has its own place")
    func linesAndPlaces() throws {
        let image = TestImages.page(
            width: 1_400, height: 400, size: size,
            lines: [
                ("Phone: 13812345678", CGPoint(x: 60, y: 50)),
                ("Mail: a@example.com", CGPoint(x: 60, y: 250)),
            ])
        let lines = try VisionTextRecognizer.recognize(image)
        let top = try #require(lines.first { $0.text.contains("13812345678") })
        let bottom = try #require(lines.first { $0.text.contains("example.com") })

        // The places start at the top left corner, like the pictures of the editor.
        #expect(top.box.minY < bottom.box.minY)
        #expect(top.box.midY < 0.5)
        #expect(bottom.box.midY > 0.5)
        // The line "Phone: …" starts about where it was drawn.
        #expect(abs(top.box.minX - 60.0 / 1_400.0) < 0.02)

        // The digits are the right part of the line, not all of it.
        let digits = try #require(top.text.range(of: "13812345678"))
        let exact = try #require(top.box(of: digits))
        let drawnLabel = TestImages.width(of: "Phone: ", size: size) / 1_400
        #expect(exact.minX > top.box.minX + drawnLabel * 0.5)
        #expect(exact.maxX <= top.box.maxX + 0.01)
        #expect(exact.width < top.box.width)
        #expect(abs(exact.width - TestImages.width(of: "13812345678", size: size) / 1_400) < 0.03)
    }

    @Test("Chinese is read, which the fast level cannot and English alone does not ask for")
    func chineseIsRead() throws {
        let image = TestImages.page(
            width: 1_800, height: 300, size: size,
            lines: [("收货地址：北京市海淀区中关村大街1号", CGPoint(x: 60, y: 100))])
        let lines = try VisionTextRecognizer.recognize(image)
        #expect(lines.contains { $0.text.contains("北京市海淀区") })
    }
}
