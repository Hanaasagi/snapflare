import Foundation
import Testing

@testable import SnapFlare

// MARK: - ScreenshotCaptureKind

@Suite("ScreenshotCaptureKind")
struct ScreenshotCaptureKindTests {

    @Test("has all expected capture modes")
    func allCases() {
        let cases = ScreenshotCaptureKind.allCases
        #expect(cases.count == 3)
        #expect(cases.contains(.fullScreen))
        #expect(cases.contains(.region))
        #expect(cases.contains(.window))
    }

    @Test("round-trips through JSON coding", arguments: ScreenshotCaptureKind.allCases)
    func jsonCoding(kind: ScreenshotCaptureKind) throws {
        let data = try JSONEncoder().encode(kind)
        let decoded = try JSONDecoder().decode(ScreenshotCaptureKind.self, from: data)
        #expect(decoded == kind)
    }

    @Test(
        "raw values are stable strings",
        arguments: [
            (ScreenshotCaptureKind.fullScreen, "fullScreen"),
            (.region, "region"),
            (.window, "window"),
        ])
    func rawValues(kind: ScreenshotCaptureKind, expected: String) {
        #expect(kind.rawValue == expected)
    }
}
