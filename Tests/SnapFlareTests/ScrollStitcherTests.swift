import CoreGraphics
import Testing

@testable import SnapFlare

struct ScrollStitcherTests {
    /// Frames of 112 by 120 pixels, from a page of 1,200 rows; small, so that the tests are fast,
    /// and with small chunks in the canvas, so that the pictures cross a few of them.
    private let page = ScrollDocument(width: 112, height: 1_200)
    private let frameHeight = 120

    private func settings(
        maximumHeight: Int = 30_000, settleMargin: Int? = nil,
        estimator: any ScrollShiftEstimating = ScrollShiftEstimator()
    ) -> ScrollStitchSettings {
        ScrollStitchSettings(
            maximumHeight: maximumHeight, estimator: estimator, settleMargin: settleMargin,
            chunkHeight: 64)
    }

    /// Stitches the frames of `scene` at `offsets` one after the other.
    private func stitch(
        _ scene: ScrollScene, _ offsets: [Int], settings: ScrollStitchSettings? = nil
    ) throws -> (stitcher: ScrollStitcher, outcomes: [ScrollStitchOutcome]) {
        let settings = settings ?? self.settings()
        let stitcher = try #require(
            ScrollStitcher(firstFrame: scene.frame(at: offsets[0], number: 0), settings: settings))
        var outcomes: [ScrollStitchOutcome] = []
        for (number, offset) in offsets.dropFirst().enumerated() {
            outcomes.append(stitcher.add(scene.frame(at: offset, number: number + 1)))
        }
        return (stitcher, outcomes)
    }

    private func picture(of stitcher: ScrollStitcher) throws -> [UInt8] {
        ScrollPicture.bytes(of: try #require(stitcher.finish()).image)
    }

    /// The columns of a picture that is `width` pixels wide.
    private func columns(_ bytes: [UInt8], width: Int, _ range: Range<Int>) -> [UInt8] {
        stride(from: 0, to: bytes.count, by: width * 4).flatMap {
            Array(bytes[($0 + range.lowerBound * 4)..<($0 + range.upperBound * 4)])
        }
    }

    // MARK: Plain scrolling

    @Test("the first frame alone is a picture")
    func firstFrameOnly() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let stitcher = try #require(
            ScrollStitcher(firstFrame: scene.frame(at: 300), settings: settings()))
        #expect(stitcher.height == 120)
        let result = try #require(stitcher.finish())
        #expect(result.image.height == 120)
        #expect(!result.isIncomplete)
        #expect(!result.reachedLimit)
        #expect(ScrollPicture.bytes(of: result.image) == page.bytes(300..<420))
    }

    @Test("frames that scroll down are put together without a seam")
    func scrollingDown() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let offsets = Array(stride(from: 0, through: 500, by: 25))
        let (stitcher, outcomes) = try stitch(scene, offsets)
        #expect(outcomes.allSatisfy { $0 == .moved(by: 25, appended: 25) })
        #expect(stitcher.height == 620)
        #expect(try picture(of: stitcher) == scene.expectedPicture(through: 500))
    }

    @Test("steps of one or two rows are not lost")
    func smallSteps() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let offsets = [0, 1, 2, 3, 5, 6, 9, 10, 11, 14, 15]
        let (stitcher, outcomes) = try stitch(scene, offsets)
        #expect(outcomes.allSatisfy { if case .moved = $0 { true } else { false } })
        #expect(try picture(of: stitcher) == scene.expectedPicture(through: 15))
    }

    @Test("steps of half a frame are put together too")
    func bigSteps() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let (stitcher, outcomes) = try stitch(scene, [0, 60, 120, 180, 240])
        #expect(outcomes.allSatisfy { $0 == .moved(by: 60, appended: 60) })
        #expect(try picture(of: stitcher) == scene.expectedPicture(through: 240))
    }

    @Test("a frame that is the same as the one before adds nothing")
    func pausing() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let (stitcher, outcomes) = try stitch(scene, [0, 30, 30, 30, 60, 60, 90])
        #expect(
            outcomes == [
                .moved(by: 30, appended: 30), .unchanged, .unchanged,
                .moved(by: 30, appended: 30), .unchanged, .moved(by: 30, appended: 30),
            ])
        #expect(try picture(of: stitcher) == scene.expectedPicture(through: 90))
    }

    @Test("going back up and down again does not put anything in twice")
    func goingBack() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let offsets = [0, 40, 80, 120, 70, 30, 0, 40, 80, 120, 160, 200]
        let (stitcher, outcomes) = try stitch(scene, offsets)
        #expect(outcomes[3] == .moved(by: -50, appended: 0))
        #expect(outcomes[4] == .moved(by: -40, appended: 0))
        #expect(outcomes[9] == .moved(by: 40, appended: 40))
        #expect(stitcher.height == 320)
        #expect(try picture(of: stitcher) == scene.expectedPicture(through: 200))
    }

    // MARK: The picture follows the window

    @Test("going back up takes what the user scrolled past out of the picture")
    func scrollingBackShortensThePicture() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let (stitcher, outcomes) = try stitch(scene, [0, 40, 80, 120, 160, 100])
        #expect(outcomes[3] == .moved(by: 40, appended: 40))
        #expect(outcomes[4] == .moved(by: -60, appended: 0))
        #expect(stitcher.height == 100 + frameHeight)
        #expect(try picture(of: stitcher) == scene.expectedPicture(through: 100))
    }

    @Test("a page that stands still where the user went back to ends the picture there")
    func restingAfterGoingBack() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let (stitcher, outcomes) = try stitch(scene, [0, 40, 80, 120, 70, 70])
        #expect(outcomes[4] == .unchanged)
        #expect(stitcher.height == 70 + frameHeight)
        #expect(try picture(of: stitcher) == scene.expectedPicture(through: 70))
    }

    @Test("going down again puts back what was taken out, and goes on from there")
    func scrollingDownAgainLengthensThePicture() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let stitcher = try #require(
            ScrollStitcher(firstFrame: scene.frame(at: 0), settings: settings()))
        for offset in [40, 80, 120, 160] { _ = stitcher.add(scene.frame(at: offset)) }
        #expect(stitcher.height == 280)
        #expect(stitcher.add(scene.frame(at: 100)) == .moved(by: -60, appended: 0))
        #expect(stitcher.height == 220)
        // Back at the furthest row the window has been to, and then further.
        #expect(stitcher.add(scene.frame(at: 130)) == .moved(by: 30, appended: 30))
        #expect(stitcher.add(scene.frame(at: 160)) == .moved(by: 30, appended: 30))
        #expect(stitcher.height == 280)
        #expect(stitcher.add(scene.frame(at: 200)) == .moved(by: 40, appended: 40))
        #expect(try picture(of: stitcher) == scene.expectedPicture(through: 200))
    }

    @Test("the picture ends where the window is, however far the user went before")
    func goingBackAndFurther() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let (stitcher, _) = try stitch(scene, [0, 40, 80, 120, 80, 40, 80, 120, 160, 200, 160])
        #expect(try picture(of: stitcher) == scene.expectedPicture(through: 160))
    }

    @Test("going back all the way to the first frame leaves the first frame")
    func backToTheStart() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let (stitcher, _) = try stitch(scene, [0, 40, 80, 120, 80, 40, 0])
        #expect(stitcher.height == frameHeight)
        #expect(try picture(of: stitcher) == scene.expectedPicture(through: 0))
    }

    // MARK: Scrolling up

    @Test("frames that scroll up are put together without a seam, from the first frame upwards")
    func scrollingUp() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let offsets = Array(stride(from: 500, through: 0, by: -25))
        let (stitcher, outcomes) = try stitch(scene, offsets)
        #expect(outcomes.allSatisfy { $0 == .moved(by: -25, appended: 25) })
        #expect(stitcher.height == 620)
        #expect(try picture(of: stitcher) == scene.expectedPicture(from: 0, through: 500))
    }

    @Test("steps up of one or two rows, and of half a frame, are not lost")
    func stepsUp() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let (small, smallOutcomes) = try stitch(
            scene, [500, 499, 498, 497, 495, 494, 491, 490, 489, 486, 485])
        #expect(smallOutcomes.allSatisfy { if case .moved = $0 { true } else { false } })
        #expect(try picture(of: small) == scene.expectedPicture(from: 485, through: 500))
        let (big, bigOutcomes) = try stitch(scene, [500, 440, 380, 320, 260])
        #expect(bigOutcomes.allSatisfy { $0 == .moved(by: -60, appended: 60) })
        #expect(try picture(of: big) == scene.expectedPicture(from: 260, through: 500))
    }

    @Test("a page that stands still while the window goes up adds nothing")
    func pausingWhileScrollingUp() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let (stitcher, outcomes) = try stitch(scene, [500, 470, 470, 470, 440, 440, 410])
        #expect(
            outcomes == [
                .moved(by: -30, appended: 30), .unchanged, .unchanged,
                .moved(by: -30, appended: 30), .unchanged, .moved(by: -30, appended: 30),
            ])
        #expect(try picture(of: stitcher) == scene.expectedPicture(from: 410, through: 500))
    }

    @Test("going back down and up again does not put anything in twice")
    func goingBackWhileScrollingUp() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let offsets = [500, 460, 420, 380, 430, 470, 500, 460, 420, 380, 340, 300]
        let (stitcher, outcomes) = try stitch(scene, offsets)
        #expect(outcomes[3] == .moved(by: 50, appended: 0))
        #expect(outcomes[5] == .moved(by: 30, appended: 0))
        #expect(outcomes[6] == .moved(by: -40, appended: 40))
        #expect(stitcher.height == 320)
        #expect(try picture(of: stitcher) == scene.expectedPicture(from: 300, through: 500))
    }

    @Test("going back down takes what the user scrolled past out of the picture above")
    func scrollingBackDownShortensThePicture() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let (stitcher, outcomes) = try stitch(scene, [500, 460, 420, 380, 340, 400])
        #expect(outcomes[3] == .moved(by: -40, appended: 40))
        #expect(outcomes[4] == .moved(by: 60, appended: 0))
        #expect(stitcher.height == 100 + frameHeight)
        #expect(try picture(of: stitcher) == scene.expectedPicture(from: 400, through: 500))
    }

    @Test("going up again after going back down puts back what was taken out, and goes on")
    func scrollingUpAgainLengthensThePicture() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let stitcher = try #require(
            ScrollStitcher(firstFrame: scene.frame(at: 500), settings: settings()))
        for offset in [460, 420, 380, 340] { _ = stitcher.add(scene.frame(at: offset)) }
        #expect(stitcher.height == 280)
        #expect(stitcher.add(scene.frame(at: 400)) == .moved(by: 60, appended: 0))
        #expect(stitcher.height == 220)
        // Back at the furthest row the window has been to, and then further.
        #expect(stitcher.add(scene.frame(at: 370)) == .moved(by: -30, appended: 30))
        #expect(stitcher.add(scene.frame(at: 340)) == .moved(by: -30, appended: 30))
        #expect(stitcher.height == 280)
        #expect(stitcher.add(scene.frame(at: 300)) == .moved(by: -40, appended: 40))
        #expect(try picture(of: stitcher) == scene.expectedPicture(from: 300, through: 500))
    }

    @Test(
        "when the page stands still after going up, what is not taken yet is from the newest frame")
    func restingFrameIsTheNewestScrollingUp() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let stitcher = try #require(
            ScrollStitcher(firstFrame: scene.frame(at: 300), settings: settings()))
        // A scroll bar in the strip at the right edge, which the search does not look at, over
        // rows that are held back: at the top, as the window goes up. It is gone when the page
        // stands still.
        var bytes = ScrollPicture.bytes(of: scene.frame(at: 270))
        for row in 5..<25 {
            for column in 104..<112 {
                let offset = (row * 112 + column) * 4
                bytes[offset] = 20
                bytes[offset + 1] = 20
                bytes[offset + 2] = 20
            }
        }
        let moving = ScrollPicture.image(bytes: bytes, width: 112, height: frameHeight)
        #expect(stitcher.add(moving) == .moved(by: -30, appended: 30))
        #expect(stitcher.add(scene.frame(at: 270)) == .unchanged)
        #expect(try picture(of: stitcher) == scene.expectedPicture(from: 270, through: 300))
    }

    @Test("going back to the first frame from above leaves the first frame")
    func backToTheStartFromAbove() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let (stitcher, _) = try stitch(scene, [500, 460, 420, 380, 420, 460, 500])
        #expect(stitcher.height == frameHeight)
        #expect(try picture(of: stitcher) == scene.expectedPicture(from: 500, through: 500))
    }

    @Test("a window that goes up and then down past the first frame has the page between them")
    func acrossTheStart() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let stitcher = try #require(
            ScrollStitcher(firstFrame: scene.frame(at: 300), settings: settings()))
        for offset in [260, 220, 180] { _ = stitcher.add(scene.frame(at: offset)) }
        #expect(stitcher.height == 240)
        // Down again, through the first frame, to 120 rows below it: what was above is not part
        // of the picture while the window is below.
        let down = [220, 260, 300, 340, 380, 420].map { stitcher.add(scene.frame(at: $0)) }
        #expect(
            down == [
                .moved(by: 40, appended: 0), .moved(by: 40, appended: 0),
                .moved(by: 40, appended: 0), .moved(by: 40, appended: 40),
                .moved(by: 40, appended: 40), .moved(by: 40, appended: 40),
            ])
        #expect(stitcher.height == 240)
        // And up again, past the first frame: the page above it is put together anew.
        for offset in [380, 340, 300, 260] { _ = stitcher.add(scene.frame(at: offset)) }
        #expect(stitcher.height == 160)
        #expect(stitcher.add(scene.frame(at: 220)) == .moved(by: -40, appended: 40))
        #expect(try picture(of: stitcher) == scene.expectedPicture(from: 220, through: 300))
    }

    @Test("a bar at the top and a bar at the bottom are in the picture once, scrolling up too")
    func barsScrollingUp() throws {
        let barred = ScrollDocument(width: 112, height: 1_200, headerRows: 20, footerRows: 15)
        let scene = ScrollScene(page: barred, height: frameHeight)
        let (stitcher, outcomes) = try stitch(
            scene, Array(stride(from: 500, through: 200, by: -30)))
        // The first step finds the bars: the 20 rows at the top of the frames are not rows of the
        // page that came to the picture, so it grows by 30 less 20.
        #expect(outcomes[0] == .moved(by: -30, appended: 10))
        #expect(outcomes.dropFirst().allSatisfy { $0 == .moved(by: -30, appended: 30) })
        #expect(stitcher.height == 300 + frameHeight)
        #expect(try picture(of: stitcher) == scene.expectedPicture(from: 200, through: 500))
    }

    @Test("a picture that goes up is as tall as the limit at the most, the bar at the top included")
    func limitScrollingUp() throws {
        let barred = ScrollDocument(width: 112, height: 1_200, headerRows: 15)
        let scene = ScrollScene(page: barred, height: frameHeight)
        let offsets = [600] + Array(stride(from: 560, through: 300, by: -40))
        let (stitcher, _) = try stitch(scene, offsets, settings: settings(maximumHeight: 230))
        #expect(stitcher.reachedLimit)
        #expect(stitcher.height == 230)
        #expect(stitcher.heldRows <= 256)
        let result = try #require(stitcher.finish())
        #expect(result.reachedLimit)
        // The first frame, and the page above it up to the limit: the header and 215 rows.
        #expect(
            ScrollPicture.bytes(of: result.image) == scene.expectedPicture(from: 490, through: 600))
    }

    @Test("going back down from the limit of a picture that goes up takes the limit away")
    func backFromTheLimitScrollingUp() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let (stitcher, _) = try stitch(
            scene, [500, 460, 420, 380, 420, 450], settings: settings(maximumHeight: 200))
        #expect(!stitcher.reachedLimit)
        #expect(stitcher.height == 170)
        let result = try #require(stitcher.finish())
        #expect(!result.reachedLimit)
        #expect(
            ScrollPicture.bytes(of: result.image) == scene.expectedPicture(from: 450, through: 500))
    }

    // MARK: Frames that do not fit

    @Test("a frame that does not fit is left out, and a later one that does is used")
    func recovering() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let (stitcher, outcomes) = try stitch(scene, [0, 30, 700, 50, 80])
        #expect(outcomes[1] == .unmatched(.noMatch))
        #expect(outcomes[2] == .moved(by: 20, appended: 20))
        #expect(!stitcher.isIncomplete)
        #expect(try picture(of: stitcher) == scene.expectedPicture(through: 80))
    }

    @Test(
        "a frame that is the same as the last one that fitted says that the capture is whole again")
    func restingAfterAMiss() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let stitcher = try #require(
            ScrollStitcher(firstFrame: scene.frame(at: 0), settings: settings()))
        #expect(stitcher.add(scene.frame(at: 30)) == .moved(by: 30, appended: 30))
        #expect(stitcher.add(scene.frame(at: 700)) == .unmatched(.noMatch))
        #expect(stitcher.isIncomplete)
        #expect(stitcher.add(scene.frame(at: 30)) == .unchanged)
        #expect(!stitcher.isIncomplete)
        #expect(!(try #require(stitcher.finish())).isIncomplete)
    }

    @Test("a capture that ends on a frame that did not fit says that it is incomplete")
    func endingOnAMiss() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let (stitcher, outcomes) = try stitch(scene, [0, 30, 60, 700])
        #expect(outcomes[2] == .unmatched(.noMatch))
        #expect(stitcher.isIncomplete)
        let result = try #require(stitcher.finish())
        #expect(result.isIncomplete)
        #expect(
            ScrollPicture.bytes(of: result.image) == scene.expectedPicture(through: 60))
    }

    @Test("a capture that goes up and ends on a frame that did not fit is incomplete as well")
    func endingOnAMissScrollingUp() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let (stitcher, outcomes) = try stitch(scene, [500, 470, 440, 900])
        #expect(outcomes[2] == .unmatched(.noMatch))
        #expect(stitcher.isIncomplete)
        let result = try #require(stitcher.finish())
        #expect(result.isIncomplete)
        #expect(
            ScrollPicture.bytes(of: result.image) == scene.expectedPicture(from: 440, through: 500))
    }

    @Test("a frame of another size is not put together")
    func differentSize() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let taller = ScrollScene(page: page, height: 140)
        let stitcher = try #require(
            ScrollStitcher(firstFrame: scene.frame(at: 0), settings: settings()))
        #expect(stitcher.add(taller.frame(at: 20)) == .unmatched(.differentSize))
        #expect(stitcher.isIncomplete)
        #expect(stitcher.add(scene.frame(at: 20)) == .moved(by: 20, appended: 20))
        #expect(!stitcher.isIncomplete)
    }

    @Test("a frame of a page that repeats itself is not put together, because it could be anywhere")
    func repeatingPage() throws {
        let repeating = ScrollDocument(width: 112, height: 400, style: .repeating(period: 20))
        let scene = ScrollScene(page: repeating, height: frameHeight)
        let (_, outcomes) = try stitch(scene, [0, 7, 14])
        #expect(outcomes == [.unmatched(.ambiguous), .unmatched(.ambiguous)])
    }

    @Test("a blank page gives a picture of the first frame, and no guesses")
    func blankPage() throws {
        let blank = ScrollDocument(width: 112, height: 400, style: .blank)
        let scene = ScrollScene(page: blank, height: frameHeight)
        let (stitcher, outcomes) = try stitch(scene, [0, 30, 60])
        #expect(outcomes == [.unchanged, .unchanged])
        #expect(stitcher.height == 120)
    }

    // MARK: Bars that stay on the screen

    @Test("a bar at the top is in the picture once, and the page continues below it")
    func header() throws {
        let barred = ScrollDocument(width: 112, height: 1_200, headerRows: 20)
        let scene = ScrollScene(page: barred, height: frameHeight)
        let offsets = Array(stride(from: 0, through: 300, by: 25))
        let (stitcher, outcomes) = try stitch(scene, offsets)
        #expect(outcomes.allSatisfy { $0 == .moved(by: 25, appended: 25) })
        #expect(try picture(of: stitcher) == scene.expectedPicture(through: 300))
    }

    @Test("a bar at the bottom is at the bottom of the picture once")
    func footer() throws {
        let barred = ScrollDocument(width: 112, height: 1_200, footerRows: 15)
        let scene = ScrollScene(page: barred, height: frameHeight)
        let offsets = Array(stride(from: 0, through: 300, by: 25))
        let (stitcher, _) = try stitch(scene, offsets)
        #expect(stitcher.height == 300 + 120)
        #expect(try picture(of: stitcher) == scene.expectedPicture(through: 300))
    }

    @Test("both bars, all the way to the end of the page")
    func bothBarsToTheEnd() throws {
        let barred = ScrollDocument(width: 112, height: 400, headerRows: 20, footerRows: 15)
        let scene = ScrollScene(page: barred, height: frameHeight)
        let (stitcher, _) = try stitch(scene, [0, 40, 80, 120, 160, 200, 240, 280])
        #expect(try picture(of: stitcher) == barred.bytes(0..<400))
    }

    @Test("a bar that is there from the start, when the capture starts in the middle of the page")
    func startingInTheMiddle() throws {
        let barred = ScrollDocument(width: 112, height: 1_200, headerRows: 20, footerRows: 15)
        let scene = ScrollScene(page: barred, height: frameHeight)
        let (stitcher, _) = try stitch(scene, [400, 440, 480, 520])
        #expect(try picture(of: stitcher) == scene.expectedPicture(from: 400, through: 520))
    }

    @Test("a bar that appears while scrolling is taken out of the page and put at the end")
    func footerAppearing() throws {
        let barred = ScrollDocument(width: 112, height: 1_200, footerRows: 15)
        var without = ScrollScene(page: barred, height: frameHeight)
        without.fixedBars = false
        let with = ScrollScene(page: barred, height: frameHeight)
        let stitcher = try #require(
            ScrollStitcher(firstFrame: without.frame(at: 0), settings: settings()))
        #expect(stitcher.add(without.frame(at: 30)) == .moved(by: 30, appended: 30))
        // Two frames with the bar are needed to see that it stays where it is; this is the first.
        #expect(stitcher.add(with.frame(at: 60)) == .moved(by: 30, appended: 30))
        // The rows that the bar is on are taken back out of the page, so this adds only 15.
        #expect(stitcher.add(with.frame(at: 90)) == .moved(by: 30, appended: 15))
        #expect(
            ScrollPicture.bytes(of: try #require(stitcher.finish()).image)
                == with.expectedPicture(through: 90))
    }

    @Test("a bar that is taller than what is held back is taken out of the rows that were taken")
    func tallFooterAppearing() throws {
        let barred = ScrollDocument(width: 112, height: 1_200, footerRows: 30)
        var without = ScrollScene(page: barred, height: frameHeight)
        without.fixedBars = false
        let with = ScrollScene(page: barred, height: frameHeight)
        // The last 20 rows of a frame are held back, and the bar has 30.
        let stitcher = try #require(
            ScrollStitcher(firstFrame: without.frame(at: 0), settings: settings(settleMargin: 20)))
        #expect(stitcher.add(without.frame(at: 30)) == .moved(by: 30, appended: 30))
        #expect(stitcher.add(with.frame(at: 60)) == .moved(by: 30, appended: 30))
        // The bar is found now, on rows that were taken from the frame before, so the picture
        // does not grow above it, and does not get shorter either.
        #expect(stitcher.add(with.frame(at: 80)) == .moved(by: 20, appended: 0))
        #expect(stitcher.add(with.frame(at: 110)) == .moved(by: 30, appended: 30))
        #expect(
            ScrollPicture.bytes(of: try #require(stitcher.finish()).image)
                == with.expectedPicture(through: 110))
    }

    @Test("a bar that goes away gives its rows back to the page")
    func footerDisappearing() throws {
        let barred = ScrollDocument(width: 112, height: 1_200, footerRows: 15)
        let with = ScrollScene(page: barred, height: frameHeight)
        var without = with
        without.fixedBars = false
        let stitcher = try #require(
            ScrollStitcher(firstFrame: with.frame(at: 0), settings: settings()))
        #expect(stitcher.add(with.frame(at: 30)) == .moved(by: 30, appended: 15))
        #expect(stitcher.add(with.frame(at: 60)) == .moved(by: 30, appended: 30))
        // The 15 rows that the bar was on are part of the page again.
        #expect(stitcher.add(without.frame(at: 90)) == .moved(by: 30, appended: 45))
        #expect(stitcher.add(without.frame(at: 120)) == .moved(by: 30, appended: 30))
        #expect(
            ScrollPicture.bytes(of: try #require(stitcher.finish()).image)
                == without.expectedPicture(through: 120))
    }

    @Test("a frame a few rows back from the furthest one shortens a picture with a bar by as much")
    func backAFewRowsWithABar() throws {
        let barred = ScrollDocument(width: 112, height: 1_200, footerRows: 15)
        let scene = ScrollScene(page: barred, height: frameHeight)
        let stitcher = try #require(
            ScrollStitcher(firstFrame: scene.frame(at: 0), settings: settings()))
        for offset in [30, 60, 90] { _ = stitcher.add(scene.frame(at: offset)) }
        #expect(stitcher.height == 210)
        // The window is 10 rows above the furthest, which is less than the bar is tall.
        #expect(stitcher.add(scene.frame(at: 80)) == .moved(by: -10, appended: 0))
        #expect(stitcher.height == 200)
        #expect(stitcher.add(scene.frame(at: 100)) == .moved(by: 20, appended: 20))
        #expect(
            ScrollPicture.bytes(of: try #require(stitcher.finish()).image)
                == scene.expectedPicture(through: 100))
    }

    @Test("a picture with a bar that was taken back to a few rows above the furthest is the page")
    func finishingBackAFewRowsWithABar() throws {
        let barred = ScrollDocument(width: 112, height: 1_200, footerRows: 15)
        let scene = ScrollScene(page: barred, height: frameHeight)
        let (stitcher, _) = try stitch(scene, [0, 30, 60, 90, 80])
        #expect(try picture(of: stitcher) == scene.expectedPicture(through: 80))
    }

    // MARK: Things on the screen that do not belong to the page

    @Test("a scroll bar that moves does not get in the way")
    func scrollBar() throws {
        var scene = ScrollScene(page: page, height: frameHeight)
        scene.scrollBar = true
        let (stitcher, outcomes) = try stitch(scene, Array(stride(from: 0, through: 300, by: 30)))
        #expect(outcomes.allSatisfy { $0 == .moved(by: 30, appended: 30) })
        let expected = scene.expectedPicture(through: 300)
        #expect(
            columns(try picture(of: stitcher), width: 112, 0..<104)
                == columns(expected, width: 112, 0..<104))
    }

    @Test("a side bar that does not scroll does not get in the way")
    func sideBar() throws {
        var scene = ScrollScene(page: page, height: frameHeight)
        scene.sideBarColumns = 30
        let (stitcher, outcomes) = try stitch(scene, Array(stride(from: 0, through: 300, by: 30)))
        #expect(outcomes.allSatisfy { $0 == .moved(by: 30, appended: 30) })
        let expected = scene.expectedPicture(through: 300)
        #expect(
            columns(try picture(of: stitcher), width: 112, 30..<112)
                == columns(expected, width: 112, 30..<112))
    }

    @Test("a video that plays in a part of the frame does not get in the way")
    func video() throws {
        var scene = ScrollScene(page: page, height: frameHeight)
        scene.video = (rows: 10..<45, columns: 35..<60)
        let (stitcher, outcomes) = try stitch(scene, Array(stride(from: 0, through: 300, by: 30)))
        #expect(outcomes.allSatisfy { $0 == .moved(by: 30, appended: 30) })
        let expected = scene.expectedPicture(through: 300)
        let result = try picture(of: stitcher)
        for range in [0..<35, 60..<112] {
            #expect(columns(result, width: 112, range) == columns(expected, width: 112, range))
        }
    }

    @Test("a highlight under the mouse is in the picture once, in the first screenful")
    func highlight() throws {
        var scene = ScrollScene(page: page, height: frameHeight)
        scene.highlight = (rows: 40..<54, columns: 0..<48)
        let (stitcher, outcomes) = try stitch(scene, Array(stride(from: 0, through: 300, by: 25)))
        #expect(outcomes.allSatisfy { $0 == .moved(by: 25, appended: 25) })
        let expected = scene.expectedPicture(through: 300)
        let result = try picture(of: stitcher)
        #expect(result.count == expected.count)
        let rowBytes = 112 * 4
        let wrongRows = (0..<expected.count / rowBytes).filter {
            result[$0 * rowBytes..<($0 + 1) * rowBytes]
                != expected[$0 * rowBytes..<($0 + 1) * rowBytes]
        }
        #expect(!wrongRows.isEmpty)
        #expect(wrongRows.count <= 14)
        #expect(wrongRows.allSatisfy { $0 < 120 })
    }

    @Test("a button that floats over the page is in the picture once, at the end")
    func floatingButton() throws {
        var scene = ScrollScene(page: page, height: frameHeight)
        scene.widget = (rows: 90..<115, columns: 70..<100)
        let (stitcher, outcomes) = try stitch(scene, Array(stride(from: 0, through: 300, by: 25)))
        #expect(outcomes.allSatisfy { $0 == .moved(by: 25, appended: 25) })
        var expected = scene.expectedPicture(through: 300)
        let last = ScrollPicture.bytes(of: scene.frame(at: 300))
        // The rows of the last frame that the picture has from the frame itself, not from the
        // frames before it, still have the button.
        let start = (300 + 90) * 112 * 4
        expected.replaceSubrange(
            start..<(300 + 115) * 112 * 4, with: last[90 * 112 * 4..<115 * 112 * 4])
        #expect(try picture(of: stitcher) == expected)
    }

    @Test("when the page stands still, what is not taken yet comes from the newest frame")
    func restingFrameIsTheNewest() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let stitcher = try #require(
            ScrollStitcher(firstFrame: scene.frame(at: 0), settings: settings()))
        // A scroll bar in the strip at the right edge, which the search does not look at, while
        // the page moves, over rows that are held back. It is gone when the page stands still.
        var bytes = ScrollPicture.bytes(of: scene.frame(at: 30))
        for row in 95..<115 {
            for column in 104..<112 {
                let offset = (row * 112 + column) * 4
                bytes[offset] = 20
                bytes[offset + 1] = 20
                bytes[offset + 2] = 20
            }
        }
        let moving = ScrollPicture.image(bytes: bytes, width: 112, height: frameHeight)
        #expect(stitcher.add(moving) == .moved(by: 30, appended: 30))
        #expect(stitcher.add(scene.frame(at: 30)) == .unchanged)
        #expect(try picture(of: stitcher) == scene.expectedPicture(through: 30))
    }

    @Test("a part of the page that was not painted yet when it came into view is painted later")
    func latePaint() throws {
        var scene = ScrollScene(page: page, height: frameHeight)
        scene.unpainted = 150..<200
        scene.paintedFrom = 3
        let offsets = Array(stride(from: 0, through: 300, by: 30))
        let (stitcher, _) = try stitch(scene, offsets, settings: settings(settleMargin: 50))
        #expect(try picture(of: stitcher) == scene.expectedPicture(through: 300))
    }

    @Test("a part of the page that is painted late at the end, when the page stands still")
    func latePaintAtRest() throws {
        var scene = ScrollScene(page: page, height: frameHeight)
        scene.unpainted = 200..<230
        scene.paintedFrom = 5
        let stitcher = try #require(
            ScrollStitcher(
                firstFrame: scene.frame(at: 0, number: 0), settings: settings(settleMargin: 50)))
        for (number, offset) in [30, 60, 90, 120].enumerated() {
            _ = stitcher.add(scene.frame(at: offset, number: number + 1))
        }
        #expect(stitcher.add(scene.frame(at: 120, number: 5)) == .unchanged)
        #expect(try picture(of: stitcher) == scene.expectedPicture(through: 120))
    }

    @Test("going up, a part of the page that was not painted yet at the top is painted later")
    func latePaintScrollingUp() throws {
        var scene = ScrollScene(page: page, height: frameHeight)
        scene.unpainted = 350..<400
        scene.paintedFrom = 5
        let offsets = Array(stride(from: 500, through: 200, by: -30))
        let (stitcher, _) = try stitch(scene, offsets, settings: settings(settleMargin: 50))
        #expect(try picture(of: stitcher) == scene.expectedPicture(from: 200, through: 500))
    }

    @Test("going up, a part that is painted late at the top, when the page stands still")
    func latePaintAtRestScrollingUp() throws {
        var scene = ScrollScene(page: page, height: frameHeight)
        scene.unpainted = 80..<110
        scene.paintedFrom = 5
        let stitcher = try #require(
            ScrollStitcher(
                firstFrame: scene.frame(at: 200, number: 0), settings: settings(settleMargin: 50)))
        for (number, offset) in [170, 140, 110, 80].enumerated() {
            _ = stitcher.add(scene.frame(at: offset, number: number + 1))
        }
        #expect(stitcher.add(scene.frame(at: 80, number: 5)) == .unchanged)
        #expect(try picture(of: stitcher) == scene.expectedPicture(from: 80, through: 200))
    }

    // MARK: The limit

    @Test("the picture is never taller than the limit, the footer included, and it says so")
    func limit() throws {
        let barred = ScrollDocument(width: 112, height: 1_200, footerRows: 15)
        let scene = ScrollScene(page: barred, height: frameHeight)
        let limited = settings(maximumHeight: 230)
        let stitcher = try #require(
            ScrollStitcher(firstFrame: scene.frame(at: 0), settings: limited))
        #expect(!stitcher.reachedLimit)
        #expect(stitcher.add(scene.frame(at: 40)) == .moved(by: 40, appended: 25))
        #expect(stitcher.add(scene.frame(at: 80)) == .moved(by: 40, appended: 40))
        #expect(!stitcher.reachedLimit)
        #expect(stitcher.height == 200)
        // This one would make the picture 240 rows tall: the page is used as far as 215 rows.
        #expect(stitcher.add(scene.frame(at: 120)) == .moved(by: 40, appended: 30))
        #expect(stitcher.reachedLimit)
        #expect(stitcher.height == 230)
        // The window goes on, and the picture does not: what is past the limit is not kept.
        #expect(stitcher.add(scene.frame(at: 160)) == .moved(by: 40, appended: 0))
        #expect(stitcher.add(scene.frame(at: 200)) == .moved(by: 40, appended: 0))
        #expect(stitcher.reachedLimit)
        #expect(stitcher.height == 230)
        let result = try #require(stitcher.finish())
        #expect(result.reachedLimit)
        #expect(result.image.height == 230)
        let expected = barred.bytes(0..<215) + barred.bytes(1_185..<1_200)
        #expect(ScrollPicture.bytes(of: result.image) == expected)
    }

    @Test("a window that goes on far past the limit does not make the stitcher keep more rows")
    func nothingIsKeptPastTheLimit() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let offsets = [0] + Array(stride(from: 30, through: 900, by: 30))
        let (stitcher, _) = try stitch(scene, offsets, settings: settings(maximumHeight: 200))
        // The chunks of the canvas are 64 rows tall: the 200 rows of the picture are four.
        #expect(stitcher.heldRows <= 256)
        #expect(try picture(of: stitcher) == scene.expectedPicture(through: 80))
    }

    @Test("going back up from the limit shortens the picture, which is not at the limit then")
    func backFromTheLimit() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let stitcher = try #require(
            ScrollStitcher(firstFrame: scene.frame(at: 0), settings: settings(maximumHeight: 200)))
        for offset in [40, 80, 120] { _ = stitcher.add(scene.frame(at: offset)) }
        #expect(stitcher.reachedLimit)
        #expect(stitcher.height == 200)

        #expect(stitcher.add(scene.frame(at: 60)) == .moved(by: -60, appended: 0))
        #expect(!stitcher.reachedLimit)
        #expect(stitcher.height == 180)
        // Down again: the picture is as tall as the limit when the window is 80 rows down, and no
        // taller when it goes past that.
        #expect(stitcher.add(scene.frame(at: 90)) == .moved(by: 30, appended: 20))
        #expect(stitcher.reachedLimit)
        #expect(stitcher.add(scene.frame(at: 150)) == .moved(by: 60, appended: 0))
        #expect(stitcher.height == 200)
        let result = try #require(stitcher.finish())
        #expect(result.reachedLimit)
        #expect(ScrollPicture.bytes(of: result.image) == scene.expectedPicture(through: 80))
    }

    @Test("the picture that was taken back from the limit is the page up to where the window is")
    func finishingBackFromTheLimit() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let (stitcher, _) = try stitch(
            scene, [0, 40, 80, 120, 100, 70], settings: settings(maximumHeight: 200))
        let result = try #require(stitcher.finish())
        #expect(!result.reachedLimit)
        #expect(ScrollPicture.bytes(of: result.image) == scene.expectedPicture(through: 70))
    }

    @Test("a picture with a bar that was taken back from the limit has the bar once, at the end")
    func finishingBackFromTheLimitWithABar() throws {
        let barred = ScrollDocument(width: 112, height: 1_200, footerRows: 15)
        let scene = ScrollScene(page: barred, height: frameHeight)
        let (stitcher, _) = try stitch(
            scene, [0, 40, 80, 120, 100, 70], settings: settings(maximumHeight: 230))
        let result = try #require(stitcher.finish())
        #expect(!result.reachedLimit)
        #expect(ScrollPicture.bytes(of: result.image) == scene.expectedPicture(through: 70))
    }

    @Test("a picture that is exactly as tall as the limit has reached it")
    func exactLimit() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let stitcher = try #require(
            ScrollStitcher(firstFrame: scene.frame(at: 0), settings: settings(maximumHeight: 150)))
        #expect(stitcher.add(scene.frame(at: 30)) == .moved(by: 30, appended: 30))
        #expect(stitcher.reachedLimit)
        #expect(stitcher.height == 150)
    }

    @Test("a first frame that is exactly as tall as the limit has reached it")
    func firstFrameAsTallAsTheLimit() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let stitcher = try #require(
            ScrollStitcher(firstFrame: scene.frame(at: 0), settings: settings(maximumHeight: 120)))
        #expect(stitcher.reachedLimit)
        #expect(stitcher.add(scene.frame(at: 30)) == .moved(by: 30, appended: 0))
        let result = try #require(stitcher.finish())
        #expect(result.reachedLimit)
        #expect(ScrollPicture.bytes(of: result.image) == page.bytes(0..<120))
    }

    @Test("a first frame that is taller than the limit is cut")
    func firstFrameBeyondTheLimit() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let stitcher = try #require(
            ScrollStitcher(firstFrame: scene.frame(at: 0), settings: settings(maximumHeight: 100)))
        #expect(stitcher.reachedLimit)
        #expect(stitcher.height == 100)
        #expect(try picture(of: stitcher) == page.bytes(0..<100))
    }

    @Test("a limit that leaves no room for a row gives no stitcher, instead of one with no picture")
    func noRoomForAPicture() {
        let scene = ScrollScene(page: page, height: frameHeight)
        for maximumHeight in [0, -1] {
            let stitcher = ScrollStitcher(
                firstFrame: scene.frame(at: 0), settings: settings(maximumHeight: maximumHeight))
            #expect(stitcher == nil)
        }
    }

    // MARK: Finishing

    @Test("a stitcher gives its picture once")
    func finishOnce() throws {
        let scene = ScrollScene(page: page, height: frameHeight)
        let stitcher = try #require(
            ScrollStitcher(firstFrame: scene.frame(at: 0), settings: settings()))
        #expect(stitcher.finish() != nil)
        #expect(stitcher.finish() == nil)
        #expect(stitcher.add(scene.frame(at: 30)) == .finished)
    }

    // MARK: Whatever the user does

    @Test(
        "whatever the scrolling is, the picture is the page or the stitching says that it missed",
        arguments: [0, 540])
    func randomScrolling(start: Int) throws {
        for (seed, bars) in [(UInt64(1), false), (2, false), (3, true), (4, true)] {
            let barred =
                bars
                ? ScrollDocument(
                    width: 112, height: 1_200, seed: seed, headerRows: 20, footerRows: 15)
                : ScrollDocument(width: 112, height: 1_200, seed: seed)
            let scene = ScrollScene(page: barred, height: frameHeight)
            var random = ScrollRandom(seed: seed)
            var offset = start
            // Where the window was at the last frame that fitted.
            var fitted = start
            let stitcher = try #require(
                ScrollStitcher(firstFrame: scene.frame(at: start), settings: settings()))
            var height = stitcher.height
            var refused = 0
            var afterFarFrame = false
            for number in 1..<60 {
                offset = min(1_080, max(0, offset + Int.random(in: -45...55, using: &random)))
                let outcome = stitcher.add(scene.frame(at: offset, number: number))
                switch outcome {
                case .moved, .unchanged: fitted = offset
                case .unmatched, .finished: break
                }
                // The frame after a far one is compared with the one before the far one.
                if afterFarFrame { #expect(!isRefused(outcome), "the frame at \(offset)") }
                afterFarFrame = false
                // The picture goes from the first frame to where the window was at the last frame
                // that fitted, whichever way it went to get there.
                #expect(
                    stitcher.height == abs(fitted - start) + frameHeight, "the frame at \(offset)")
                height = stitcher.height

                // Now and then a frame shows a part of the page far from the others, as when the
                // window was scrolled too fast to follow. It is not used.
                if number % 7 == 0 {
                    let far = farAway(from: offset, using: &random)
                    let farOutcome = stitcher.add(scene.frame(at: far, number: 100 + number))
                    #expect(isRefused(farOutcome), "the frame at \(far), after one at \(offset)")
                    #expect(stitcher.height == height)
                    refused += 1
                    afterFarFrame = true
                }
            }
            #expect(refused == 8)
            // A last frame that does not fit: the picture is the same, and says that it may stop
            // short of what the window showed.
            let far = farAway(from: offset, using: &random)
            #expect(isRefused(stitcher.add(scene.frame(at: far, number: 200))))
            let result = try #require(stitcher.finish())
            #expect(result.isIncomplete)
            let expected = scene.expectedPicture(
                from: min(start, fitted), through: max(start, fitted))
            #expect(ScrollPicture.bytes(of: result.image) == expected)
        }
    }

    /// An offset of the frame that is too far from `offset` to have anything in common with it.
    private func farAway(from offset: Int, using random: inout ScrollRandom) -> Int {
        let distance = Int.random(in: 300...450, using: &random)
        return offset < 540 ? offset + distance : offset - distance
    }

    private func isRefused(_ outcome: ScrollStitchOutcome) -> Bool {
        if case .unmatched = outcome { return true }
        return false
    }
}
