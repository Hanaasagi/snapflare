import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("WatermarkLayout")
struct WatermarkLayoutTests {
    @Test("an empty or blank text has no watermark")
    func empty() {
        let canvas = CGSize(width: 800, height: 600)
        #expect(WatermarkLayout.placements(text: "", canvas: canvas).isEmpty)
        #expect(WatermarkLayout.placements(text: " \n\t ", canvas: canvas).isEmpty)
    }

    @Test("a short text is centered, tilted up to the right, and staggered by half a repeat")
    func centerAndStagger() throws {
        let canvas = CGSize(width: 1440, height: 900)
        let places = WatermarkLayout.placements(text: "内部资料", canvas: canvas)
        let center = try #require(
            places.first { abs($0.center.x - 720) < 0.5 && abs($0.center.y - 450) < 0.5 })
        #expect(center.fontSize >= 9)
        #expect(WatermarkLayout.angle < 0)
        let dx = WatermarkLayout.pitch(
            textSize: center.textSize, canvas: canvas, density: .sparse,
            gap: center.fontSize * WatermarkDensity.sparse.gapScale
        ).dx
        let odd = places.filter { abs($0.center.y - 450) > 1 && $0.center.x > 700 }
        #expect(
            odd.contains {
                abs(($0.center.x - 720).truncatingRemainder(dividingBy: dx) - dx / 2) < 1
            })
    }

    @Test("a small selection gets a subtle watermark, not a headline")
    func smallSelection() {
        let canvas = CGSize(width: 702, height: 386)
        let size = WatermarkLayout.initialFontSize(for: canvas)
        #expect(size <= 12)
        #expect(size >= WatermarkLayout.minimumFontSize)
        let places = WatermarkLayout.placements(text: "test", canvas: canvas)
        #expect(places.allSatisfy { $0.fontSize == size })
    }

    @Test("a long text is shrunk, but not past the readable floor")
    func longText() {
        let canvas = CGSize(width: 320, height: 180)
        let long = String(repeating: "中英混合 long sentence ", count: 6)
        let places = WatermarkLayout.placements(text: long, canvas: canvas)
        let size = places.first?.fontSize ?? 0
        #expect(size < WatermarkLayout.initialFontSize(for: canvas))
        #expect(size >= WatermarkLayout.minimumFontSize)
    }

    @Test("dense pulls the lattice in, but the words never touch")
    func dense() {
        let canvas = CGSize(width: 884, height: 624)
        let sparse = WatermarkLayout.placements(text: "abc ddd", canvas: canvas)
        let dense = WatermarkLayout.placements(text: "abc ddd", canvas: canvas, density: .dense)
        #expect(dense.count > sparse.count)
        let box = dense[0].textSize
        let s = dense[0].fontSize
        let dx = WatermarkLayout.pitch(
            textSize: box, canvas: canvas, density: .dense,
            gap: s * WatermarkDensity.dense.gapScale
        ).dx
        let row0 = dense.filter { abs($0.center.y - canvas.height / 2) < 0.5 }
        let xs = row0.map(\.center.x).sorted()
        for (a, b) in zip(xs, xs.dropFirst()) {
            #expect(abs((b - a) - dx) < 0.5)
        }
    }

    @Test("on a roomy canvas the room around the words is the same in both directions")
    func evenGaps() {
        let c = abs(Darwin.cos(WatermarkLayout.angle))
        let sn = abs(Darwin.sin(WatermarkLayout.angle))
        let canvas = CGSize(width: 1440, height: 900)
        for text in ["test", "1234567890123456"] {
            for density in WatermarkDensity.allCases {
                let places = WatermarkLayout.placements(
                    text: text, canvas: canvas, density: density)
                let p = places[0]
                let rw = p.textSize.width * c + p.textSize.height * sn
                let rh = p.textSize.width * sn + p.textSize.height * c
                let gap = p.fontSize * density.gapScale
                let row0 = places.filter { abs($0.center.y - 450) < 0.5 }
                    .map(\.center.x).sorted()
                let dx = zip(row0, row0.dropFirst()).map { $1 - $0 }.first ?? 0
                let ys = Array(Set(places.map { ($0.center.y * 2).rounded() / 2 })).sorted()
                let dy = zip(ys, ys.dropFirst()).map { $1 - $0 }.first ?? 0
                #expect(abs((dx - rw) - gap) < 0.5, "\(text) \(density)")
                #expect(abs((dy - rh) - gap) < 0.5, "\(text) \(density)")
            }
        }
    }

    @Test("a wide short picture still gets several rows, not one line of words")
    func shortPictureGetsRows() {
        for canvas in [CGSize(width: 748, height: 202), CGSize(width: 320, height: 180)] {
            for density in WatermarkDensity.allCases {
                let places = WatermarkLayout.placements(
                    text: "abc", canvas: canvas, density: density)
                let ys = Array(Set(places.map { ($0.center.y * 2).rounded() / 2 })).sorted()
                let row0 = places.filter { abs($0.center.y - canvas.height / 2) < 0.5 }
                #expect(ys.count >= 3, "\(canvas) \(density) rows \(ys.count)")
                #expect(row0.count >= 3, "\(canvas) \(density) cols \(row0.count)")
                let p = places[0]
                let pitch = WatermarkLayout.pitch(
                    textSize: p.textSize, canvas: canvas, density: density,
                    gap: p.fontSize * density.gapScale)
                let dx =
                    zip(row0.map(\.center.x).sorted(), row0.map(\.center.x).sorted().dropFirst())
                    .map { $1 - $0 }.first ?? 0
                let dy = zip(ys, ys.dropFirst()).map { $1 - $0 }.first ?? 0
                #expect(abs(dx - pitch.dx) < 0.5)
                #expect(abs(dy - pitch.dy) < 0.5)
                var overlaps = 0
                for i in places.indices {
                    for j in (i + 1)..<places.count
                    where WatermarkLayout.bounds(of: places[i]).intersects(
                        WatermarkLayout.bounds(of: places[j]))
                    { overlaps += 1 }
                }
                #expect(overlaps == 0, "\(canvas) \(density)")
            }
        }
    }

    @Test("only the visible part of a long picture is drawn")
    func visible() {
        let canvas = CGSize(width: 400, height: 8000)
        let all = WatermarkLayout.placements(text: "INTERNAL", canvas: canvas)
        let top = WatermarkLayout.placements(
            text: "INTERNAL", canvas: canvas, visible: CGRect(x: 0, y: 0, width: 400, height: 600))
        #expect(top.count < all.count)
        #expect(top.allSatisfy { WatermarkLayout.bounds(of: $0).maxY < 700 })
    }

    @Test("a crop recenters the watermark on the new picture")
    func crop() {
        let full = WatermarkLayout.placements(text: "X", canvas: CGSize(width: 800, height: 600))
        let cut = WatermarkLayout.placements(text: "X", canvas: CGSize(width: 200, height: 600))
        #expect(full.contains { abs($0.center.x - 400) < 0.5 && abs($0.center.y - 300) < 0.5 })
        #expect(cut.contains { abs($0.center.x - 100) < 0.5 && abs($0.center.y - 300) < 0.5 })
    }
}
