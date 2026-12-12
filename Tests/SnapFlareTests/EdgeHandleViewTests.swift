import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The handle at the edge (F-005, M10.3), as a view: what is the mouse's, what a press does, and
/// what the tooltip and VoiceOver say. How it is drawn is for its previews, how it is placed and
/// when it is up is `EditorContentViewTests`'s, and how the pointer finds it is the reveal's.
@MainActor
@Suite("EdgeHandleView")
struct EdgeHandleViewTests {
    private static let languages = ["en", "zh-Hans"]

    /// A handle as the window lays it: 26 wide and 548 high, with the lens in the one view, as
    /// the window would have it in a view of its own that is in a superview of the same size.
    private func make(
        shown: Bool = true, panelOut: Bool = false, language: String = "en"
    ) -> (superview: NSView, handle: EdgeHandleView) {
        _ = NSApplication.shared
        let superview = NSView(frame: CGRect(x: 0, y: 0, width: 848, height: 548))
        let handle = EdgeHandleView(locale: Locale(identifier: language))
        handle.frame = CGRect(x: 822, y: 0, width: 26, height: 548)
        superview.addSubview(handle)
        handle.isShown = shown
        handle.isPanelOut = panelOut
        return (superview, handle)
    }

    private func mouseDown() -> NSEvent {
        NSEvent.mouseEvent(
            with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    // MARK: What is the handle's

    @Test("a point of the lens is the handle's, and a point of its frame outside the lens is not")
    func lensIsTheHandles() {
        let (superview, handle) = make()

        // The middle of the lens, and a point next to the straight side near the top.
        #expect(superview.hitTest(CGPoint(x: 835, y: 274)) === handle)
        #expect(superview.hitTest(CGPoint(x: 847.5, y: 30)) === handle)
        #expect(superview.hitTest(CGPoint(x: 823, y: 274)) === handle)
        // In the frame, where the lens is not: it is thin at the top.
        #expect(superview.hitTest(CGPoint(x: 823, y: 20)) !== handle)
        #expect(superview.hitTest(CGPoint(x: 830, y: 5)) !== handle)
        #expect(superview.hitTest(CGPoint(x: 830, y: 543)) !== handle)
        // Left of the frame.
        #expect(superview.hitTest(CGPoint(x: 821, y: 274)) !== handle)
    }

    @Test("every point of the lens is the handle's, and no other point of the frame is")
    func everyPointOfTheLens() {
        let (superview, handle) = make()
        let lens = handle.lens
        var inside = 0
        var outside = 0

        for x in stride(from: 0.25, to: 26, by: 0.5) {
            for y in stride(from: 0.25, to: 548, by: 3.0) {
                let local = CGPoint(x: x, y: y)
                let hit = superview.hitTest(handle.convert(local, to: superview))
                if lens.contains(local) {
                    #expect(hit === handle, "\(local)")
                    inside += 1
                } else {
                    #expect(hit !== handle, "\(local)")
                    outside += 1
                }
            }
        }
        // Both kinds of points were tried, a good many of each.
        #expect(inside > 2_000)
        #expect(outside > 2_000)
    }

    @Test("a handle that is down takes nothing, and neither does one that is hidden")
    func downTakesNothing() {
        let (superview, handle) = make(shown: false)
        let middle = CGPoint(x: 835, y: 274)

        #expect(superview.hitTest(middle) !== handle)
        #expect(!handle.covers(windowPoint: middle))

        handle.isShown = true
        #expect(superview.hitTest(middle) === handle)
        #expect(handle.covers(windowPoint: middle))

        handle.isHidden = true
        #expect(superview.hitTest(middle) !== handle)
        #expect(!handle.covers(windowPoint: middle))
    }

    @Test("what the canvas is told the handle covers is the lens too")
    func covers() {
        let (superview, handle) = make()
        _ = superview

        #expect(handle.covers(windowPoint: CGPoint(x: 835, y: 274)))
        #expect(!handle.covers(windowPoint: CGPoint(x: 823, y: 20)))
        #expect(!handle.covers(windowPoint: CGPoint(x: 700, y: 274)))
    }

    // MARK: The press

    @Test("a press acts when the button goes down, once, and the rest of the press does nothing")
    func pressActs() {
        let (_, handle) = make()
        var presses = 0
        handle.onPress = { presses += 1 }

        handle.mouseDown(with: mouseDown())
        #expect(presses == 1)
        handle.mouseDragged(with: mouseDown())
        handle.mouseUp(with: mouseDown())
        #expect(presses == 1)
        #expect(handle.acceptsFirstMouse(for: nil))
        #expect(!handle.mouseDownCanMoveWindow)
    }

    // MARK: What it is drawn as

    @Test(
        "the drawing follows what the handle is told: up or down, the panel out, the pointer on it")
    func drawingFollows() {
        let (_, handle) = make(shown: false)
        func drawn() -> [Bool] {
            let art = handle.host.rootView
            return [art.isShown, art.isPanelOut, art.isHovered]
        }
        #expect(drawn() == [false, false, false])

        // Each is drawn as soon as it is told, and not with the one that is told after it.
        handle.isShown = true
        #expect(drawn() == [true, false, false])
        handle.isPanelOut = true
        #expect(drawn() == [true, true, false])
        handle.isHovered = true
        #expect(drawn() == [true, true, true])

        handle.isShown = false
        #expect(drawn() == [false, true, true])
        handle.isHovered = false
        #expect(drawn() == [false, true, false])
        handle.isPanelOut = false
        #expect(drawn() == [false, false, false])
    }

    @Test(
        "what is drawn fills the view, so that the lens that is drawn is the lens that is measured")
    func drawingFillsTheView() {
        let (_, handle) = make()
        handle.layoutSubtreeIfNeeded()

        #expect(handle.host.frame == handle.bounds)
    }

    // MARK: What it says

    @Test(
        "the tooltip says what a press does, in both languages, and something else with the panel out"
    )
    func tooltips() {
        for language in Self.languages {
            let locale = Locale(identifier: language)
            let (_, handle) = make(language: language)
            let inLens = CGPoint(x: 13, y: 274)
            func tip(_ handle: EdgeHandleView, at point: CGPoint) -> String {
                handle.view(handle, stringForToolTip: 0, point: point, userData: nil)
            }

            let away = tip(handle, at: inLens)
            handle.isPanelOut = true
            let out = tip(handle, at: inLens)

            #expect(away == RecentsText.string("editor.action.decorate.help", locale: locale))
            #expect(out == RecentsText.string("editor.action.decorate.hide.help", locale: locale))
            #expect(!away.isEmpty && !out.isEmpty && away != out, "\(language)")
            #expect(away != "editor.action.decorate.help", "\(language)")
        }
    }

    @Test(
        "the tooltip is the lens's: none outside it in the frame, and none while the handle is down"
    )
    func tooltipOfTheLensOnly() {
        let (_, handle) = make()
        func tip(at point: CGPoint) -> String {
            handle.view(handle, stringForToolTip: 0, point: point, userData: nil)
        }

        #expect(!tip(at: CGPoint(x: 13, y: 274)).isEmpty)
        #expect(tip(at: CGPoint(x: 1, y: 10)).isEmpty)
        #expect(tip(at: CGPoint(x: 1, y: 540)).isEmpty)

        handle.isShown = false
        #expect(tip(at: CGPoint(x: 13, y: 274)).isEmpty)
    }

    @Test("VoiceOver finds a button called Decorate, which is selected while the panel is out")
    func accessibility() {
        for language in Self.languages {
            let locale = Locale(identifier: language)
            let (_, handle) = make(language: language)

            #expect(handle.isAccessibilityElement())
            #expect(handle.accessibilityRole() == .button)
            #expect(
                handle.accessibilityLabel()
                    == RecentsText.string("editor.action.decorate", locale: locale))
            #expect(!handle.isAccessibilitySelected())
            #expect(
                handle.accessibilityHelp()
                    == RecentsText.string("editor.action.decorate.help", locale: locale))

            handle.isPanelOut = true
            #expect(handle.isAccessibilitySelected())
            #expect(
                handle.accessibilityHelp()
                    == RecentsText.string("editor.action.decorate.hide.help", locale: locale))
        }
    }

    @Test("VoiceOver can press the handle when it is down, with no pointer at the edge")
    func voiceOverPresses() {
        let (_, handle) = make(shown: false)
        var presses = 0
        handle.onPress = { presses += 1 }

        #expect(handle.accessibilityPerformPress())

        #expect(presses == 1)
    }
}
