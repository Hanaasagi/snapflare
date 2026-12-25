import CoreGraphics
import Foundation

/// The four positions of the smart mosaic lever (M11.7 supplement). The presets use the categories
/// the detector already knows; no new kind of recognition is added here.
enum SmartPreset: String, CaseIterable, Sendable {
    case off
    case basic
    case standard
    case custom

    /// Whether this position asks for any automatic covering.
    var isNonOff: Bool { self != .off }

    /// The categories this position covers. Custom uses the combination the user keeps; nil is
    /// an uninitialized combination, which covers nothing until it is initialized.
    func categories(custom: Set<SensitiveCategory>?) -> Set<SensitiveCategory> {
        switch self {
        case .off: return []
        case .basic: return [.secret]
        case .standard: return [.secret, .phoneNumber, .email, .idNumber, .bankCard]
        case .custom: return custom ?? []
        }
    }
}

/// One place the detector found, with a stable identity for this picture. The identity is what
/// lets a deletion stay excluded when the lever changes, and lets undo restore the same choice.
struct SmartTarget: Identifiable, Equatable, Sendable {
    let id: Int
    var rect: CGRect
    var categories: Set<SensitiveCategory>
}

/// The smart mosaic choices of one editing session. The targets and the detection status are not
/// here: they belong to the picture, not to the user's choice.
struct SmartMosaicSettings: Equatable, Sendable {
    var preset: SmartPreset = .standard
    /// nil until the user first enters custom in this session; [] is a combination the user
    /// deliberately cleared.
    var custom: Set<SensitiveCategory>?
    var excluded: Set<Int> = []

    var selectedCategories: Set<SensitiveCategory> {
        preset.categories(custom: custom)
    }
}

/// Pure rules of the smart mosaic card: the order of the categories, the counts, and the targets
/// a choice covers.
enum SmartMosaicModel {
    /// The fixed order of the two-column grid: row by row, left then right. The last cell of the
    /// four rows is empty because the detector has seven categories, not eight.
    static let categoryOrder: [SensitiveCategory] = [
        .secret, .name, .phoneNumber, .email, .idNumber, .bankCard, .address,
    ]

    /// The two columns of the custom grid, as the design picture: the left column is what the
    /// standard position covers, the right column the rest. The last cell of the right column is
    /// empty because the detector has seven categories, not eight.
    static let categoryColumns: [[SensitiveCategory]] = [
        [.secret, .phoneNumber, .idNumber, .bankCard],
        [.name, .email, .address],
    ]

    /// The targets a choice covers, in the order they were found.
    static func selectedTargets(
        _ targets: [SmartTarget], settings: SmartMosaicSettings
    ) -> [SmartTarget] {
        let selected = settings.selectedCategories
        guard !selected.isEmpty else { return [] }
        return targets.filter {
            !settings.excluded.contains($0.id) && !$0.categories.isDisjoint(with: selected)
        }
    }

    /// How many targets each category has. A target with two categories is counted in both; the
    /// number says what was found, not what is currently covered.
    static func counts(_ targets: [SmartTarget]) -> [SensitiveCategory: Int] {
        var counts: [SensitiveCategory: Int] = [:]
        for target in targets {
            for category in target.categories {
                counts[category, default: 0] += 1
            }
        }
        return counts
    }

    /// Stable identities for one detection result. The order is the detector's order.
    static func targets(from regions: [SensitiveRegion]) -> [SmartTarget] {
        regions.enumerated().map { index, region in
            SmartTarget(id: index + 1, rect: region.rect, categories: region.categories)
        }
    }
}
