import Testing

@testable import SnapFlare

@Suite("ScrollBarGeometry.Button")
struct ScrollBarButtonsTests {
    private let phases: [ScrollPhase] = [
        .ready, .capturing, .lostTrack(.tooFast), .lostTrack(.unclear), .paused, .nearLimit,
        .atLimit, .finishing,
    ]

    @Test("every button works in every phase but the last: Done was pressed")
    func enabled() {
        for phase in phases where phase != .finishing {
            for button in ScrollBarGeometry.Button.allCases {
                #expect(button.isEnabled(in: phase))
            }
        }
    }

    @Test("once Done was pressed the way out is Cancel, and the other two buttons wait")
    func finishing() {
        #expect(ScrollBarGeometry.Button.cancel.isEnabled(in: .finishing))
        #expect(!ScrollBarGeometry.Button.done.isEnabled(in: .finishing))
        #expect(!ScrollBarGeometry.Button.reselect.isEnabled(in: .finishing))
    }
}
