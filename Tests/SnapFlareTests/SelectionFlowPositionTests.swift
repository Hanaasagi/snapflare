import AppKit
import Testing

@testable import SnapFlare

/// The flow must sit ON the selection frame in every host, not mirrored away (F-024). Renders the
/// layer inside a real plain and a flipped host view offscreen and checks where the ink lands.
@MainActor
@Suite("SelectionFlowPosition")
struct SelectionFlowPositionTests {
    final class FlippedHost: NSView {
        override var isFlipped: Bool { true }
    }

    private let hostSide: CGFloat = 200
    private let rect = CGRect(x: 50, y: 50, width: 100, height: 80)

    /// Render the flow over `rect` (in the host's coordinates) inside a plain or flipped host.
    private func render(flipped: Bool) -> NSBitmapImageRep {
        let host: NSView = flipped ? FlippedHost() : NSView()
        host.frame = CGRect(x: 0, y: 0, width: hostSide, height: hostSide)
        host.wantsLayer = true
        let layer = SelectionFlowLayer()
        layer.update(
            rect: rect, output: SelectionFlowPlayback.Output(opacity: 1, head: 0, isActive: true))
        layer.contentsScale = 2
        host.layer?.addSublayer(layer)
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        return rep
    }

    private func ink(_ rep: NSBitmapImageRep, _ region: CGRect) -> Int {
        var n = 0
        let x0 = max(0, Int(region.minX))
        let x1 = min(rep.pixelsWide, Int(region.maxX))
        let y0 = max(0, Int(region.minY))
        let y1 = min(rep.pixelsHigh, Int(region.maxY))
        guard x1 > x0, y1 > y0 else { return 0 }
        for y in y0..<y1 {
            for x in x0..<x1 {
                if (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.1 { n += 1 }
            }
        }
        return n
    }

    /// The selection's top-left corner in PNG pixels (2x, y down from the top).
    private func topLeftPNG(flipped: Bool) -> CGPoint {
        let x = 2 * rect.minX
        let y = flipped ? 2 * rect.minY : 2 * (hostSide - rect.maxY)
        return CGPoint(x: x, y: y)
    }

    private func check(flipped: Bool) {
        let rep = render(flipped: flipped)
        let tl = topLeftPNG(flipped: flipped)
        // Ink hugs the top-left corner of the frame (head 0 is there).
        let corner = CGRect(x: tl.x - 12, y: tl.y - 12, width: 80, height: 60)
        #expect(ink(rep, corner) > 10, "no flow at the frame corner")
        // The interior of the selection stays clean.
        let cx = 2 * (rect.minX + rect.width / 2)
        let cy =
            flipped
            ? 2 * (rect.minY + rect.height / 2) : 2 * (hostSide - rect.minY - rect.height / 2)
        #expect(
            ink(rep, CGRect(x: cx - 20, y: cy - 15, width: 40, height: 30)) == 0, "interior tinted")
        // The far bottom strip carries nothing: the flow is not mirrored away down the screen.
        #expect(
            ink(rep, CGRect(x: 0, y: 360, width: 400, height: 40)) == 0, "flow far from the frame")
    }

    @Test("on the frame in a plain (y-up) host")
    func plainHost() {
        check(flipped: false)
    }

    @Test("on the frame in a flipped (y-down) host")
    func flippedHost() {
        check(flipped: true)
    }
}
