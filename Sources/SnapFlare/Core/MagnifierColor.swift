import CoreGraphics

/// The color format the magnifier card shows (F-021).
enum MagnifierColorFormat: Int, Equatable, Sendable, CaseIterable {
    case hex
    case rgb

    /// The next format in the cycle.
    var next: MagnifierColorFormat {
        switch self {
        case .hex: .rgb
        case .rgb: .hex
        }
    }

    /// "HEX" or "RGB", for the key-row value label.
    var abbreviation: String {
        switch self {
        case .hex: "HEX"
        case .rgb: "RGB"
        }
    }
}

/// A sampled pixel color in sRGB, with its string representation in every supported format.
struct MagnifierColor: Equatable, Sendable {
    /// sRGB component, 0–255.
    let r: Int
    let g: Int
    let b: Int

    /// "#RRGGBB"
    var hex: String { String(format: "#%02X%02X%02X", r, g, b) }

    /// "R, G, B" — abbreviated, fits inside the card's color row.
    var rgb: String { "\(r), \(g), \(b)" }

    /// "rgb(R, G, B)" — canonical format, used when copying to the clipboard.
    var rgbFull: String { "rgb(\(r), \(g), \(b))" }

    /// The display string for `format` (abbreviated where needed to fit the card).
    func string(for format: MagnifierColorFormat) -> String {
        switch format {
        case .hex: hex
        case .rgb: rgb
        }
    }

    /// The clipboard string for `format` (always canonical: `#RRGGBB` or `rgb(R, G, B)`).
    func clipboardString(for format: MagnifierColorFormat) -> String {
        switch format {
        case .hex: hex
        case .rgb: rgbFull
        }
    }

    /// Converts a CGColor in any color space to `MagnifierColor`.
    /// Returns nil when the color cannot be expressed in sRGB.
    init?(_ cgColor: CGColor) {
        guard
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let converted = cgColor.converted(to: space, intent: .defaultIntent, options: nil),
            let comps = converted.components, comps.count >= 3
        else { return nil }
        r = Int((comps[0] * 255).rounded()).clamped(to: 0...255)
        g = Int((comps[1] * 255).rounded()).clamped(to: 0...255)
        b = Int((comps[2] * 255).rounded()).clamped(to: 0...255)
    }
}

extension Comparable {
    fileprivate func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
