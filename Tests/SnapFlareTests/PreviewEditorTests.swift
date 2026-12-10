import CoreGraphics
import Testing

@testable import SnapFlare

/// What the previews of the editor are made with (F-005, F-103): a state with strokes and regions,
/// and an automatic mosaic that can be left detecting for as long as a preview is looked at.
@MainActor
@Suite("PreviewEditor")
struct PreviewEditorTests {
    @Test("the sample regions are in the picture of the preview, and apart from each other")
    func sampleRegionsFit() {
        let picture = CGRect(x: 0, y: 0, width: 800, height: 500)
        let regions = PreviewEditor.sampleRegions
        #expect(regions.count == 5)
        for (index, region) in regions.enumerated() {
            #expect(picture.contains(region))
            for other in regions[(index + 1)...] { #expect(!region.intersects(other)) }
        }
    }

    @Test("a state has the regions it is asked for besides its strokes, and they are untouched")
    func stateWithRegions() {
        let state = PreviewEditor.state(
            strokes: PreviewEditor.sample, undone: 1, autoRegions: PreviewEditor.sampleRegions)
        #expect(state.autoRegionCount == PreviewEditor.sampleRegions.count)
        #expect(
            state.annotations.count
                == PreviewEditor.sample.count - 1 + PreviewEditor.sampleRegions.count)
        #expect(state.hasAnnotations)
    }

    @Test("a state with regions and no strokes has nothing of the user's")
    func stateWithOnlyRegions() {
        let state = PreviewEditor.state(autoRegions: PreviewEditor.sampleRegions)
        #expect(state.autoRegionCount == PreviewEditor.sampleRegions.count)
        #expect(!state.hasAnnotations)
    }

    @Test("a state has a line and a spotlight as they were drawn, with the dim they were given")
    func lineAndSpotlight() {
        let line = PreviewEditor.Stroke(
            tool: .line, from: CGPoint(x: 10, y: 20), to: CGPoint(x: 200, y: 80),
            style: AnnotationStyle(color: .blue, width: .thick))
        let spotlight = PreviewEditor.Stroke(
            tool: .spotlight, from: CGPoint(x: 100, y: 100), to: CGPoint(x: 300, y: 200),
            style: AnnotationStyle(dim: .strong))
        let state = PreviewEditor.state(strokes: [line, spotlight])
        #expect(state.annotations.map(\.kind) == [.line, .spotlight])
        #expect(state.annotations[0].style.color == .blue)
        #expect(state.annotations[0].style.width == .thick)
        #expect(state.annotations[1].style.dim == .strong)
        #expect(state.annotations[1].box == CGRect(x: 100, y: 100, width: 200, height: 100))
    }

    @Test("an automatic mosaic that has not begun is idle")
    func idle() {
        let auto = PreviewEditor.auto(for: PreviewEditor.state())
        #expect(!auto.isDetecting)
        #expect(auto.buttonState == .idle)
    }

    @Test("one that has begun goes on detecting, so that its veil can be looked at")
    func detectingGoesOn() async throws {
        let state = PreviewEditor.state()
        let auto = PreviewEditor.auto(for: state, detecting: true)
        #expect(auto.isDetecting)
        #expect(auto.buttonState == .detecting)
        try await Task.sleep(for: .milliseconds(100))
        #expect(auto.isDetecting)
        #expect(state.autoRegionCount == 0)
        auto.cancel()
    }

    @Test("one that is told what it finds puts those regions on at once")
    func findsWhatItIsTold() async {
        let state = PreviewEditor.state()
        let found = Array(PreviewEditor.sampleRegions.prefix(2))
        let auto = PreviewEditor.auto(for: state, detecting: true, finding: found)
        // Counted in turns, not read off a clock: a detection that never ends is a failure here,
        // not a test that waits for ever.
        for _ in 0..<1000 where auto.isDetecting {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(!auto.isDetecting)
        #expect(state.autoRegionCount == 2)
        #expect(auto.buttonState == .hasRegions(2))
        auto.cancel()
    }
}
