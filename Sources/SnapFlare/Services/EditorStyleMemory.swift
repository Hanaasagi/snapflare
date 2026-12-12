import Foundation

/// What the editor remembers between windows and launches (F-005, M10.3): how each tool draws,
/// and how a screenshot is decorated. Annotations, the crop and whether the decoration is on are
/// not remembered: they belong to the window.
///
/// Each tool is stored under a key of its own, as a plain dictionary of strings, numbers and
/// booleans, and what changed is the only thing written, so that a window that changed one tool
/// never writes over what another window changed in a second one. The values are read when a
/// window opens, and nothing in the defaults is looked at after that.
///
/// What is read is trusted no further than it can be checked: a field that is missing, of the wrong
/// type, or not one of the values the editor knows (say, a color that a later version added) is
/// the factory value, and the fields next to it are kept. There is no way to reset: the user
/// chooses what they want, and the factory values are only what the first window has.
@MainActor
final class EditorStyleMemory {
    /// The kinds a tool draws. The region of the automatic mosaic is not one: detection makes
    /// it, and what it looks like is the effect and the strength the mosaic tool has.
    static let kinds = AnnotationKind.allCases.filter { $0 != .region }

    /// The key the style of a tool is stored under.
    static func key(for kind: AnnotationKind) -> String { "editor.style.\(kind.rawValue)" }

    /// The key the decoration is stored under.
    static let decorationKey = "editor.decoration"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // MARK: Tools

    /// The style of every kind of annotation: the remembered one, or the factory one for a kind
    /// that was never changed.
    func toolStyles() -> [AnnotationKind: AnnotationStyle] {
        var styles: [AnnotationKind: AnnotationStyle] = [:]
        for kind in AnnotationKind.allCases {
            styles[kind] = style(for: kind)
        }
        return styles
    }

    /// The remembered style of a tool, or the factory one.
    func style(for kind: AnnotationKind) -> AnnotationStyle {
        guard Self.kinds.contains(kind),
            let stored = defaults.dictionary(forKey: Self.key(for: kind))
        else { return AnnotationStyle() }
        return Self.style(from: stored)
    }

    /// Remembers how a tool draws, from now on. The region of the automatic mosaic has no tool
    /// and is not remembered.
    func setStyle(_ style: AnnotationStyle, for kind: AnnotationKind) {
        guard Self.kinds.contains(kind) else { return }
        defaults.set(Self.stored(style), forKey: Self.key(for: kind))
    }

    // MARK: Decoration

    /// The remembered decoration, or the factory one.
    func decoration() -> DecorationStyle {
        guard let stored = defaults.dictionary(forKey: Self.decorationKey) else {
            return DecorationStyle()
        }
        return Self.decoration(from: stored)
    }

    func setDecoration(_ style: DecorationStyle) {
        defaults.set(Self.stored(style), forKey: Self.decorationKey)
    }

    // MARK: Stored form

    nonisolated static func stored(_ style: AnnotationStyle) -> [String: Any] {
        [
            "color": style.color.rawValue,
            "width": style.width.rawValue,
            "textSize": style.textSize.rawValue,
            "filled": style.isFilled,
            "effect": style.effect.rawValue,
            "strength": style.strength.rawValue,
            "dim": style.dim.rawValue,
        ]
    }

    nonisolated static func stored(_ style: DecorationStyle) -> [String: Any] {
        var stored: [String: Any] = [
            "background": style.background.name,
            "margin": style.margin,
            "cornerRadius": style.cornerRadius,
            "shadow": style.shadow,
        ]
        // Only when there is one: a style that never had a color of its own stores the four.
        if let color = style.customColor { stored["customColor"] = color.hex }
        return stored
    }

    nonisolated static func style(from stored: [String: Any]) -> AnnotationStyle {
        let factory = AnnotationStyle()
        var style = factory
        style.color = choice(stored["color"], factory.color)
        style.width = choice(stored["width"], factory.width)
        style.textSize =
            (stored["textSize"] as? Int).flatMap(TextSize.init(rawValue:)) ?? factory.textSize
        style.isFilled = stored["filled"] as? Bool ?? factory.isFilled
        style.effect = choice(stored["effect"], factory.effect)
        style.strength = choice(stored["strength"], factory.strength)
        style.dim = choice(stored["dim"], factory.dim)
        return style
    }

    nonisolated static func decoration(from stored: [String: Any]) -> DecorationStyle {
        let background =
            (stored["background"] as? String).flatMap(DecorationBackground.init(name:))
            ?? DecorationStyle.standard.background
        return DecorationStyle(
            background: background,
            margin: number(
                stored["margin"], in: DecorationStyle.marginRange,
                else: DecorationStyle.standardMargin),
            cornerRadius: number(
                stored["cornerRadius"], in: DecorationStyle.cornerRadiusRange,
                else: DecorationStyle.standardCornerRadius),
            shadow: number(
                stored["shadow"], in: DecorationStyle.shadowRange,
                else: DecorationStyle.standardShadow),
            customColor: (stored["customColor"] as? String).flatMap(DecorationColor.init(hex:)))
    }

    /// The case that has the stored name; `factory` for anything else.
    private nonisolated static func choice<Value: RawRepresentable>(
        _ stored: Any?, _ factory: Value
    ) -> Value where Value.RawValue == String {
        (stored as? String).flatMap(Value.init(rawValue:)) ?? factory
    }

    /// A stored whole number that is inside `range`; `factory` for anything else. A number that
    /// is outside does not say what the user wanted, so it is not brought into the range.
    private nonisolated static func number(
        _ stored: Any?, in range: ClosedRange<Int>, else factory: Int
    ) -> Int {
        guard let value = stored as? Int, range.contains(value) else { return factory }
        return value
    }
}
