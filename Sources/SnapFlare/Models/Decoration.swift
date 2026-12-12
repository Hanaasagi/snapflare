import CoreGraphics

/// A plain color a decoration can have as its background (F-005, M10.3). The raw value is the name
/// the catalog uses, `editor.decorate.solid.<raw value>`, and part of the name a stored style has.
enum DecorationSolid: String, Sendable, CaseIterable {
    case white
    case silver
    case charcoal
    case blue
    case orange
    case green

    var rgb: AnnotationRGB {
        switch self {
        case .white: AnnotationRGB(255, 255, 255)
        case .silver: AnnotationRGB(233, 233, 238)
        case .charcoal: AnnotationRGB(43, 43, 47)
        case .blue: AnnotationRGB(10, 122, 255)
        case .orange: AnnotationRGB(255, 159, 10)
        case .green: AnnotationRGB(48, 178, 90)
        }
    }
}

/// A gradient a decoration can have as its background: two colors, the first at the top left
/// corner and the second at the bottom right, on a line at 135 degrees. The raw value is the name
/// the catalog uses, `editor.decorate.gradient.<raw value>`, and part of the name a stored style
/// has.
enum DecorationGradient: String, Sendable, CaseIterable {
    case indigo
    case rose
    case aqua
    case sunset
    case midnight
    case lime
    case lavender
    case graphite

    var colors: (start: AnnotationRGB, end: AnnotationRGB) {
        switch self {
        case .indigo: (AnnotationRGB(91, 141, 239), AnnotationRGB(122, 90, 248))
        case .rose: (AnnotationRGB(255, 154, 139), AnnotationRGB(255, 95, 143))
        case .aqua: (AnnotationRGB(123, 224, 195), AnnotationRGB(58, 166, 217))
        case .sunset: (AnnotationRGB(255, 179, 107), AnnotationRGB(240, 86, 140))
        case .midnight: (AnnotationRGB(35, 41, 70), AnnotationRGB(90, 79, 207))
        case .lime: (AnnotationRGB(212, 240, 106), AnnotationRGB(76, 195, 138))
        case .lavender: (AnnotationRGB(224, 195, 252), AnnotationRGB(142, 197, 252))
        case .graphite: (AnnotationRGB(107, 114, 128), AnnotationRGB(31, 41, 55))
        }
    }
}

/// A plain color that the user chose themselves for the background of a decoration (F-005, M10.3,
/// after the acceptance): whole numbers from 0 to 255 of red, green and blue, in sRGB, which is
/// what the color panel is asked for and what the picture is drawn with. Eight bits are what a
/// color is stored as, so the same color is always the same value, and a value can be compared.
struct DecorationColor: Sendable, Hashable {
    let red: UInt8
    let green: UInt8
    let blue: UInt8

    /// From the usual 0 to 255 for each; a number outside is the nearest end.
    init(_ red: Int, _ green: Int, _ blue: Int) {
        self.red = UInt8(min(max(red, 0), 255))
        self.green = UInt8(min(max(green, 0), 255))
        self.blue = UInt8(min(max(blue, 0), 255))
    }

    /// From red, green and blue as numbers from 0 to 1, each taken to the nearest of the 256
    /// there are; a number outside is the nearest end, and one that is not a number is 0.
    init(red: Double, green: Double, blue: Double) {
        func eight(_ value: Double) -> Int {
            guard !value.isNaN else { return 0 }
            return Int((min(max(value, 0), 1) * 255).rounded())
        }
        self.init(eight(red), eight(green), eight(blue))
    }

    /// The color that the color panel starts from when the user has not chosen one yet: a teal,
    /// which none of the plain colors is.
    static let standard = DecorationColor(0x14, 0xB8, 0xA6)

    var rgb: AnnotationRGB { AnnotationRGB(Int(red), Int(green), Int(blue)) }

    /// The six digits the color is stored as, in small letters: `14b8a6`.
    var hex: String {
        let digits = Array("0123456789abcdef")
        return String(
            [red, green, blue].flatMap { [digits[Int($0 >> 4)], digits[Int($0 & 0xF)]] })
    }

    /// The color that `hex` is the six digits of, 0 to 9 and a to f; nil for anything else. Only
    /// small letters are a name, so that a color has one name.
    init?(hex: String) {
        guard hex.utf8.count == 6,
            hex.utf8.allSatisfy({ ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x61 && $0 <= 0x66) }),
            let number = UInt32(hex, radix: 16)
        else { return nil }
        self.init(Int(number >> 16 & 0xFF), Int(number >> 8 & 0xFF), Int(number & 0xFF))
    }

    /// Whether a mark on the color is better black than white: how light the color looks, by the
    /// weights the eye has for the three.
    var isLight: Bool {
        0.299 * Double(red) + 0.587 * Double(green) + 0.114 * Double(blue) > 0.6 * 255
    }
}

/// What is behind the picture in a decoration (F-005, M10.3): nothing, a plain color, a gradient,
/// the wallpaper of the desktop, or a picture of the user's own. A color of the user's own is
/// also a case, kept for the custom color that a later version may offer again: no panel asks
/// for one now.
enum DecorationBackground: Sendable, Hashable {
    /// Nothing: the margin and what the shadow leaves are transparent, and so is the PNG.
    case transparent
    case solid(DecorationSolid)
    case gradient(DecorationGradient)
    /// A plain color that the user chose at the color panel, and not one of the six.
    case custom(DecorationColor)
    /// The wallpaper of the screen the editor is on, as it was when the panel opened. It is not
    /// part of the style: only the choice is.
    case wallpaper
    /// A picture that the user chose from a file (F-005, M10.3, third round), drawn as the
    /// wallpaper is. Like the wallpaper it is not part of the style: only the choice is. The
    /// picture lives in memory, in the editor and not on the disk, so a launch that follows has
    /// none.
    case customImage

    /// What a decoration has until the user chooses: the first gradient.
    static let standard = DecorationBackground.gradient(.indigo)

    /// Every choice that is the same for everyone, in the order the panel shows them: nothing,
    /// the plain colors, the gradients, the wallpaper. A color of the user's own is not here:
    /// there is one for every color. Nor is the picture of the user's own, which the sixteenth
    /// swatch of the panel stands for, and not one of these.
    static let all: [DecorationBackground] =
        [.transparent] + DecorationSolid.allCases.map { .solid($0) }
        + DecorationGradient.allCases.map { .gradient($0) } + [.wallpaper]

    /// Whether it is a color of the user's own, whichever color. The picture of the user's own is
    /// not: it has its own answer, in `isCustomImage`.
    var isCustom: Bool {
        if case .custom = self { return true }
        return false
    }

    /// Whether it is the picture of the user's own.
    var isCustomImage: Bool { self == .customImage }

    /// The name the choice is stored under (`none`, `solid.white`, `gradient.indigo`,
    /// `custom.14b8a6`, `wallpaper`, `customImage`): they stay the same whatever the order of the
    /// cases is. The catalog has the names of all but a color of the user's own, after
    /// `editor.decorate.`.
    var name: String {
        switch self {
        case .transparent: "none"
        case .solid(let solid): "solid.\(solid.rawValue)"
        case .gradient(let gradient): "gradient.\(gradient.rawValue)"
        case .custom(let color): "\(Self.customPrefix)\(color.hex)"
        case .wallpaper: "wallpaper"
        case .customImage: Self.customImageName
        }
    }

    private static let customPrefix = "custom."
    private static let customImageName = "customImage"

    /// The choice that has `name`; nil for a name no choice has.
    init?(name: String) {
        if name.hasPrefix(Self.customPrefix),
            let color = DecorationColor(hex: String(name.dropFirst(Self.customPrefix.count)))
        {
            self = .custom(color)
            return
        }
        if name == Self.customImageName {
            self = .customImage
            return
        }
        guard let background = Self.all.first(where: { $0.name == name }) else { return nil }
        self = background
    }
}

/// How a screenshot is decorated (F-005, M10.3): what is behind it, how much room there is round
/// it, how round its corners are and how strong its shadow is. This is what the editor
/// remembers between windows, with the color of the user's own that the last custom background
/// was; whether the decoration is on is not part of it.
///
/// The numbers are whole and always inside their ranges: the setters and the initializer bring a
/// number that is outside to the nearest one inside.
struct DecorationStyle: Sendable, Equatable {
    /// How much room there is round the picture, in image points.
    static let marginRange = 0...160
    /// The radius of the corners of the picture, in image points.
    static let cornerRadiusRange = 0...32
    /// How strong the shadow is: 0 is none, and the offset, the blur and the opacity follow.
    static let shadowRange = 0...100

    static let standardMargin = 48
    static let standardCornerRadius = 12
    static let standardShadow = 40

    /// What the panel brings the numbers back to, and what a style that was never changed is.
    static let standard = DecorationStyle()

    var background: DecorationBackground {
        didSet {
            if case .custom(let color) = background { customColor = color }
        }
    }
    /// The color that the user chose last for a background of their own, nil until they have
    /// chosen one. It stays when another background is chosen, so that the swatch of the custom
    /// color can bring it back, and a background that is a custom color is always it.
    var customColor: DecorationColor?
    var margin: Int {
        didSet { margin = Self.clamped(margin, to: Self.marginRange) }
    }
    var cornerRadius: Int {
        didSet { cornerRadius = Self.clamped(cornerRadius, to: Self.cornerRadiusRange) }
    }
    var shadow: Int {
        didSet { shadow = Self.clamped(shadow, to: Self.shadowRange) }
    }

    init(
        background: DecorationBackground = .standard, margin: Int = standardMargin,
        cornerRadius: Int = standardCornerRadius, shadow: Int = standardShadow,
        customColor: DecorationColor? = nil
    ) {
        self.background = background
        if case .custom(let color) = background {
            self.customColor = color
        } else {
            self.customColor = customColor
        }
        self.margin = Self.clamped(margin, to: Self.marginRange)
        self.cornerRadius = Self.clamped(cornerRadius, to: Self.cornerRadiusRange)
        self.shadow = Self.clamped(shadow, to: Self.shadowRange)
    }

    private static func clamped(_ value: Int, to range: ClosedRange<Int>) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }
}

/// A decoration that is ready to be drawn: the style, and the wallpaper or the picture of the
/// user's own when the style has it as its background and it is there (F-005, M10.3). The canvas
/// draws it, and the export puts it round the picture that is saved.
struct Decoration: Sendable {
    let style: DecorationStyle
    /// The picture of the wallpaper, in the pixels of the screen it was taken from.
    let wallpaper: CGImage?
    /// The picture that the user chose from a file, as large as it was kept (see
    /// `CustomImageLoader`).
    let customImage: CGImage?

    init(style: DecorationStyle, wallpaper: CGImage? = nil, customImage: CGImage? = nil) {
        self.style = style
        self.wallpaper = wallpaper
        self.customImage = customImage
    }

    /// What is drawn behind the picture. A wallpaper that is not there (it is being got, or could
    /// not be), and a picture of the user's own that is not there (a launch that follows the one
    /// where it was chosen has none), is the first gradient, in the canvas and in the export
    /// alike, so that what is on the screen is what is saved.
    var background: DecorationBackground {
        switch style.background {
        case .wallpaper where wallpaper == nil: .standard
        case .customImage where customImage == nil: .standard
        default: style.background
        }
    }
}
