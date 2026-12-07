import AppKit
import Testing

@testable import SnapFlare

/// A window that only writes down what it was asked to do, and whose fades the test finishes.
@MainActor
final class FakePeekPanel: PeekPanelDriving {
    enum Call: Equatable {
        case set(pixels: CGSize, frame: CGRect)
        case orderIn(alpha: CGFloat)
        case fade(to: CGFloat, duration: TimeInterval)
        case orderOut
    }

    private(set) var calls: [Call] = []
    private(set) var isShown = false
    private var pending: [@MainActor () -> Void] = []

    func set(_ picture: CGImage, layout: PeekGeometry.Layout) {
        calls.append(
            .set(
                pixels: CGSize(width: picture.width, height: picture.height),
                frame: layout.frame))
    }

    func orderIn(alpha: CGFloat) {
        calls.append(.orderIn(alpha: alpha))
        isShown = true
    }

    func fade(to alpha: CGFloat, duration: TimeInterval, completion: (@MainActor () -> Void)?) {
        calls.append(.fade(to: alpha, duration: duration))
        if let completion { pending.append(completion) }
    }

    func orderOut() {
        calls.append(.orderOut)
        isShown = false
    }

    /// The fades end, the first one first: the ones that were cut short end as well.
    func finishFades() {
        let ended = pending
        pending = []
        for completion in ended { completion() }
    }
}

/// How the window of the preview comes, changes and goes (F-013 "空格预览"): a fade in, a change
/// from one picture to the next without a fade, and a fade out that a newer picture cancels.
@MainActor
@Suite("PeekWindowController")
struct PeekWindowControllerTests {
    private let picture = TestImages.redBlue(width: 200, height: 100)
    private let size = CGSize(width: 200, height: 100)
    private let first = PeekGeometry.Layout(
        frame: CGRect(x: 100, y: 300, width: 400, height: 200),
        content: CGSize(width: 400, height: 200))
    private let second = PeekGeometry.Layout(
        frame: CGRect(x: 50, y: 300, width: 500, height: 250),
        content: CGSize(width: 500, height: 250))
    private let fadeIn = FakePeekPanel.Call.fade(to: 1, duration: PeekWindowController.fadeIn)
    private let fadeOut = FakePeekPanel.Call.fade(to: 0, duration: PeekWindowController.fadeOut)

    private func make(reduceMotion: Bool = false) -> (PeekWindowController, FakePeekPanel) {
        let panel = FakePeekPanel()
        return (PeekWindowController(panel: panel, reduceMotion: { reduceMotion }), panel)
    }

    @Test("the first picture is put in the window before it comes up, and the window fades in")
    func firstShow() {
        let (controller, panel) = make()

        controller.show(picture, layout: first)

        #expect(
            panel.calls == [
                .set(pixels: size, frame: first.frame), .orderIn(alpha: 0), fadeIn,
            ])
        #expect(panel.isShown)
    }

    @Test("with less motion asked for the window is there at once, with no fade")
    func firstShowWithoutMotion() {
        let (controller, panel) = make(reduceMotion: true)

        controller.show(picture, layout: first)

        #expect(panel.calls == [.set(pixels: size, frame: first.frame), .orderIn(alpha: 1)])
    }

    @Test("another picture while one is shown takes its place at once, with no fade in between")
    func replacing() {
        let (controller, panel) = make()
        controller.show(picture, layout: first)

        controller.show(picture, layout: second)

        #expect(panel.calls.count == 4)
        #expect(panel.calls.last == .set(pixels: size, frame: second.frame))
    }

    @Test("hiding fades the window out, and takes it off the screen when the fade is over")
    func hiding() {
        let (controller, panel) = make()
        controller.show(picture, layout: first)

        controller.hide()
        #expect(panel.calls.last == fadeOut)
        #expect(panel.isShown)

        panel.finishFades()
        #expect(panel.calls.last == .orderOut)
        #expect(!panel.isShown)
    }

    @Test("with less motion asked for the window goes at once, with no fade")
    func hidingWithoutMotion() {
        let (controller, panel) = make(reduceMotion: true)
        controller.show(picture, layout: first)

        controller.hide()

        #expect(panel.calls.last == .orderOut)
        #expect(!panel.isShown)
    }

    @Test("hiding when there is no window on screen does nothing")
    func hidingNothing() {
        let (controller, panel) = make()

        controller.hide()

        #expect(panel.calls.isEmpty)
    }

    @Test("hiding again while the window fades out fades nothing twice")
    func hidingTwice() {
        let (controller, panel) = make()
        controller.show(picture, layout: first)

        controller.hide()
        controller.hide()
        panel.finishFades()

        #expect(panel.calls.filter { $0 == fadeOut }.count == 1)
        #expect(panel.calls.filter { $0 == .orderOut }.count == 1)
    }

    @Test("a picture that comes while the window fades out brings it back for good")
    func comingBackWhileFading() {
        let (controller, panel) = make()
        controller.show(picture, layout: first)
        controller.hide()

        controller.show(picture, layout: second)
        #expect(panel.calls.suffix(2) == [.set(pixels: size, frame: second.frame), fadeIn])

        // The end of the fade out comes late, and must not take the window away.
        panel.finishFades()
        #expect(!panel.calls.contains(.orderOut))
        #expect(panel.isShown)
    }

    @Test("after the window went, the next picture comes up the way the first one did")
    func comingAgain() {
        let (controller, panel) = make()
        controller.show(picture, layout: first)
        controller.hide()
        panel.finishFades()

        controller.show(picture, layout: second)

        #expect(
            panel.calls.suffix(3) == [
                .set(pixels: size, frame: second.frame), .orderIn(alpha: 0), fadeIn,
            ])
    }

    @Test("a window that went and is hidden again is not faded a second time")
    func hidingAfterItWent() {
        let (controller, panel) = make()
        controller.show(picture, layout: first)
        controller.hide()
        panel.finishFades()
        let calls = panel.calls

        controller.hide()

        #expect(panel.calls == calls)
    }
}
