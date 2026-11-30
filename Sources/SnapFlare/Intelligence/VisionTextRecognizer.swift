import CoreGraphics
import Vision

/// `TextRecognition` on the system's text recognizer (Vision), which runs on this Mac and asks
/// for no permission.
enum VisionTextRecognizer {
    /// Simplified Chinese and English. The fast level cannot read Chinese at all, so the accurate
    /// one is used; other languages are not asked for, because they were not tried (F-103).
    static let languages = ["zh-Hans", "en-US"]

    /// The lines of text in `image`, from the recognizer's own order. Language correction is off:
    /// it is meant for words, and what is looked for here are numbers and addresses that must be
    /// read as they are written.
    static func recognize(_ image: CGImage) throws -> [any RecognizedLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = languages
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        return (request.results ?? []).compactMap(Line.init)
    }

    /// A line the recognizer read. The recognizer's places start at the bottom left corner; the
    /// ones handed on start at the top left.
    private struct Line: RecognizedLine {
        private let candidate: VNRecognizedText
        let box: CGRect

        init?(_ observation: VNRecognizedTextObservation) {
            guard let candidate = observation.topCandidates(1).first else { return nil }
            self.candidate = candidate
            box = Self.flipped(observation.boundingBox)
        }

        var text: String { candidate.string }

        func box(of range: Range<String.Index>) -> CGRect? {
            (try? candidate.boundingBox(for: range)).map { Self.flipped($0.boundingBox) }
        }

        private static func flipped(_ box: CGRect) -> CGRect {
            CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
        }
    }
}
