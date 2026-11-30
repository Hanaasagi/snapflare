import CoreGraphics
import Testing

@testable import SnapFlare

struct DetectionGeometryTests {
    private func region(
        _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat,
        _ categories: Set<SensitiveCategory> = [.phoneNumber]
    ) -> SensitiveRegion {
        SensitiveRegion(
            rect: CGRect(x: x, y: y, width: width, height: height), categories: categories)
    }

    // MARK: - points(of:in:)

    @Test("Fractions of a picture are turned into points of it")
    func pointsOfFractions() {
        let frame = CGRect(x: 0, y: 0, width: 400, height: 200)
        let rect = DetectionGeometry.points(
            of: CGRect(x: 0.25, y: 0.5, width: 0.5, height: 0.125), in: frame)
        #expect(rect == CGRect(x: 100, y: 100, width: 200, height: 25))
    }

    @Test("The frame of a band moves the points down, and sizes them by the band")
    func pointsInABand() {
        let frame = CGRect(x: 0, y: 1_000, width: 400, height: 500)
        let rect = DetectionGeometry.points(
            of: CGRect(x: 0, y: 0.5, width: 1, height: 0.25), in: frame)
        #expect(rect == CGRect(x: 0, y: 1_250, width: 400, height: 125))
    }

    @Test("A frame that is not at the left edge moves the points across too")
    func pointsInAFrameToTheRight() {
        let frame = CGRect(x: 50, y: 0, width: 400, height: 200)
        let rect = DetectionGeometry.points(
            of: CGRect(x: 0.25, y: 0.5, width: 0.5, height: 0.125), in: frame)
        #expect(rect == CGRect(x: 150, y: 100, width: 200, height: 25))
    }

    // MARK: - grown(_:within:)

    private let bounds = CGRect(x: 0, y: 0, width: 400, height: 300)

    @Test("A rectangle grows by the outset on every side")
    func grows() {
        let grown = DetectionGeometry.grown(
            CGRect(x: 100, y: 100, width: 50, height: 20), within: bounds)
        let outset = DetectionGeometry.outset
        #expect(outset > 0)
        #expect(
            grown
                == CGRect(
                    x: 100 - outset, y: 100 - outset, width: 50 + 2 * outset,
                    height: 20 + 2 * outset))
    }

    @Test("It stops at the edges of the picture")
    func clamped() {
        let corner = DetectionGeometry.grown(
            CGRect(x: 0, y: 0, width: 50, height: 20), within: bounds)
        #expect(corner?.minX == 0)
        #expect(corner?.minY == 0)
        let far = DetectionGeometry.grown(
            CGRect(x: 380, y: 290, width: 20, height: 10), within: bounds)
        #expect(far?.maxX == 400)
        #expect(far?.maxY == 300)
    }

    @Test("A rectangle that is outside of the picture gives nothing")
    func nothingToPut() {
        #expect(
            DetectionGeometry.grown(CGRect(x: 500, y: 500, width: 10, height: 10), within: bounds)
                == nil)
        #expect(
            DetectionGeometry.grown(CGRect(x: -100, y: 10, width: 10, height: 10), within: bounds)
                == nil)
    }

    @Test("A rectangle whose growth only touches the edge of the picture has no area, so nothing")
    func touchingTheEdge() {
        let outset = DetectionGeometry.outset
        // Just outside, by as much as it grows: the grown one ends where the picture ends.
        #expect(
            DetectionGeometry.grown(
                CGRect(x: bounds.maxX + outset, y: 10, width: 10, height: 10), within: bounds)
                == nil)
        #expect(
            DetectionGeometry.grown(
                CGRect(x: 10, y: bounds.maxY + outset, width: 10, height: 10), within: bounds)
                == nil)
    }

    // MARK: - merged

    @Test("Regions that touch are one region, with the categories of both")
    func mergesTouching() {
        let merged = DetectionGeometry.merged([
            region(0, 0, 50, 20, [.phoneNumber]), region(40, 2, 50, 20, [.email]),
        ])
        #expect(merged == [region(0, 0, 90, 22, [.phoneNumber, .email])])
    }

    @Test("Regions that are apart stay apart")
    func keepsApart() {
        let regions = [region(0, 0, 50, 20), region(60, 0, 50, 20)]
        #expect(DetectionGeometry.merged(regions) == regions)
    }

    @Test("Regions are one when they are linked by another between them")
    func mergesAChain() {
        let merged = DetectionGeometry.merged([
            region(0, 0, 30, 20), region(100, 0, 30, 20), region(20, 0, 90, 20),
        ])
        #expect(merged.count == 1)
        #expect(merged.first?.rect == CGRect(x: 0, y: 0, width: 130, height: 20))
    }

    @Test("Nothing is nothing")
    func mergesNothing() {
        #expect(DetectionGeometry.merged([]).isEmpty)
    }

    // MARK: - consolidated

    @Test("The same place found twice is one region")
    func sameTwice() {
        let one = region(10, 10, 100, 20)
        #expect(DetectionGeometry.consolidated([one, one]) == [one])
    }

    @Test("A place found again with a little less or more is one region, as large as both")
    func nearlyTheSame() {
        let result = DetectionGeometry.consolidated([
            region(10, 10, 100, 20, [.phoneNumber]), region(12, 11, 100, 22, [.phoneNumber]),
        ])
        #expect(result == [region(10, 10, 102, 23)])
    }

    @Test("A small region inside a larger one is the larger one")
    func inside() {
        let result = DetectionGeometry.consolidated([
            region(0, 0, 200, 40, [.address]), region(50, 10, 30, 20, [.phoneNumber]),
        ])
        #expect(result == [region(0, 0, 200, 40, [.address, .phoneNumber])])
    }

    @Test("Regions that overlap only a little are two")
    func overlappingALittle() {
        let regions = [region(0, 0, 100, 20), region(0, 19, 100, 20)]
        #expect(DetectionGeometry.consolidated(regions).count == 2)
    }

    @Test("Half of the smaller region is the least that makes it the same place")
    func halfIsTheLimit() {
        let a = CGRect(x: 0, y: 0, width: 100, height: 20)
        #expect(DetectionGeometry.overlapsMostly(a, CGRect(x: 50, y: 0, width: 100, height: 20)))
        #expect(!DetectionGeometry.overlapsMostly(a, CGRect(x: 51, y: 0, width: 100, height: 20)))
        #expect(!DetectionGeometry.overlapsMostly(a, CGRect(x: 200, y: 0, width: 100, height: 20)))
        #expect(!DetectionGeometry.overlapsMostly(a, .zero))
    }

    @Test("The result is from the top down, and in a row from the left")
    func ordered() {
        let result = DetectionGeometry.consolidated([
            region(200, 100, 50, 20), region(10, 100, 50, 20), region(300, 10, 50, 20),
        ])
        #expect(
            result.map(\.rect.origin) == [
                CGPoint(x: 300, y: 10), CGPoint(x: 10, y: 100), CGPoint(x: 200, y: 100),
            ])
    }
}
