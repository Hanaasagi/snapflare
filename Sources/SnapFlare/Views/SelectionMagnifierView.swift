import AppKit
import CoreGraphics

/// The magnifier card that floats near the cursor during a region-selection session (F-021).
///
/// It is built of Core Animation layers for the same reason as `SelectionPictureView`: the mouse
/// moves fast and SwiftUI misses the budget. The card shows a nearest-neighbor magnified patch of
/// the frozen screen, a solid blue crosshair centered on the cursor pixel, the sampled color in
/// HEX or RGB, the cursor coordinates in device pixels, and four key-hint rows.
///
/// Every layer is in the card's own coordinate system: origin at the bottom-left, y grows up.
@MainActor
final class SelectionMagnifierView: NSView {
    // MARK: - Card dimensions

    /// The width and height of the pixel well (27 cells × ≈ 5 pt each = 133 pt).
    private static let wellSize: CGFloat = 133
    /// Height of the info section below the well.
    private static let infoHeight: CGFloat = 145
    /// Total card height.
    static let cardHeight: CGFloat = wellSize + infoHeight
    /// Total card width — same as the well.
    static let cardWidth: CGFloat = wellSize
    /// Card corner radius.
    private static let cornerRadius: CGFloat = 12

    // MARK: - Crosshair dimensions

    /// Width of each crosshair arm in points (= one cell).
    private static let crosshairWidth: CGFloat = 5
    /// Side length of the white center marker.
    private static let centerMarkerSize: CGFloat = 5

    // MARK: - Info layout constants (y-up from bottom of card)

    /// Key row height.
    private static let keyRowHeight: CGFloat = 20
    /// Vertical gap between key rows.
    private static let keyRowGap: CGFloat = 3
    /// Bottom padding inside the info section.
    private static let infoPad: CGFloat = 3
    /// y positions (bottom of each row in card-local coords, y-up).
    private static let ySpace = infoPad  // 3
    private static let yR = ySpace + keyRowHeight + keyRowGap  // 26
    private static let yC = yR + keyRowHeight + keyRowGap  // 49
    private static let yF = yC + keyRowHeight + keyRowGap  // 72
    private static let ySeparator = yF + keyRowHeight + 1  // 93
    private static let yCoord = ySeparator + 1 + 3  // 97
    private static let yColor = yCoord + 22 + 1  // 120

    // MARK: - Fonts

    private static let colorFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    private static let coordFont = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular)
    private static let keyLabelFont = NSFont.systemFont(ofSize: 10, weight: .regular)
    private static let keyValueFont = NSFont.systemFont(ofSize: 10, weight: .regular)
    private static let keyBadgeFont = NSFont.monospacedSystemFont(ofSize: 9, weight: .medium)

    // MARK: - Colors

    private static let cardBackground = NSColor(white: 0.12, alpha: 0.95).cgColor
    private static let borderColor = NSColor(white: 0.4, alpha: 0.6).cgColor
    private static let separatorColor = NSColor(white: 0.35, alpha: 1).cgColor
    // Semi-transparent blue with a frosted-glass look: lower alpha lets pixels show through,
    // and backgroundFilters adds a subtle blur behind each arm for the glass quality.
    private static let crosshairColor = NSColor.systemBlue.withAlphaComponent(0.45).cgColor
    private static let dimmedAlpha: CGFloat = 0.32

    // MARK: - State

    /// The current state of the card. Setting to nil hides the card.
    var state: MagnifierCardState? {
        didSet {
            guard state != oldValue else { return }
            apply()
        }
    }

    // MARK: - Layer tree

    private let cardLayer = CALayer()
    // Well
    private let wellLayer = CALayer()
    private let hBarLayer = CALayer()
    private let vBarLayer = CALayer()
    private let centerMarkerLayer = CALayer()
    // Info — color
    private let colorRowLayer = CALayer()
    private let swatchLayer = CALayer()
    private let colorTextLayer = CATextLayer()
    // Info — coordinates
    private let coordRowLayer = CALayer()
    private let coordTextLayer = CATextLayer()
    // Info — separator
    private let keySeparatorLayer = CALayer()
    // Info — key rows (Space, R, C, F from bottom to top)
    private let keySpaceRow = KeyRowLayers()
    private let keyRRow = KeyRowLayers()
    private let keyCRow = KeyRowLayers()
    private let keyFRow = KeyRowLayers()

    // MARK: - Init

    init() {
        super.init(frame: .zero)
        buildLayers()
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    // MARK: - Layer setup

    private func buildLayers() {
        let w = Self.cardWidth
        let h = Self.cardHeight

        // Root
        layer = cardLayer
        wantsLayer = true
        cardLayer.frame = CGRect(x: 0, y: 0, width: w, height: h)
        cardLayer.backgroundColor = Self.cardBackground
        cardLayer.cornerRadius = Self.cornerRadius
        cardLayer.borderColor = Self.borderColor
        cardLayer.borderWidth = 0.5
        cardLayer.masksToBounds = true

        // Well
        wellLayer.frame = CGRect(x: 0, y: Self.infoHeight, width: w, height: Self.wellSize)
        wellLayer.contentsGravity = .resize
        wellLayer.magnificationFilter = .nearest
        wellLayer.masksToBounds = true
        cardLayer.addSublayer(wellLayer)

        // Crosshair horizontal arm
        let cw = Self.crosshairWidth
        let armY = (Self.wellSize - cw) / 2
        let armX = (Self.wellSize - cw) / 2
        hBarLayer.frame = CGRect(x: 0, y: armY, width: Self.wellSize, height: cw)
        hBarLayer.backgroundColor = Self.crosshairColor
        // Frosted-glass blur: blurs the pixel content behind each arm slightly.
        if let blur = CIFilter(name: "CIGaussianBlur") {
            blur.setValue(1.5, forKey: kCIInputRadiusKey)
            hBarLayer.backgroundFilters = [blur]
            hBarLayer.isDoubleSided = false
        }
        wellLayer.addSublayer(hBarLayer)

        // Crosshair vertical arm
        vBarLayer.frame = CGRect(x: armX, y: 0, width: cw, height: Self.wellSize)
        vBarLayer.backgroundColor = Self.crosshairColor
        if let blur = CIFilter(name: "CIGaussianBlur") {
            blur.setValue(1.5, forKey: kCIInputRadiusKey)
            vBarLayer.backgroundFilters = [blur]
            vBarLayer.isDoubleSided = false
        }
        wellLayer.addSublayer(vBarLayer)

        // Center marker — white-bordered square; fill is set in apply() to the sampled pixel color.
        let ms = Self.centerMarkerSize
        let mx = (Self.wellSize - ms) / 2
        let my = (Self.wellSize - ms) / 2
        centerMarkerLayer.frame = CGRect(x: mx, y: my, width: ms, height: ms)
        centerMarkerLayer.backgroundColor = CGColor(gray: 0.5, alpha: 1)  // placeholder; apply() sets it
        centerMarkerLayer.borderColor = NSColor.white.cgColor
        centerMarkerLayer.borderWidth = 1
        wellLayer.addSublayer(centerMarkerLayer)

        // Info separator (between well and info)
        let sep0 = CALayer()
        sep0.frame = CGRect(x: 0, y: Self.infoHeight - 1, width: w, height: 1)
        sep0.backgroundColor = Self.separatorColor
        cardLayer.addSublayer(sep0)

        // Color row
        colorRowLayer.frame = CGRect(x: 0, y: Self.yColor, width: w, height: 22)
        cardLayer.addSublayer(colorRowLayer)

        // Swatch
        swatchLayer.frame = CGRect(x: 12, y: 3, width: 16, height: 16)
        swatchLayer.cornerRadius = 2
        swatchLayer.borderColor = NSColor.white.withAlphaComponent(0.3).cgColor
        swatchLayer.borderWidth = 0.5
        colorRowLayer.addSublayer(swatchLayer)

        // Color text
        colorTextLayer.frame = CGRect(x: 36, y: 1, width: w - 48, height: 20)
        colorTextLayer.font = Self.colorFont
        colorTextLayer.fontSize = Self.colorFont.pointSize
        colorTextLayer.foregroundColor = NSColor.white.cgColor
        colorTextLayer.isWrapped = false
        colorTextLayer.truncationMode = .end
        colorRowLayer.addSublayer(colorTextLayer)

        // Coord row
        coordRowLayer.frame = CGRect(x: 0, y: Self.yCoord, width: w, height: 22)
        cardLayer.addSublayer(coordRowLayer)

        let coordTextLayer = self.coordTextLayer
        coordTextLayer.frame = CGRect(x: 12, y: 1, width: w - 24, height: 20)
        coordTextLayer.font = Self.coordFont
        coordTextLayer.fontSize = Self.coordFont.pointSize
        coordTextLayer.foregroundColor = NSColor.white.withAlphaComponent(0.65).cgColor
        coordTextLayer.isWrapped = false
        coordRowLayer.addSublayer(coordTextLayer)

        // Key separator
        keySeparatorLayer.frame = CGRect(x: 12, y: Self.ySeparator, width: w - 24, height: 1)
        keySeparatorLayer.backgroundColor = Self.separatorColor
        cardLayer.addSublayer(keySeparatorLayer)

        // Key rows (from top in visual order: F, C, R, Space)
        let fLabel = String(localized: "magnifier.key.format.label", bundle: .snapflare)
        let cLabel = String(localized: "magnifier.key.copy.label", bundle: .snapflare)
        let rLabel = String(localized: "magnifier.key.ratio.label", bundle: .snapflare)
        let spLabel = String(localized: "magnifier.key.scroll.label", bundle: .snapflare)
        addKeyRow(keyFRow, y: Self.yF, key: "F", label: fLabel, value: "HEX")
        addKeyRow(keyCRow, y: Self.yC, key: "C", label: cLabel, value: "")
        let freeLabel = SelectionRatio.free.label
        addKeyRow(keyRRow, y: Self.yR, key: "R", label: rLabel, value: freeLabel)
        addKeyRow(keySpaceRow, y: Self.ySpace, key: "⎵", label: spLabel, value: "")
    }

    private func addKeyRow(
        _ row: KeyRowLayers, y: CGFloat, key: String, label: String, value: String
    ) {
        let w = Self.cardWidth
        let h = Self.keyRowHeight

        // Badge
        row.badge.frame = CGRect(x: 12, y: (h - 14) / 2, width: 18, height: 14)
        row.badge.backgroundColor = NSColor.white.withAlphaComponent(0.18).cgColor
        row.badge.cornerRadius = 3
        row.badgeText.frame = CGRect(x: 0, y: 1, width: 18, height: 12)
        row.badgeText.alignmentMode = .center
        row.badgeText.font = Self.keyBadgeFont
        row.badgeText.fontSize = Self.keyBadgeFont.pointSize
        row.badgeText.foregroundColor = NSColor.white.cgColor
        row.badgeText.string = key
        row.badge.addSublayer(row.badgeText)

        // Label
        row.label.frame = CGRect(x: 36, y: (h - 14) / 2, width: 90, height: 14)
        row.label.font = Self.keyLabelFont
        row.label.fontSize = Self.keyLabelFont.pointSize
        row.label.foregroundColor = NSColor.white.withAlphaComponent(0.8).cgColor
        row.label.string = label
        row.label.isWrapped = false
        row.label.truncationMode = .end

        // Value
        row.value.frame = CGRect(x: w - 72, y: (h - 14) / 2, width: 60, height: 14)
        row.value.alignmentMode = .right
        row.value.font = Self.keyValueFont
        row.value.fontSize = Self.keyValueFont.pointSize
        row.value.foregroundColor = NSColor.white.withAlphaComponent(0.5).cgColor
        row.value.string = value
        row.value.isWrapped = false

        row.root.frame = CGRect(x: 0, y: y, width: w, height: h)
        row.root.addSublayer(row.badge)
        row.root.addSublayer(row.label)
        row.root.addSublayer(row.value)
        cardLayer.addSublayer(row.root)
    }

    // MARK: - Apply state

    private func apply() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        guard let s = state else {
            isHidden = true
            return
        }

        isHidden = false
        frame = s.cardFrame

        // Update contentsScale on text layers for crisp rendering.
        let scale = s.scale
        for tl in allTextLayers { tl.contentsScale = scale }
        wellLayer.contentsScale = 1  // pixel content; contentsScale must be 1

        // Well image
        wellLayer.contents = s.patch

        // Color swatch and center marker: both show the sampled pixel color.
        if let color = s.color {
            let pixelCGColor = CGColor(
                colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                components: [
                    CGFloat(color.r) / 255, CGFloat(color.g) / 255,
                    CGFloat(color.b) / 255, 1,
                ])
            swatchLayer.backgroundColor = pixelCGColor
            centerMarkerLayer.backgroundColor = pixelCGColor
            colorTextLayer.string = color.string(for: s.colorFormat)
        } else {
            let fallback = CGColor(gray: 0.5, alpha: 1)
            swatchLayer.backgroundColor = fallback
            centerMarkerLayer.backgroundColor = fallback
            colorTextLayer.string = "—"
        }

        // Coordinates
        coordTextLayer.string = "X: \(s.deviceX)  Y: \(s.deviceY)"

        // Key-row values
        keyFRow.value.string = s.colorFormat.abbreviation
        let copiedLabel = String(localized: "magnifier.copied", bundle: .snapflare)
        keyCRow.value.string = s.isCopied ? copiedLabel : ""
        keyRRow.value.string = s.ratio.label
        let scrollLabel = String(localized: "magnifier.key.scroll.label", bundle: .snapflare)
        let regionLabel = String(localized: "magnifier.key.scroll.label.region", bundle: .snapflare)
        keySpaceRow.label.string = s.purpose == .scrollingCapture ? regionLabel : scrollLabel

        // Dim R, C, and Space rows while dragging (all three are locked during an active drag).
        let dragAlpha: Float = s.isDragging ? Float(Self.dimmedAlpha) : 1
        keyRRow.root.opacity = dragAlpha
        keyCRow.root.opacity = dragAlpha
        keySpaceRow.root.opacity = dragAlpha
    }

    // MARK: - Helpers

    private lazy var allTextLayers: [CATextLayer] = [
        colorTextLayer, coordTextLayer,
        keyFRow.badgeText, keyFRow.label, keyFRow.value,
        keyCRow.badgeText, keyCRow.label, keyCRow.value,
        keyRRow.badgeText, keyRRow.label, keyRRow.value,
        keySpaceRow.badgeText, keySpaceRow.label, keySpaceRow.value,
    ]
}

// MARK: - KeyRowLayers

/// The CALayer objects that make up one key-hint row.
private final class KeyRowLayers {
    let root = CALayer()
    let badge = CALayer()
    let badgeText = CATextLayer()
    let label = CATextLayer()
    let value = CATextLayer()
}

// MARK: - MagnifierCardState

/// Everything the magnifier card needs to render one frame (F-021).
struct MagnifierCardState: Equatable {
    /// The display the card is on.
    let display: CGDirectDisplayID
    /// The card frame in the container view's coordinate system (AppKit, y-up from display bottom).
    let cardFrame: CGRect
    /// A `PixelSampler.cellCount × cellCount` pixel patch of the frozen display.
    let patch: CGImage
    /// The sampled color; nil when sampling failed.
    let color: MagnifierColor?
    /// Cursor device-pixel x, counted from the left edge of the display.
    let deviceX: Int
    /// Cursor device-pixel y, counted from the top edge of the display (y grows down).
    let deviceY: Int
    /// The color format to show.
    let colorFormat: MagnifierColorFormat
    /// Whether the "Copied ✓" feedback is active (1 second after C is pressed).
    let isCopied: Bool
    /// The current aspect ratio.
    let ratio: SelectionRatio
    /// Whether a drag is active (dims R and Space rows).
    let isDragging: Bool
    /// The current session purpose (determines Space row label).
    let purpose: SelectionPurpose
    /// The display scale, for text layer contentsScale.
    let scale: CGFloat

    static func == (lhs: MagnifierCardState, rhs: MagnifierCardState) -> Bool {
        lhs.display == rhs.display
            && lhs.cardFrame == rhs.cardFrame
            && lhs.patch === rhs.patch  // identity: same image object
            && lhs.color == rhs.color
            && lhs.deviceX == rhs.deviceX
            && lhs.deviceY == rhs.deviceY
            && lhs.colorFormat == rhs.colorFormat
            && lhs.isCopied == rhs.isCopied
            && lhs.ratio == rhs.ratio
            && lhs.isDragging == rhs.isDragging
            && lhs.purpose == rhs.purpose
            && lhs.scale == rhs.scale
    }
}
