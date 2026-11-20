import AppKit
import ImageIO
import Testing
import os

@testable import SnapFlare

/// The PNG of a screenshot is encoded once and shared by the clipboard and the screenshot file.
/// The tests that count or time the encoder use a stand-in for it; the tests of the bytes
/// themselves use the real one.
@Suite("EncodedPNG")
struct EncodedPNGTests {
    @Test(
        "the PNG keeps the pixels and the color profile",
        arguments: [(name: "sRGB", displayP3: false), (name: "Display P3", displayP3: true)])
    func pngKeepsPixelsAndProfile(name: String, displayP3: Bool) throws {
        let source = TestImages.redBlue(width: 40, height: 20, displayP3: displayP3)

        let data = try EncodedPNG(Shot(image: source, scale: 2)).data()

        let decoded = try TestPNG.decode(data)
        #expect(decoded.width == 40)
        #expect(decoded.height == 20)
        #expect(decoded.colorSpace?.name == source.colorSpace?.name)
        let left = TestPNG.samples(of: decoded, x: 5, y: 5)
        let right = TestPNG.samples(of: decoded, x: 35, y: 5)
        #expect(left == TestPNG.samples(of: source, x: 5, y: 5))
        #expect(right == TestPNG.samples(of: source, x: 35, y: 5))
        #expect(left != right)
    }

    @Test(
        "the PNG records the size on screen as its resolution",
        arguments: [(scale: 2.0, dpi: 144.0), (scale: 3.0, dpi: 216.0)])
    func recordsTheSizeOnScreen(scale: CGFloat, dpi: Double) throws {
        let shot = Shot(image: TestImages.redBlue(width: 40, height: 20), scale: scale)

        let properties = try TestPNG.properties(of: EncodedPNG(shot).data())

        #expect(properties[kCGImagePropertyDPIWidth] as? Double == dpi)
        #expect(properties[kCGImagePropertyDPIHeight] as? Double == dpi)
    }

    @Test("a 1x screenshot needs no resolution; viewers take 72 pixels per inch")
    func standardResolution() throws {
        let shot = Shot(image: TestImages.redBlue(width: 40, height: 20), scale: 1)

        let properties = try TestPNG.properties(of: EncodedPNG(shot).data())

        // The encoder leaves the resolution out when it is the default 72.
        let dpi = properties[kCGImagePropertyDPIWidth] as? Double
        #expect(dpi == nil || dpi == 72)
    }

    @Test("everybody who asks gets the same bytes, and the encoder runs only once")
    func encodesOnce() {
        let runs = OSAllocatedUnfairLock(initialState: 0)
        let png = EncodedPNG {
            runs.withLock { $0 += 1 }
            // Slow enough that the askers below overlap with the encoding.
            Thread.sleep(forTimeInterval: 0.05)
            return Data("encoded".utf8)
        }
        let answers = OSAllocatedUnfairLock<[Data?]>(initialState: [])

        DispatchQueue.concurrentPerform(iterations: 16) { _ in
            let data = try? png.data()
            answers.withLock { $0.append(data) }
        }

        #expect(answers.withLock { $0 }.count == 16)
        #expect(Set(answers.withLock { $0 }) == [Data("encoded".utf8)])
        #expect(runs.withLock { $0 } == 1)
    }

    @Test("encoding starts as soon as the value exists, before anybody asks")
    func startsAtOnce() {
        let started = DispatchSemaphore(value: 0)

        // Nobody asks for the bytes, yet the encoder has to run: the clipboard promises a PNG
        // from the moment of the write on, and a paste should find it finished or nearly so.
        let png = EncodedPNG {
            started.signal()
            return Data("encoded".utf8)
        }

        #expect(started.wait(timeout: .now() + 5) == .success)
        withExtendedLifetime(png) {}
    }

    @Test("a failed encoding is reported to everybody who asks")
    func failureReachesEveryone() {
        let png = EncodedPNG { nil }

        #expect(throws: EncodedPNG.Failure.encodingFailed) { try png.data() }
        #expect(throws: EncodedPNG.Failure.encodingFailed) { try png.data() }
    }
}
