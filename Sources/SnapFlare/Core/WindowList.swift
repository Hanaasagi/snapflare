import CoreGraphics
import Foundation

/// Reads the windows on screen and keeps the ones window mode can pick (F-002).
enum WindowList {
    /// A window needs at least this many points on each side to be a candidate: it keeps the
    /// small helper windows of apps from being picked by accident.
    static let minimumSide: CGFloat = 40

    /// The candidates on screen now, front to back. Needs no permission.
    static func live() -> [WindowCandidate] {
        let infos =
            CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]]
        return candidates(
            from: infos ?? [], primaryHeight: CGDisplayBounds(CGMainDisplayID()).height,
            ownPID: ProcessInfo.processInfo.processIdentifier)
    }

    /// The candidates among `infos`, the entries of `CGWindowListCopyWindowInfo`, in the order of
    /// the system.
    ///
    /// A candidate is an ordinary app window (layer 0: the menu bar, the status items, the Dock,
    /// menus and the desktop are not), is not one of `ownPID`'s, can be seen at all, and measures
    /// at least `minimumSide` in both directions. An entry that lacks a field is skipped.
    /// - Parameter primaryHeight: The height of the primary display, to turn the coordinates of
    ///   the system, which start at the top left, into AppKit's.
    static func candidates(
        from infos: [[String: Any]], primaryHeight: CGFloat, ownPID: pid_t
    ) -> [WindowCandidate] {
        infos.compactMap { info in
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
                layer == Int(CGWindowLevelForKey(.normalWindow)), pid != ownPID, alpha > 0,
                bounds.width >= minimumSide, bounds.height >= minimumSide
            else { return nil }
            return WindowCandidate(
                windowID: number, ownerPID: pid, appName: name,
                frame: flipped(bounds, primaryHeight: primaryHeight))
        }
    }

    /// `rect` with its y axis turned around the height of the primary display: from the system's
    /// coordinates, which start at the top left, to AppKit's, which start at the bottom left, and
    /// the other way round. It is its own inverse.
    static func flipped(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(
            x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }
}
