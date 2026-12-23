/// The aspect ratio a region drag can be constrained to (F-021).
enum SelectionRatio: Equatable, Sendable, CaseIterable {
    /// No constraint — the user drags any rectangle.
    case free
    /// 1 ∶ 1 — a square.
    case square
    /// 4 ∶ 3 — standard television.
    case r4x3
    /// 16 ∶ 9 — widescreen.
    case r16x9
    /// 9 ∶ 16 — portrait (phone/vertical).
    case r9x16

    /// The coprime (width, height) pair, or nil for `.free`.
    var components: (width: Int, height: Int)? {
        switch self {
        case .free: nil
        case .square: (1, 1)
        case .r4x3: (4, 3)
        case .r16x9: (16, 9)
        case .r9x16: (9, 16)
        }
    }

    /// A short label for the value column of the key-row (e.g. "Free", "1:1").
    /// Only `.free` is localized; the rest are numeric tokens identical in every locale.
    var label: String {
        switch self {
        case .free: String(localized: "magnifier.ratio.free", bundle: .snapflare)
        case .square: "1:1"
        case .r4x3: "4:3"
        case .r16x9: "16:9"
        case .r9x16: "9:16"
        }
    }

    /// The next ratio in the cycle: free → 1:1 → 4:3 → 16:9 → 9:16 → free.
    var next: SelectionRatio {
        let cases = Self.allCases
        let idx = cases.firstIndex(of: self)!
        return cases[(idx + 1) % cases.count]
    }
}
