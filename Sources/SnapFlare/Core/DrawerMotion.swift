import CoreGraphics
import Foundation

/// How the drawer moves when it rises, falls and changes its size: how long each takes, how far
/// it travels and with what curve. See F-013 "动画".
///
/// The numbers are the ones of the prototype, which the owner tried and liked. They are defaults:
/// the owner tunes them at L4 if his hands want something else.
enum DrawerMotion {
    /// How the speed of a movement changes over its time.
    enum Curve: Equatable, Sendable {
        /// Fast at first and settling gently: the rise, `cubic-bezier(.2, .8, .2, 1)`.
        case rise
        /// Slow at first and then quick: the fall.
        case easeIn
        /// Quick at first and slowing down: a change of size.
        case easeOut
    }

    /// One movement. The frame of the window and its opacity move on their own times: the drawer
    /// is mostly there before it is fully opaque.
    struct Step: Equatable, Sendable {
        var frameDuration: TimeInterval
        var fadeDuration: TimeInterval
        var curve: Curve
    }

    /// How far below its place the drawer starts rising and ends its fall, in points. The
    /// prototype slides it from below the screen, all of its height and a little more. A window
    /// cannot do that on a computer with a second display under the first: it would show there. So
    /// it slides a short way and fades, which reads the same.
    static let travel: CGFloat = 48

    static let rise = Step(frameDuration: 0.22, fadeDuration: 0.16, curve: .rise)
    static let fall = Step(frameDuration: 0.16, fadeDuration: 0.16, curve: .easeIn)
    static let resize = Step(frameDuration: 0.18, fadeDuration: 0, curve: .easeOut)
    /// The drawer makes room for a drag that began on it: quickly, because the drag is already
    /// under way. The probe of M8.0 measured 123 to 136 ms for the slide and fade it tried.
    static let away = Step(frameDuration: 0.125, fadeDuration: 0.125, curve: .easeIn)

    /// Where the drawer is while it is not there: below its place, or in it when motion is
    /// reduced, which leaves the fade alone.
    static func offstage(_ frame: CGRect, reduceMotion: Bool) -> CGRect {
        reduceMotion ? frame : frame.offsetBy(dx: 0, dy: -travel)
    }
}
