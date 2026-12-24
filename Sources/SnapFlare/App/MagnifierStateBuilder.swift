import CoreGraphics

/// Builds the magnifier card states from the session's model snapshot. Kept out of
/// `SelectionSession` so the placement/display rules can be tested without a session.
enum MagnifierStateBuilder {
    /// - Parameters:
    ///   - pointer: Where the mouse was last seen, in global points.
    ///   - drag: The active drag, if any. While dragging, the card stays on the display the drag
    ///     began on, and samples the pointer clamped to that display.
    static func states(
        pointer: CGPoint?,
        drag: SelectionModel.DragSnapshot?,
        displays: [FrozenDisplay],
        colorFormat: MagnifierColorFormat,
        ratio: SelectionRatio,
        purpose: SelectionPurpose
    ) -> [CGDirectDisplayID: MagnifierCardState] {
        guard let pointer else { return [:] }

        let frozen: FrozenDisplay
        let point: CGPoint
        if let drag {
            frozen = drag.display
            point = CGPoint(
                x: min(max(pointer.x, frozen.frame.minX), frozen.frame.maxX),
                y: min(max(pointer.y, frozen.frame.minY), frozen.frame.maxY))
        } else {
            guard
                let info = CaptureGeometry.display(containing: pointer, in: displays.map(\.info)),
                let found = displays.first(where: { $0.id == info.id })
            else { return [:] }
            frozen = found
            point = pointer
        }

        let sample = PixelSampler.sample(
            at: point, in: frozen.frame, from: frozen.shot.image, scale: frozen.scale)
        let color = MagnifierColor(sample.centerColor)
        let localCursor = CGPoint(
            x: point.x - frozen.frame.minX, y: point.y - frozen.frame.minY)
        let cardFrame = MagnifierPlacement.frame(
            for: localCursor, on: CGRect(origin: .zero, size: frozen.frame.size))

        let state = MagnifierCardState(
            display: frozen.id,
            cardFrame: cardFrame,
            patch: sample.patch,
            color: color,
            deviceX: sample.deviceX,
            deviceY: sample.deviceY,
            colorFormat: colorFormat,
            isCopied: false,
            ratio: ratio,
            isDragging: drag != nil,
            purpose: purpose,
            scale: frozen.scale)
        return [frozen.id: state]
    }
}
