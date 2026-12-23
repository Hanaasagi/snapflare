import CoreGraphics

/// Where the magnifier card sits on the display, relative to the cursor (F-021).
///
/// The preferred placement is lower-left; the card steps through the other quadrants until one
/// fits entirely on the display. All geometry is in display-local coordinates, with the origin at
/// the bottom-left of the display (AppKit's convention).
enum MagnifierPlacement: Equatable, Sendable, CaseIterable {
    case lowerLeft
    case lowerRight
    case upperLeft
    case upperRight

    /// The size of the card in points: 133 wide, 278 tall (27 cells × ≈ 5 pt each + 145 pt info).
    static let cardSize = CGSize(width: 133, height: 278)

    /// Gap between the cursor hot-spot and the nearest edge of the card, in points.
    static let gap: CGFloat = 12

    /// The frame of the card in display-local coordinates, placed next to `cursor`, chosen to
    /// stay within `displayBounds` (origin at zero, size of the display). Falls back to
    /// lower-left when nothing fits (display smaller than the card).
    static func frame(for cursor: CGPoint, on displayBounds: CGRect) -> CGRect {
        for placement in allCases {
            if let frame = candidate(for: cursor, placement: placement, in: displayBounds) {
                return frame
            }
        }
        // No quadrant fits: anchor to lower-left as a last resort.
        return CGRect(
            x: cursor.x - gap - cardSize.width, y: cursor.y - gap - cardSize.height,
            width: cardSize.width, height: cardSize.height)
    }

    // MARK: - Helpers

    private static func candidate(
        for cursor: CGPoint, placement: MagnifierPlacement, in displayBounds: CGRect
    ) -> CGRect? {
        let size = cardSize
        let g = gap
        let x: CGFloat
        let y: CGFloat
        switch placement {
        case .lowerLeft:
            x = cursor.x - g - size.width
            y = cursor.y - g - size.height
        case .lowerRight:
            x = cursor.x + g
            y = cursor.y - g - size.height
        case .upperLeft:
            x = cursor.x - g - size.width
            y = cursor.y + g
        case .upperRight:
            x = cursor.x + g
            y = cursor.y + g
        }
        let frame = CGRect(x: x, y: y, width: size.width, height: size.height)
        return displayBounds.contains(frame) ? frame : nil
    }
}
