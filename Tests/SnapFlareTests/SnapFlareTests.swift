import Foundation
import Testing

@testable import SnapFlare

// MARK: - ScreenshotCaptureKind

@Suite("ScreenshotCaptureKind")
struct ScreenshotCaptureKindTests {

    @Test("has all expected capture modes")
    func allCases() {
        let cases = ScreenshotCaptureKind.allCases
        #expect(cases.count == 4)
        #expect(cases.contains(.fullScreen))
        #expect(cases.contains(.region))
        #expect(cases.contains(.window))
        #expect(cases.contains(.scroll))
    }

    @Test(
        "the kinds come in the order of the shortcut rows: region, window, full screen, scrolling")
    func order() {
        #expect(ScreenshotCaptureKind.allCases == [.region, .window, .fullScreen, .scroll])
    }

    @Test("the region, window and full-screen captures have a default shortcut of their own")
    func defaultBindings() {
        #expect(ScreenshotCaptureKind.region.defaultBinding == .region)
        #expect(ScreenshotCaptureKind.window.defaultBinding == .window)
        #expect(ScreenshotCaptureKind.fullScreen.defaultBinding == .fullScreen)
        let bindings = ScreenshotCaptureKind.allCases.compactMap(\.defaultBinding)
        #expect(bindings.count == 3)
        #expect(Set(bindings).count == bindings.count)
    }

    @Test("the scrolling capture has no default shortcut: the region capture reaches it (F-012)")
    func scrollHasNoDefaultBinding() {
        #expect(ScreenshotCaptureKind.scroll.defaultBinding == nil)
    }

    @Test("only the scrolling capture is a direct entry, which Settings lists apart")
    func directEntries() {
        #expect(ScreenshotCaptureKind.allCases.filter(\.isDirectEntry) == [.scroll])
        #expect(
            ScreenshotCaptureKind.allCases.filter { !$0.isDirectEntry }
                == [.region, .window, .fullScreen])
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
            (.scroll, "scroll"),
        ])
    func rawValues(kind: ScreenshotCaptureKind, expected: String) {
        #expect(kind.rawValue == expected)
    }
}
