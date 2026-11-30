import Testing

@testable import SnapFlare

struct DetectionPlanTests {
    // MARK: - bands

    @Test("Bands of the height, each starting overlap rows above the end of the one before")
    func bands() {
        #expect(
            DetectionPlan.bands(height: 2_000, overlap: 200, imageHeight: 5_000)
                == [0..<2_000, 1_800..<3_800, 3_600..<5_000])
    }

    @Test("A picture that is not taller than a band is one band")
    func oneBand() {
        #expect(DetectionPlan.bands(height: 2_000, overlap: 200, imageHeight: 1_500) == [0..<1_500])
        #expect(DetectionPlan.bands(height: 2_000, overlap: 200, imageHeight: 2_000) == [0..<2_000])
    }

    @Test("A picture a little taller than a band has a short band at the end")
    func shortBandAtTheEnd() {
        #expect(
            DetectionPlan.bands(height: 2_000, overlap: 200, imageHeight: 2_100)
                == [0..<2_000, 1_800..<2_100])
    }

    @Test("Bands without overlap follow each other")
    func noOverlap() {
        #expect(
            DetectionPlan.bands(height: 1_000, overlap: 0, imageHeight: 2_500)
                == [0..<1_000, 1_000..<2_000, 2_000..<2_500])
        #expect(
            DetectionPlan.bands(height: 1_000, overlap: -50, imageHeight: 1_500)
                == [0..<1_000, 1_000..<1_500])
    }

    @Test("An overlap of more than half a band is half a band, so every step goes on")
    func overlapIsBounded() {
        let bands = DetectionPlan.bands(height: 10, overlap: 20, imageHeight: 30)
        #expect(bands == [0..<10, 5..<15, 10..<20, 15..<25, 20..<30])
    }

    @Test("Nothing to read when there is no height")
    func noHeight() {
        #expect(DetectionPlan.bands(height: 2_000, overlap: 200, imageHeight: 0).isEmpty)
        #expect(DetectionPlan.bands(height: 0, overlap: 0, imageHeight: 100).isEmpty)
    }

    @Test("Every row is in a band, for any height of the picture")
    func everyRowIsRead() {
        for imageHeight in [1, 199, 200, 201, 1_999, 2_000, 2_001, 3_800, 3_801, 30_000, 123_457] {
            let bands = DetectionPlan.bands(height: 2_000, overlap: 200, imageHeight: imageHeight)
            #expect(bands.first?.lowerBound == 0, "\(imageHeight)")
            #expect(bands.last?.upperBound == imageHeight, "\(imageHeight)")
            #expect(bands.allSatisfy { $0.count <= 2_000 }, "\(imageHeight)")
            // The next band starts above the end of the one before: nothing between them is lost.
            for (before, after) in zip(bands, bands.dropFirst()) {
                #expect(after.lowerBound < before.upperBound, "\(imageHeight)")
            }
        }
    }

    // MARK: - slices

    private let plan = DetectionPlan(
        passes: [.whole, .bands(height: 2_000, overlap: 200)], wholeLimit: 6_000)

    @Test("The whole picture is read first, and then the bands")
    func wholeThenBands() {
        #expect(
            plan.slices(imageHeight: 5_000) == [0..<5_000, 0..<2_000, 1_800..<3_800, 3_600..<5_000])
    }

    @Test("A picture taller than the limit is not read whole")
    func tooTallForWhole() {
        let slices = plan.slices(imageHeight: 6_001)
        #expect(!slices.contains(0..<6_001))
        #expect(slices.first == 0..<2_000)
        #expect(plan.slices(imageHeight: 6_000).first == 0..<6_000)
    }

    @Test("A piece that an earlier pass read is not read again")
    func noPieceTwice() {
        // The whole picture and its only band are the same rows.
        #expect(plan.slices(imageHeight: 1_500) == [0..<1_500])
    }

    @Test("Passes are read in the order they are given")
    func passOrder() {
        let reversed = DetectionPlan(
            passes: [.bands(height: 1_000, overlap: 0), .whole], wholeLimit: 10_000)
        #expect(reversed.slices(imageHeight: 1_500) == [0..<1_000, 1_000..<1_500, 0..<1_500])
    }

    @Test("A picture without rows has nothing to read")
    func emptyPicture() {
        #expect(plan.slices(imageHeight: 0).isEmpty)
    }

    @Test("A plan without passes reads nothing")
    func noPasses() {
        #expect(DetectionPlan(passes: [], wholeLimit: 6_000).slices(imageHeight: 100).isEmpty)
    }

    @Test("The standard plan reads every row of a picture of any height")
    func standardPlanCoversEverything() {
        for imageHeight in [100, 1_200, 4_000, 4_001, 30_000, 200_000] {
            let slices = DetectionPlan.standard.slices(imageHeight: imageHeight)
            #expect(!slices.isEmpty, "\(imageHeight)")
            var covered = 0
            for slice in slices.sorted(by: { $0.lowerBound < $1.lowerBound }) {
                #expect(slice.lowerBound <= covered, "\(imageHeight): a gap at \(covered)")
                covered = max(covered, slice.upperBound)
            }
            #expect(covered == imageHeight)
        }
    }

    @Test("The standard plan reads no piece taller than the recognizer reads reliably")
    func standardPlanPiecesAreNotTooTall() {
        for imageHeight in [100, 4_000, 4_001, 6_000, 30_000, 200_000] {
            for slice in DetectionPlan.standard.slices(imageHeight: imageHeight) {
                #expect(slice.count <= 4_000, "\(imageHeight)")
            }
        }
    }
}
