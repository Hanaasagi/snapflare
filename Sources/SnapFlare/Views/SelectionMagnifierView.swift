import AppKit
import CoreGraphics
import Foundation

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
    /// The shadow that lifts the card off the picture, as `QuickEditLayerView.lift` and the QR
    /// card's shadow do.
    private static let shadowOpacity: Float = 0.28
    private static let shadowRadius: CGFloat = 8
    private static let shadowOffset = CGSize(width: 0, height: -2)
    /// The two edge lines. Their opacities are the pin's; the widths are a hairline each, so the
    /// edge is present without becoming a frame around the pixel well.
    private static let keylineWidth: CGFloat = 1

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

    // MARK: - Colors (appearance-independent)

    // Semi-transparent blue with a frosted-glass look: lower alpha lets pixels show through,
    // and backgroundFilters adds a subtle blur behind each arm for the glass quality.
    private static let crosshairColor = NSColor.systemBlue.withAlphaComponent(0.45).cgColor
    private static let dimmedAlpha: CGFloat = 0.32
    // Appearance-dependent colors are in Palette below; applyPalette() sets them on layers.

    // MARK: - State

    /// The current state of the card. Setting to nil hides the card.
    var state: MagnifierCardState? {
        didSet {
            guard state != oldValue else { return }
            apply()
        }
    }

    // MARK: - Layer tree

    /// The view's layer. It is not masked, so the card's shadow can fall outside the card; the
    /// rounded, clipped card is a sublayer. Same lift as the quick-edit bar and the QR card.
    private let shellLayer = CALayer()
    private let cardLayer = CALayer()
    /// Appearance-independent edge: a light line outside and a dark one inside, as the pin and the
    /// selection line do, so one of them shows on any background and next to any pixel content.
    private let lightKeyline = CAShapeLayer()
    private let darkKeyline = CAShapeLayer()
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
    // Info — separators
    private let wellSepLayer = CALayer()  // between pixel well and info section
    private let keySeparatorLayer = CALayer()  // between color/coord block and key-hint rows
    // Info — key rows (Space, R, C, F from bottom to top)
    private let keySpaceRow = KeyRowLayers()
    private let keyRRow = KeyRowLayers()
    private let keyCRow = KeyRowLayers()
    private let keyFRow = KeyRowLayers()

    // MARK: - Init

    private let locale: Locale

    init(locale: Locale = .current) {
        self.locale = locale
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

        // Shell — carries the shadow and is not masked; the card inside is rounded and clipped.
        layer = shellLayer
        wantsLayer = true
        shellLayer.frame = CGRect(x: 0, y: 0, width: w, height: h)
        shellLayer.masksToBounds = false
        shellLayer.shadowColor = CGColor(gray: 0, alpha: 1)
        shellLayer.shadowOpacity = Self.shadowOpacity
        shellLayer.shadowRadius = Self.shadowRadius
        shellLayer.shadowOffset = Self.shadowOffset
        shellLayer.shadowPath = CGPath(
            roundedRect: shellLayer.frame, cornerWidth: Self.cornerRadius,
            cornerHeight: Self.cornerRadius, transform: nil)
        shellLayer.addSublayer(cardLayer)

        // Card — colors are set by applyPalette(); the edge is the two keylines below.
        cardLayer.frame = CGRect(x: 0, y: 0, width: w, height: h)
        cardLayer.cornerRadius = Self.cornerRadius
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

        // Center marker — border color is set by applyPalette(); fill by apply() (sampled pixel).
        let ms = Self.centerMarkerSize
        let mx = (Self.wellSize - ms) / 2
        let my = (Self.wellSize - ms) / 2
        centerMarkerLayer.frame = CGRect(x: mx, y: my, width: ms, height: ms)
        // Placeholder; apply() sets it to the sampled pixel color.
        centerMarkerLayer.backgroundColor = CGColor(gray: 0.5, alpha: 1)
        centerMarkerLayer.borderWidth = 1
        wellLayer.addSublayer(centerMarkerLayer)

        // Info separator (between pixel well and info section)
        wellSepLayer.frame = CGRect(x: 0, y: Self.infoHeight - 1, width: w, height: 1)
        cardLayer.addSublayer(wellSepLayer)

        // Color row
        colorRowLayer.frame = CGRect(x: 0, y: Self.yColor, width: w, height: 22)
        cardLayer.addSublayer(colorRowLayer)

        // Swatch — border color set by applyPalette(); fill set by apply() (sampled pixel).
        swatchLayer.frame = CGRect(x: 12, y: 3, width: 16, height: 16)
        swatchLayer.cornerRadius = 2
        swatchLayer.borderWidth = 0.5
        colorRowLayer.addSublayer(swatchLayer)

        // Color text — foreground set by applyPalette().
        colorTextLayer.frame = CGRect(x: 36, y: 1, width: w - 48, height: 20)
        colorTextLayer.font = Self.colorFont
        colorTextLayer.fontSize = Self.colorFont.pointSize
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
        coordTextLayer.isWrapped = false
        coordRowLayer.addSublayer(coordTextLayer)

        // Key separator — color set by applyPalette().
        keySeparatorLayer.frame = CGRect(x: 12, y: Self.ySeparator, width: w - 24, height: 1)
        cardLayer.addSublayer(keySeparatorLayer)

        // Key rows (from top in visual order: F, C, R, Space)
        let fLabel = RecentsText.string("magnifier.key.format.label", locale: locale)
        let cLabel = RecentsText.string("magnifier.key.copy.label", locale: locale)
        let rLabel = RecentsText.string("magnifier.key.ratio.label", locale: locale)
        let spLabel = RecentsText.string("magnifier.key.scroll.label", locale: locale)
        addKeyRow(keyFRow, y: Self.yF, key: "F", label: fLabel, value: "HEX")
        addKeyRow(keyCRow, y: Self.yC, key: "C", label: cLabel, value: "")
        let freeLabel = SelectionText.ratioLabel(.free, locale: locale)
        addKeyRow(keyRRow, y: Self.yR, key: "R", label: rLabel, value: freeLabel)
        addKeyRow(keySpaceRow, y: Self.ySpace, key: "⎵", label: spLabel, value: "")

        // Edge — over the well and the info area, inside the rounded card. The light line shows
        // on a dark background or dark pixel well; the dark line shows on a light one.
        let bounds = CGRect(x: 0, y: 0, width: w, height: h)
        lightKeyline.path = CGPath(
            roundedRect: bounds.insetBy(dx: Self.keylineWidth / 2, dy: Self.keylineWidth / 2),
            cornerWidth: Self.cornerRadius - Self.keylineWidth / 2,
            cornerHeight: Self.cornerRadius - Self.keylineWidth / 2, transform: nil)
        lightKeyline.strokeColor =
            NSColor.white.withAlphaComponent(CGFloat(PinAppearance.borderLightOpacity)).cgColor
        lightKeyline.fillColor = nil
        lightKeyline.lineWidth = Self.keylineWidth
        cardLayer.addSublayer(lightKeyline)

        let innerInset = Self.keylineWidth * 1.5
        darkKeyline.path = CGPath(
            roundedRect: bounds.insetBy(dx: innerInset, dy: innerInset),
            cornerWidth: Self.cornerRadius - innerInset,
            cornerHeight: Self.cornerRadius - innerInset, transform: nil)
        darkKeyline.strokeColor =
            NSColor.black.withAlphaComponent(CGFloat(PinAppearance.borderDarkOpacity)).cgColor
        darkKeyline.fillColor = nil
        darkKeyline.lineWidth = Self.keylineWidth
        cardLayer.addSublayer(darkKeyline)

        // Apply the initial appearance after all layers are in place.
        applyPalette(currentPalette)
    }

    private func addKeyRow(
        _ row: KeyRowLayers, y: CGFloat, key: String, label: String, value: String
    ) {
        let w = Self.cardWidth
        let h = Self.keyRowHeight

        // Badge — colors set by applyPalette(); geometry and content here.
        row.badge.frame = CGRect(x: 12, y: (h - 14) / 2, width: 18, height: 14)
        row.badge.cornerRadius = 3
        row.badgeText.frame = CGRect(x: 0, y: 1, width: 18, height: 12)
        row.badgeText.alignmentMode = .center
        row.badgeText.font = Self.keyBadgeFont
        row.badgeText.fontSize = Self.keyBadgeFont.pointSize
        row.badgeText.string = key
        row.badge.addSublayer(row.badgeText)

        // Label — foreground set by applyPalette().
        row.label.frame = CGRect(x: 36, y: (h - 14) / 2, width: 90, height: 14)
        row.label.font = Self.keyLabelFont
        row.label.fontSize = Self.keyLabelFont.pointSize
        row.label.string = label
        row.label.isWrapped = false
        row.label.truncationMode = .end

        // Value — foreground set by applyPalette().
        row.value.frame = CGRect(x: w - 72, y: (h - 14) / 2, width: 60, height: 14)
        row.value.alignmentMode = .right
        row.value.font = Self.keyValueFont
        row.value.fontSize = Self.keyValueFont.pointSize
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
        let copiedLabel = RecentsText.string("magnifier.copied", locale: locale)
        keyCRow.value.string = s.isCopied ? copiedLabel : ""
        keyRRow.value.string = SelectionText.ratioLabel(s.ratio, locale: locale)
        keyFRow.label.string = RecentsText.string("magnifier.key.format.label", locale: locale)
        keyCRow.label.string = RecentsText.string("magnifier.key.copy.label", locale: locale)
        keyRRow.label.string = RecentsText.string("magnifier.key.ratio.label", locale: locale)
        let scrollLabel = RecentsText.string("magnifier.key.scroll.label", locale: locale)
        let regionLabel = RecentsText.string(
            "magnifier.key.scroll.label.region", locale: locale)
        keySpaceRow.label.string = s.purpose == .scrollingCapture ? regionLabel : scrollLabel

        // Dim R, C, and Space rows while dragging (all three are locked during an active drag).
        let dragAlpha: Float = s.isDragging ? Float(Self.dimmedAlpha) : 1
        keyRRow.root.opacity = dragAlpha
        keyCRow.root.opacity = dragAlpha
        keySpaceRow.root.opacity = dragAlpha
    }

    // MARK: - Appearance

    /// All appearance-dependent colors for the info card.
    ///
    /// Two palettes: `dark` mirrors the SnapFlare dark-toolbar style (near-black, white text);
    /// `light` mirrors the `QuickEditBar` light style (near-white card, dark text) so the card
    /// feels like a family member of the editing tools, not a foreign widget.
    private struct Palette {
        let cardBackground: CGColor
        let separator: CGColor
        let primaryText: CGColor  // color row, badge key letters
        let dimText: CGColor  // coordinate row
        let keyLabel: CGColor  // key-hint label text
        let keyValue: CGColor  // key-hint value text (HEX / ratio / …)
        let badgeFill: CGColor  // key badge pill background
        let badgeText: CGColor  // key badge letter foreground
        let swatchBorder: CGColor  // thin outline round the color swatch
        let markerBorder: CGColor  // outline of the center pixel marker

        /// Near-black card — same dark-toolbar style as the rest of the selection overlay.
        static let dark = Palette(
            cardBackground: NSColor(white: 0.12, alpha: 0.95).cgColor,
            separator: NSColor(white: 0.35, alpha: 1.00).cgColor,
            primaryText: NSColor.white.cgColor,
            dimText: NSColor.white.withAlphaComponent(0.65).cgColor,
            keyLabel: NSColor.white.withAlphaComponent(0.80).cgColor,
            keyValue: NSColor.white.withAlphaComponent(0.50).cgColor,
            badgeFill: NSColor.white.withAlphaComponent(0.18).cgColor,
            badgeText: NSColor.white.cgColor,
            swatchBorder: NSColor.white.withAlphaComponent(0.30).cgColor,
            markerBorder: NSColor.white.cgColor
        )

        /// Near-white card — matches QuickEditBar's light appearance: controlBackground + dark ink.
        static let light = Palette(
            cardBackground: NSColor(white: 0.98, alpha: 0.97).cgColor,
            separator: NSColor(white: 0.00, alpha: 0.09).cgColor,
            primaryText: NSColor(white: 0.10, alpha: 1.00).cgColor,
            dimText: NSColor(white: 0.00, alpha: 0.45).cgColor,
            keyLabel: NSColor(white: 0.00, alpha: 0.70).cgColor,
            keyValue: NSColor(white: 0.00, alpha: 0.38).cgColor,
            badgeFill: NSColor(white: 0.00, alpha: 0.07).cgColor,
            badgeText: NSColor(white: 0.10, alpha: 0.90).cgColor,
            swatchBorder: NSColor(white: 0.00, alpha: 0.15).cgColor,
            markerBorder: NSColor(white: 0.20, alpha: 0.90).cgColor
        )
    }

    private var currentPalette: Palette {
        effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .dark : .light
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyPalette(currentPalette)
    }

    /// Updates every appearance-dependent layer color to match `p`.
    /// Wrapped in a no-animation transaction so the swap is instant.
    private func applyPalette(_ p: Palette) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        cardLayer.backgroundColor = p.cardBackground
        wellSepLayer.backgroundColor = p.separator
        keySeparatorLayer.backgroundColor = p.separator
        colorTextLayer.foregroundColor = p.primaryText
        swatchLayer.borderColor = p.swatchBorder
        coordTextLayer.foregroundColor = p.dimText
        centerMarkerLayer.borderColor = p.markerBorder

        for row in [keyFRow, keyCRow, keyRRow, keySpaceRow] {
            row.badge.backgroundColor = p.badgeFill
            row.badgeText.foregroundColor = p.badgeText
            row.label.foregroundColor = p.keyLabel
            row.value.foregroundColor = p.keyValue
        }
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
