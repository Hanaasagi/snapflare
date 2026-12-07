import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("PeekScroll")
struct PeekScrollTests {
    /// A window 600 wide and 708 high, in front of a picture that is 600 wide and 5000 high.
    private let tall = PeekScroll(
        layout: .init(
            frame: CGRect(x: 100, y: 200, width: 600, height: 708),
            content: CGSize(width: 600, height: 5000)))
    /// A window 1422 wide and 400 high, in front of a picture that is 12000 wide.
    private let wide = PeekScroll(
        layout: .init(
            frame: CGRect(x: 24, y: 200, width: 1422, height: 400),
            content: CGSize(width: 12000, height: 400)))
    /// A picture that is shown whole.
    private let whole = PeekScroll(
        layout: .init(
            frame: CGRect(x: 24, y: 200, width: 400, height: 300),
            content: CGSize(width: 400, height: 300)))

    @Test("a tall picture starts at its top and a wide one at its left")
    func starts() {
        #expect(tall.axis == .vertical)
        #expect(tall.offset == 0)
        #expect(tall.visible == CGRect(x: 0, y: 0, width: 600, height: 708))
        #expect(wide.axis == .horizontal)
        #expect(wide.visible == CGRect(x: 0, y: 0, width: 1422, height: 400))
    }

    @Test("scrolling moves the window toward the end, and stops at both ends")
    func scrollsAndStops() {
        var scroll = tall

        scroll.scroll(by: 100)
        #expect(scroll.offset == 100)
        #expect(scroll.visible == CGRect(x: 0, y: 100, width: 600, height: 708))

        scroll.scroll(by: -250)
        #expect(scroll.offset == 0)

        // 5000 − 708: the window at the end of the picture.
        #expect(scroll.maximumOffset == 4292)
        scroll.scroll(by: 100_000)
        #expect(scroll.offset == 4292)
        #expect(scroll.visible == CGRect(x: 0, y: 4292, width: 600, height: 708))
        scroll.scroll(by: 1)
        #expect(scroll.offset == 4292)
    }

    @Test("a wide picture scrolls along its width")
    func scrollsSideways() {
        var scroll = wide

        scroll.scroll(by: 500)

        #expect(scroll.visible == CGRect(x: 500, y: 0, width: 1422, height: 400))
        #expect(scroll.maximumOffset == 10578)
    }

    @Test("a picture that is shown whole does not scroll")
    func wholeDoesNotScroll() {
        var scroll = whole

        scroll.scroll(by: 50)
        scroll.wheel(deltaX: 10, deltaY: -10, precise: true)

        #expect(scroll.axis == nil)
        #expect(scroll.offset == 0)
        #expect(scroll.maximumOffset == 0)
        #expect(scroll.visible == CGRect(x: 0, y: 0, width: 400, height: 300))
        #expect(scroll.indicator == nil)
    }

    @Test("the picture follows the fingers: moving them up shows what is further down")
    func wheelFollowsTheFingers() {
        var scroll = tall

        // The system reports a negative vertical delta when the fingers go up.
        scroll.wheel(deltaX: 0, deltaY: -30, precise: true)
        #expect(scroll.offset == 30)
        scroll.wheel(deltaX: 0, deltaY: 10, precise: true)
        #expect(scroll.offset == 20)
        // Sideways movement does nothing to a tall picture.
        scroll.wheel(deltaX: 50, deltaY: 0, precise: true)
        #expect(scroll.offset == 20)
    }

    @Test("a mouse wheel reports lines, and each is twelve points")
    func wheelLines() {
        var scroll = tall

        scroll.wheel(deltaX: 0, deltaY: -2, precise: false)

        #expect(scroll.offset == 24)
    }

    @Test("a wide picture follows the sideways movement, or the vertical one when there is none")
    func wideWheel() {
        var scroll = wide

        scroll.wheel(deltaX: -40, deltaY: 0, precise: true)
        #expect(scroll.offset == 40)
        // A mouse wheel only turns up and down, which moves a wide picture along.
        scroll.wheel(deltaX: 0, deltaY: -1, precise: false)
        #expect(scroll.offset == 52)
        // When there is both, the sideways one counts.
        scroll.wheel(deltaX: 10, deltaY: -100, precise: true)
        #expect(scroll.offset == 42)
    }

    @Test("the indicator is the part of the track the window covers")
    func indicator() throws {
        var scroll = tall
        let start = try #require(scroll.indicator)

        #expect(start.start == 0)
        #expect(abs(start.length - 708.0 / 5000.0) < 1e-9)

        scroll.scroll(by: 100_000)
        let end = try #require(scroll.indicator)
        #expect(abs(end.start + end.length - 1) < 1e-9)

        let sideways = try #require(wide.indicator)
        #expect(abs(sideways.length - 1422.0 / 12000.0) < 1e-9)
    }
}
