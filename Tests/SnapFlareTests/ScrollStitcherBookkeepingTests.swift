import CoreGraphics
import Testing

@testable import SnapFlare

/// An estimator that gives the answers it was told to give, one for every question, and keeps the
/// frame that it was asked to start from, for the tests of what the stitcher does with answers that
/// real frames do not give.
final class ScriptedEstimator: ScrollShiftEstimating, @unchecked Sendable {
    private var answers: [ScrollShift]
    private(set) var anchors: [ScrollProbe] = []

    init(_ answers: [ScrollShift]) {
        self.answers = answers
    }

    func estimate(from anchor: ScrollProbe, to frame: ScrollProbe, bands: ScrollBands)
        -> ScrollShift
    {
        anchors.append(anchor)
        return answers.removeFirst()
    }
}

struct ScrollStitcherBookkeepingTests {
    private let page = ScrollDocument(width: 112, height: 1_200)

    private func stitcher(
        _ estimator: ScriptedEstimator, firstFrameAt offset: Int, maximumHeight: Int = 30_000
    ) throws -> ScrollStitcher {
        let settings = ScrollStitchSettings(
            maximumHeight: maximumHeight, estimator: estimator, settleMargin: 32, chunkHeight: 64)
        return try #require(
            ScrollStitcher(firstFrame: page.image(offset..<offset + 120), settings: settings))
    }

    @Test("a frame that would leave a gap between itself and what there is, is not used")
    func gap() throws {
        let estimator = ScriptedEstimator([.moved(200), .moved(50)])
        let stitcher = try stitcher(estimator, firstFrameAt: 0)
        #expect(stitcher.add(page.image(200..<320)) == .unmatched(.gap))
        #expect(stitcher.isIncomplete)
        #expect(stitcher.height == 120)
        // The next frame is compared with the first one, which is still the one to start from.
        #expect(stitcher.add(page.image(50..<170)) == .moved(by: 50, appended: 50))
        #expect(!stitcher.isIncomplete)
        #expect(
            ScrollPicture.bytes(of: try #require(stitcher.finish()).image) == page.bytes(0..<170))
    }

    @Test("a frame that would leave a gap above the first frame is not used either")
    func gapAbove() throws {
        let estimator = ScriptedEstimator([.moved(-200), .moved(-50)])
        let stitcher = try stitcher(estimator, firstFrameAt: 300)
        #expect(stitcher.add(page.image(100..<220)) == .unmatched(.gap))
        #expect(stitcher.isIncomplete)
        #expect(stitcher.height == 120)
        // The next frame is compared with the first one, which is still the one to start from.
        #expect(stitcher.add(page.image(250..<370)) == .moved(by: -50, appended: 50))
        #expect(!stitcher.isIncomplete)
        #expect(
            ScrollPicture.bytes(of: try #require(stitcher.finish()).image) == page.bytes(250..<420))
    }

    @Test("a frame that leaves a gap on one side of the first frame is not used on either")
    func gapAfterGoingUp() throws {
        // The window went up 100 rows, and the next frame is 150 rows further up: there is a gap
        // between what the picture has above the first frame and the frame.
        let estimator = ScriptedEstimator([.moved(-100), .moved(-150), .moved(-50)])
        let stitcher = try stitcher(estimator, firstFrameAt: 300)
        #expect(stitcher.add(page.image(200..<320)) == .moved(by: -100, appended: 100))
        #expect(stitcher.add(page.image(50..<170)) == .unmatched(.gap))
        #expect(stitcher.height == 220)
        // The frame that did not fit is not the one to start from: this one is 50 rows above the
        // frame at 200.
        #expect(stitcher.add(page.image(150..<270)) == .moved(by: -50, appended: 50))
        #expect(stitcher.height == 270)
        #expect(
            ScrollPicture.bytes(of: try #require(stitcher.finish()).image) == page.bytes(150..<420))
    }

    @Test("what is above the first row of the capture is in the picture while the window is there")
    func aboveTheStart() throws {
        // The page is seen from row 300 on. The frames go up 100 rows from there, and then down to
        // 50 rows below the first frame.
        let estimator = ScriptedEstimator([.moved(-100), .moved(150)])
        let stitcher = try stitcher(estimator, firstFrameAt: 300)
        #expect(stitcher.add(page.image(200..<320)) == .moved(by: -100, appended: 100))
        #expect(stitcher.height == 220)
        #expect(stitcher.add(page.image(350..<470)) == .moved(by: 150, appended: 0))
        #expect(stitcher.height == 170)
        #expect(
            ScrollPicture.bytes(of: try #require(stitcher.finish()).image) == page.bytes(300..<470))
    }

    @Test(
        "the next frame is compared with the last one that was used, not with one that did not fit")
    func anchors() throws {
        let estimator = ScriptedEstimator([
            .moved(30), .unmatched(.noMatch), .moved(20), .unchanged, .moved(10),
        ])
        let stitcher = try stitcher(estimator, firstFrameAt: 0)
        let frames = [30, 900, 50, 50, 60].map { page.image($0..<$0 + 120) }
        for frame in frames { _ = stitcher.add(frame) }
        let expected = [0, 30, 30, 50, 50].map { ScrollProbe(page.image($0..<$0 + 120))!.pixels }
        #expect(estimator.anchors.map(\.pixels) == expected)
    }

    @Test("a frame that is the same but for some rows becomes the one to start from")
    func unchangedFramesReplaceTheAnchor() throws {
        let estimator = ScriptedEstimator([.unchanged, .moved(30)])
        let stitcher = try stitcher(estimator, firstFrameAt: 0)
        let other = ScrollDocument(width: 112, height: 1_200, seed: 5).image(0..<120)
        #expect(stitcher.add(other) == .unchanged)
        #expect(stitcher.add(page.image(30..<150)) == .moved(by: 30, appended: 30))
        #expect(estimator.anchors.last?.pixels == ScrollProbe(other)?.pixels)
        #expect(!stitcher.isIncomplete)
    }

    @Test("a frame that continues the picture without a row in common is not a gap")
    func framesThatTouch() throws {
        let estimator = ScriptedEstimator([.moved(120)])
        let stitcher = try stitcher(estimator, firstFrameAt: 0)
        #expect(stitcher.add(page.image(120..<240)) == .moved(by: 120, appended: 120))
        #expect(
            ScrollPicture.bytes(of: try #require(stitcher.finish()).image) == page.bytes(0..<240))
    }

    @Test("a bar that is found where the frame that reaches furthest is not compared is not used")
    func barFoundAwayFromTheFrontier() throws {
        // Rows 150 to 260 of the page are blank: two frames above the furthest one that have it
        // at their bottom look like they have a bar there, and have none.
        let text = ScrollDocument(width: 112, height: 1_200)
        let blank = [UInt8](repeating: 255, count: 112 * 4 * 110)
        let gappy = ScrollDocument(
            width: 112, bytes: text.bytes(0..<150) + blank + text.bytes(260..<1_200))
        let estimator = ScriptedEstimator([
            .moved(100), .moved(100), .moved(-120), .moved(40), .moved(70),
        ])
        let settings = ScrollStitchSettings(
            maximumHeight: 30_000, estimator: estimator, settleMargin: 32, chunkHeight: 64)
        let stitcher = try #require(
            ScrollStitcher(firstFrame: gappy.image(0..<120), settings: settings))
        for offset in [100, 200] { _ = stitcher.add(gappy.image(offset..<offset + 120)) }
        #expect(stitcher.height == 320)
        // Back to row 80 and on to row 120, which end in blank rows that are the same.
        #expect(stitcher.add(gappy.image(80..<200)) == .moved(by: -120, appended: 0))
        #expect(stitcher.height == 200)
        #expect(stitcher.add(gappy.image(120..<240)) == .moved(by: 40, appended: 40))
        // A frame that ends a few rows before the end of the furthest one.
        #expect(stitcher.add(gappy.image(190..<310)) == .moved(by: 70, appended: 70))
        // The picture ends where the window does, with no bar in the blank rows.
        #expect(stitcher.height == 310)
        #expect(
            ScrollPicture.bytes(of: try #require(stitcher.finish()).image) == gappy.bytes(0..<310))
    }

    @Test("rows are held back by a quarter of the frame, but by at least 32 and at most 320")
    func margins() {
        let settings = ScrollStitchSettings()
        #expect(settings.margin(frameHeight: 100) == 32)
        #expect(settings.margin(frameHeight: 400) == 100)
        #expect(settings.margin(frameHeight: 1_400) == 320)
        var fixed = settings
        fixed.settleMargin = 7
        #expect(fixed.margin(frameHeight: 1_400) == 7)
    }

    @Test("a frame that is a few rows too wide for the page is not used")
    func tooWide() throws {
        let estimator = ScriptedEstimator([])
        let stitcher = try stitcher(estimator, firstFrameAt: 0)
        let wider = ScrollDocument(width: 120, height: 200).image(0..<120)
        #expect(stitcher.add(wider) == .unmatched(.differentSize))
        #expect(estimator.anchors.isEmpty)
    }

    @Test("a limit that is smaller than a frame still gives a picture")
    func limitInsideTheFirstFrame() throws {
        let estimator = ScriptedEstimator([.moved(10)])
        let stitcher = try stitcher(estimator, firstFrameAt: 0, maximumHeight: 50)
        #expect(stitcher.reachedLimit)
        // The window moves on, and the picture, which is as tall as it may be, does not.
        #expect(stitcher.add(page.image(10..<130)) == .moved(by: 10, appended: 0))
        #expect(
            ScrollPicture.bytes(of: try #require(stitcher.finish()).image) == page.bytes(0..<50))
    }
}
