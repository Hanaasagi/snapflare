import SwiftUI

/// That a pin has just appeared where the selection was, and since when (F-020).
struct PinArrival: Equatable, Sendable {
    /// The moment the pin was shown.
    var startedAt: Date
    /// Whether the system asked for less motion when the pin appeared. The border then breathes
    /// once, slowly, and does not blink.
    var reducesMotion = false
}

/// The border of a pin that appears where the selection was breathes for a few seconds: a pin
/// that is exactly where the picture it was made from was is hard to see, and the border says it
/// is there. This is when the border is how bright, and the moments the view is drawn at.
enum PinArrivalPulse {
    /// How many times the light rises and falls. One slow breath, not a few quick ones: the
    /// border is a calm notice that the pin is there, not a blink (2026-12-24).
    static let breaths = 1
    /// The length of one breath: it is dark at the start, brightest near the end of the rise and
    /// dark again at the end.
    static let period: TimeInterval = 2.0
    /// With Reduce Motion on, the one breath it makes. The whole thing is kept short; it is not
    /// quicker than the usual breath, and it does not blink (2026-12-24).
    static let reducedPeriod: TimeInterval = 2.0
    /// The share of a breath spent rising. The light comes on slowly (most of the breath) and
    /// goes out in the shorter rest, so the blue does not arrive all at once (2026-12-24).
    static let riseShare = 0.6
    /// The time between two frames of the view.
    static let frameInterval: TimeInterval = 1.0 / 60

    /// How long the border breathes.
    static func duration(reducesMotion: Bool = false) -> TimeInterval {
        reducesMotion ? reducedPeriod : Double(breaths) * period
    }

    /// How bright the border is `elapsed` seconds after the pin appeared, from 0 (not there) to 1
    /// (as bright as it gets). The rise is a slow cosine over `riseShare` of the breath, the fall
    /// a shorter cosine over the rest; both ends are dark, and the light is out after the last
    /// breath.
    static func strength(at elapsed: TimeInterval, reducesMotion: Bool = false) -> Double {
        guard elapsed >= 0, elapsed <= duration(reducesMotion: reducesMotion) else { return 0 }
        let length = reducesMotion ? reducedPeriod : period
        let phase = elapsed.truncatingRemainder(dividingBy: length) / length
        if phase < riseShare {
            return 0.5 - 0.5 * cos(.pi * phase / riseShare)
        }
        let fall = (phase - riseShare) / (1 - riseShare)
        return 0.5 + 0.5 * cos(.pi * fall)
    }

    /// The moments the view of `arrival` is drawn at when it is asked from `start` on: every
    /// `interval` seconds until the breathing is over, and a last one at its end, which draws
    /// nothing. Asked after the end, there is that one moment only. The list is finite, so that
    /// nothing keeps drawing once there is nothing to draw.
    static func frames(of arrival: PinArrival, from start: Date, interval: TimeInterval) -> [Date] {
        let end = arrival.startedAt.addingTimeInterval(
            duration(reducesMotion: arrival.reducesMotion))
        guard start < end else { return [start] }
        let first = max(start, arrival.startedAt)
        var dates: [Date] = []
        var index = 0.0
        while true {
            let moment = first.addingTimeInterval(index * interval)
            if moment >= end { break }
            dates.append(moment)
            index += 1
        }
        dates.append(end)
        return dates
    }
}

/// The clock that draws the breathing border: a frame sixty times a second while it lasts, and
/// then no more.
struct PinArrivalSchedule: TimelineSchedule {
    let arrival: PinArrival

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> [Date] {
        PinArrivalPulse.frames(
            of: arrival, from: startDate,
            interval: mode == .lowFrequency ? 1 : PinArrivalPulse.frameInterval)
    }
}

/// The breathing border over a pin that has just arrived. It is drawn by a clock for the few
/// seconds it lasts and has nothing to draw after that, and it takes no mouse events.
struct PinArrivalLayer: View {
    let shape: RoundedRectangle
    let arrival: PinArrival?

    var body: some View {
        if let arrival {
            TimelineView(PinArrivalSchedule(arrival: arrival)) { context in
                let strength = PinArrivalPulse.strength(
                    at: context.date.timeIntervalSince(arrival.startedAt),
                    reducesMotion: arrival.reducesMotion)
                if strength > 0 {
                    PinArrivalGlow(shape: shape, strength: strength)
                }
            }
            .allowsHitTesting(false)
        }
    }
}

/// The border at one moment of a breath: a ring in the accent color along the edge, a light line
/// just inside it, which keeps the border to be seen on a picture that is the accent color
/// itself, and the light of the ring spreading a little way into the picture, as bright as
/// `strength` says.
struct PinArrivalGlow: View {
    let shape: RoundedRectangle
    let strength: Double

    var body: some View {
        ZStack {
            ForEach(PinAppearance.arrivalHalo, id: \.width) { band in
                shape.strokeBorder(Color.accentColor.opacity(band.opacity), lineWidth: band.width)
            }
            shape.strokeBorder(Color.accentColor, lineWidth: PinAppearance.arrivalRingWidth)
            shape.inset(by: PinAppearance.arrivalRingWidth).strokeBorder(
                Color.white.opacity(PinAppearance.arrivalLightOpacity),
                lineWidth: PinAppearance.arrivalLightWidth)
        }
        .opacity(strength)
    }
}
