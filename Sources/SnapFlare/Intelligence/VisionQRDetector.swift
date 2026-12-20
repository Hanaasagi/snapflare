import CoreGraphics
import Vision

/// The QR codes in a picture, found by the system's barcode detector (Vision), which runs on this
/// Mac and asks for no permission (F-019, M11.3).
///
/// Only QR and Micro QR are asked for: the badge, the card and the words of the feature are about
/// those, and a detector that is asked for every symbology has to try each of them. A code that
/// is found but whose content is not text comes back as `.unreadable`, with its place.
enum VisionQRDetector {
    /// What the detector reports of a code: what it read, which is nil when it read no text, and
    /// where, as a fraction of the picture with the origin at its bottom left.
    struct Found: Equatable, Sendable {
        let payload: String?
        let box: CGRect
    }

    /// The most codes that are kept. A picture of a sheet of codes has no use for a badge on
    /// every one; the first ones, in reading order, are the ones that can be reached.
    static let limit = 32

    /// The QR codes of `image`, in reading order, with their places in the points of the picture
    /// (`scale` pixels to the point), from its top left. Throws what the detector throws.
    static func detect(in image: CGImage, scale: CGFloat) throws -> [QRCode] {
        let request = VNDetectBarcodesRequest()
        request.symbologies = [.qr, .microQR]
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        let found = (request.results ?? []).map {
            Found(payload: $0.payloadStringValue, box: $0.boundingBox)
        }
        return codes(
            from: found, pixelSize: CGSize(width: image.width, height: image.height), scale: scale)
    }

    /// The codes for what was found: in the points of the picture from its top left, where the
    /// detector gave places in fractions of it from its bottom left, seen once each, in reading
    /// order, and no more than `limit`.
    static func codes(from found: [Found], pixelSize: CGSize, scale: CGFloat) -> [QRCode] {
        let pixelsToPoints = scale > 0 ? 1 / scale : 1
        let width = pixelSize.width * pixelsToPoints
        let height = pixelSize.height * pixelsToPoints
        let codes = found.map {
            QRCode(
                payload: QRPayload(decoded: $0.payload),
                rect: CGRect(
                    x: $0.box.minX * width, y: (1 - $0.box.maxY) * height,
                    width: $0.box.width * width, height: $0.box.height * height))
        }
        return Array(QRCode.arranged(codes).prefix(limit))
    }
}
