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

    @Test("The values of a card of labels and values are covered, and its labels and the rest not")
    func detectsTheValuesOfACard() async throws {
        // The keys are put together here, so that no line of the source is a key. The first two
        // are the examples that the documentation of the service gives.
        let accessKey = "AKIA" + "IOSFODNN7EXAMPLE"
        let secretKey = "wJalrXUtnFEMI/" + "K7MDENG/bPxRfiCYEXAMPLEKEY"
        let token = "gh" + "p_0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
        let rows: [(label: String, value: String, isSensitive: Bool)] = [
            ("联系人", "林晓宁", true), ("Contact", "Emily Parker", true),
            ("Phone", "+1 (415) 555-0138", true), ("Access Key ID", accessKey, true),
            ("Secret Key", secretKey, true), ("GitHub Token", token, true),
            ("Order", "ORD-20261201-00128", false),
            ("API Endpoint", "https://api.example.com/v1", false),
            ("Time zone", "Pacific Time (UTC-08:00)", false),
        ]
        // The labels are in a column at the left and the values in another: the recognizer reads
        // each as a line of its own, and what a value is, only its label says.
        let labelX: CGFloat = 60
        let valueX: CGFloat = 800
        let rowHeight: CGFloat = 110
        let widest = rows.map { TestImages.width(of: $0.value, size: size) }.max() ?? 0
        let image = TestImages.page(
            width: Int(valueX + widest + 60), height: Int(rowHeight * CGFloat(rows.count) + 60),
            size: size,
            lines: rows.enumerated().flatMap { index, row -> [(text: String, at: CGPoint)] in
                let y = 40 + rowHeight * CGFloat(index)
                return [
                    (row.label, CGPoint(x: labelX, y: y)), (row.value, CGPoint(x: valueX, y: y)),
                ]
            })
        let found = try await SensitiveDetector.live.detect(in: image, scale: 2)

        // In points, as the regions are.
        func covered(_ point: CGPoint) -> Bool { found.contains { $0.rect.contains(point) } }
        for (index, row) in rows.enumerated() {
            let middle = (40 + rowHeight * CGFloat(index) + size / 2) / 2
            let label = CGPoint(
                x: (labelX + TestImages.width(of: row.label, size: size) / 2) / 2, y: middle)
            let value = CGPoint(
                x: (valueX + TestImages.width(of: row.value, size: size) / 2) / 2, y: middle)
            #expect(covered(value) == row.isSensitive, "the value of \(row.label)")
            #expect(!covered(label), "the label \(row.label)")
        }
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
