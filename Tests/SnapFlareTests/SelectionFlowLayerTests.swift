import AppKit
import Testing

@testable import SnapFlare

/// The flow layer drawn offscreen (F-024): two comets on the border, the interior left clean,
/// nothing when faded out or the rect is invalid. How it looks on a real screen is L3/L4.
@MainActor
@Suite("SelectionFlowLayer")
struct SelectionFlowLayerTests {
    private let rect = CGRect(x: 0, y: 0, width: 200, height: 100)

    /// Render the layer over `rect` at a head distance, into a bitmap, scale 1.
    private func render(head: CGFloat, opacity: CGFloat, rect: CGRect? = nil) -> NSBitmapImageRep {
        let r = rect ?? self.rect
        let layer = SelectionFlowLayer()
        let m = SelectionFlowLayer.margin(for: layer.flow)
        layer.frame = CGRect(x: 0, y: 0, width: r.width + 2 * m, height: r.height + 2 * m)
        layer.selectionRect = CGRect(x: m, y: m, width: r.width, height: r.height)
        layer.head = head
        layer.flowOpacity = opacity
        layer.contentsScale = 1
        let side = Int(layer.frame.width)
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: Int(layer.frame.height),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let ctx = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        layer.draw(in: ctx.cgContext)
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    private func ink(_ rep: NSBitmapImageRep, in region: CGRect) -> Int {
        var n = 0
        for y in Int(region.minY)..<Int(region.maxY) {
            for x in Int(region.minX)..<Int(region.maxX) {
                if (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.1 { n += 1 }
            }
        }
        return n
    }

    @Test("the flow lights the border and leaves the interior clean")
    func borderAndInterior() {
        let rep = render(head: 0, opacity: 1)
        let m = SelectionFlowLayer.margin(for: SelectionFlow())
        // The center of the selection is untouched.
        let center = CGRect(x: m + 80, y: m + 40, width: 40, height: 20)
        #expect(ink(rep, in: center) == 0)
        // The border ring carries ink.
        let whole = CGRect(x: 0, y: 0, width: rep.pixelsWide, height: rep.pixelsHigh)
        #expect(ink(rep, in: whole) > 50)
    }

    @Test("two comets half a perimeter apart")
    func twoComets() {
        let rep = render(head: 0, opacity: 1)
        let m = SelectionFlowLayer.margin(for: SelectionFlow())
        // Head 0 is the top-left corner; head P/2 = 300 is the bottom-right corner.
        let topLeft = CGRect(x: m - 4, y: m - 4, width: 40, height: 30)
        let bottomRight = CGRect(x: m + 160, y: m + 70, width: 44, height: 34)
        #expect(ink(rep, in: topLeft) > 5)
        #expect(ink(rep, in: bottomRight) > 5)
        // A stretch of the top edge with no comet (distance ~100) stays quiet.
        let quiet = CGRect(x: m + 90, y: m - 4, width: 30, height: 8)
        #expect(ink(rep, in: quiet) == 0)
    }

    @Test("faded out or invalid draws nothing")
    func nothing() {
        let faded = render(head: 0, opacity: 0)
        let whole = CGRect(x: 0, y: 0, width: faded.pixelsWide, height: faded.pixelsHigh)
        #expect(ink(faded, in: whole) == 0)
        let invalid = render(head: 0, opacity: 1, rect: CGRect(x: 0, y: 0, width: 0, height: 100))
        let whole2 = CGRect(x: 0, y: 0, width: invalid.pixelsWide, height: invalid.pixelsHigh)
        #expect(ink(invalid, in: whole2) == 0)
    }
}

/// The flow layer must not animate implicitly (the third-round lag root cause, F-024).
@MainActor
@Suite("SelectionFlowLayerGuard")
struct SelectionFlowLayerGuardTests {
    @Test("implicit actions are disabled so the frame never lags the selection")
    func noImplicitAnimation() {
        let layer = SelectionFlowLayer()
        #expect(layer.action(forKey: "position") is NSNull)
        #expect(layer.action(forKey: "bounds") is NSNull)
        #expect(layer.action(forKey: "opacity") is NSNull)
    }
}
