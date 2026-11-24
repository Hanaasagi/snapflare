import CoreGraphics
import Foundation

/// Reads the windows on screen and keeps the ones window mode can pick (F-002).
enum WindowList {
    /// A window needs at least this many points on each side to be a candidate: it keeps the
    /// small helper windows of apps from being picked by accident.
    static let minimumSide: CGFloat = 40

    /// The candidates on screen now, front to back. Needs no permission.
    /// - Parameter keeping: The windows of this app that are candidates too (see `candidates`).
    static func live(keeping: Set<CGWindowID> = []) -> [WindowCandidate] {
        let infos =
            CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]]
        return candidates(
            from: infos ?? [], primaryHeight: CGDisplayBounds(CGMainDisplayID()).height,
            ownPID: ProcessInfo.processInfo.processIdentifier, keeping: keeping)
    }

    /// The candidates among `infos`, the entries of `CGWindowListCopyWindowInfo`, in the order of
    /// the system.
    ///
    /// A candidate is an ordinary app window (layer 0: the menu bar, the status items, the Dock,
    /// menus and the desktop are not), is not one of `ownPID`'s, can be seen at all, and measures
    /// at least `minimumSide` in both directions. An entry that lacks a field is skipped. The
    /// title strip of a full-screen window is joined with its window (`joiningTitleStrips`).
    /// - Parameter primaryHeight: The height of the primary display, to turn the coordinates of
    ///   the system, which start at the top left, into AppKit's.
    /// - Parameter keeping: The numbers of windows of `ownPID` that are candidates all the same:
    ///   the editor windows, which the user may want a picture of. The flash, the thumbnail and
    ///   the other panels of the app are not asked for, so they stay out.
    static func candidates(
        from infos: [[String: Any]], primaryHeight: CGFloat, ownPID: pid_t,
        keeping: Set<CGWindowID> = []
    ) -> [WindowCandidate] {
        let windows: [WindowCandidate] = infos.compactMap { info in
            guard
                let number = (info[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                let pid = (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                let name = info[kCGWindowOwnerName as String] as? String,
                let layer = (info[kCGWindowLayer as String] as? NSNumber)?.intValue,
                let alpha = (info[kCGWindowAlpha as String] as? NSNumber)?.doubleValue,
                let boundsInfo = info[kCGWindowBounds as String] as? NSDictionary,
                let bounds = CGRect(dictionaryRepresentation: boundsInfo as CFDictionary)
            else { return nil }
            guard
                layer == Int(CGWindowLevelForKey(.normalWindow)),
                pid != ownPID || keeping.contains(number), alpha > 0,
                bounds.width >= minimumSide, bounds.height >= minimumSide
            else { return nil }
            return WindowCandidate(
                windowID: number, ownerPID: pid, appName: name,
                frame: flipped(bounds, primaryHeight: primaryHeight))
        }
        return joiningTitleStrips(windows)
    }

    /// How far apart the sides of a title strip and of its window may be and still be the same
    /// side, in points. The system gives whole points for both.
    private static let sideTolerance: CGFloat = 1

    /// `candidates`, front to back, with each title strip joined with its window.
    ///
    /// In native full screen the title and the toolbar of a window are a window of their own, which
    /// the system lists in front of the window, as wide as it, and with its lower part over the
    /// top edge of the window. Left as two candidates the highlight stops at the foot of the strip,
    /// and the picture of the window has no title. So a candidate is joined with the nearest
    /// window behind it of the same app that it is the strip of: as wide, above its top edge,
    /// reaching into it, and less than half as tall. A window that only touches the other one,
    /// like the halves of a tiled pair, is not a strip.
    ///
    /// The joined candidate keeps the number of the window and takes the place of the strip in the
    /// order; its frame holds both. Each window is joined at most once.
    static func joiningTitleStrips(_ candidates: [WindowCandidate]) -> [WindowCandidate] {
        var joined: [WindowCandidate] = []
        var taken: Set<Int> = []
        for (index, candidate) in candidates.enumerated() where !taken.contains(index) {
            let behind = candidates.indices.dropFirst(index + 1).first { other in
                !taken.contains(other) && isTitleStrip(candidate, of: candidates[other])
            }
            guard let behind else {
                joined.append(candidate)
                continue
            }
            taken.insert(behind)
            let window = candidates[behind]
            joined.append(
                WindowCandidate(
                    windowID: window.windowID, ownerPID: window.ownerPID,
                    appName: window.appName, frame: window.frame.union(candidate.frame),
                    companionIDs: [candidate.windowID]))
        }
        return joined
    }

    /// Whether `strip`, which is in front of `window`, is its title strip (see
    /// `joiningTitleStrips`). The frames are in AppKit's coordinates, so the top edge is `maxY`.
    private static func isTitleStrip(_ strip: WindowCandidate, of window: WindowCandidate) -> Bool {
        let above = strip.frame
        let below = window.frame
        return strip.ownerPID == window.ownerPID
            && abs(above.minX - below.minX) <= sideTolerance
            && abs(above.maxX - below.maxX) <= sideTolerance
            && above.maxY > below.maxY && above.minY < below.maxY
            && above.height < below.height / 2
    }

    /// `rect` with its y axis turned around the height of the primary display: from the system's
    /// coordinates, which start at the top left, to AppKit's, which start at the bottom left, and
    /// the other way round. It is its own inverse.
    static func flipped(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(
            x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }
}
