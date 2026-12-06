import Foundation

/// Where the row of the drawer is scrolled to, the glide that a key asks for, and the nudge at an
/// end of the row. A plain value that is told what time it is, so a test can run it frame by
/// frame; the view asks it for a position on every frame of the display.
///
/// The wheel moves the row at once and stops a glide. A key moves the selection, and the row
/// glides to where the selection shows (F-013 "滚到完整可见").
struct DrawerScroller: Equatable, Sendable {
    /// How long the row glides to a tile that a key selected.
    static let glideDuration: TimeInterval = 0.2
    /// How far the row is nudged at an end, and for how long.
    static let bumpDistance: CGFloat = 5
    static let bumpDuration: TimeInterval = 0.18

    private struct Glide: Equatable, Sendable {
        let from: CGFloat
        let to: CGFloat
        let start: TimeInterval
    }

    private struct Bump: Equatable, Sendable {
        let edge: DrawerModel.Edge
        let start: TimeInterval
    }

    /// How far the row is scrolled now.
    private(set) var offset: CGFloat = 0
    private var glide: Glide?
    private var bump: Bump?

    /// Where the row is going: the end of the glide, or where it is when none is running.
    var target: CGFloat {
        glide?.to ?? offset
    }

    /// Whether anything moves, so the view has to keep drawing frames.
    var isMoving: Bool {
        glide != nil || bump != nil
    }

    /// The glide slows down as it comes in: `1 − (1 − t)³`.
    static func ease(_ progress: Double) -> Double {
        let left = 1 - min(max(progress, 0), 1)
        return 1 - left * left * left
    }

    // MARK: - Moving

    /// The wheel: moves the row by `delta` at once, within `maxOffset`, and stops a glide.
    /// Returns whether the row moved.
    @discardableResult
    mutating func scroll(by delta: CGFloat, maxOffset: CGFloat) -> Bool {
        glide = nil
        let before = offset
        offset = min(max(0, offset + delta), maxOffset)
        return offset != before
    }

    /// Takes the row to `target`, within `maxOffset`: gliding when `animated`, otherwise at once
    /// (the user asked for less motion). A glide that is running goes on from where it is.
    mutating func move(to target: CGFloat, maxOffset: CGFloat, animated: Bool, now: TimeInterval) {
        let end = min(max(0, target), maxOffset)
        guard animated, abs(end - offset) >= 0.5 else {
            offset = end
            glide = nil
            return
        }
        glide = Glide(from: offset, to: end, start: now)
    }

    /// Nudges the row at an end: it gives a few points the way it cannot go, and comes back.
    mutating func nudge(_ edge: DrawerModel.Edge, now: TimeInterval) {
        bump = Bump(edge: edge, start: now)
    }

    /// The row is shorter now, because tiles went: keeps it where it can be.
    mutating func clamp(maxOffset: CGFloat) {
        offset = min(offset, maxOffset)
        if let glide {
            self.glide = Glide(
                from: min(glide.from, maxOffset), to: min(glide.to, maxOffset), start: glide.start)
        }
    }

    /// Back to the start, for a drawer that is opened again.
    mutating func reset() {
        self = DrawerScroller()
    }

    // MARK: - Time

    /// Moves everything to `now`. Returns whether something is still moving.
    @discardableResult
    mutating func advance(to now: TimeInterval) -> Bool {
        if let glide {
            let progress = (now - glide.start) / Self.glideDuration
            if progress >= 1 {
                offset = glide.to
                self.glide = nil
            } else {
                offset = glide.from + (glide.to - glide.from) * CGFloat(Self.ease(progress))
            }
        }
        if let bump, now - bump.start >= Self.bumpDuration {
            self.bump = nil
        }
        return isMoving
    }

    /// How far the row is pushed past its end by a nudge at `now`: out and back, 0 at the start
    /// and at the end. Positive moves the row to the right, which is what hitting the start of
    /// the row does; negative is the end of the row.
    func nudgeShift(at now: TimeInterval) -> CGFloat {
        guard let bump else { return 0 }
        let progress = (now - bump.start) / Self.bumpDuration
        guard progress > 0, progress < 1 else { return 0 }
        let push = Self.bumpDistance * CGFloat(sin(progress * .pi))
        return bump.edge == .leading ? push : -push
    }
}
