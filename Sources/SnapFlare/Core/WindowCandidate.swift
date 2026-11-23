import CoreGraphics

/// A window the user can pick in window mode (F-002).
struct WindowCandidate: Equatable, Sendable {
    /// The system's number of the window, the one the window-level capture asks for.
    let windowID: CGWindowID
    let ownerPID: pid_t
    /// The name of the app that owns the window, as the label shows it.
    let appName: String
    /// Where the window is, in AppKit's global coordinates (see `SelectionGeometry`). For a
    /// window that was joined with others, the frame that holds all of them.
    let frame: CGRect
    /// The windows that were joined into this one: the title strip of a full-screen window is a
    /// window of its own. Empty for an ordinary window. See `WindowList.joiningTitleStrips`.
    var companionIDs: [CGWindowID] = []
}

extension WindowCandidate {
    /// Whether the candidate is made of more than one window.
    var isJoined: Bool { !companionIDs.isEmpty }

    /// The window under `point`: the first of `candidates`, which come front to back, that
    /// contains it. A window covered by others is therefore never found where it is covered,
    /// which is what the screen shows.
    ///
    /// The left and the top edge of a window belong to it, the right and the bottom edge do not,
    /// as on screen, so two windows that touch never both contain the same point. The y axis of
    /// AppKit points up, which makes the top edge `maxY`.
    static func hit(at point: CGPoint, in candidates: [WindowCandidate]) -> WindowCandidate? {
        candidates.first { candidate in
            let frame = candidate.frame
            return point.x >= frame.minX && point.x < frame.maxX && point.y > frame.minY
                && point.y <= frame.maxY
        }
    }

    /// The part of the window that is on each display, clipped to that display and keyed by its
    /// ID. A display the window only touches along an edge, or does not reach, has no entry.
    func visibleParts(on displays: [DisplayInfo]) -> [CGDirectDisplayID: CGRect] {
        var parts: [CGDirectDisplayID: CGRect] = [:]
        for display in displays {
            let part = frame.intersection(display.frame)
            if !part.isNull, part.width > 0, part.height > 0 {
                parts[display.id] = part
            }
        }
        return parts
    }
}
