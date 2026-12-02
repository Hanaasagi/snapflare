import AppKit
import Foundation
import Testing

@testable import SnapFlare

/// What the user sees of the automatic mosaic over the picture (F-103, M6.2): the veil and the
/// capsule while it detects, the note when it is over, and where the mouse goes. The overlay
/// follows the controller, which has tests of its own; here the controller has a detector and a
/// clock that a test moves by hand, and the fades are logged instead of played, so that a test
/// sees what was asked of the animation and when it ended. What the animation looks like is for
/// the previews and for L4.
@MainActor
@Suite("AutoMosaicOverlay")
struct AutoMosaicOverlayTests {
    private let english = Locale(identifier: "en")

    /// What the overlay asked of the animation and of VoiceOver, and what the system says about
    /// motion.
    @MainActor
    private final class Log {
        var fades: [String] = []
        /// Where each fade began: the alpha that the view had when it was asked to fade.
        var starts: [String] = []
        var announced: [String] = []
        var reduceMotion = false
        /// Whether a fade ends when a test says so, instead of at once.
        var holdsFades = false
        private var pending: [@MainActor () -> Void] = []
        weak var overlay: AutoMosaicOverlayView?

        /// Does what the real fade does at the start: the view has its alpha at once.
        func fade(
            _ view: NSView, to alpha: CGFloat, over duration: TimeInterval,
            then completion: @escaping @MainActor () -> Void
        ) {
            fades.append("\(name(of: view)) \(alpha) \(duration)")
            starts.append("\(name(of: view)) from \(view.alphaValue)")
            view.alphaValue = alpha
            if holdsFades {
                pending.append(completion)
            } else {
                completion()
            }
        }

        /// Ends the fades that were held.
        func endFades() {
            let ended = pending
            pending = []
            for completion in ended { completion() }
        }

        private func name(of view: NSView) -> String {
            if view === overlay?.veil { return "veil" }
            if view === overlay?.capsule { return "capsule" }
            if view === overlay?.note { return "note" }
            return "unknown"
        }
    }

    @MainActor
    private struct Rig {
        let overlay: AutoMosaicOverlayView
        let parent: NSView
        let auto: AutoMosaic
        let gate: DetectionGate
        let sleeper: ManualSleeper
        let log: Log

        /// Ends whatever is still waiting, so that no test leaves a task behind.
        func release() {
            auto.cancel()
            gate.releaseAll()
            sleeper.finishAll()
        }
    }

    /// An overlay over a view of `size`, pinned to its edges as it is over the canvas, and a
    /// controller with a detector and a clock that the test moves.
    private func makeRig(
        dim: AutoMosaicVeilDim = .none, locale: Locale? = nil, reduceMotion: Bool = false,
        holdFades: Bool = false, size: CGSize = CGSize(width: 800, height: 500)
    ) -> Rig {
        let state = EditorState(
            imageSize: CGSize(width: 400, height: 300), viewport: CGSize(width: 800, height: 600))
        let gate = DetectionGate()
        let sleeper = ManualSleeper()
        let auto = AutoMosaic(
            state: state, detect: { try await gate.detect() }, sleep: { await sleeper.sleep($0) })
        let log = Log()
        log.reduceMotion = reduceMotion
        log.holdsFades = holdFades
        let overlay = AutoMosaicOverlayView(
            auto: auto, dim: dim, locale: locale ?? english, reduceMotion: { log.reduceMotion },
            announce: { log.announced.append($0) },
            fade: { view, alpha, duration, completion in
                log.fade(view, to: alpha, over: duration, then: completion)
            })
        log.overlay = overlay
        let parent = NSView(frame: CGRect(origin: .zero, size: size))
        overlay.translatesAutoresizingMaskIntoConstraints = false
        parent.addSubview(overlay)
        NSLayoutConstraint.activate([
            overlay.topAnchor.constraint(equalTo: parent.topAnchor),
            overlay.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
            overlay.bottomAnchor.constraint(equalTo: parent.bottomAnchor),
        ])
        parent.layoutSubtreeIfNeeded()
        return Rig(
            overlay: overlay, parent: parent, auto: auto, gate: gate, sleeper: sleeper, log: log)
    }

    private var phone: SensitiveRegion {
        SensitiveRegion(
            rect: CGRect(x: 20, y: 20, width: 120, height: 16), categories: [.phoneNumber])
    }

    /// Begins a detection and lets the time of the veil pass, so that the veil is on.
    private func showTheVeil(_ rig: Rig, call: Int = 1) async throws {
        let sleeping = rig.sleeper.sleeping.count
        rig.auto.buttonTapped()
        await rig.gate.untilCalled(call)
        await rig.sleeper.untilSleeping(sleeping + 1)
        let timer = try #require(rig.auto.veilTimer)
        rig.sleeper.finishAll()
        await timer.value
        #expect(rig.auto.isVeilShown)
    }

    /// Ends the detection that is on, with these regions.
    private func finish(_ rig: Rig, with regions: [SensitiveRegion]) async throws {
        let detection = try #require(rig.auto.detection)
        rig.gate.succeed(regions)
        await detection.value
    }

    /// Where the middle of `view` is, in the view that the overlay is in: where the mouse is when
    /// it is on `view`.
    private func middle(of view: NSView, in rig: Rig) -> CGPoint {
        rig.parent.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), from: view)
    }

    // MARK: The veil and the capsule

    @Test("nothing shows until the controller says so")
    func startsEmpty() {
        let rig = makeRig()
        defer { rig.release() }

        #expect(!rig.overlay.isVeilVisible)
        #expect(!rig.overlay.isNoteVisible)
        #expect(rig.overlay.veil.isHidden)
        #expect(rig.overlay.capsule.isHidden)
        #expect(rig.overlay.note.isHidden)
        #expect(!rig.overlay.veil.isSweeping)
        #expect(!rig.overlay.capsule.isSpinning)
        // Each one comes in from nothing.
        #expect(rig.overlay.veil.alphaValue == 0)
        #expect(rig.overlay.capsule.alphaValue == 0)
        #expect(rig.overlay.note.alphaValue == 0)
        #expect(rig.log.fades.isEmpty)
        #expect(rig.log.announced.isEmpty)
    }

    @Test(
        "the veil has the dimming that the overlay was made with",
        arguments: [AutoMosaicVeilDim.none, AutoMosaicVeilDim(amount: 0.2)])
    func veilDim(dim: AutoMosaicVeilDim) {
        let rig = makeRig(dim: dim)
        defer { rig.release() }

        #expect(rig.overlay.veil.dim == dim)
    }

    @Test("the veil and the capsule come in together, and the band and the spinner begin")
    func veilComes() async throws {
        let rig = makeRig()
        defer { rig.release() }

        try await showTheVeil(rig)

        #expect(rig.overlay.isVeilVisible)
        #expect(!rig.overlay.veil.isHidden)
        #expect(!rig.overlay.capsule.isHidden)
        #expect(rig.overlay.veil.isSweeping)
        #expect(rig.overlay.capsule.isSpinning)
        #expect(rig.log.fades.count == 2)
        #expect(Set(rig.log.fades) == ["veil 1.0 0.15", "capsule 1.0 0.15"])
        #expect(rig.log.announced.isEmpty)
    }

    @Test("when the regions are on the veil and the capsule fade out, and then they are gone")
    func veilGoes() async throws {
        let rig = makeRig()
        defer { rig.release() }
        try await showTheVeil(rig)
        rig.log.fades.removeAll()

        try await finish(rig, with: [phone])

        #expect(!rig.overlay.isVeilVisible)
        let faded = rig.log.fades.filter { !$0.hasPrefix("note") }
        #expect(faded.count == 2)
        #expect(Set(faded) == ["veil 0.0 0.25", "capsule 0.0 0.25"])
        #expect(rig.overlay.veil.isHidden)
        #expect(rig.overlay.capsule.isHidden)
        #expect(!rig.overlay.veil.isSweeping)
        #expect(!rig.overlay.capsule.isSpinning)
    }

    @Test("the band and the spinner go on until the fade has ended")
    func veilFadesBeforeItIsGone() async throws {
        let rig = makeRig(holdFades: true)
        defer { rig.release() }
        try await showTheVeil(rig)
        rig.log.endFades()

        try await finish(rig, with: [])

        #expect(!rig.overlay.isVeilVisible)
        #expect(!rig.overlay.veil.isHidden)
        #expect(!rig.overlay.capsule.isHidden)
        #expect(rig.overlay.veil.isSweeping)
        #expect(rig.overlay.capsule.isSpinning)

        rig.log.endFades()

        #expect(rig.overlay.veil.isHidden)
        #expect(rig.overlay.capsule.isHidden)
        #expect(!rig.overlay.veil.isSweeping)
        #expect(!rig.overlay.capsule.isSpinning)
    }

    @Test("a veil that is on again before the old one has faded is not taken away by it")
    func veilBackBeforeItWent() async throws {
        let rig = makeRig(holdFades: true)
        defer { rig.release() }
        try await showTheVeil(rig)
        rig.log.endFades()
        let detection = try #require(rig.auto.detection)
        rig.gate.fail()
        await detection.value
        #expect(!rig.overlay.isVeilVisible)

        // A failure is not the answer: the next tap detects again, and the veil comes back
        // while the fade of the old one is still on its way.
        try await showTheVeil(rig, call: 2)
        rig.log.endFades()

        #expect(rig.overlay.isVeilVisible)
        #expect(!rig.overlay.veil.isHidden)
        #expect(!rig.overlay.capsule.isHidden)
        #expect(rig.overlay.veil.isSweeping)
        #expect(rig.overlay.capsule.isSpinning)
    }

    @Test("with less motion the veil is the wash alone, and the setting is read when it comes")
    func lessMotion() async throws {
        let rig = makeRig(reduceMotion: true)
        defer { rig.release() }

        try await showTheVeil(rig)

        #expect(rig.overlay.isVeilVisible)
        #expect(!rig.overlay.veil.isHidden)
        #expect(!rig.overlay.veil.isSweeping)

        rig.auto.stop()
        rig.log.reduceMotion = false
        try await showTheVeil(rig, call: 2)

        #expect(rig.overlay.veil.isSweeping)
    }

    @Test("an overlay made while the veil is on has the veil on")
    func madeWhileTheVeilIsOn() async throws {
        let rig = makeRig()
        defer { rig.release() }
        try await showTheVeil(rig)

        let late = AutoMosaicOverlayView(
            auto: rig.auto, dim: .none, locale: english, reduceMotion: { false },
            announce: { _ in }, fade: { _, _, _, completion in completion() })

        #expect(late.isVeilVisible)
        #expect(!late.veil.isHidden)
        #expect(!late.capsule.isHidden)
        #expect(late.veil.isSweeping)
        #expect(late.capsule.isSpinning)
    }

    // MARK: The words

    @Test("the capsule says that it looks, and has the words of the Stop")
    func capsuleWords() async throws {
        let rig = makeRig()
        defer { rig.release() }
        try await showTheVeil(rig)
        #expect(rig.overlay.capsule.text == AutoMosaicText.capsule(locale: english))
        #expect(rig.overlay.capsule.stopButton.title == AutoMosaicText.stop(locale: english))
    }

    @Test("the words are in the language of the locale")
    func wordsFollowTheLocale() async throws {
        let chinese = Locale(identifier: "zh-Hans")
        let rig = makeRig(locale: chinese)
        defer { rig.release() }
        try await showTheVeil(rig)

        #expect(rig.overlay.capsule.text == AutoMosaicText.capsule(locale: chinese))
        #expect(rig.overlay.capsule.text != AutoMosaicText.capsule(locale: english))
        #expect(rig.overlay.capsule.stopButton.title == AutoMosaicText.stop(locale: chinese))
        #expect(rig.overlay.capsule.stopButton.title != AutoMosaicText.stop(locale: english))

        try await finish(rig, with: [phone])

        let said = AutoMosaicText.toast(.applied(1), locale: chinese)
        #expect(rig.overlay.note.text == said)
        #expect(rig.log.announced == [said])
    }

    // MARK: Stop

    @Test("the Stop button of the capsule stops the detection")
    func stopButton() async throws {
        let rig = makeRig()
        defer { rig.release() }
        try await showTheVeil(rig)

        rig.overlay.capsule.stopButton.performClick(nil)

        #expect(!rig.auto.isDetecting)
        #expect(!rig.overlay.isVeilVisible)
    }

    // MARK: The mouse

    @Test(
        "only the Stop button takes the mouse: the rest of the veil, the capsule and the note do not"
    )
    func mouse() async throws {
        let rig = makeRig(holdFades: true)
        defer { rig.release() }
        try await showTheVeil(rig)
        let capsule = rig.overlay.capsule
        let stop = capsule.stopButton

        #expect(rig.overlay.hitTest(middle(of: stop, in: rig)) === stop)
        #expect(rig.overlay.hitTest(middle(of: capsule.label, in: rig)) == nil)
        #expect(rig.overlay.hitTest(middle(of: capsule.spinner, in: rig)) == nil)
        let edge = CGPoint(x: capsule.frame.minX + 2, y: capsule.frame.midY)
        #expect(rig.overlay.hitTest(edge) == nil)
        #expect(rig.overlay.hitTest(middle(of: rig.overlay, in: rig)) == nil)
        for corner in [
            CGPoint(x: 1, y: 1), CGPoint(x: rig.parent.bounds.maxX - 1, y: 1),
            CGPoint(x: 1, y: rig.parent.bounds.maxY - 1),
            CGPoint(x: rig.parent.bounds.maxX - 1, y: rig.parent.bounds.maxY - 1),
        ] {
            #expect(rig.overlay.hitTest(corner) == nil)
        }

        // The note comes while the veil is still going: it does not take the mouse either.
        try await finish(rig, with: [phone])
        #expect(!rig.overlay.note.isHidden)
        #expect(rig.overlay.hitTest(middle(of: rig.overlay.note, in: rig)) == nil)
    }

    @Test("with no veil on, nothing takes the mouse, not even where the button is")
    func noVeilNoMouse() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let stop = rig.overlay.capsule.stopButton
        #expect(rig.overlay.hitTest(middle(of: stop, in: rig)) == nil)

        try await showTheVeil(rig)
        #expect(rig.overlay.hitTest(middle(of: stop, in: rig)) === stop)

        try await finish(rig, with: [])
        #expect(rig.overlay.capsule.isHidden)
        #expect(rig.overlay.hitTest(middle(of: stop, in: rig)) == nil)
    }

    // MARK: The pointer

    @Test(
        "the capsule has the pointer where it is, while it is on; the rest of the picture has not")
    func capsuleCovers() async throws {
        let rig = makeRig()
        defer { rig.release() }
        let capsule = rig.overlay.capsule
        let inside = middle(of: capsule, in: rig)
        // The capsule is not on yet: there is nothing there for the pointer to be over.
        #expect(!rig.overlay.capsuleCovers(windowPoint: inside))

        try await showTheVeil(rig)
        #expect(rig.overlay.capsuleCovers(windowPoint: inside))

        // All of it, as far as its edge, and not beyond.
        let frame = rig.parent.convert(capsule.bounds, from: capsule)
        let near = [
            CGPoint(x: frame.minX + 1, y: frame.minY + 1),
            CGPoint(x: frame.maxX - 1, y: frame.minY + 1),
            CGPoint(x: frame.minX + 1, y: frame.maxY - 1),
            CGPoint(x: frame.maxX - 1, y: frame.maxY - 1),
        ]
        for point in near { #expect(rig.overlay.capsuleCovers(windowPoint: point), "\(point)") }
        let beyond = [
            CGPoint(x: frame.minX - 2, y: frame.midY), CGPoint(x: frame.maxX + 2, y: frame.midY),
            CGPoint(x: frame.midX, y: frame.minY - 2), CGPoint(x: frame.midX, y: frame.maxY + 2),
        ]
        for point in beyond { #expect(!rig.overlay.capsuleCovers(windowPoint: point), "\(point)") }

        // The veil that is around it lets the mouse through, and the pointer with it.
        #expect(!rig.overlay.capsuleCovers(windowPoint: middle(of: rig.overlay, in: rig)))

        try await finish(rig, with: [phone])
        #expect(capsule.isHidden)
        #expect(!rig.overlay.capsuleCovers(windowPoint: inside))
    }

    @Test("the point is a point of the window, whether or not the picture is at its corner")
    func capsuleCoversInTheWindow() async throws {
        let rig = makeRig()
        defer { rig.release() }
        // The window is a larger view, and the picture is not at its corner.
        let window = NSView(frame: CGRect(x: 0, y: 0, width: 1000, height: 700))
        window.addSubview(rig.parent)
        rig.parent.setFrameOrigin(CGPoint(x: 60, y: 90))
        try await showTheVeil(rig)

        let capsule = rig.overlay.capsule
        let center = CGPoint(x: capsule.bounds.midX, y: capsule.bounds.midY)
        let inWindow = capsule.convert(center, to: nil)
        #expect(rig.overlay.capsuleCovers(windowPoint: inWindow))

        // The same place, counted from the corner of the overlay, is another place in the window.
        let inOverlay = rig.overlay.convert(center, from: capsule)
        #expect(inOverlay != inWindow)
        #expect(!rig.overlay.capsuleCovers(windowPoint: inOverlay))
    }

    @Test("the note does not have the pointer: it lets the mouse through, and the tool goes on")
    func noteDoesNotCover() async throws {
        let rig = makeRig()
        defer { rig.release() }
        try await showTheVeil(rig)
        try await finish(rig, with: [phone])
        #expect(!rig.overlay.note.isHidden)
        #expect(!rig.overlay.capsuleCovers(windowPoint: middle(of: rig.overlay.note, in: rig)))
    }

    // MARK: Where they are

    @Test("the capsule hangs 12 points from the top edge, the note stands 20 above the bottom edge")
    func places() async throws {
        let rig = makeRig(holdFades: true)
        defer { rig.release() }
        try await showTheVeil(rig)
        // The note comes while the capsule is still fading out, so both are on.
        try await finish(rig, with: [phone])
        #expect(!rig.overlay.capsule.isHidden)
        #expect(!rig.overlay.note.isHidden)

        for size in [CGSize(width: 800, height: 500), CGSize(width: 1100, height: 640)] {
            rig.parent.setFrameSize(size)
            rig.parent.layoutSubtreeIfNeeded()

            let bounds = rig.overlay.bounds
            #expect(bounds.size == size)
            // Centered as far as a frame on whole points can be: a width that is odd leaves half
            // a point to one side, which is as close as it gets.
            let capsule = rig.overlay.capsule.frame
            #expect(abs(capsule.midX - bounds.midX) <= 0.5)
            #expect(bounds.maxY - capsule.maxY == 12)
            let note = rig.overlay.note.frame
            #expect(abs(note.midX - bounds.midX) <= 0.5)
            #expect(note.minY == 20)
            #expect(rig.overlay.veil.frame == bounds)
        }
    }

    @Test("the veil is under the capsule, and the note is over both")
    func order() {
        let rig = makeRig()
        defer { rig.release() }

        #expect(rig.overlay.subviews == [rig.overlay.veil, rig.overlay.capsule, rig.overlay.note])
        #expect(!rig.overlay.isAccessibilityElement())
        #expect(!rig.overlay.acceptsFirstResponder)
    }

    // MARK: The note

    @Test("the note comes with the result, with its words, and is read out")
    func noteComes() async throws {
        let rig = makeRig()
        defer { rig.release() }
        try await showTheVeil(rig)
        rig.log.fades.removeAll()

        try await finish(rig, with: [phone])

        let said = AutoMosaicText.toast(.applied(1), locale: english)
        #expect(rig.overlay.isNoteVisible)
        #expect(!rig.overlay.note.isHidden)
        #expect(rig.overlay.note.text == said)
        #expect(rig.log.fades.contains("note 1.0 0.15"))
        #expect(rig.log.announced == [said])
    }

    @Test("the note goes when its time is up, with a fade, and nothing is read out")
    func noteGoes() async throws {
        let rig = makeRig()
        defer { rig.release() }
        try await showTheVeil(rig)
        try await finish(rig, with: [phone])
        await rig.sleeper.untilSleeping(1)
        let timer = try #require(rig.auto.toastTimer)
        rig.log.fades.removeAll()

        rig.sleeper.finishAll()
        await timer.value

        #expect(rig.auto.toast == nil)
        #expect(!rig.overlay.isNoteVisible)
        #expect(rig.log.fades == ["note 0.0 0.25"])
        #expect(rig.overlay.note.isHidden)
        #expect(rig.log.announced == [AutoMosaicText.toast(.applied(1), locale: english)])
    }

    @Test("the same note once more comes in once more, and is read out once more")
    func sameNoteOnceMore() async throws {
        let rig = makeRig()
        defer { rig.release() }
        try await showTheVeil(rig)
        try await finish(rig, with: [])
        let said = AutoMosaicText.toast(.nothingFound, locale: english)
        #expect(rig.log.announced == [said])
        rig.log.fades.removeAll()

        rig.log.starts.removeAll()

        // What the detection found is kept, so a tap gives the same answer at once.
        rig.auto.buttonTapped()

        #expect(rig.auto.toast == .nothingFound)
        #expect(rig.overlay.isNoteVisible)
        #expect(rig.log.fades == ["note 1.0 0.15"])
        // It comes in from nothing, though the one before was still on.
        #expect(rig.log.starts == ["note from 0.0"])
        #expect(rig.log.announced == [said, said])
    }

    @Test("a note that is on again before the old one has faded is not taken away by it")
    func noteBackBeforeItWent() async throws {
        let rig = makeRig(holdFades: true)
        defer { rig.release() }
        try await showTheVeil(rig)
        try await finish(rig, with: [])
        rig.log.endFades()
        await rig.sleeper.untilSleeping(1)
        let timer = try #require(rig.auto.toastTimer)
        rig.sleeper.finishAll()
        await timer.value
        #expect(!rig.overlay.isNoteVisible)
        #expect(!rig.overlay.note.isHidden)

        // The kept answer is the same note again, while the fade of the old one is on its way.
        rig.auto.buttonTapped()
        rig.log.endFades()

        #expect(rig.overlay.isNoteVisible)
        #expect(!rig.overlay.note.isHidden)
    }

    @Test("a note takes the place of the one on, with its own words, and is read out too")
    func noteReplaced() async throws {
        let rig = makeRig()
        defer { rig.release() }
        try await showTheVeil(rig)
        let detection = try #require(rig.auto.detection)
        rig.gate.fail()
        await detection.value
        let failed = AutoMosaicText.toast(.failed, locale: english)
        #expect(rig.overlay.note.text == failed)

        // A failure is not the answer: the next tap detects again, while the note is still on.
        rig.auto.buttonTapped()
        await rig.gate.untilCalled(2)
        try await finish(rig, with: [phone])

        let applied = AutoMosaicText.toast(.applied(1), locale: english)
        #expect(rig.overlay.isNoteVisible)
        #expect(rig.overlay.note.text == applied)
        #expect(rig.log.announced == [failed, applied])
    }

    @Test("when the window closes the veil and the note go")
    func closing() async throws {
        let rig = makeRig()
        defer { rig.release() }
        try await showTheVeil(rig)
        rig.auto.cancel()
        // The detection that was stopped ends in its own time, and its result is thrown away.
        rig.gate.releaseAll()
        #expect(!rig.overlay.isVeilVisible)
        #expect(rig.overlay.veil.isHidden)
        #expect(rig.overlay.capsule.isHidden)

        try await showTheVeil(rig, call: 2)
        try await finish(rig, with: [])
        #expect(rig.overlay.isNoteVisible)
        rig.auto.cancel()
        #expect(!rig.overlay.isNoteVisible)
        #expect(rig.overlay.note.isHidden)
    }

    // MARK: The real fades

    /// Starts a fade with `start`, which is given what tells the end of it, and waits for the end:
    /// `true` when it came, `false` when `limit` was up first.
    ///
    /// The limit is a job of the main actor, like the end, and the jobs of an actor take their
    /// turns in the order they are due. On a full run the whole suite is queued for that actor, so
    /// both come late, but the limit does not come in ahead of an end that was due sooner. A poll
    /// that reads a deadline at its own turn does: that turn is the first to come, and it gives up
    /// on an end that waits right behind it.
    private func endCame(
        limit: Duration = .seconds(10),
        after start: (@escaping @MainActor () -> Void) -> Void
    ) async -> Bool {
        let (events, sink) = AsyncStream.makeStream(of: Bool.self)
        start { sink.yield(true) }
        let timer = Task { @MainActor in
            try? await Task.sleep(for: limit)
            sink.yield(false)
        }
        defer { timer.cancel() }
        for await came in events { return came }
        return false
    }

    @Test("a fade gives the view its alpha at once, shows the way there, and ends by the clock")
    func realFade() async throws {
        let view = NSView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        view.wantsLayer = true
        view.alphaValue = 0
        var ended = false

        let came = await endCame { end in
            AutoMosaicOverlayView.animate(view, to: 1, over: 0.05) {
                ended = true
                end()
            }

            // The end is a job of this actor: it cannot come before this closure returns.
            #expect(view.alphaValue == 1)
            let way =
                view.layer?.animation(forKey: AutoMosaicOverlayView.fadeKey) as? CABasicAnimation
            #expect(way?.keyPath == "opacity")
            #expect(way?.fromValue as? Float == 0)
            #expect(way?.toValue as? Float == 1)
            #expect(way?.duration == 0.05)
            #expect(!ended)
        }
        #expect(came)

        // The next fade takes the place of the one that was, and goes the other way.
        AutoMosaicOverlayView.animate(view, to: 0, over: 0.25) {}
        #expect(view.alphaValue == 0)
        let back = try #require(
            view.layer?.animation(forKey: AutoMosaicOverlayView.fadeKey) as? CABasicAnimation)
        #expect(back.fromValue as? Float == 1)
        #expect(back.toValue as? Float == 0)
        #expect(back.duration == 0.25)
    }

    @Test("a fade does not end before the time it was given")
    func fadeEndsInItsTime() async throws {
        let view = NSView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        var ended = false

        // Long enough that no busy machine makes the nap below last as long.
        AutoMosaicOverlayView.animate(view, to: 1, over: 30) { ended = true }
        try await Task.sleep(for: .milliseconds(50))

        #expect(!ended)
    }

    @Test("a view with no layer still has its alpha and its end")
    func fadeWithoutALayer() async {
        let view = NSView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))

        let came = await endCame { end in
            AutoMosaicOverlayView.animate(view, to: 0.5, over: 0.01, then: end)
        }

        #expect(view.alphaValue == 0.5)
        #expect(came)
    }
}
