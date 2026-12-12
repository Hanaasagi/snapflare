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

/// What is behind the picture in a decoration (F-005, M10.3): nothing, a plain color, a gradient,
/// or the wallpaper of the desktop.
enum DecorationBackground: Sendable, Hashable {
    /// Nothing: the margin and what the shadow leaves are transparent, and so is the PNG.
    case transparent
    case solid(DecorationSolid)
    case gradient(DecorationGradient)
    /// The wallpaper of the screen the editor is on, as it was when the panel opened. It is not
    /// part of the style: only the choice is.
    case wallpaper

    /// What a decoration has until the user chooses: the first gradient.
    static let standard = DecorationBackground.gradient(.indigo)

    /// Every choice, in the order the panel shows them: nothing, the plain colors, the gradients,
    /// the wallpaper.
    static let all: [DecorationBackground] =
        [.transparent] + DecorationSolid.allCases.map { .solid($0) }
        + DecorationGradient.allCases.map { .gradient($0) } + [.wallpaper]

    /// The name the choice is stored under, and the one the catalog uses after `editor.decorate.`
    /// (`none`, `solid.white`, `gradient.indigo`, `wallpaper`): they stay the same whatever
    /// the order of the cases is.
    var name: String {
        switch self {
        case .transparent: "none"
        case .solid(let solid): "solid.\(solid.rawValue)"
        case .gradient(let gradient): "gradient.\(gradient.rawValue)"
        case .wallpaper: "wallpaper"
        }
    }

    /// The choice that has `name`; nil for a name no choice has.
    init?(name: String) {
        guard let background = Self.all.first(where: { $0.name == name }) else { return nil }
        self = background
    }
}

/// How a screenshot is decorated (F-005, M10.3): what is behind it, how much room there is round
/// it, how round its corners are and how strong its shadow is. This is what the editor
/// remembers between windows; whether the decoration is on is not part of it.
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

    var background: DecorationBackground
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
        cornerRadius: Int = standardCornerRadius, shadow: Int = standardShadow
    ) {
        self.background = background
        self.margin = Self.clamped(margin, to: Self.marginRange)
        self.cornerRadius = Self.clamped(cornerRadius, to: Self.cornerRadiusRange)
        self.shadow = Self.clamped(shadow, to: Self.shadowRange)
    }

    private static func clamped(_ value: Int, to range: ClosedRange<Int>) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }
}

/// A decoration that is ready to be drawn: the style, and the wallpaper when the style has it
/// as its background and it has been got (F-005, M10.3). The canvas draws it, and the export puts
/// it round the picture that is saved.
struct Decoration: Sendable {
    let style: DecorationStyle
    /// The picture of the wallpaper, in the pixels of the screen it was taken from.
    let wallpaper: CGImage?

    init(style: DecorationStyle, wallpaper: CGImage? = nil) {
        self.style = style
        self.wallpaper = wallpaper
    }

    /// What is drawn behind the picture. The wallpaper that is not there (it is being got, or
    /// could not be) is the first gradient, in the canvas and in the export alike, so that what
    /// is on the screen is what is saved.
    var background: DecorationBackground {
        style.background == .wallpaper && wallpaper == nil ? .standard : style.background
    }
}
