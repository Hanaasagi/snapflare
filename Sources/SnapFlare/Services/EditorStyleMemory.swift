import CoreGraphics
import Foundation

/// What the editor remembers between windows and launches (F-005, M10.3): how each tool draws,
/// how a screenshot is decorated, and which tool the user chose last (M10.4). Annotations, the
/// crop and whether the decoration is on are not remembered: they belong to the window.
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
///
/// Two things are kept that are not styles (third round of M10.3): the picture that the user
/// chose for the background of a decoration, which is kept in memory only, for the windows that
/// open while the app runs and never on the disk; and the folder it was chosen from, which is
/// stored, so that the next time the user is asked for a picture the panel starts there.
@MainActor
final class EditorStyleMemory {
    /// The kinds a tool draws. The region of the automatic mosaic is not one: detection makes
    /// it, and what it looks like is the effect and the strength the mosaic tool has.
    static let kinds = AnnotationKind.allCases.filter { $0 != .region }

    /// The key the style of a tool is stored under.
    static func key(for kind: AnnotationKind) -> String { "editor.style.\(kind.rawValue)" }

    /// The key the decoration is stored under.
    static let decorationKey = "editor.decoration"

    /// The key the tool that the user chose last is stored under: its name.
    static let lastToolKey = "editor.lastTool"

    /// The key the folder that the last picture was chosen from is stored under: its path.
    static let customImageFolderKey = "editor.customImageFolder"

    /// The key the watermark is stored under (M11.9, F-023): its text, color and opacity.
    static let watermarkKey = "editor.watermark"

    /// The one that every window of the app is given, so that a picture that was chosen in one
    /// is in the next. It is made when it is first asked for, and it reads and writes the
    /// preferences of the app.
    static let shared = EditorStyleMemory()

    /// The picture that the user chose from a file for the background, as it was kept: nil until
    /// one is chosen, and nil again in every launch, since it is not written anywhere. A window
    /// that opens gets it, and a window that chooses another leaves it for the next.
    var customImage: CGImage?

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // MARK: The folder of the picture

    /// The folder that a picture was last chosen from, for the panel that asks for the next one
    /// to start in; nil when none was, or when what is stored is not the path of a folder (an
    /// empty text, a relative path, anything but text). The folder is not looked at on the disk:
    /// it may be gone, or on a disk that is not there, and the panel starts where it can.
    func customImageFolder() -> URL? {
        guard let path = defaults.string(forKey: Self.customImageFolderKey), path.hasPrefix("/")
        else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    /// Remembers the folder that a picture was chosen from, from now on. Only the folder of a
    /// file is remembered: a URL that is not a file is not.
    func setCustomImageFolder(_ folder: URL) {
        guard folder.isFileURL else { return }
        defaults.set(folder.path, forKey: Self.customImageFolderKey)
    }

    // MARK: The smart mosaic

    /// The last non-off position of the smart mosaic lever. Off belongs to the session, not to
    /// the next picture.
    static let smartPresetKey = "editor.smartMosaic.preset"
    /// The custom combination. A missing key is uninitialized; an empty array is a combination
    /// the user deliberately cleared.
    static let smartCustomKey = "editor.smartMosaic.custom"

    /// The custom combination, or nil when none was stored.
    func smartCustom() -> Set<SensitiveCategory>? {
        guard let stored = defaults.array(forKey: Self.smartCustomKey) as? [String] else {
            return nil
        }
        return Set(stored.compactMap(SensitiveCategory.init(rawValue:)))
    }

    /// The settings a new session starts with: the last non-off position, or standard. A custom
    /// combination that was cleared starts a new session on standard, but stays cleared.
    func smartInitialSettings() -> SmartMosaicSettings {
        let custom = smartCustom()
        var preset =
            defaults.string(forKey: Self.smartPresetKey)
            .flatMap(SmartPreset.init(rawValue:)) ?? .standard
        if !preset.isNonOff { preset = .standard }
        if preset == .custom && custom == [] { preset = .standard }
        return SmartMosaicSettings(preset: preset, custom: custom, excluded: [])
    }

    /// The combination a first entry into custom falls back to when the session was off.
    func smartCustomFallback() -> Set<SensitiveCategory> {
        smartInitialSettings().selectedCategories
    }

    /// Remembers a non-off position. Off is not remembered.
    func rememberSmartPreset(_ preset: SmartPreset) {
        guard preset.isNonOff else { return }
        defaults.set(preset.rawValue, forKey: Self.smartPresetKey)
    }

    /// Remembers the custom combination, including an empty one.
    func rememberSmartCustom(_ custom: Set<SensitiveCategory>) {
        defaults.set(custom.map(\.rawValue).sorted(), forKey: Self.smartCustomKey)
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
        else { return kind.standardStyle }
        return Self.style(from: stored, for: kind)
    }

    /// Remembers how a tool draws, from now on. The region of the automatic mosaic has no tool
    /// and is not remembered.
    func setStyle(_ style: AnnotationStyle, for kind: AnnotationKind) {
        guard Self.kinds.contains(kind) else { return }
        defaults.set(Self.stored(style), forKey: Self.key(for: kind))
    }

    // MARK: The tool of the last choice

    /// The tool that the user chose last, which the next window opens with: someone who marks up
    /// every picture with the spotlight has it under the pointer from the start, instead of the
    /// arrow, and one click less to make each time. The arrow when none was chosen, and for
    /// anything stored that is not the name of a tool. The crop is never the answer: it is a step
    /// in a picture, not a tool to start a window with.
    func lastTool() -> EditorTool {
        guard let name = defaults.string(forKey: Self.lastToolKey),
            let tool = EditorTool(rawValue: name), tool != .crop, tool != .watermark
        else { return .arrow }
        return tool
    }

    /// Remembers the tool that was chosen, from now on. The crop is not remembered: what was
    /// remembered before it stays.
    func setLastTool(_ tool: EditorTool) {
        guard tool != .crop, tool != .watermark else { return }
        defaults.set(tool.rawValue, forKey: Self.lastToolKey)
    }

    // MARK: Watermark

    /// The remembered watermark, or the factory one. The text is kept as the user typed it; a
    /// color that is not one of the palette, or an opacity outside the range, is the factory value.
    func watermark() -> WatermarkSettings {
        guard let stored = defaults.dictionary(forKey: Self.watermarkKey) else {
            return .standard
        }
        let factory = WatermarkSettings.standard
        return WatermarkSettings(
            text: stored["text"] as? String ?? factory.text,
            color: Self.choice(stored["color"], factory.color),
            opacity: Self.number(
                stored["opacity"], in: WatermarkSettings.opacityRange, else: factory.opacity),
            density: Self.choice(stored["density"], factory.density))
    }

    /// Remembers the watermark from now on. It is written when the user commits a change, as the
    /// other tools' styles are; undo and redo do not write it.
    func setWatermark(_ settings: WatermarkSettings) {
        defaults.set(
            [
                "text": settings.text, "color": settings.color.rawValue,
                "opacity": settings.opacity, "density": settings.density.rawValue,
            ],
            forKey: Self.watermarkKey)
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
            "textBackground": style.textBackground.rawValue,
            "effect": style.effect.rawValue,
            "strength": style.strength.percent,
            "dim": style.dim.percent,
            "arrowStyle": style.arrowStyle.rawValue,
            "stepSize": style.stepSize.points,
            "highlightWidth": style.highlightWidth.points,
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

    nonisolated static func style(
        from stored: [String: Any], for kind: AnnotationKind? = nil
    ) -> AnnotationStyle {
        let factory = kind?.standardStyle ?? AnnotationStyle()
        var style = factory
        style.color = choice(stored["color"], factory.color)
        style.width = choice(stored["width"], factory.width)
        style.textSize =
            (stored["textSize"] as? Int).flatMap(TextSize.init(rawValue:)) ?? factory.textSize
        style.textBackground = choice(stored["textBackground"], factory.textBackground)
        style.isFilled = stored["filled"] as? Bool ?? factory.isFilled
        style.effect = choice(stored["effect"], factory.effect)
        // Percentages (M10.8). The words that the editor stored before it had sliders are not a
        // number, so they are the factory value like anything else that is not one it knows.
        style.strength = MosaicStrength(
            percent: number(
                stored["strength"], in: MosaicStrength.range, else: factory.strength.percent))
        style.dim = SpotlightDim(
            percent: number(stored["dim"], in: SpotlightDim.range, else: factory.dim.percent))
        style.arrowStyle = choice(stored["arrowStyle"], factory.arrowStyle)
        style.stepSize = StepSize(
            points: number(stored["stepSize"], in: StepSize.range, else: factory.stepSize.points))
        style.highlightWidth = HighlightWidth(
            points: number(
                stored["highlightWidth"], in: HighlightWidth.range,
                else: factory.highlightWidth.points))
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
