import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The panel of the decoration (F-005, M10.3), in a hosting view with no window: how wide and
/// how high it is, and, drawn, what changes when the state does. How it looks as a whole is for
/// the Previews (L3), and the clicks on it are for the L4 steps.
@MainActor
@Suite("DecorationPanel", MainActorWorkload())
struct DecorationPanelTests {
    private static let languages = ["en", "zh-Hans"]
    private static let sample = PreviewEditor.wallpaper(width: 756, height: 204)
    private static let width = EditorGeometry.decorationPanelWidth

    private func state(
        _ style: DecorationStyle? = nil, decorated: Bool = true,
        wallpaper: WallpaperState = .ready(sample),
        image: CGSize = CGSize(width: 800, height: 500), scale: CGFloat = 1,
        customImage: CGImage? = nil, customImageStatus: CustomImageStatus = .idle
    ) -> EditorState {
        _ = NSApplication.shared
        return PreviewEditor.state(
            imageSize: image, pixelScale: scale, decoration: style, decorated: decorated,
            panel: true, wallpaper: wallpaper, customImage: customImage,
            customImageStatus: customImageStatus)
    }

    private func host(_ state: EditorState, language: String = "en", dark: Bool = false)
        -> NSHostingView<some View>
    {
        _ = NSApplication.shared
        let host = NSHostingView(
            rootView: DecorationPanel(state: state)
                .environment(\.locale, Locale(identifier: language)))
        host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        return host
    }

    /// What the panel asks for: as wide as it is, and as high as what is in it.
    private func size(_ state: EditorState, language: String = "en") -> CGSize {
        host(state, language: language).fittingSize
    }

    /// The panel drawn in a column as high as the window, 264 × 720 points, at a pixel to the
    /// point whatever the screen of the machine is.
    private func drawn(_ state: EditorState, language: String = "en", dark: Bool = false) throws
        -> RenderedImage
    {
        let view = host(state, language: language, dark: dark)
        view.frame = CGRect(x: 0, y: 0, width: Self.width, height: 720)
        view.layoutSubtreeIfNeeded()
        let rep = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(Self.width), pixelsHigh: 720,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: rep)
        return RenderedImage(try #require(rep.cgImage))
    }

    /// The title, in AppKit's geometry: the top left of the column. The switch is at the right.
    private let titleArea = CGRect(x: 0, y: 690, width: 150, height: 30)
    /// Everything under the title: backgrounds, numbers, readout and button.
    private let bodyArea = CGRect(x: 0, y: 40, width: 264, height: 630)

    // MARK: Size

    @Test("the panel is as wide as the geometry says, in both languages and in every state")
    func width() {
        let states: [(String, EditorState)] = [
            ("on", state()), ("off", state(decorated: false)),
            ("unavailable", state(wallpaper: .unavailable)),
            ("loading", state(wallpaper: .fetching(previous: nil))),
            ("reduced", state(image: CGSize(width: 5200, height: 3800), scale: 2)),
            ("shadow cut", state(DecorationStyle(margin: 8, shadow: 80))),
        ]
        for language in Self.languages {
            for (name, each) in states {
                #expect(size(each, language: language).width == Self.width, "\(language) \(name)")
            }
        }
    }

    @Test("a note is a line the panel has when there is something to say, and not before")
    func notesAddHeight() {
        for language in Self.languages {
            let plain = size(state(), language: language).height
            let reduced = size(
                state(image: CGSize(width: 5200, height: 3800), scale: 2), language: language
            ).height
            let cut = size(state(DecorationStyle(margin: 8, shadow: 80)), language: language).height
            #expect(reduced > plain, "\(language): the note of the reduced padding is not there")
            #expect(cut > plain, "\(language): the note of the cut shadow is not there")
            // A padding as large as the shadow reaches, or a shadow of none, has no note.
            let enough = size(
                state(DecorationStyle(margin: 8, shadow: 0)), language: language
            ).height
            #expect(enough == plain, "\(language): there is a note where there is nothing to say")
            let reach = DecorationStyle(margin: 100, shadow: 100)
            #expect(size(state(reach), language: language).height == plain, "\(language)")
            // The note of the reduced padding does not wait for the shadow to be cut: with no
            // shadow there is nothing to cut, and the padding that was reduced is still told.
            let reducedAlone = size(
                state(
                    DecorationStyle(shadow: 0), image: CGSize(width: 5200, height: 3800), scale: 2),
                language: language
            ).height
            #expect(reducedAlone > enough, "\(language): the reduced padding is not told")
        }
    }

    @Test(
        "the wallpaper is a tile with a note when there is one, a line while it is got, a note when it is not to be had"
    )
    func wallpaperStates() {
        for language in Self.languages {
            let ready = size(state(wallpaper: .ready(Self.sample)), language: language).height
            let again = size(
                state(wallpaper: .fetching(previous: Self.sample)), language: language
            ).height
            let loading = size(state(wallpaper: .fetching(previous: nil)), language: language)
                .height
            let gone = size(state(wallpaper: .unavailable), language: language).height
            let never = size(state(wallpaper: .notAsked), language: language).height
            // While it is got again the old tile stays, so the panel does not jump.
            #expect(again == ready, "\(language)")
            #expect(loading < ready && gone < ready, "\(language)")
            #expect(loading < gone, "\(language): a line is shorter than the note")
            #expect(never == gone, "\(language): a wallpaper never asked for is one not to be had")
        }
    }

    @Test("a file that could not be read is a note of a line, and a picture or a reading is none")
    func customImageNote() {
        let picture = PreviewEditor.ownPicture(width: 64, height: 40)
        for language in Self.languages {
            let plain = size(state(), language: language).height
            let failed = size(state(customImageStatus: .failed), language: language).height
            let reading = size(state(customImageStatus: .loading), language: language).height
            let kept = size(state(customImage: picture), language: language).height
            let chosen = size(
                state(DecorationStyle(background: .customImage), customImage: picture),
                language: language
            ).height
            let both = size(
                state(customImage: picture, customImageStatus: .failed), language: language
            ).height
            #expect(failed > plain, "\(language): the note of the file is not there")
            // Nothing is said while the file is read, and the swatch is as large with a picture
            // on it as without.
            #expect(reading == plain, "\(language)")
            #expect(kept == plain && chosen == plain, "\(language)")
            // A picture that was kept does not take the note away.
            #expect(both == failed, "\(language)")
        }
    }

    // MARK: Drawn

    @Test("with the decoration off the controls are dimmed, and the title is not")
    func dimmedWhileOff() throws {
        for language in Self.languages {
            let on = try drawn(state(), language: language)
            let off = try drawn(state(decorated: false), language: language)
            #expect(on.width == off.width && on.height == off.height)
            #expect(on.differences(from: off, in: titleArea) == 0, "\(language): the title changed")
            #expect(
                on.differences(from: off, in: bodyArea) > 1_000,
                "\(language): the controls are not dimmed")
        }
    }

    @Test(
        "the panel is a rectangle with a line along its left edge, which is where it begins over the canvas, in both appearances"
    )
    func lineAlongTheLeftEdge() throws {
        for dark in [false, true] {
            let image = try drawn(state(), dark: dark)
            // Down the whole of the edge, and not only where the controls are not: the line is
            // the edge's, and the next column is the panel's own color.
            var different = 0
            var rows = 0
            for row in stride(from: 4, to: 716, by: 4) {
                let line = image.pixel(column: 0, row: row)
                let inside = image.pixel(column: 3, row: row)
                rows += 1
                if abs(Int(line.red) - Int(inside.red)) >= 8
                    || abs(Int(line.green) - Int(inside.green)) >= 8
                    || abs(Int(line.blue) - Int(inside.blue)) >= 8
                {
                    different += 1
                }
            }
            #expect(different == rows, "dark \(dark): \(different) of \(rows) rows have the line")
            // And only that column: the second one is already what the panel is made of.
            let second = image.pixel(column: 1, row: 360)
            let inside = image.pixel(column: 3, row: 360)
            #expect(abs(Int(second.red) - Int(inside.red)) <= 2, "dark \(dark)")
        }
    }

    @Test("the panel has no line of that kind on its right, where the window is")
    func noLineOnTheRight() throws {
        let image = try drawn(state())
        let last = image.pixel(column: Int(Self.width) - 1, row: 360)
        let inside = image.pixel(column: Int(Self.width) - 4, row: 360)
        #expect(abs(Int(last.red) - Int(inside.red)) <= 2)
    }

    @Test("while Copy or Save is going on the whole panel is dimmed, and the title is not")
    func dimmedWhileBusy() throws {
        let idle = try drawn(state())
        let busy = state()
        busy.beginExport()
        let dimmed = try drawn(busy)
        #expect(idle.differences(from: dimmed, in: titleArea) == 0, "the title changed")
        #expect(idle.differences(from: dimmed, in: bodyArea) > 1_000, "the controls are not dimmed")
    }

    @Test("the ring is on the background that is chosen, and nothing else in the panel changes")
    func ringFollowsTheBackground() throws {
        let white = try drawn(state(DecorationStyle(background: .solid(.white))))
        let indigo = try drawn(state(DecorationStyle(background: .gradient(.indigo))))
        let wallpaper = try drawn(state(DecorationStyle(background: .wallpaper)))
        let whole = CGRect(x: 0, y: 0, width: Self.width, height: 720)
        // A ring is a line of two points and a half round something 50 × 30: some hundreds of
        // pixels, and the two rings of a change are no more than a few thousand.
        for (name, other) in [("indigo", indigo), ("wallpaper", wallpaper)] {
            let changed = white.differences(from: other, in: whole, tolerance: 24)
            #expect(changed > 100, "white to \(name): the ring did not move")
            #expect(changed < 4_000, "white to \(name): more than the rings changed (\(changed))")
        }
        #expect(indigo.differences(from: wallpaper, in: whole, tolerance: 24) > 100)
    }

    @Test("a number that changes is a number that is drawn: the field and the slider move")
    func numbersAreDrawn() throws {
        let narrow = try drawn(state(DecorationStyle(margin: 40)))
        let wide = try drawn(state(DecorationStyle(margin: 140)))
        let whole = CGRect(x: 0, y: 0, width: Self.width, height: 720)
        let changed = narrow.differences(from: wide, in: whole, tolerance: 24)
        #expect(changed > 50, "the margin row did not change")
        #expect(changed < 4_000, "more than the margin row changed (\(changed))")
    }

    // MARK: What is typed in a number field

    @Test(
        "a text is taken as the nearest number inside the range",
        arguments: [
            ("48", 48), (" 48 ", 48), ("0", 0), ("160", 160), ("500", 160), ("-5", 0),
            ("12.4", 12), ("12.5", 13), ("+7", 7), ("1e30", 160),
            ("99999999999999999999", 160),
        ])
    func typedNumbers(text: String, expected: Int) {
        #expect(NumberFieldInput.number(in: text, within: 0...160) == expected)
    }

    @Test(
        "a text that is no number, or no finite one, is none",
        arguments: ["", "  ", "abc", "4 8", "12px", "nan", "inf", "-inf", "٤٨"])
    func notNumbers(text: String) {
        #expect(NumberFieldInput.number(in: text, within: 0...160) == nil)
    }

    @Test("the range is the one that the row has")
    func rangeOfTheRow() {
        #expect(NumberFieldInput.number(in: "40", within: 0...32) == 32)
        #expect(NumberFieldInput.number(in: "7", within: 10...20) == 10)
        #expect(NumberFieldInput.number(in: "15", within: 10...20) == 15)
    }
}
