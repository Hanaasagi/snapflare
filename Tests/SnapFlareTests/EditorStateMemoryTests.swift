import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

/// What the editor window remembers of how the tools draw and how the picture is decorated
/// (F-005, M10.3): read once when the window opens, written when the user changes it, and only for
/// what changed. Every test has a `UserDefaults` suite of its own.
@MainActor
@Suite("EditorStateMemory")
struct EditorStateMemoryTests {
    private let size = CGSize(width: 400, height: 300)

    private func window(_ temporary: TemporaryDefaults) -> EditorState {
        EditorState(
            imageSize: size, viewport: CGSize(width: 800, height: 600),
            memory: EditorStyleMemory(defaults: temporary.defaults))
    }

    private func drag(_ state: EditorState, from start: CGPoint, to end: CGPoint) {
        state.pointerDown(at: start)
        state.pointerDragged(to: end, constrained: false)
        state.pointerUp(at: end, constrained: false)
    }

    /// Whether anything of the editor's styles is stored in the suite.
    private func storedKeys(_ temporary: TemporaryDefaults) -> [String] {
        temporary.defaults.dictionaryRepresentation().keys.filter {
            $0.hasPrefix("editor.")
        }.sorted()
    }

    // MARK: Tools

    @Test("a first window draws with the factory styles, and writes nothing")
    func firstWindow() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let state = window(temporary)
        for kind in AnnotationKind.allCases {
            #expect(state.toolStyle(of: kind) == kind.standardStyle, "\(kind)")
        }
        #expect(state.decorationStyle == .standard)
        #expect(storedKeys(temporary).isEmpty)
    }

    @Test(
        "what a tool was changed to is what the next window draws with, for the tool and not another"
    )
    func nextWindow() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let first = window(temporary)
        first.selectTool(.rectangle)
        first.setColor(.blue)
        first.setWidth(.thick)
        first.setFilled(true)

        let second = window(temporary)
        #expect(
            second.toolStyle(of: .rectangle)
                == AnnotationStyle(color: .blue, width: .thick, isFilled: true))
        #expect(second.toolStyle(of: .ellipse) == AnnotationStyle())
        #expect(second.toolStyle(of: .arrow) == AnnotationStyle())
    }

    // MARK: The tool of the last choice

    @Test("a first window opens with the arrow, and choosing nothing writes nothing")
    func firstWindowTool() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let state = window(temporary)
        #expect(state.tool == .arrow)
        #expect(storedKeys(temporary).isEmpty)
    }

    @Test("the tool that was chosen is the tool the next window opens with, and its layer is out")
    func nextWindowTool() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let first = window(temporary)
        first.selectTool(.spotlight)

        let second = window(temporary)
        #expect(second.tool == .spotlight)
        #expect(second.attributes == .controls(kind: .spotlight, style: AnnotationStyle()))
        #expect(second.isAttributeLayerShown)
        #expect(second.annotations.isEmpty)
        // The window that chose it has it, and the choice is not undone by opening another.
        #expect(first.tool == .spotlight)
    }

    @Test("a click on a tool in the bar is a choice too, and the last one is the one that stays")
    func pressedToolIsRemembered() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let first = window(temporary)
        first.pressTool(.text)
        first.pressTool(.mosaic)
        // The same tool again puts its layer away, which is not a choice of a tool.
        first.pressTool(.mosaic)

        #expect(window(temporary).tool == .mosaic)
    }

    @Test("every tool that the user can choose comes back, the select tool too")
    func everyToolIsRemembered() {
        for tool in EditorTool.allCases where tool != .crop && tool != .watermark {
            let temporary = TemporaryDefaults()
            defer { temporary.remove() }
            let first = window(temporary)
            first.selectTool(tool)
            #expect(window(temporary).tool == tool, "\(tool)")
        }
    }

    @Test("the crop is not a tool to start a window with: the tool from before it is remembered")
    func cropIsNotRemembered() {
        for end in [EditorState.applyCrop, EditorState.cancelCrop] {
            let temporary = TemporaryDefaults()
            defer { temporary.remove() }
            let first = window(temporary)
            first.selectTool(.pen)
            first.selectTool(.crop)
            // A window that is left with the crop tool on, or opened now, has the pen.
            #expect(window(temporary).tool == .pen)

            end(first)()
            #expect(first.tool == .pen)
            #expect(window(temporary).tool == .pen)
        }
    }

    @Test("a tool that a paste puts on is not a choice of the user, and is not remembered")
    func pasteIsNotAChoice() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let first = window(temporary)
        first.selectTool(.rectangle)
        drag(first, from: CGPoint(x: 50, y: 50), to: CGPoint(x: 150, y: 120))
        first.copySelection()
        first.paste()
        #expect(first.tool == .select)

        #expect(window(temporary).tool == .rectangle)
    }

    @Test("a window with no memory opens with the arrow, and remembers nothing")
    func noMemoryTool() {
        let state = EditorState(imageSize: size, viewport: CGSize(width: 800, height: 600))
        #expect(state.tool == .arrow)
        state.selectTool(.pen)
        #expect(
            EditorState(imageSize: size, viewport: CGSize(width: 800, height: 600)).tool == .arrow)
    }

    @Test("a tool that is stored wrong opens as the arrow, and the window can choose again")
    func wrongToolStored() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set("lasso", forKey: EditorStyleMemory.lastToolKey)
        let state = window(temporary)
        #expect(state.tool == .arrow)
        state.selectTool(.line)
        #expect(window(temporary).tool == .line)
    }

    @Test("each tool has its own style: the text size, the mosaic, the spotlight")
    func eachTool() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let first = window(temporary)
        first.selectTool(.text)
        first.setTextSize(.pt48)
        first.setColor(.green)
        first.selectTool(.mosaic)
        first.setEffect(.blur)
        first.setStrength(.strong)
        first.setWidth(.thick)
        first.selectTool(.spotlight)
        first.setDim(.strong)

        let second = window(temporary)
        #expect(second.toolStyle(of: .text).textSize == .pt48)
        #expect(second.toolStyle(of: .text).color == .green)
        #expect(second.toolStyle(of: .mosaic).effect == .blur)
        #expect(second.toolStyle(of: .mosaic).strength == .strong)
        #expect(second.toolStyle(of: .mosaic).width == .thick)
        #expect(second.toolStyle(of: .spotlight).dim == .strong)
        #expect(second.toolStyle(of: .pen) == AnnotationStyle())
    }

    @Test("a change made to the annotation that is selected is remembered for its tool too")
    func selectedAnnotation() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let first = window(temporary)
        first.selectTool(.rectangle)
        drag(first, from: CGPoint(x: 10, y: 10), to: CGPoint(x: 80, y: 80))
        #expect(first.selectedAnnotation != nil)
        first.setColor(.purple)

        #expect(window(temporary).toolStyle(of: .rectangle).color == .purple)
    }

    @Test(
        "only the tool that was changed is written: a window that is open does not overwrite another's"
    )
    func onlyWhatChanged() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let early = window(temporary)
        let late = window(temporary)
        late.selectTool(.pen)
        late.setColor(.orange)
        early.selectTool(.arrow)
        early.setColor(.green)

        let third = window(temporary)
        #expect(third.toolStyle(of: .pen).color == .orange)
        #expect(third.toolStyle(of: .arrow).color == .green)
        // The tool that was chosen is written as well: the pen of the window that chose it. The
        // other window had the arrow on already, and a click on a tool that is on is no choice.
        #expect(
            storedKeys(temporary) == ["editor.lastTool", "editor.style.arrow", "editor.style.pen"])
        #expect(third.tool == .pen)
    }

    @Test("a change to what the tool already had writes nothing")
    func sameValue() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let state = window(temporary)
        state.selectTool(.arrow)
        state.setColor(.red)
        state.setWidth(.medium)
        #expect(storedKeys(temporary).isEmpty)
    }

    @Test("the styles are read once: a window does not follow what another one writes")
    func readOnce() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let open = window(temporary)
        let other = window(temporary)
        other.selectTool(.line)
        other.setColor(.yellow)
        #expect(open.toolStyle(of: .line).color == .red)
        #expect(window(temporary).toolStyle(of: .line).color == .yellow)
    }

    @Test("the spotlights that are on the picture decide the dim, whatever was remembered")
    func spotlightDimOfThePicture() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let state = window(temporary)
        state.selectTool(.spotlight)
        state.setDim(.weak)
        drag(state, from: CGPoint(x: 20, y: 20), to: CGPoint(x: 120, y: 90))
        #expect(state.annotations.first?.style.dim == .weak)

        // Another window remembers another dim; this picture has one.
        let other = window(temporary)
        other.selectTool(.spotlight)
        other.setDim(.strong)
        #expect(state.toolStyle(of: .spotlight).dim == .weak)
        #expect(window(temporary).toolStyle(of: .spotlight).dim == .strong)
    }

    @Test("there is no way back to the factory styles: whatever is chosen is what is remembered")
    func noReset() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let first = window(temporary)
        first.selectTool(.ellipse)
        first.setColor(.blue)
        first.setColor(.red)
        // Red is the factory color, and it is what was chosen, so it is what is stored.
        #expect(window(temporary).toolStyle(of: .ellipse).color == .red)
        #expect(storedKeys(temporary).contains("editor.style.ellipse"))
    }

    @Test("a window without a memory remembers nothing, and keeps what it changed to itself")
    func withoutMemory() {
        let state = EditorState(imageSize: size, viewport: CGSize(width: 800, height: 600))
        state.selectTool(.arrow)
        state.setColor(.blue)
        #expect(state.toolStyle(of: .arrow).color == .blue)
        let other = EditorState(imageSize: size, viewport: CGSize(width: 800, height: 600))
        #expect(other.toolStyle(of: .arrow).color == .red)
    }

    @Test("a stored style that cannot be read is the factory one, a field at a time")
    func damagedStyle() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set(
            ["color": "blue", "width": "enormous", "filled": "yes"],
            forKey: EditorStyleMemory.key(for: .rectangle))
        let state = window(temporary)
        let style = state.toolStyle(of: .rectangle)
        #expect(style.color == .blue)
        #expect(style.width == AnnotationStyle().width)
        #expect(style.isFilled == AnnotationStyle().isFilled)
    }

    // MARK: Decoration

    @Test("the style of the decoration is what the next window has, and the decoration is off")
    func decorationNextWindow() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let first = window(temporary)
        first.setDecorated(true)
        first.setDecorationBackground(.solid(.charcoal))
        first.setDecorationMargin(96)
        first.setDecorationCornerRadius(20)
        first.setDecorationShadow(10)

        let second = window(temporary)
        #expect(
            second.decorationStyle
                == DecorationStyle(
                    background: .solid(.charcoal), margin: 96, cornerRadius: 20, shadow: 10))
        #expect(!second.isDecorated)
        #expect(!second.isDecorationPanelOpen)
        #expect(second.frame == second.picture)
        #expect(second.exportDecoration == nil)
    }

    @Test("the switch is not remembered, and nothing of it is stored")
    func switchIsNotRemembered() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let state = window(temporary)
        state.setDecorated(true)
        #expect(storedKeys(temporary).isEmpty)
        state.setDecorationMargin(10)
        #expect(storedKeys(temporary) == [EditorStyleMemory.decorationKey])
        let stored = temporary.defaults.dictionary(forKey: EditorStyleMemory.decorationKey) ?? [:]
        #expect(Set(stored.keys) == ["background", "margin", "cornerRadius", "shadow"])
    }

    @Test("the style is written when it changes, and not when it is set to what it was")
    func writtenOnChange() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let state = window(temporary)
        state.setDecorationMargin(48)
        state.setDecorationBackground(.standard)
        #expect(storedKeys(temporary).isEmpty)
        state.setDecorationShadow(41)
        #expect(window(temporary).decorationStyle.shadow == 41)
    }

    @Test("the button that brings the style back is remembered too: it is a choice like any other")
    func resetIsRemembered() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let first = window(temporary)
        first.setDecorationMargin(100)
        first.setDecorationBackground(.transparent)
        first.resetDecoration()
        #expect(window(temporary).decorationStyle == .standard)
    }

    @Test("a color of the user's own is remembered, and so is the swatch that keeps it")
    func customColorNextWindow() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let plum = DecorationColor(120, 40, 140)
        let first = window(temporary)
        first.setDecorationBackground(.custom(plum))
        first.setDecorationBackground(.solid(.green))

        let second = window(temporary)
        #expect(second.decorationStyle.background == .solid(.green))
        #expect(second.decorationStyle.customColor == plum)
        // The color comes back as the background when it is chosen, and that is remembered too.
        // PARKED (custom color entry): a press on the swatch did it, without asking for the
        // color, and `pressCustomColorBackground()` is commented out.
        second.setDecorationBackground(.custom(plum))
        #expect(second.decorationStyle.background == .custom(plum))
        #expect(window(temporary).decorationStyle.background == .custom(plum))
        let stored = temporary.defaults.dictionary(forKey: EditorStyleMemory.decorationKey) ?? [:]
        #expect(
            Set(stored.keys) == ["background", "margin", "cornerRadius", "shadow", "customColor"])
    }

    @Test("the button that brings the style back is remembered, with the color it does not take")
    func resetRemembersTheColor() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let plum = DecorationColor(120, 40, 140)
        let first = window(temporary)
        first.setDecorationBackground(.custom(plum))
        first.setDecorationMargin(100)
        first.resetDecoration()

        let second = window(temporary)
        #expect(second.decorationStyle.background == DecorationStyle.standard.background)
        #expect(second.decorationStyle.margin == DecorationStyle.standardMargin)
        #expect(second.decorationStyle.customColor == plum)
    }

    @Test("the wallpaper as a background is remembered by name, and the picture of it never")
    func wallpaperIsRememberedByName() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let picture = TestImages.flat(width: 4, height: 4, red: 1, green: 0, blue: 0)
        let first = EditorState(
            imageSize: size, viewport: CGSize(width: 800, height: 600),
            memory: EditorStyleMemory(defaults: temporary.defaults), wallpaper: .ready(picture))
        first.setDecorated(true)
        first.setDecorationBackground(.wallpaper)

        let stored = temporary.defaults.dictionary(forKey: EditorStyleMemory.decorationKey) ?? [:]
        #expect(stored["background"] as? String == "wallpaper")
        // The four fields of the style, and nothing that is the picture.
        #expect(stored.count == 4)
        let second = window(temporary)
        #expect(second.decorationStyle.background == .wallpaper)
        #expect(second.wallpaper == .notAsked)
        // No wallpaper yet, so the standard gradient is what a decoration has until it comes.
        second.setDecorated(true)
        #expect(second.exportDecoration?.background == .standard)
    }

    @Test(
        "a stored decoration with a number out of its range has the standard number, and the rest"
    )
    func damagedDecoration() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        temporary.defaults.set(
            ["background": "solid.blue", "margin": 9_999, "cornerRadius": 5, "shadow": "lots"],
            forKey: EditorStyleMemory.decorationKey)
        let style = window(temporary).decorationStyle
        #expect(style.background == .solid(.blue))
        #expect(style.margin == DecorationStyle.standardMargin)
        #expect(style.cornerRadius == 5)
        #expect(style.shadow == DecorationStyle.standardShadow)
    }
}
