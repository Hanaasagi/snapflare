import SwiftUI

/// The panel of the decoration (F-005, M10.3): over the right of the canvas, as wide as
/// `EditorGeometry.decorationPanelWidth`, and as high as the canvas. It is where the user chooses
/// the background, the margin, the corners and the shadow, turns the decoration on and off, and
/// sees how large the picture they get will be.
///
/// It only shows `EditorState` and reports what the user did; what the numbers mean, and what
/// they come to, is `DecorationLayout`'s. The controls are dimmed while the decoration is off, and
/// while Copy or Save is going on. A panel that is taller than the window scrolls.
struct DecorationPanel: View {
    @ObservedObject var state: EditorState
    /// What a press on the custom swatch does when the user is to be asked for a picture: it
    /// shows the open panel, which is the window's to do. A Preview does nothing.
    var pickCustomImage: () -> Void = {}
    // PARKED (custom color entry): what the custom swatch did when it asked for a color at the
    // color panel. The swatch asks for a picture now; see `EditorState.pressCustomBackground`.
    //
    // /// What a press on the custom swatch does when the user is to be asked for a color: it
    // /// shows the color panel, which is the window's to do. A Preview does nothing.
    // var pickCustomColor: () -> Void = {}
    @Environment(\.locale) private var locale

    /// The width of what is in the panel: what the padding leaves.
    private static let contentWidth = EditorGeometry.decorationPanelWidth - 2 * padding
    private static let padding: CGFloat = 14

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                VStack(alignment: .leading, spacing: 16) {
                    backgrounds
                    numbers
                    output
                    reset
                }
                .disabled(!state.isDecorated)
            }
            .padding(Self.padding)
            .frame(width: EditorGeometry.decorationPanelWidth, alignment: .topLeading)
        }
        .frame(width: EditorGeometry.decorationPanelWidth)
        .background(.bar)
        // The panel is a rectangle over the canvas, and its left edge has the line that the bars
        // have under them: 1 point, in the color of separators, in the light appearance and the
        // dark. It is not dimmed with the controls.
        .overlay(alignment: .leading) { Rectangle().fill(.separator).frame(width: 1) }
        .disabled(state.isBusy)
    }

    // MARK: Header

    private var header: some View {
        HStack {
            Text("editor.decorate.title", bundle: .snapflare)
                .font(.headline)
            Spacer()
            // The title is the switch's name: for VoiceOver, and not shown a second time.
            Toggle(
                isOn: Binding(get: { state.isDecorated }, set: { state.setDecorated($0) })
            ) {
                Text("editor.decorate.title", bundle: .snapflare)
            }
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
        }
    }

    // MARK: Background

    private var backgrounds: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("editor.decorate.background", bundle: .snapflare)
                .font(.subheadline.weight(.semibold))
            swatches
            if state.customImageStatus == .failed {
                Text("editor.decorate.customImage.failed", bundle: .snapflare)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            wallpaperSection
        }
    }

    /// What a cell of the grid of swatches is: a background that is the same for everyone, or the
    /// picture of the user's own, which is the last cell.
    enum Cell: Hashable {
        case background(DecorationBackground)
        case customImage
    }

    /// The sixteen cells, in the order they are laid: nothing, the six plain colors, the eight
    /// gradients, and the picture of the user's own. They are one group, in four rows of four.
    static let cells: [Cell] =
        ([DecorationBackground.transparent] + DecorationSolid.allCases.map { .solid($0) }
        + DecorationGradient.allCases.map { .gradient($0) }).map { .background($0) }
        + [.customImage]

    private var swatches: some View {
        // Rows of stacks and not a lazy grid: all the swatches are there from the first layout,
        // and so are their press areas.
        VStack(alignment: .leading, spacing: Swatch.rowGap) {
            ForEach(Array(Self.rows(of: Self.cells).enumerated()), id: \.offset) { _, row in
                HStack(spacing: Swatch.columnGap) {
                    ForEach(row, id: \.self) { cell in swatch(for: cell) }
                }
            }
        }
    }

    @ViewBuilder
    private func swatch(for cell: Cell) -> some View {
        switch cell {
        case .background(let background):
            Swatch(
                look: .background(background),
                isSelected: state.decorationStyle.background == background
            ) {
                state.setDecorationBackground(background)
            }
        case .customImage:
            Swatch(
                look: .customImage(state.customImage),
                isSelected: state.decorationStyle.background.isCustomImage
            ) {
                // A picture the user chose before comes back; with none, or when it is the one
                // that is on, the user is asked for a picture.
                if state.pressCustomBackground() { pickCustomImage() }
            }
        // PARKED (custom color entry): the cell that asked for a color, in the place of the
        // one above. The look it used, `Swatch.Look.custom`, is still in `Swatch`.
        //
        // case .custom:
        //     Swatch(
        //         look: .custom(state.decorationStyle.customColor),
        //         isSelected: state.decorationStyle.background.isCustom
        //     ) {
        //         // A color the user chose before comes back; with none, or when it is the one
        //         // that is on, the user is asked for a color.
        //         if state.pressCustomColorBackground() { pickCustomColor() }
        //     }
        }
    }

    /// How many swatches there are in a row.
    static let swatchesPerRow = 4

    /// `cells` in rows of `swatchesPerRow`, the last one with what is left.
    static func rows<Element>(of cells: [Element]) -> [[Element]] {
        stride(from: 0, to: cells.count, by: swatchesPerRow).map {
            Array(cells[$0..<min($0 + swatchesPerRow, cells.count)])
        }
    }

    /// The wallpaper: a picture of it to choose when there is one, what it is when there is not.
    private var wallpaperSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("editor.decorate.section.picture", bundle: .snapflare)
                .font(.caption)
                .foregroundStyle(.secondary)
            if let image = state.wallpaper.image {
                WallpaperTile(
                    image: image, width: Self.contentWidth,
                    isSelected: state.decorationStyle.background == .wallpaper
                ) {
                    state.setDecorationBackground(.wallpaper)
                }
                Text("editor.decorate.wallpaper.note", bundle: .snapflare)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if state.wallpaper.isFetchingWithoutPicture {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("editor.decorate.wallpaper.loading", bundle: .snapflare)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("editor.decorate.wallpaper.unavailable", bundle: .snapflare)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Numbers

    private var numbers: some View {
        let layout = state.decorationLayout
        return VStack(alignment: .leading, spacing: 14) {
            NumberRow(
                title: "editor.decorate.margin", unit: "pt", value: state.decorationStyle.margin,
                range: DecorationStyle.marginRange,
                note: layout.isMarginReduced
                    ? EditorText.reducedMarginNote(layout.reducedMargin, locale: locale) : nil
            ) {
                state.setDecorationMargin($0)
            }
            NumberRow(
                title: "editor.decorate.corners", unit: "pt",
                value: state.decorationStyle.cornerRadius, range: DecorationStyle.cornerRadiusRange
            ) {
                state.setDecorationCornerRadius($0)
            }
            NumberRow(
                title: "editor.decorate.shadow", unit: nil, value: state.decorationStyle.shadow,
                range: DecorationStyle.shadowRange,
                noteKey: layout.isShadowCut ? "editor.decorate.note.shadowCut" : nil
            ) {
                state.setDecorationShadow($0)
            }
        }
    }

    // MARK: Output and reset

    /// How large the picture is that Copy and Save make, in pixels.
    private var output: some View {
        let size = state.outputPixelSize
        return HStack {
            Text("editor.decorate.size", bundle: .snapflare)
            Spacer()
            Text(
                verbatim: RecentsText.size(
                    width: Int(size.width), height: Int(size.height), locale: locale) + " px"
            )
            .monospacedDigit()
            .foregroundStyle(.secondary)
        }
    }

    /// Brings the four settings back to what they are at first. The switch stays as it is.
    private var reset: some View {
        Button {
            state.resetDecoration()
        } label: {
            Text("editor.decorate.reset", bundle: .snapflare)
        }
        .controlSize(.small)
    }
}

// MARK: Parts

/// One choice of background: a small picture of it, with a ring round the one that is on. The
/// name is for VoiceOver and the tooltip.
///
/// The mouse is the press area's, which is laid over the swatch and half of the gaps round it:
/// the areas of the swatches of a grid meet along the middle of the gaps, so a press anywhere in
/// the grid chooses the swatch it is nearest to. The `Button` under it is for VoiceOver and the
/// keyboard.
private struct Swatch: View {
    static let width: CGFloat = 50
    static let height: CGFloat = 30
    /// The space between two swatches of a row, and between two rows.
    static let columnGap: CGFloat = 12
    static let rowGap: CGFloat = 10

    /// What is on the swatch.
    enum Look {
        case background(DecorationBackground)
        /// The picture of the user's own: with none chosen yet it is an empty swatch with a plus,
        /// which asks for one; with one it is the picture, and the plus stays on it.
        case customImage(CGImage?)
        /// The color of the user's own: with none chosen yet it is an empty swatch with a plus,
        /// which asks for one; with one it is the color, and the plus stays on it. No swatch of
        /// the panel has this look while the color is parked (see `EditorState`).
        case custom(DecorationColor?)
    }

    let look: Look
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.locale) private var locale

    var body: some View {
        Button(action: action) {
            fill
                .frame(width: Self.width, height: Self.height)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(ring)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .overlay {
            PressArea(action: action, tooltip: name)
                .padding(.horizontal, -Self.columnGap / 2)
                .padding(.vertical, -Self.rowGap / 2)
        }
    }

    /// What the swatch is called, in the language of the panel: the text of the catalog that has
    /// the name the background is stored under, and for the custom picture and the custom color,
    /// their own.
    private var name: String {
        switch look {
        case .background(let background):
            RecentsText.string("editor.decorate.\(background.name)", locale: locale)
        case .customImage(let image):
            EditorText.customImageName(hasImage: image != nil, locale: locale)
        case .custom(let color):
            EditorText.customColorName(color, locale: locale)
        }
    }

    @ViewBuilder
    private var fill: some View {
        switch look {
        case .background(let background):
            fill(of: background)
        case .customImage(let image):
            ZStack {
                if let image {
                    // The picture fills the swatch, and a picture is of any shape: what is
                    // beyond the swatch is cut off in the drawing, and it must not be in what
                    // the mouse reaches either (see `WallpaperTile`). It is on white, as it is
                    // in what is saved (`DecorationRenderer`), if it is see-through in places.
                    Color.white
                        .overlay {
                            Image(decorative: image, scale: 1)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .allowsHitTesting(false)
                        }
                } else {
                    Color.primary.opacity(0.05)
                }
                // The plus stays on the picture, so that the swatch still says that a press
                // chooses another one: white with a soft shadow, to be seen on any picture.
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(
                        image == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.white)
                    )
                    .shadow(color: .black.opacity(image == nil ? 0 : 0.6), radius: 1.5)
                    .accessibilityHidden(true)
            }
        case .custom(let color):
            ZStack {
                if let color {
                    Self.color(color.rgb)
                } else {
                    Color.primary.opacity(0.05)
                }
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(plusStyle(on: color))
                    .accessibilityHidden(true)
            }
        }
    }

    /// The plus is dark on a light color and light on a dark one, and plain gray on the empty
    /// swatch.
    private func plusStyle(on color: DecorationColor?) -> AnyShapeStyle {
        guard let color else { return AnyShapeStyle(.secondary) }
        return AnyShapeStyle(
            color.isLight ? Color.black.opacity(0.55) : Color.white.opacity(0.85))
    }

    @ViewBuilder
    private func fill(of background: DecorationBackground) -> some View {
        switch background {
        case .transparent:
            Canvas { context, size in
                let side: CGFloat = 6
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white))
                for row in 0..<Int((size.height / side).rounded(.up)) {
                    for column in 0..<Int((size.width / side).rounded(.up))
                    where (row + column) % 2 == 0 {
                        context.fill(
                            Path(
                                CGRect(
                                    x: CGFloat(column) * side, y: CGFloat(row) * side, width: side,
                                    height: side)),
                            with: .color(Color(white: 0.82)))
                    }
                }
            }
        case .solid(let solid):
            Self.color(solid.rgb)
        case .custom(let custom):
            Self.color(custom.rgb)
        case .gradient(let gradient):
            LinearGradient(
                colors: [Self.color(gradient.colors.start), Self.color(gradient.colors.end)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
        case .wallpaper, .customImage:
            // The wallpaper has a tile of its own, and the picture of the user's own is a look.
            Color.clear
        }
    }

    /// A ring round the swatch: the accent color and thick when it is the one that is on, a fine
    /// line when it is not, and a dashed one on the custom swatch that has no picture yet.
    @ViewBuilder
    private var ring: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        if isSelected {
            shape.strokeBorder(Color.accentColor, lineWidth: 2.5)
        } else if case .customImage(nil) = look {
            shape.strokeBorder(
                Color.primary.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [3, 2.5]))
        } else if case .custom(nil) = look {
            shape.strokeBorder(
                Color.primary.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [3, 2.5]))
        } else {
            shape.strokeBorder(Color.primary.opacity(0.18), lineWidth: 1)
        }
    }

    private static func color(_ rgb: AnnotationRGB) -> Color {
        Color(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue, opacity: 1)
    }
}

/// The wallpaper, to choose as the background: a small picture of it, as wide as the panel's
/// content, with a ring round it when it is the one that is on.
///
/// The picture fills the tile, and a picture of the shape of a screen is taller than the tile
/// when it does: what is beyond is cut off in the drawing, but not in what the mouse reaches. A
/// picture that is left to take presses took them from the last row of swatches above the tile,
/// in the lower part of each (the acceptance of M10.3, after the swatches had been given press
/// areas that fill the grid: the areas were there, and something above them took the press).
/// The picture is so shaped that it takes none, and the tile is the rectangle that is drawn.
private struct WallpaperTile: View {
    static let height: CGFloat = 64

    let image: CGImage
    let width: CGFloat
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.locale) private var locale

    var body: some View {
        Button(action: action) {
            Color.clear
                .frame(width: width, height: Self.height)
                .overlay {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .allowsHitTesting(false)
                }
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentShape(Rectangle())
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            isSelected ? Color.accentColor : Color.primary.opacity(0.18),
                            lineWidth: isSelected ? 2.5 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("editor.decorate.wallpaper", bundle: .snapflare))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .overlay {
            PressArea(
                action: action,
                tooltip: RecentsText.string("editor.decorate.wallpaper", locale: locale))
        }
    }
}

/// What a number field of the panel makes of the text that was typed in it.
enum NumberFieldInput {
    /// The number that `text` means, taken to the nearest number inside `range`: a number typed
    /// outside it is the largest or the smallest, and a decimal is rounded. Nil when it is no
    /// number at all (letters, nothing), which the field answers by going back to the number it
    /// had.
    static func number(in text: String, within range: ClosedRange<Int>) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let typed = Double(trimmed), typed.isFinite else { return nil }
        let nearest = min(max(typed, Double(range.lowerBound)), Double(range.upperBound))
        return Int(nearest.rounded())
    }
}

/// A number the user can set: its name, a field to type it in, and a slider, with a line under
/// them when there is something to say about it. The text in the field is the user's until they
/// are done with it (Return, or leaving the field); then the row takes it as a number inside the
/// range and shows that number, so the field never keeps a text that is not the row's number.
private struct NumberRow: View {
    let title: String
    let unit: String?
    let value: Int
    let range: ClosedRange<Int>
    var note: String?
    var noteKey: String?
    let change: (Int) -> Void
    /// What is in the field.
    @State private var draft: String
    @FocusState private var isTyping: Bool

    init(
        title: String, unit: String?, value: Int, range: ClosedRange<Int>, note: String? = nil,
        noteKey: String? = nil, change: @escaping (Int) -> Void
    ) {
        self.title = title
        self.unit = unit
        self.value = value
        self.range = range
        self.note = note
        self.noteKey = noteKey
        self.change = change
        _draft = State(initialValue: String(value))
    }

    /// Takes the text as the number of the row, and shows the number it came to, which is not
    /// the text when that is outside the range or is no number.
    private func commit() {
        guard let number = NumberFieldInput.number(in: draft, within: range) else {
            draft = String(value)
            return
        }
        if number != value { change(number) }
        draft = String(number)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(LocalizedStringKey(title), bundle: .snapflare)
                Spacer()
                TextField("", text: $draft)
                    .focused($isTyping)
                    .onSubmit(commit)
                    .onChange(of: isTyping) { _, typing in
                        if !typing { commit() }
                    }
                    // The slider, the button that brings the numbers back, and anything else
                    // that changes the number is what the field shows.
                    .onChange(of: value) { _, number in
                        draft = String(number)
                    }
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .frame(width: 48)
                    .accessibilityLabel(Text(LocalizedStringKey(title), bundle: .snapflare))
                if let unit {
                    Text(verbatim: unit)
                        .foregroundStyle(.secondary)
                }
            }
            // No `step`: a stepped slider draws a tick for every number.
            Slider(
                value: Binding(get: { Double(value) }, set: { change(Int($0.rounded())) }),
                in: Double(range.lowerBound)...Double(range.upperBound)
            ) {
                Text(LocalizedStringKey(title), bundle: .snapflare)
            }
            .labelsHidden()
            if let note {
                Text(verbatim: note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let noteKey {
                Text(LocalizedStringKey(noteKey), bundle: .snapflare)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
