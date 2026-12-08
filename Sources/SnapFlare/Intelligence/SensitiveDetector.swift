import CoreGraphics
import Foundation
import OSLog

private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "intelligence")

/// Finds the sensitive text in a picture (F-103): reads the text in it, in the pieces its plan
/// says, applies the rules to every line, and says where the sensitive parts are.
///
/// What it reads is only ever in memory. Nothing of the text is logged or kept: what comes out is
/// rectangles and the kinds of text they cover.
struct SensitiveDetector: Sendable {
    /// What can go wrong other than the recognizer failing.
    enum Failure: Error {
        /// A band of the picture could not be cut out of it.
        case cannotCut
        /// The scale is not a number of pixels to the point: zero, negative or not finite.
        case invalidScale
    }

    /// The detector of the app: the standard plan, read by the system's text recognizer, and the
    /// names of the values told by the system's language tagger.
    static let live = SensitiveDetector(
        plan: .standard, recognize: VisionTextRecognizer.recognize,
        names: NaturalLanguageNames.live)

    var plan: DetectionPlan
    var recognize: TextRecognition
    /// What tells whether a value is the name of a person. None unless it is given, so that a
    /// detector made for a test does not depend on what the machine has installed.
    var names: any NameRecognizing = NoNames()

    /// The regions of sensitive text in `image`, from the top down.
    ///
    /// The work runs off the thread that asks, and stops soon after the task that asks is
    /// cancelled: between two pieces of the picture, so within the time one piece takes to read
    /// (about a second) and not in the middle of one. A cancelled task gets `CancellationError`
    /// and no regions, even if the work was done by then or was failing when the stop came.
    ///
    /// - Parameters:
    ///   - image: The picture, in pixels.
    ///   - scale: Pixels per point, more than zero; the regions are in points. Anything else is
    ///     refused with `Failure.invalidScale`.
    ///   - priority: How urgent the work is: what the user waits for is more than what is done
    ///     ahead of time.
    func detect(
        in image: CGImage, scale: CGFloat, priority: TaskPriority = .userInitiated
    ) async throws -> [SensitiveRegion] {
        guard scale > 0, scale.isFinite else { throw Failure.invalidScale }
        let work = Task.detached(priority: priority) { try read(image, scale: scale) }
        do {
            let regions = try await withTaskCancellationHandler {
                try await work.value
            } onCancel: {
                work.cancel()
            }
            try Task.checkCancellation()
            return regions
        } catch {
            // A stop is a stop, whatever the work was doing when it came: it is not a failure to
            // tell anyone about.
            if error is CancellationError || Task.isCancelled { throw CancellationError() }
            log.error("detection failed: \(String(describing: type(of: error)), privacy: .public)")
            throw error
        }
    }

    private func read(_ image: CGImage, scale: CGFloat) throws -> [SensitiveRegion] {
        #if DEBUG
            let started = ContinuousClock.now
        #endif
        let bounds = CGRect(
            x: 0, y: 0, width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
        let slices = plan.slices(imageHeight: image.height)
        var found: [SensitiveRegion] = []
        for rows in slices {
            try Task.checkCancellation()
            let piece = try Self.cut(rows, from: image)
            let frame = CGRect(
                x: 0, y: CGFloat(rows.lowerBound) / scale, width: bounds.width,
                height: CGFloat(rows.count) / scale)
            found += LineRegions.regions(
                in: try recognize(piece), frame: frame, bounds: bounds, names: names)
        }
        let regions = DetectionGeometry.consolidated(found)
        #if DEBUG
            // Counts and times only: what the pictures say never goes in a log.
            let kinds = Dictionary(grouping: regions.flatMap(\.categories), by: { $0 })
                .map { "\($0.key.rawValue) \($0.value.count)" }.sorted().joined(separator: ", ")
            log.info(
                """
                detected \(regions.count) regions (\(kinds, privacy: .public)) in \
                \(slices.count) pieces of a \(image.width) × \(image.height) px picture, \
                \((ContinuousClock.now - started).milliseconds, format: .fixed(precision: 0)) ms
                """)
        #endif
        return regions
    }

    private static func cut(_ rows: Range<Int>, from image: CGImage) throws -> CGImage {
        if rows == 0..<image.height { return image }
        let band = CGRect(x: 0, y: rows.lowerBound, width: image.width, height: rows.count)
        guard let piece = image.cropping(to: band) else { throw Failure.cannotCut }
        return piece
    }
}

#if DEBUG
    extension Duration {
        fileprivate var milliseconds: Double {
            Double(components.seconds) * 1000 + Double(components.attoseconds) / 1e15
        }
    }
#endif
