import AppKit
import Testing

@testable import SnapFlare

/// What the window controller asks of the window, with a window that only writes it down. A real
/// window would make the test process a foreground app; what a real one does, the levels, the
/// spaces, the focus it never takes and the animations on screen, is for L4 of F-013.
@MainActor
final class FakePanel: DrawerPanelDriving {
    enum Call: Equatable {
        case place(CGRect)
        case show(CGRect, CGFloat)
        case animate(CGRect, CGFloat?, DrawerMotion.Step)
        case hide
        case ignoresMouseEvents(Bool)
    }

    private(set) var calls: [Call] = []
    var isShown = false
    /// Only a change is written down: a window that is told to take the mouse again when it
    /// does so already has nothing to report.
    var ignoresMouseEvents = false {
        didSet {
            guard ignoresMouseEvents != oldValue else { return }
            calls.append(.ignoresMouseEvents(ignoresMouseEvents))
        }
    }
    private var completions: [(@MainActor () -> Void)?] = []

    func place(at frame: CGRect) { calls.append(.place(frame)) }

    func show(at frame: CGRect, alpha: CGFloat) {
        isShown = true
        calls.append(.show(frame, alpha))
    }

    func animate(
        to frame: CGRect, alpha: CGFloat?, step: DrawerMotion.Step,
        completion: (@MainActor () -> Void)?
    ) {
        calls.append(.animate(frame, alpha, step))
        completions.append(completion)
    }

    func hide() {
        isShown = false
        calls.append(.hide)
    }

    /// Ends the `index`th animation that was started, as the system does when it is over.
    func finishAnimation(_ index: Int) {
        completions[index]?()
    }
}

@MainActor
@Suite("DrawerWindowController")
struct DrawerWindowControllerTests {
    private let frame = CGRect(x: 100, y: 16, width: 1280, height: 167)
    private var below: CGRect { frame.offsetBy(dx: 0, dy: -DrawerMotion.travel) }

    private func make(reduceMotion: Bool = false) -> (DrawerWindowController, FakePanel) {
        let panel = FakePanel()
        return (DrawerWindowController(panel: panel, reduceMotion: { reduceMotion }), panel)
    }

    // MARK: - Rising

    @Test("the drawer comes up from below its place, transparent, and rises while it fades in")
    func rise() {
        let (controller, panel) = make()

        controller.rise(to: frame)

        #expect(
            panel.calls == [.show(below, 0), .animate(frame, 1, DrawerMotion.rise)])
    }

    @Test("with reduced motion it comes up in its place and only fades")
    func riseWithReducedMotion() {
        let (controller, panel) = make(reduceMotion: true)

        controller.rise(to: frame)

        #expect(panel.calls == [.show(frame, 0), .animate(frame, 1, DrawerMotion.rise)])
    }

    @Test("a drawer that is still on screen is called back from where it is, not from below")
    func riseWhileShown() {
        let (controller, panel) = make()
        controller.rise(to: frame)
        controller.fall()

        controller.rise(to: frame)

        #expect(panel.calls.filter { if case .show = $0 { true } else { false } }.count == 1)
        #expect(panel.calls.last == .animate(frame, 1, DrawerMotion.rise))
    }

    // MARK: - Falling

    @Test("the drawer sinks and fades, and leaves the screen when it has gone")
    func fall() {
        let (controller, panel) = make()
        controller.rise(to: frame)

        controller.fall()
        #expect(panel.calls.last == .animate(below, 0, DrawerMotion.fall))
        #expect(panel.isShown)

        panel.finishAnimation(1)
        #expect(panel.calls.last == .hide)
        #expect(!panel.isShown)
    }

    @Test("with reduced motion it only fades, in its place")
    func fallWithReducedMotion() {
        let (controller, panel) = make(reduceMotion: true)
        controller.rise(to: frame)

        controller.fall()

        #expect(panel.calls.last == .animate(frame, 0, DrawerMotion.fall))
    }

    @Test("it falls from the place it was going to, even when it was still rising")
    func fallWhileRising() {
        let (controller, panel) = make()
        controller.rise(to: frame)

        controller.fall()

        #expect(panel.calls.last == .animate(below, 0, DrawerMotion.fall))
    }

    @Test("the end of a fall does not hide a drawer that was called back meanwhile")
    func calledBackDuringTheFall() {
        let (controller, panel) = make()
        controller.rise(to: frame)
        controller.fall()
        controller.rise(to: frame)

        // The fall ends, cut short by the rise.
        panel.finishAnimation(1)

        #expect(panel.isShown)
        #expect(!panel.calls.contains(.hide))
    }

    @Test("the end of an older fall does not hide the drawer that fell again")
    func oldFallEndsLate() {
        let (controller, panel) = make()
        controller.rise(to: frame)
        controller.fall()
        controller.rise(to: frame)
        controller.fall()

        panel.finishAnimation(1)
        #expect(panel.isShown)

        panel.finishAnimation(3)
        #expect(!panel.isShown)
    }

    @Test("a drawer that is not on screen has nothing to fall")
    func fallWhenHidden() {
        let (controller, panel) = make()

        controller.fall()

        #expect(panel.calls.isEmpty)
    }

    // MARK: - Stepping aside

    @Test("a drawer that a drag begins on lets the mouse through, sinks and fades, and stays")
    func stepAside() {
        let (controller, panel) = make()
        controller.rise(to: frame)

        controller.stepAside()

        #expect(
            panel.calls.suffix(2)
                == [.ignoresMouseEvents(true), .animate(below, 0, DrawerMotion.away)])
        #expect(panel.isShown)
        #expect(!panel.calls.contains(.hide))
    }

    @Test("with reduced motion it only fades, in its place")
    func stepAsideWithReducedMotion() {
        let (controller, panel) = make(reduceMotion: true)
        controller.rise(to: frame)

        controller.stepAside()

        #expect(
            panel.calls.suffix(2)
                == [.ignoresMouseEvents(true), .animate(frame, 0, DrawerMotion.away)])
    }

    @Test("a drawer that is not on screen has nothing to step aside")
    func stepAsideWhenHidden() {
        let (controller, panel) = make()

        controller.stepAside()

        #expect(panel.calls.isEmpty)
        #expect(!panel.ignoresMouseEvents)
    }

    @Test("a drawer that stepped aside comes back from where it is, and takes the mouse again")
    func riseAfterSteppingAside() {
        let (controller, panel) = make()
        controller.rise(to: frame)
        controller.stepAside()

        controller.rise(to: frame)

        #expect(panel.calls.filter { if case .show = $0 { true } else { false } }.count == 1)
        #expect(
            panel.calls.suffix(2)
                == [.ignoresMouseEvents(false), .animate(frame, 1, DrawerMotion.rise)])
        #expect(!panel.ignoresMouseEvents)
    }

    @Test("a drawer that stepped aside falls from where it rests, and leaves when it is gone")
    func fallAfterSteppingAside() {
        let (controller, panel) = make()
        controller.rise(to: frame)
        controller.stepAside()

        controller.fall()
        #expect(panel.calls.last == .animate(below, 0, DrawerMotion.fall))

        panel.finishAnimation(2)
        #expect(panel.calls.last == .hide)
        #expect(!panel.isShown)
    }

    @Test("the end of a fall that a step aside cut short does not hide the drawer")
    func steppingAsideDuringTheFall() {
        let (controller, panel) = make()
        controller.rise(to: frame)
        controller.fall()
        controller.stepAside()

        // The fall ends, cut short by the step aside.
        panel.finishAnimation(1)

        #expect(panel.isShown)
        #expect(!panel.calls.contains(.hide))
    }

    // MARK: - Resizing

    @Test("a drawer that gets narrower glides to its new size, and stays opaque")
    func resize() {
        let (controller, panel) = make()
        controller.rise(to: frame)
        let narrower = CGRect(x: 200, y: 16, width: 1080, height: 167)

        controller.resize(to: narrower)

        #expect(panel.calls.last == .animate(narrower, nil, DrawerMotion.resize))
    }

    @Test("with reduced motion it takes its new size at once")
    func resizeWithReducedMotion() {
        let (controller, panel) = make(reduceMotion: true)
        controller.rise(to: frame)
        let narrower = CGRect(x: 200, y: 16, width: 1080, height: 167)

        controller.resize(to: narrower)

        #expect(panel.calls.last == .place(narrower))
    }

    @Test("a drawer that is not on screen is not resized")
    func resizeWhenHidden() {
        let (controller, panel) = make()

        controller.resize(to: frame)

        #expect(panel.calls.isEmpty)
    }

    @Test("a drawer that was resized falls from its new place")
    func fallAfterResize() {
        let (controller, panel) = make()
        controller.rise(to: frame)
        let narrower = CGRect(x: 200, y: 16, width: 1080, height: 167)
        controller.resize(to: narrower)

        controller.fall()

        #expect(
            panel.calls.last
                == .animate(
                    narrower.offsetBy(dx: 0, dy: -DrawerMotion.travel), 0, DrawerMotion.fall))
    }

    // MARK: - The numbers

    @Test("the rise is the prototype's: 220 ms and a gentle landing, with the fade 160 ms")
    func riseNumbers() {
        #expect(DrawerMotion.rise.frameDuration == 0.22)
        #expect(DrawerMotion.rise.fadeDuration == 0.16)
        #expect(DrawerMotion.rise.curve == .rise)
        #expect(DrawerMotion.fall.frameDuration == 0.16)
        #expect(DrawerMotion.fall.curve == .easeIn)
        #expect(DrawerMotion.travel == 48)
    }

    @Test("stepping aside takes 125 ms, move and fade alike, slow at first like the fall")
    func awayNumbers() {
        #expect(DrawerMotion.away.frameDuration == 0.125)
        #expect(DrawerMotion.away.fadeDuration == 0.125)
        #expect(DrawerMotion.away.curve == .easeIn)
    }

    @Test("the curves are the system's ease in and ease out, and the prototype's for the rise")
    func curves() {
        func points(_ function: CAMediaTimingFunction) -> [Float] {
            (0..<4).flatMap { index -> [Float] in
                var point: [Float] = [0, 0]
                function.getControlPoint(at: index, values: &point)
                return point
            }
        }

        #expect(
            points(DrawerPanel.timing(for: .rise))
                == points(CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)))
        #expect(
            points(DrawerPanel.timing(for: .easeIn))
                == points(CAMediaTimingFunction(name: .easeIn)))
        #expect(
            points(DrawerPanel.timing(for: .easeOut))
                == points(CAMediaTimingFunction(name: .easeOut)))
        #expect(points(DrawerPanel.timing(for: .rise)) != points(DrawerPanel.timing(for: .easeIn)))
    }
}
