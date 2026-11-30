import CoreGraphics
import Testing

@testable import SnapFlare

/// The detector of the app, with the real recognizer of the system, on synthetic pictures: what
/// the pieces of the plan, the places of the lines and the rules do together (a fake recognizer
/// cannot show that they fit what the system really answers).
struct SensitiveDetectorVisionTests {
    private let size: CGFloat = 64

    @Test("The detector with the real recognizer covers the number and leaves the label alone")
    func detectsAPhoneNumber() async throws {
        // 1400 × 300 pixels, at 2 pixels to the point.
        let image = TestImages.page(
            width: 1_400, height: 300, size: size,
            lines: [("Phone: 13812345678", CGPoint(x: 60, y: 100))])
        let found = try await SensitiveDetector.live.detect(in: image, scale: 2)
        let region = try #require(found.first)
        #expect(found.count == 1)
        #expect(region.categories == [.phoneNumber])

        // In points: the centre of the digits is inside, the centre of the label is not.
        let labelWidth = TestImages.width(of: "Phone: ", size: size)
        let digitsWidth = TestImages.width(of: "13812345678", size: size)
        let middle = (100 + size / 2) / 2
        let digitsCentre = CGPoint(x: (60 + labelWidth + digitsWidth / 2) / 2, y: middle)
        let labelCentre = CGPoint(
            x: (60 + TestImages.width(of: "Phone", size: size) / 2) / 2, y: middle)
        #expect(region.rect.contains(digitsCentre), "\(region.rect) \(digitsCentre)")
        #expect(!region.rect.contains(labelCentre), "\(region.rect) \(labelCentre)")
    }

    @Test("A number far down a tall picture is found where it is, and once")
    func detectsInATallPicture() async throws {
        // 1400 × 2600 pixels: the number is in the last band and not in the first.
        let image = TestImages.page(
            width: 1_400, height: 2_600, size: size,
            lines: [("Phone: 13812345678", CGPoint(x: 60, y: 2_300))])
        let found = try await SensitiveDetector.live.detect(in: image, scale: 1)
        #expect(found.count == 1)
        let region = try #require(found.first)
        #expect(region.rect.minY > 2_200 && region.rect.maxY < 2_450, "\(region.rect)")
    }
}
