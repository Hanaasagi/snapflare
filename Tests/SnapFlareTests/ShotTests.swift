import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("Shot")
struct ShotTests {
    @Test("counts pixels, not points")
    func pixelCount() {
        let shot = Shot(image: TestImages.redBlue(width: 30, height: 20), scale: 2)
        #expect(shot.pixelCount == 600)
    }

    @Test("the size in points is the pixel size divided by the scale")
    func pointSize() {
        let retina = Shot(image: TestImages.redBlue(width: 30, height: 20), scale: 2)
        #expect(retina.pointSize == CGSize(width: 15, height: 10))

        let standard = Shot(image: TestImages.redBlue(width: 30, height: 20), scale: 1)
        #expect(standard.pointSize == CGSize(width: 30, height: 20))
    }
}
