import Testing

@testable import SnapFlare

@Suite("HotKeyAction")
struct HotKeyActionTests {
    @Test("the actions come in the order of the rows of Settings, the drawer last")
    func order() {
        #expect(HotKeyAction.allCases == [.region, .window, .fullScreen, .scroll, .recents])
    }

    @Test(
        "an action is the shortcut of a capture, or of the drawer, which starts none",
        arguments: ScreenshotCaptureKind.allCases)
    func captureAndBack(kind: ScreenshotCaptureKind) {
        #expect(HotKeyAction(kind).capture == kind)
        #expect(HotKeyAction(kind).rawValue == kind.rawValue)
        #expect(HotKeyAction(kind).defaultBinding == kind.defaultBinding)
        #expect(HotKeyAction.recents.capture == nil)
    }

    @Test("the drawer is opened with Control-Option-R until the user says otherwise")
    func recentsDefault() {
        #expect(HotKeyAction.recents.defaultBinding == .recents)
    }
}
