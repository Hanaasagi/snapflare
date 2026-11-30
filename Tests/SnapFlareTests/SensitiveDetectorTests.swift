import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

/// What a fake recognizer is asked to read, noted from any thread.
private final class Calls: @unchecked Sendable {
    private let lock = NSLock()
    private var heights: [Int] = []

    /// Notes one piece that is read, and says how many pieces there have been, this one included.
    func note(_ image: CGImage) -> Int {
        lock.withLock {
            heights.append(image.height)
            return heights.count
        }
    }

    var imageHeights: [Int] { lock.withLock { heights } }
}

/// The task that a fake recognizer cancels while the work is done for that task.
private final class TaskBox: @unchecked Sendable {
    private let lock = NSLock()
    private var task: Task<[SensitiveRegion], Error>?

    func set(_ task: Task<[SensitiveRegion], Error>) {
        lock.withLock { self.task = task }
    }

    func cancel() {
        lock.withLock { task?.cancel() }
    }

    func value() async throws -> [SensitiveRegion] {
        let task = lock.withLock { self.task! }
        return try await task.value
    }
}

private struct Failure: Error {}

private func picture(width: Int = 400, height: Int) -> CGImage {
    TestImages.flat(width: width, height: height, red: 1, green: 1, blue: 1)
}

private func detector(
    _ passes: [DetectionPlan.Pass], wholeLimit: Int = 10_000,
    recognize: @escaping TextRecognition
) -> SensitiveDetector {
    SensitiveDetector(
        plan: DetectionPlan(passes: passes, wholeLimit: wholeLimit), recognize: recognize)
}

/// One line with a phone number in it, in `box` (fractions of the piece that is read).
private func phoneLine(_ box: CGRect) -> [any RecognizedLine] {
    [FixedLine(text: "13812345678", box: box)]
}

struct SensitiveDetectorTests {
    @Test("A region comes back in the points of the picture, not in its pixels")
    func regionInPoints() async throws {
        // 400 × 200 pixels at 2 pixels to the point: 200 × 100 points.
        let found = try await detector([.whole]) { _ in
            phoneLine(CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.125))
        }.detect(in: picture(height: 200), scale: 2)
        let outset = DetectionGeometry.outset
        let expected = CGRect(x: 50, y: 25, width: 100, height: 12.5)
        #expect(
            found == [
                SensitiveRegion(
                    rect: expected.insetBy(dx: -outset, dy: -outset), categories: [.phoneNumber])
            ])
    }

    @Test("The recognizer is given the pieces of the plan, from the top down")
    func piecesAreRead() async throws {
        let calls = Calls()
        _ = try await detector([.bands(height: 2_000, overlap: 200)]) { image in
            _ = calls.note(image)
            return []
        }.detect(in: picture(height: 5_000), scale: 1)
        #expect(calls.imageHeights == [2_000, 2_000, 1_400])
    }

    @Test("A region found in a band is placed where that band is in the picture")
    func bandOffset() async throws {
        let calls = Calls()
        // 400 × 5000 pixels at 2 pixels to the point: 200 × 2500 points.
        let found = try await detector([.bands(height: 2_000, overlap: 200)]) { image in
            // Only the second band, which starts 1800 rows (900 points) down and is 1000 points
            // high, has a number, in its middle.
            calls.note(image) == 2
                ? phoneLine(CGRect(x: 0.25, y: 0.5, width: 0.5, height: 0.015625)) : []
        }.detect(in: picture(height: 5_000), scale: 2)
        // 900 + half of 1000 points down; a band is 1000 points high: 0.015625 of it is 15.625.
        let outset = DetectionGeometry.outset
        let expected = CGRect(x: 50, y: 1_400, width: 100, height: 15.625)
        #expect(found.count == 1)
        #expect(found.first?.rect == expected.insetBy(dx: -outset, dy: -outset))
    }

    @Test("Every piece is cut from the rows the plan gives it, not from the top of the picture")
    func piecesAreCutFromTheirRows() async throws {
        // Red from row 1800 to row 3600, which are the rows of the second band, and black in the
        // rest: a piece that begins in the red is that band.
        let image = TestImages.drawn(width: 400, height: 5_000) { context in
            context.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 400, height: 5_000))
            context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 1_800, width: 400, height: 1_800))
        }
        let found = try await detector([.bands(height: 2_000, overlap: 200)]) { piece in
            RenderedImage(piece).pixel(column: 0, row: 0).red > 128
                ? phoneLine(CGRect(x: 0, y: 0, width: 1, height: 0.01)) : []
        }.detect(in: image, scale: 1)
        #expect(found.count == 1)
        #expect(found.first?.rect.minY == 1_800 - DetectionGeometry.outset)
    }

    @Test("What is found in the same place by several passes is one region")
    func passesAreUnited() async throws {
        let calls = Calls()
        // How many rows down each piece that is read starts.
        let tops = [3_000: 0, 2_000: 0, 1_200: 1_800]
        let found = try await detector([.whole, .bands(height: 2_000, overlap: 200)]) { image in
            _ = calls.note(image)
            let height = CGFloat(image.height)
            // Always the 30 rows from row 1900 on, whichever piece it is found in.
            let top = CGFloat(1_900 - tops[image.height]!)
            return phoneLine(CGRect(x: 0.25, y: top / height, width: 0.5, height: 30 / height))
        }.detect(in: picture(height: 3_000), scale: 1)
        #expect(Set(calls.imageHeights) == [3_000, 2_000, 1_200])
        #expect(found.count == 1)
        let outset = DetectionGeometry.outset
        let expected = CGRect(x: 100, y: 1_900, width: 200, height: 30)
        #expect(found.first?.rect.isClose(to: expected.insetBy(dx: -outset, dy: -outset)) == true)
    }

    @Test("A picture with nothing in it that is sensitive gives no regions")
    func nothingFound() async throws {
        let found = try await detector([.whole]) { _ in
            [
                UniformLine(
                    text: "Total 1,234.56", box: CGRect(x: 0.1, y: 0.1, width: 0.5, height: 0.1))
            ]
        }.detect(in: picture(height: 100), scale: 1)
        #expect(found.isEmpty)
    }

    @Test("A failure of the recognizer is the failure of the detection")
    func failure() async {
        let detector = detector([.whole]) { _ in throw Failure() }
        await #expect(throws: Failure.self) {
            try await detector.detect(in: picture(height: 100), scale: 1)
        }
    }

    @Test("The work stops between two pieces when the task is cancelled")
    func cancelledBetweenPieces() async {
        let calls = Calls()
        let started = DispatchSemaphore(value: 0)
        let detector = detector([.bands(height: 1_000, overlap: 0)]) { image in
            _ = calls.note(image)
            started.signal()
            // Reading takes as long as it takes: this one lasts until the work is cancelled.
            let giveUp = Date().addingTimeInterval(10)
            while !Task.isCancelled, Date() < giveUp { Thread.sleep(forTimeInterval: 0.002) }
            return []
        }
        let image = picture(width: 100, height: 3_000)
        let task = Task { try await detector.detect(in: image, scale: 1) }
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                _ = started.wait(timeout: .now() + 10)
                continuation.resume()
            }
        }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(calls.imageHeights == [1_000])
    }

    @Test("A task that is cancelled gets no regions, though the work was done")
    func cancelledAtTheEnd() async {
        let ready = DispatchSemaphore(value: 0)
        let box = TaskBox()
        let detector = detector([.whole]) { _ in
            _ = ready.wait(timeout: .now() + 10)
            box.cancel()
            return phoneLine(CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.125))
        }
        let image = picture(height: 200)
        box.set(Task { try await detector.detect(in: image, scale: 1) })
        ready.signal()
        await #expect(throws: CancellationError.self) { try await box.value() }
    }

    @Test("A task that is cancelled while the recognizer fails was stopped, it did not fail")
    func cancelledWhileFailing() async {
        let ready = DispatchSemaphore(value: 0)
        let box = TaskBox()
        let detector = detector([.whole]) { _ in
            _ = ready.wait(timeout: .now() + 10)
            box.cancel()
            throw Failure()
        }
        let image = picture(height: 200)
        box.set(Task { try await detector.detect(in: image, scale: 1) })
        ready.signal()
        await #expect(throws: CancellationError.self) { try await box.value() }
    }

    @Test(
        "A scale that is not a number of pixels to the point is refused before anything is read",
        arguments: [0, -1, CGFloat.nan, CGFloat.infinity])
    func invalidScale(_ scale: CGFloat) async {
        let calls = Calls()
        let detector = detector([.whole]) { image in
            _ = calls.note(image)
            return []
        }
        await #expect(throws: SensitiveDetector.Failure.invalidScale) {
            try await detector.detect(in: picture(height: 100), scale: scale)
        }
        #expect(calls.imageHeights.isEmpty)
    }
}
