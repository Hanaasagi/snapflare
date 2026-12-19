import AppKit
import Testing

@testable import SnapFlare

@Suite("GuideDragIcon")
@MainActor
struct GuideDragIconTests {
    private let app = URL(fileURLWithPath: "/Applications/SnapFlare.app")

    @Test("the drag carries the app as a file URL, and nothing else")
    func payload() {
        let item = GuideDragIconView.pasteboardItem(for: app)
        // The one type that the list in System Settings took in the probe. A drag with only the
        // older file-name type could not be started, and nothing else was needed.
        #expect(item.types == [.fileURL])
        #expect(item.string(forType: .fileURL) == app.absoluteString)
        #expect(item.string(forType: .URL) == nil)
        #expect(item.string(forType: .string) == nil)
        #expect(
            item.propertyList(forType: NSPasteboard.PasteboardType("NSFilenamesPboardType")) == nil)
    }

    @Test("the URL on the pasteboard is the one of the app, for the app that is running too")
    func payloadIsTheApp() throws {
        let running = Bundle.main.bundleURL
        let item = GuideDragIconView.pasteboardItem(for: running)
        let text = try #require(item.string(forType: .fileURL))
        #expect(URL(string: text) == running)
    }

    @Test("the list may copy the icon, and nothing else, in the app and outside of it")
    func operation() {
        #expect(GuideDragIconView.operation(for: .outsideApplication) == .copy)
        #expect(GuideDragIconView.operation(for: .withinApplication) == .copy)
    }

    @Test("the pointer has to move four points to start a drag")
    func threshold() {
        let start = CGPoint(x: 10, y: 10)
        #expect(!GuideDragIconView.isDrag(from: start, to: start))
        #expect(!GuideDragIconView.isDrag(from: start, to: CGPoint(x: 13, y: 10)))
        #expect(GuideDragIconView.isDrag(from: start, to: CGPoint(x: 14, y: 10)))
        #expect(GuideDragIconView.isDrag(from: start, to: CGPoint(x: 10, y: 6)))
        #expect(GuideDragIconView.isDrag(from: start, to: CGPoint(x: 13, y: 13)))
        #expect(!GuideDragIconView.isDrag(from: start, to: CGPoint(x: 12, y: 12)))
    }

    @Test("the first click starts the drag, and the icon is a button with a label")
    func firstClick() {
        let view = GuideDragIconView(appURL: app, icon: NSImage(), label: "SnapFlare icon")
        #expect(view.acceptsFirstMouse(for: nil))
        #expect(!view.mouseDownCanMoveWindow)
        #expect(view.accessibilityLabel() == "SnapFlare icon")
        #expect(view.accessibilityRole() == .button)
    }

    @Test("the icon is as large as the picture that follows the pointer")
    func size() {
        let view = GuideDragIconView(appURL: app, icon: NSImage(), label: "")
        #expect(view.intrinsicContentSize.width == GuideDragIconView.dragImageSide)
        #expect(view.intrinsicContentSize.height == GuideDragIconView.dragImageSide)
    }
}
