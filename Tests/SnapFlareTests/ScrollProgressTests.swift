import Testing

@testable import SnapFlare

struct ScrollProgressTests {
    private let moved = ScrollStitchOutcome.moved(by: 100, appended: 100)

    private func progress(height: Int = 800, maximum: Int = 30_000) -> ScrollProgress {
        ScrollProgress(height: height, maximumHeight: maximum)
    }

    private func record(
        _ progress: inout ScrollProgress, _ outcome: ScrollStitchOutcome, height: Int? = nil,
        atMilliseconds milliseconds: Int, reachedLimit: Bool = false
    ) {
        progress.record(
            outcome, height: height ?? progress.height, reachedLimit: reachedLimit,
            at: .milliseconds(milliseconds))
    }

    // MARK: The way forward

    @Test("a capture begins ready, with the height of the first picture")
    func begins() {
        let progress = progress(height: 812)
        #expect(progress.display == ScrollDisplay(phase: .ready, height: 812))
    }

    @Test("pictures that did not change leave a capture ready until the page moves")
    func standingStill() {
        var progress = progress()
        for step in 1...80 {
            record(&progress, .unchanged, atMilliseconds: step * 50)
        }
        #expect(progress.phase == .ready)
    }

    @Test("a picture that moved makes the capture go on, with the new height")
    func moving() {
        var progress = progress()
        record(&progress, moved, height: 900, atMilliseconds: 50)
        #expect(progress.display == ScrollDisplay(phase: .capturing, height: 900))
    }

    @Test("two seconds without movement after it moved make the capture paused, no sooner")
    func pausing() {
        var progress = progress()
        record(&progress, moved, height: 900, atMilliseconds: 1_000)
        record(&progress, .unchanged, atMilliseconds: 2_950)
        #expect(progress.phase == .capturing)
        record(&progress, .unchanged, atMilliseconds: 3_000)
        #expect(progress.phase == .paused)
        record(&progress, moved, height: 1_000, atMilliseconds: 3_050)
        #expect(progress.phase == .capturing)
    }

    // MARK: Pictures that do not fit

    @Test("one or two pictures that do not fit are not told to the user, the third is")
    func lostAfterThree() {
        var progress = progress()
        record(&progress, moved, height: 900, atMilliseconds: 50)
        record(&progress, .unmatched(.noMatch), atMilliseconds: 100)
        record(&progress, .unmatched(.noMatch), atMilliseconds: 150)
        #expect(progress.phase == .capturing)
        record(&progress, .unmatched(.noMatch), atMilliseconds: 200)
        #expect(progress.phase == .lostTrack(.tooFast))
    }

    @Test("a picture that fits in between starts the count again")
    func aFitStartsOver() {
        var progress = progress()
        record(&progress, moved, height: 900, atMilliseconds: 50)
        record(&progress, .unmatched(.noMatch), atMilliseconds: 100)
        record(&progress, .unmatched(.noMatch), atMilliseconds: 150)
        record(&progress, .unchanged, atMilliseconds: 200)
        record(&progress, .unmatched(.noMatch), atMilliseconds: 250)
        record(&progress, .unmatched(.noMatch), atMilliseconds: 300)
        #expect(progress.phase == .capturing)
    }

    @Test("a plain or repeating page is told apart from a page that went too far")
    func causes() {
        var unclear = progress()
        for step in 1...3 {
            record(&unclear, .unmatched(.ambiguous), atMilliseconds: step * 50)
        }
        #expect(unclear.phase == .lostTrack(.unclear))

        var plain = progress()
        for step in 1...3 {
            record(&plain, .unmatched(.tooLittleDetail), atMilliseconds: step * 50)
        }
        #expect(plain.phase == .lostTrack(.unclear))

        let tooFastReasons: [ScrollMismatch] = [.noMatch, .gap, .differentSize]
        for reason in tooFastReasons {
            var tooFast = progress()
            for step in 1...3 {
                record(&tooFast, .unmatched(reason), atMilliseconds: step * 50)
            }
            #expect(tooFast.phase == .lostTrack(.tooFast), "\(reason)")
        }
    }

    @Test("the cause is the one of the latest picture that did not fit")
    func latestCause() {
        var progress = progress()
        record(&progress, .unmatched(.noMatch), atMilliseconds: 50)
        record(&progress, .unmatched(.noMatch), atMilliseconds: 100)
        record(&progress, .unmatched(.ambiguous), atMilliseconds: 150)
        #expect(progress.phase == .lostTrack(.unclear))
        record(&progress, .unmatched(.gap), atMilliseconds: 200)
        #expect(progress.phase == .lostTrack(.tooFast))
    }

    @Test("a picture that fits again ends the trouble, whether the page moved or not")
    func recovery() {
        var moving = progress()
        record(&moving, moved, height: 900, atMilliseconds: 50)
        for step in 1...3 {
            record(&moving, .unmatched(.gap), atMilliseconds: 50 + step * 50)
        }
        #expect(moving.phase == .lostTrack(.tooFast))
        record(&moving, moved, height: 1_000, atMilliseconds: 250)
        #expect(moving.phase == .capturing)

        var standing = progress()
        record(&standing, moved, height: 900, atMilliseconds: 50)
        for step in 1...3 {
            record(&standing, .unmatched(.gap), atMilliseconds: 50 + step * 50)
        }
        record(&standing, .unchanged, atMilliseconds: 250)
        #expect(standing.phase == .capturing)
    }

    // MARK: The limit

    @Test("within a tenth of the limit the capture says so, and not before")
    func nearLimit() {
        var progress = progress(maximum: 30_000)
        record(&progress, moved, height: 26_999, atMilliseconds: 50)
        #expect(progress.phase == .capturing)
        record(&progress, moved, height: 27_000, atMilliseconds: 100)
        #expect(progress.phase == .nearLimit)
        record(&progress, moved, height: 29_999, atMilliseconds: 150)
        #expect(progress.phase == .nearLimit)
    }

    @Test("a capture is at the limit for as long as its picture is as tall as it may get")
    func atLimit() {
        var progress = progress(maximum: 30_000)
        record(&progress, moved, height: 30_000, atMilliseconds: 50, reachedLimit: true)
        #expect(progress.display == ScrollDisplay(phase: .atLimit, height: 30_000))
        // Pictures that change nothing, or that do not fit, do not take it back.
        record(&progress, .unchanged, atMilliseconds: 100, reachedLimit: true)
        record(&progress, .unmatched(.noMatch), atMilliseconds: 150, reachedLimit: true)
        record(&progress, .unmatched(.noMatch), atMilliseconds: 200, reachedLimit: true)
        record(&progress, .unmatched(.noMatch), atMilliseconds: 250, reachedLimit: true)
        #expect(progress.phase == .atLimit)
    }

    @Test("a capture is not at the limit any more when the picture gets shorter than it may be")
    func backFromTheLimit() {
        var progress = progress(maximum: 30_000)
        record(&progress, moved, height: 30_000, atMilliseconds: 50, reachedLimit: true)
        #expect(progress.phase == .atLimit)

        record(&progress, moved, height: 29_000, atMilliseconds: 100)
        #expect(progress.display == ScrollDisplay(phase: .nearLimit, height: 29_000))
        record(&progress, moved, height: 20_000, atMilliseconds: 150)
        #expect(progress.display == ScrollDisplay(phase: .capturing, height: 20_000))

        record(&progress, moved, height: 30_000, atMilliseconds: 200, reachedLimit: true)
        #expect(progress.phase == .atLimit)
    }

    @Test("trouble with the pictures is shown before nearness to the limit, the limit before both")
    func order() {
        var progress = progress(maximum: 30_000)
        record(&progress, moved, height: 28_000, atMilliseconds: 50)
        #expect(progress.phase == .nearLimit)
        for step in 1...3 {
            record(&progress, .unmatched(.noMatch), atMilliseconds: 50 + step * 50)
        }
        #expect(progress.phase == .lostTrack(.tooFast))
        record(&progress, moved, height: 30_000, atMilliseconds: 250, reachedLimit: true)
        #expect(progress.phase == .atLimit)
    }

    @Test("a first picture can be at the limit already")
    func startsAtLimit() {
        let progress = ScrollProgress(height: 500, maximumHeight: 500, reachedLimit: true)
        #expect(progress.phase == .atLimit)
    }

    // MARK: Tones

    @Test("each phase has the tone the frame is drawn in")
    func tones() {
        #expect(ScrollPhase.ready.tone == .normal)
        #expect(ScrollPhase.capturing.tone == .normal)
        #expect(ScrollPhase.paused.tone == .normal)
        #expect(ScrollPhase.finishing.tone == .normal)
        #expect(ScrollPhase.lostTrack(.tooFast).tone == .attention)
        #expect(ScrollPhase.lostTrack(.unclear).tone == .attention)
        #expect(ScrollPhase.nearLimit.tone == .attention)
        #expect(ScrollPhase.atLimit.tone == .stop)
    }
}
