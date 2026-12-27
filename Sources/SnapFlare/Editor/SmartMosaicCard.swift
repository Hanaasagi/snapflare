import AppKit
import SwiftUI

/// The words of the smart mosaic card, as `QRCodeText` and `AutoMosaicText` do: a view passes the
/// locale of its environment, and the words come from the bundle of that language. The card is
/// hosted by AppKit panels, so it does not rely on the process language.
enum SmartMosaicText {
    static func string(_ key: String, locale: Locale) -> String {
        String(
            localized: String.LocalizationValue(key),
            bundle: .snapflare(matching: locale), locale: locale)
    }

    /// The status line once detection is done with hits: how many places will be masked. It stays
    /// on screen so the card's height never changes while it is open; a height change would move
    /// the card for a frame when detection finishes.
    static func hitsNote(count: Int, locale: Locale) -> String {
        String(
            localized: "smart.status.hits", defaultValue: "Found \(count) sensitive areas",
            bundle: .snapflare(matching: locale), locale: locale)
    }
}

/// The arithmetic of the four-position lever: where a drag is, and where the knob sits. Pure, so
/// the snapping can be tested without a window.
enum SmartMosaicLeverGeometry {
    static let positions = SmartPreset.allCases.count

    static func segmentWidth(_ width: CGFloat) -> CGFloat {
        width / CGFloat(positions)
    }

    /// The position whose segment `x` is in. Crossing a midpoint enters the next segment.
    static func index(forX x: CGFloat, width: CGFloat) -> Int {
        guard width > 0 else { return 0 }
        let segment = segmentWidth(width)
        return min(max(Int(x / segment), 0), positions - 1)
    }

    static func knobCenter(index: Int, width: CGFloat) -> CGFloat {
        (CGFloat(index) + 0.5) * segmentWidth(width)
    }

    static func draggedIndex(startX: CGFloat, translation: CGFloat, width: CGFloat) -> Int {
        index(forX: startX + translation, width: width)
    }
}

/// The one source of the smart mosaic card's size. The view lays out to exactly this size and the
/// controllers place with it, so a card is never placed with a size its content has not adopted
/// yet. The compact card is the tool card's height: 40 of content and the caret.
enum SmartMosaicCardGeometry {
    // Wide enough that a lever segment fits the longest preset knob (English "Standard")
    // without the raised knob covering the neighbouring name (F-009, language switch).
    static let width: CGFloat = 320
    static let compactContent: CGFloat = 40
    static let caretHeight: CGFloat = AttributeLayerGeometry.caretHeight
    static let rowHeight: CGFloat = 30
    static let rows: CGFloat = 4
    static let gridPadding: CGFloat = 12
    static let divider: CGFloat = 1
    static let footerHeight: CGFloat = 21

    static func size(preset: SmartPreset, hasFooter: Bool) -> CGSize {
        var height = compactContent
        if preset == .custom {
            height += divider + gridPadding + rows * rowHeight
        }
        if hasFooter { height += footerHeight }
        return CGSize(width: width, height: height + caretHeight)
    }

    /// Exactly the condition under which the view draws a status line, so the fixed height and
    /// the content can never disagree. The line is kept for as long as the card is open (any
    /// preset but off): detecting, failed, empty, or done with hits. A constant height while open
    /// means detection finishing never moves the card.
    static func hasFooter(
        preset: SmartPreset, isDetecting: Bool, didFail: Bool, targets: [SmartTarget],
        settings: SmartMosaicSettings
    ) -> Bool {
        preset != .off
    }
}

/// The four-position lever: a grey track, four names, and a raised white knob with grip lines on
/// both sides of the chosen name. A click chooses; a drag of the knob previews and commits on
/// release. Esc during the drag is the controller's.
struct SmartMosaicLever: View {
    @ObservedObject var auto: AutoMosaic
    @ObservedObject var state: EditorState
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @State private var dragStartX: CGFloat?

    static let height: CGFloat = 28
    static let knobHeight: CGFloat = 24

    private var preset: SmartPreset { state.smartSettings.preset }

    /// The card width is fixed, so the lever is laid out at its real width from the first pass.
    /// A GeometryReader here would propose zero on the first intrinsic pass and put the knob in
    /// the corner for a frame, which the fixed-size tool cards never do.
    private var trackWidth: CGFloat { SmartMosaicCard.width - 24 }

    var body: some View {
        let width = trackWidth
        let segment = SmartMosaicLeverGeometry.segmentWidth(width)
        ZStack(alignment: .leading) {
            Capsule()
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.07))
            HStack(spacing: 0) {
                ForEach(SmartPreset.allCases, id: \.self) { position in
                    Button {
                        auto.selectPreset(position)
                    } label: {
                        Text(
                            verbatim: SmartMosaicText.string(
                                "smart.preset." + position.rawValue, locale: locale)
                        )
                        .font(.system(size: 12, weight: preset == position ? .semibold : .regular))
                        .foregroundStyle(preset == position ? Color.accentColor : Color.primary)
                        .frame(width: segment, height: Self.height)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            knob(width: width, segment: segment)
        }
        .frame(width: width, height: Self.height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: SmartMosaicText.string("smart.lever", locale: locale)))
    }

    private func knob(width: CGFloat, segment: CGFloat) -> some View {
        let index = SmartPreset.allCases.firstIndex(of: preset) ?? 0
        let center = SmartMosaicLeverGeometry.knobCenter(index: index, width: width)
        let label = Bundle.snapflare(matching: locale).localizedString(
            forKey: "smart.preset.\(preset.rawValue)", value: nil, table: nil)
        let textWidth = NSAttributedString(
            string: label,
            attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold)]
        ).size().width
        // The knob is at least one segment, and grows when a longer word needs room between the
        // grip lines, so English is not cut.
        let knobWidth = max(segment + 10, ceil(textWidth) + 29)
        return HStack(spacing: 3) {
            grip
            Text(verbatim: label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .lineLimit(1)
            grip
        }
        .padding(.horizontal, 4)
        .frame(width: knobWidth, height: Self.knobHeight)
        .background {
            Capsule()
                .fill(Color(nsColor: colorScheme == .dark ? .controlBackgroundColor : .white))
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.16), radius: 3, y: 1)
        }
        .overlay {
            Capsule().stroke(Color.primary.opacity(0.10), lineWidth: 1)
        }
        .offset(x: center - knobWidth / 2)
        .gesture(
            DragGesture(minimumDistance: 2)
                .onChanged { value in
                    if dragStartX == nil {
                        dragStartX = center
                        auto.beginLeverDrag()
                    }
                    let start = dragStartX ?? center
                    let next = SmartMosaicLeverGeometry.draggedIndex(
                        startX: start, translation: value.translation.width, width: width)
                    auto.previewLever(next)
                }
                .onEnded { _ in
                    dragStartX = nil
                    auto.commitLeverDrag()
                }
        )
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: auto.moveLever(by: 1)
            case .decrement: auto.moveLever(by: -1)
            @unknown default: break
            }
        }
    }

    private var grip: some View {
        HStack(spacing: 1.5) {
            ForEach(0..<3, id: \.self) { _ in
                Capsule()
                    .fill(Color.secondary.opacity(0.45))
                    .frame(width: 1.5, height: 10)
            }
        }
    }
}

/// The smart mosaic card, as the design picture: the lever on top, and under a divider the custom
/// categories in two columns with their counts. It is a control card with words, not the wordless
/// attribute card of a drawing tool.
struct SmartMosaicCard: View {
    @ObservedObject var auto: AutoMosaic
    @ObservedObject var state: EditorState
    var edge: AttributeLayerGeometry.Edge = .above
    var caretX: CGFloat = 80
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme

    static let width: CGFloat = SmartMosaicCardGeometry.width
    static let rowHeight: CGFloat = SmartMosaicCardGeometry.rowHeight
    static let footerHeight: CGFloat = SmartMosaicCardGeometry.footerHeight

    private var hasFooter: Bool {
        SmartMosaicCardGeometry.hasFooter(
            preset: state.smartSettings.preset, isDetecting: auto.isDetecting,
            didFail: auto.didFail, targets: state.smartTargets, settings: state.smartSettings)
    }

    private var contentHeight: CGFloat {
        SmartMosaicCardGeometry.size(preset: state.smartSettings.preset, hasFooter: hasFooter)
            .height
            - SmartMosaicCardGeometry.caretHeight
    }

    private var fill: Color {
        Color(nsColor: colorScheme == .dark ? .windowBackgroundColor : .controlBackgroundColor)
    }

    var body: some View {
        VStack(spacing: 0) {
            SmartMosaicLever(auto: auto, state: state)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            if state.smartSettings.preset == .custom {
                Divider().padding(.horizontal, 12)
                categoryGrid
            }
            if state.smartSettings.preset != .off {
                status
            }
        }
        .frame(width: Self.width, height: contentHeight)
        .padding(edge == .above ? .bottom : .top, SmartMosaicCardGeometry.caretHeight)
        .background {
            AttributeLayerShape(edge: edge, caretX: caretX).fill(fill)
        }
        .overlay {
            AttributeLayerShape(edge: edge, caretX: caretX)
                .stroke(Color.primary.opacity(0.18), lineWidth: 1)
        }
        .fixedSize()
    }

    private var categoryGrid: some View {
        let columns = SmartMosaicModel.categoryColumns
        let rows = (0..<columns[0].count).map { row in
            columns.compactMap { column in row < column.count ? column[row] : nil }
        }
        return VStack(spacing: 0) {
            ForEach(rows.indices, id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(rows[row], id: \.self) { category in
                        categoryCell(category)
                    }
                    if rows[row].count == 1 {
                        Spacer().frame(maxWidth: .infinity)
                    }
                }
                .frame(height: Self.rowHeight)
            }
        }
        .padding(.horizontal, 12)
        .frame(
            height: SmartMosaicCardGeometry.rows * Self.rowHeight
                + SmartMosaicCardGeometry.gridPadding)
    }

    private func categoryCell(_ category: SensitiveCategory) -> some View {
        let selected = state.smartSelectedCategories.contains(category)
        let count = state.smartCounts[category] ?? 0
        return Button {
            auto.toggleCategory(category)
        } label: {
            HStack(spacing: 6) {
                checkbox(selected)
                Text(
                    verbatim: SmartMosaicText.string(
                        "smart.category." + category.rawValue, locale: locale)
                )
                .font(.system(size: 12))
                .foregroundStyle(Color.primary)
                .lineLimit(1)
                Spacer(minLength: 4)
                if count > 0 {
                    Text(verbatim: "\(count)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityLabel(
            Text(
                verbatim: SmartMosaicText.string(
                    "smart.category." + category.rawValue, locale: locale))
        )
        .accessibilityValue(Text(verbatim: "\(count)"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func checkbox(_ selected: Bool) -> some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(selected ? Color.accentColor : Color.clear)
            .overlay {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(
                        selected ? Color.accentColor : Color.secondary.opacity(0.6), lineWidth: 1.2)
            }
            .overlay {
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 16, height: 16)
    }

    @ViewBuilder private var status: some View {
        if auto.isDetecting {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(verbatim: SmartMosaicText.string("smart.status.detecting", locale: locale))
            }
            .font(.system(size: 11))
            .foregroundStyle(Color.secondary)
            .padding(.horizontal, 12)
            .frame(height: Self.footerHeight)
        } else if auto.didFail {
            HStack(spacing: 6) {
                Text(verbatim: SmartMosaicText.string("smart.status.failed", locale: locale))
                Button {
                    auto.start()
                } label: {
                    Text(verbatim: SmartMosaicText.string("smart.status.retry", locale: locale))
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
            }
            .font(.system(size: 11))
            .padding(.horizontal, 12)
            .frame(height: Self.footerHeight)
        } else if state.smartTargets.isEmpty {
            cardNote("smart.status.none")
        } else if state.smartSelectedCategories.isEmpty {
            cardNote("smart.status.noCategories")
        } else if SmartMosaicModel.selectedTargets(
            state.smartTargets, settings: state.smartSettings
        )
        .isEmpty {
            cardNote("smart.status.noSelectedHits")
        } else {
            Text(
                verbatim: SmartMosaicText.hitsNote(
                    count: SmartMosaicModel.selectedTargets(
                        state.smartTargets, settings: state.smartSettings
                    ).count, locale: locale)
            )
            .font(.system(size: 11))
            .foregroundStyle(Color.secondary)
            .padding(.horizontal, 12)
            .frame(height: Self.footerHeight)
        }
    }

    private func cardNote(_ key: String) -> some View {
        Text(verbatim: SmartMosaicText.string(key, locale: locale))
            .font(.system(size: 11))
            .foregroundStyle(Color.secondary)
            .padding(.horizontal, 12)
            .frame(height: Self.footerHeight)
    }
}

// MARK: Previews

private struct CardPreview: View {
    let preset: SmartPreset
    var detecting = false
    var failed = false
    var targets = true
    var emptyCustom = false
    var locale = Locale(identifier: "zh_Hans_CN")
    var body: some View {
        let state = EditorState(
            imageSize: CGSize(width: 800, height: 600), viewport: CGSize(width: 800, height: 600))
        let auto = AutoMosaic(
            state: state,
            detect: {
                if detecting { try await Task.sleep(for: .seconds(3600)) }
                if failed { throw CancellationError() }
                return []
            })
        state.initializeSmart(
            SmartMosaicSettings(
                preset: preset,
                custom: emptyCustom ? [] : [.secret, .phoneNumber, .idNumber, .bankCard],
                excluded: []))
        if targets {
            state.setSmartTargets([
                SmartTarget(
                    id: 1, rect: CGRect(x: 10, y: 10, width: 80, height: 20), categories: [.secret]),
                SmartTarget(
                    id: 2, rect: CGRect(x: 10, y: 40, width: 80, height: 20), categories: [.name]),
                SmartTarget(
                    id: 3, rect: CGRect(x: 10, y: 70, width: 80, height: 20),
                    categories: [.phoneNumber]),
            ])
        }
        auto.openCard()
        return SmartMosaicCard(auto: auto, state: state)
            .padding(24)
            .background(Color(nsColor: .windowBackgroundColor))
            .environment(\.locale, locale)
    }
}

#Preview("Smart mosaic card: standard, Chinese") { CardPreview(preset: .standard) }
#Preview("Smart mosaic card: custom, Chinese") { CardPreview(preset: .custom) }
#Preview("Smart mosaic card: custom, English") {
    CardPreview(preset: .custom, locale: Locale(identifier: "en_US"))
}
#Preview("Smart mosaic card: custom, dark") {
    CardPreview(preset: .custom).preferredColorScheme(.dark)
}
#Preview("Smart mosaic card: off, Chinese") { CardPreview(preset: .off) }
#Preview("Smart mosaic card: no targets, Chinese") { CardPreview(preset: .custom, targets: false) }
#Preview("Smart mosaic card: basic, Chinese") { CardPreview(preset: .basic) }
#Preview("Smart mosaic card: empty custom, Chinese") {
    CardPreview(preset: .custom, emptyCustom: true)
}
#Preview("Smart mosaic card: detecting, Chinese") { CardPreview(preset: .custom, detecting: true) }
#Preview("Smart mosaic card: failed, Chinese") { CardPreview(preset: .custom, failed: true) }
