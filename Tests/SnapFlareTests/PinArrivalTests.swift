import Foundation
import Testing

@testable import SnapFlare

/// The border that breathes when a pin appears where the selection was (F-020): when the light is
/// how strong, how long it lasts, and the moments the view is drawn at. What it looks like is for
/// the previews, and how it is drawn on a pin is in `PinViewTests`.
@Suite("PinArrival")
struct PinArrivalTests {
    private let start = Date(timeIntervalSinceReferenceDate: 1_000)

    /// The strength sampled every `step` seconds from 0 to `until`, inclusive.
    private func samples(
        until: TimeInterval, step: TimeInterval = 1.0 / 240, reducesMotion: Bool = false
    ) -> [Double] {
        stride(from: 0, through: until, by: step).map {
            PinArrivalPulse.strength(at: $0, reducesMotion: reducesMotion)
        }
    }

    /// How many times the light peaks in `values`: a run of samples at the top counts once.
    private func peaks(in values: [Double]) -> Int {
        var count = 0
        var isAtTheTop = false
        for value in values {
            if value > 0.99 {
                if !isAtTheTop { count += 1 }
                isAtTheTop = true
            } else {
                isAtTheTop = false
            }
        }
        return count
    }

    // MARK: The light

    @Test("a breath starts dark, rises slowly to its brightest and is dark again at its end")
    func aBreath() {
        let period = PinArrivalPulse.period
        let peak = period * PinArrivalPulse.riseShare
        #expect(PinArrivalPulse.strength(at: 0) == 0)
        #expect(abs(PinArrivalPulse.strength(at: peak) - 1) < 1e-9)
        #expect(PinArrivalPulse.strength(at: period) < 1e-9)
        // The rise takes most of the breath; the fall is the shorter rest. Both are smooth.
        #expect(PinArrivalPulse.riseShare > 0.5)
        let rising = (0...20).map { PinArrivalPulse.strength(at: peak * Double($0) / 20) }
        let falling = (0...20).map {
            PinArrivalPulse.strength(at: peak + (period - peak) * Double($0) / 20)
        }
        #expect(zip(rising, rising.dropFirst()).allSatisfy { $0 < $1 })
        #expect(zip(falling, falling.dropFirst()).allSatisfy { $0 > $1 })
    }

    @Test("the light is never less than nothing or more than full, whenever it is asked")
    func inRange() {
        for reduced in [false, true] {
            for elapsed in stride(from: -1.0, through: 6.0, by: 0.013) {
                let strength = PinArrivalPulse.strength(at: elapsed, reducesMotion: reduced)
                #expect((0...1).contains(strength), "\(elapsed) \(reduced)")
            }
        }
    }

    @Test("it breathes once, slowly, and the light is out when the breath is over")
    func oneBreath() {
        let duration = PinArrivalPulse.duration()
        #expect(PinArrivalPulse.breaths == 1)
        #expect(peaks(in: samples(until: duration)) == 1)
        #expect(PinArrivalPulse.strength(at: duration) < 1e-9)
    }

    @Test("it lasts a couple of seconds, long enough to be seen and short enough not to nag")
    func aFewSeconds() {
        #expect((1.8...2.4).contains(PinArrivalPulse.duration()))
        #expect((1.8...2.4).contains(PinArrivalPulse.duration(reducesMotion: true)))
    }

    @Test("when it is over it stays over, and before it began there is nothing")
    func over() {
        let duration = PinArrivalPulse.duration()
        #expect(PinArrivalPulse.strength(at: duration) < 1e-9)
        #expect(PinArrivalPulse.strength(at: duration + 0.001) == 0)
        #expect(PinArrivalPulse.strength(at: 60) == 0)
        #expect(PinArrivalPulse.strength(at: -0.5) == 0)
    }

    @Test("with Reduce Motion on it breathes once, slowly, and does not blink")
    func reducedMotion() {
        let duration = PinArrivalPulse.duration(reducesMotion: true)
        #expect(duration == PinArrivalPulse.reducedPeriod)
        #expect(peaks(in: samples(until: duration, reducesMotion: true)) == 1)
        #expect(
            abs(
                PinArrivalPulse.strength(
                    at: duration * PinArrivalPulse.riseShare, reducesMotion: true) - 1) < 1e-9)
        #expect(PinArrivalPulse.strength(at: duration + 0.001, reducesMotion: true) == 0)
        // No quicker than the usual breath: nothing in it comes quickly, and the whole is short.
        #expect(PinArrivalPulse.reducedPeriod >= PinArrivalPulse.period)
    }

    // MARK: The moments it is drawn at

    @Test("the view is drawn from the moment the pin appeared, a frame at a time, and then not")
    func framesOfAnArrival() throws {
        let arrival = PinArrival(startedAt: start)
        let frames = PinArrivalPulse.frames(
            of: arrival, from: start, interval: PinArrivalPulse.frameInterval)
        #expect(frames.first == start)
        let end = start.addingTimeInterval(PinArrivalPulse.duration())
        #expect(try #require(frames.last) >= end)
        // Sixty frames a second for the one breath, and then it stops: no clock keeps running.
        #expect((115...130).contains(frames.count))
        let steps = zip(frames, frames.dropFirst()).map { $1.timeIntervalSince($0) }
        #expect(steps.dropLast().allSatisfy { abs($0 - PinArrivalPulse.frameInterval) < 1e-6 })
    }

    @Test("asked from the middle of the pulse it goes on from there, and not from the start")
    func framesFromTheMiddle() throws {
        let arrival = PinArrival(startedAt: start)
        let middle = start.addingTimeInterval(1.1)
        let frames = PinArrivalPulse.frames(
            of: arrival, from: middle, interval: PinArrivalPulse.frameInterval)
        #expect(frames.first == middle)
        let end = start.addingTimeInterval(PinArrivalPulse.duration())
        #expect(try #require(frames.last) >= end)
    }

    @Test("asked before the pin appeared it still begins when the pin did")
    func framesAskedBeforeItBegan() {
        let arrival = PinArrival(startedAt: start)
        let earlier = start.addingTimeInterval(-2)
        let frames = PinArrivalPulse.frames(
            of: arrival, from: earlier, interval: PinArrivalPulse.frameInterval)
        #expect(frames.first == start)
    }

    @Test("asked after it is over there is one frame, which draws nothing")
    func framesAfterTheEnd() {
        let arrival = PinArrival(startedAt: start)
        let later = start.addingTimeInterval(PinArrivalPulse.duration() + 5)
        let frames = PinArrivalPulse.frames(
            of: arrival, from: later, interval: PinArrivalPulse.frameInterval)
        #expect(frames == [later])
        #expect(
            PinArrivalPulse.strength(at: later.timeIntervalSince(start)) == 0)
    }

    @Test("Reduce Motion shortens the run of frames to the one slow breath")
    func framesWhenReduced() throws {
        let arrival = PinArrival(startedAt: start, reducesMotion: true)
        let frames = PinArrivalPulse.frames(
            of: arrival, from: start, interval: PinArrivalPulse.frameInterval)
        let end = start.addingTimeInterval(PinArrivalPulse.reducedPeriod)
        #expect(try #require(frames.last) >= end)
        #expect(try #require(frames.last) < end.addingTimeInterval(0.1))
    }

    @Test("a slow clock, for a view that is not on screen, asks for a frame a second")
    func framesAtALowFrequency() {
        let arrival = PinArrival(startedAt: start)
        let frames = PinArrivalPulse.frames(of: arrival, from: start, interval: 1)
        #expect((3...5).contains(frames.count))
    }

    @Test("the clock of the view asks for sixty frames a second, or for one a second when slow")
    func theClock() {
        let schedule = PinArrivalSchedule(arrival: PinArrival(startedAt: start))
        let live = schedule.entries(from: start, mode: .normal)
        let slow = schedule.entries(from: start, mode: .lowFrequency)
        #expect((115...130).contains(live.count))
        #expect((3...5).contains(slow.count))
    }

    // MARK: Where it is used

    @Test("a new pin has no arrival, and one that began is a part of what the pin looks like")
    func arrivalIsPartOfTheLook() {
        #expect(PinLook().arrival == nil)
        let arrival = PinArrival(startedAt: start)
        #expect(PinLook(arrival: arrival) != PinLook())
        #expect(PinLook(arrival: arrival) == PinLook(arrival: arrival))
        // It does not make the pin look hovered: the border and the controls are the pointer's.
        #expect(!PinLook(arrival: arrival).showsBorder)
        #expect(!PinLook(arrival: arrival).showsControls)
    }

    @Test("only a pin that appears where the selection was breathes: one that slid in does not")
    func onlyInPlaceBreathes() {
        let frame = CGRect(x: 100, y: 100, width: 300, height: 200)
        #expect(PinGeometry.Arrival.inPlace(frame).breathes)
        #expect(!PinGeometry.Arrival.handOff(from: frame).breathes)
    }
}
