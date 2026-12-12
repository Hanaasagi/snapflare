import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The tab of the panel of the decoration (F-005, M10.3). It only draws, and the mouse is a press
/// area's: where the area is, what a press on it does, and what its tooltip says. How the tab
/// looks is for its previews, and how the pointer finds it is `EditorContentViewTests`'s.
@MainActor
@Suite("DecorationTab")
struct DecorationTabTests {
    private static let languages = ["en", "zh-Hans"]

    private struct Rig {
        let window: NSWindow
        let host: NSHostingView<AnyView>
        let area: PressAreaView
    }

    /// The tab in a window that is never shown, with the press area that SwiftUI made of it.
    private func hosted(
        kept: Bool = false, language: String = "en", onPress: @escaping () -> Void = {}
    ) throws -> Rig {
        _ = NSApplication.shared
        let state = EditorState(
            imageSize: CGSize(width: 800, height: 500), viewport: CGSize(width: 848, height: 548))
        let tab = DecorationTab(state: state, isKept: kept, onPress: onPress)
            .environment(\.locale, Locale(identifier: language))
        let host = NSHostingView(rootView: AnyView(tab))
        host.frame = CGRect(origin: .zero, size: EditorGeometry.decorationTabSize)
        let window = NSWindow(
            contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = host
        let deadline = Date().addingTimeInterval(3)
        while PressAreaTests.areas(in: host).isEmpty, Date() < deadline {
            host.layoutSubtreeIfNeeded()
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
        let area = try #require(PressAreaTests.areas(in: host).first)
        return Rig(window: window, host: host, area: area)
    }

    private func mouseDown() -> NSEvent {
        NSEvent.mouseEvent(
            with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    @Test("one press area is the whole of the tab, so that a press anywhere on it is the tab's")
    func areaFillsTheTab() throws {
        let rig = try hosted()

        #expect(PressAreaTests.areas(in: rig.host).count == 1)
        #expect(rig.host.convert(rig.area.bounds, from: rig.area) == rig.host.bounds)
        #expect(rig.host.bounds.size == EditorGeometry.decorationTabSize)
        // Every point of the tab reaches the area, and not what is under it.
        for x in stride(from: 0.5, to: rig.host.bounds.width, by: 3) {
            for y in stride(from: 0.5, to: rig.host.bounds.height, by: 3) {
                let hit = rig.host.hitTest(rig.host.convert(CGPoint(x: x, y: y), to: nil))
                #expect(hit === rig.area, "\(x), \(y)")
            }
        }
    }

    @Test("a press on the tab is the action of the tab, once, when the button goes down")
    func pressActs() throws {
        var presses = 0
        let rig = try hosted(onPress: { presses += 1 })

        rig.area.mouseDown(with: mouseDown())

        #expect(presses == 1)
    }

    @Test("the tooltip says what a click does, in both languages, and not the same when kept")
    func tooltips() throws {
        for language in Self.languages {
            let locale = Locale(identifier: language)
            let resting = try hosted(language: language).area.toolTip
            let kept = try hosted(kept: true, language: language).area.toolTip

            #expect(resting == RecentsText.string("editor.action.decorate.help", locale: locale))
            #expect(
                kept == RecentsText.string("editor.action.decorate.kept.help", locale: locale))
            #expect(resting != nil && resting != kept, "\(language)")
            #expect(resting != "editor.action.decorate.help", "\(language)")
        }
    }
}
