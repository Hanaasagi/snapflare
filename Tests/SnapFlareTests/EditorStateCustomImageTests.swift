import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

/// The picture of the user's own as the background of the decoration, to the state of the editor
/// (F-005, M10.3, third round): what a press on the swatch asks, what becomes of the file the
/// user chose, what is kept for the windows that open next and what is not. The file is never
/// read here: a stand-in answers when the test says.
@MainActor
@Suite("EditorState custom image")
struct EditorStateCustomImageTests {
    /// The file that is chosen. Nothing opens it: the reader of these tests is a stand-in.
    private let file = URL(fileURLWithPath: "/tmp/pictures/dusk.jpg")

    /// A reader of files that answers when the test says: each request waits for `answer`.
    @MainActor
    private final class Door {
        private var waiting: [CheckedContinuation<CGImage?, Never>] = []
        private(set) var asked: [URL] = []

        var load: CustomImageLoad {
            { [self] url in
                asked.append(url)
                return await withCheckedContinuation { waiting.append($0) }
            }
        }

        /// Lets request number `index`, counted from 0, have `image`.
        func answer(_ index: Int, with image: CGImage?) {
            waiting[index].resume(returning: image)
        }
    }

    private func makeState(
        memory: EditorStyleMemory? = nil, door: Door? = nil, customImage: CGImage? = nil
    ) -> EditorState {
        EditorState(
            imageSize: CGSize(width: 400, height: 300), viewport: CGSize(width: 800, height: 600),
            memory: memory, customImage: customImage,
            customImageLoad: door?.load ?? Self.noPicture)
    }

    /// A reader that finds no picture in any file.
    private static let noPicture: CustomImageLoad = { _ in nil }

    private func image(_ red: CGFloat = 1) -> CGImage {
        TestImages.flat(width: 8, height: 8, red: red, green: 0, blue: 0)
    }

    /// Lets what is waiting on the main actor run.
    private func settle() async {
        for _ in 0..<10 { await Task.yield() }
    }

    /// Chooses `file` in `state` and lets `picture` be what is read from it.
    private func choose(_ state: EditorState, door: Door, picture: CGImage?, index: Int = 0) async {
        state.chooseCustomImage(at: file)
        await settle()
        door.answer(index, with: picture)
        await settle()
    }

    // MARK: At first

    @Test("a window has no picture of the user's own at first, and a press on the swatch asks")
    func atFirst() {
        let state = makeState()

        #expect(state.customImage == nil)
        #expect(state.customImageStatus == .idle)
        #expect(state.customImageFolder == nil)
        #expect(state.pressCustomBackground())
        // Nothing was chosen by asking.
        #expect(state.decorationStyle == .standard)
        #expect(state.customImageStatus == .idle)
    }

    // MARK: Choosing a file

    @Test("a file that is a picture is kept, and is the background, in the canvas and the export")
    func chosenFileIsTheBackground() async {
        let door = Door()
        let state = makeState(door: door)
        let picture = image()
        state.setDecorated(true)

        state.chooseCustomImage(at: file)
        #expect(state.customImageStatus == .loading)
        #expect(state.customImage == nil)
        await settle()
        #expect(door.asked == [file])
        door.answer(0, with: picture)
        await settle()

        #expect(state.customImageStatus == .idle)
        #expect(state.customImage === picture)
        #expect(state.decorationStyle.background == .customImage)
        #expect(state.shownDecoration?.customImage === picture)
        #expect(state.shownDecoration?.background == .customImage)
        #expect(state.exportDecoration?.customImage === picture)
        #expect(state.exportDecoration?.background == .customImage)
    }

    @Test("choosing a picture changes nothing in the frame, the history or the edits")
    func onlyAStyle() async {
        let door = Door()
        let state = makeState(door: door)
        state.setDecorated(true)
        let frame = state.frame
        let size = state.outputPixelSize

        await choose(state, door: door, picture: image())

        #expect(state.frame == frame)
        #expect(state.outputPixelSize == size)
        #expect(!state.canUndo)
        #expect(!state.hasEdits)
        #expect(state.decorationStyle.customColor == nil)
    }

    @Test("a picture chosen while the decoration is off is kept, and is not drawn")
    func chosenWhileOff() async {
        let door = Door()
        let state = makeState(door: door)
        let picture = image()

        await choose(state, door: door, picture: picture)

        #expect(state.customImage === picture)
        #expect(state.decorationStyle.background == .customImage)
        #expect(state.shownDecoration == nil)
        #expect(state.exportDecoration == nil)
        state.setDecorated(true)
        #expect(state.shownDecoration?.customImage === picture)
    }

    @Test("a second file replaces the first, and is the one that stays")
    func secondFileReplacesTheFirst() async {
        let door = Door()
        let state = makeState(door: door)
        let first = image(1)
        let second = image(0.5)
        await choose(state, door: door, picture: first)

        await choose(state, door: door, picture: second, index: 1)

        #expect(state.customImage === second)
        #expect(state.decorationStyle.background == .customImage)
    }

    @Test("the swatch takes no press while the file is being read")
    func pressWhileReading() async {
        let door = Door()
        let state = makeState(door: door)
        state.setDecorationBackground(.solid(.green))

        state.chooseCustomImage(at: file)
        #expect(!state.pressCustomBackground())
        #expect(state.decorationStyle.background == .solid(.green))
        #expect(state.customImageStatus == .loading)

        await settle()
        door.answer(0, with: image())
        await settle()
        #expect(state.decorationStyle.background == .customImage)
    }

    // MARK: A file that is not a picture

    @Test("a file that is not a picture is said so, and nothing else changes")
    func notAPicture() async {
        let door = Door()
        let state = makeState(door: door)
        state.setDecorationBackground(.solid(.green))

        await choose(state, door: door, picture: nil)

        #expect(state.customImageStatus == .failed)
        #expect(state.customImage == nil)
        #expect(state.decorationStyle.background == .solid(.green))
        // A press goes on to ask again, and the note is gone: the user has moved on.
        #expect(state.pressCustomBackground())
        #expect(state.customImageStatus == .idle)
    }

    @Test("a file that is not a picture leaves the picture that there was, and the background")
    func notAPictureKeepsThePicture() async {
        let door = Door()
        let state = makeState(door: door)
        let before = image()
        await choose(state, door: door, picture: before)
        state.setDecorationBackground(.solid(.green))

        await choose(state, door: door, picture: nil, index: 1)

        #expect(state.customImageStatus == .failed)
        #expect(state.customImage === before)
        #expect(state.decorationStyle.background == .solid(.green))
        // The press brings the picture that there was back, without asking, and ends the note.
        #expect(!state.pressCustomBackground())
        #expect(state.customImageStatus == .idle)
        #expect(state.decorationStyle.background == .customImage)
        #expect(state.customImage === before)
    }

    @Test("a picture that is chosen after a file that was not one ends the note")
    func pictureAfterAFailure() async {
        let door = Door()
        let state = makeState(door: door)
        await choose(state, door: door, picture: nil)
        #expect(state.customImageStatus == .failed)

        let picture = image()
        await choose(state, door: door, picture: picture, index: 1)

        #expect(state.customImageStatus == .idle)
        #expect(state.customImage === picture)
    }

    @Test("choosing a file ends the note of the last one at once, while the new one is read")
    func choosingEndsTheNote() async {
        let door = Door()
        let state = makeState(door: door)
        await choose(state, door: door, picture: nil)
        #expect(state.customImageStatus == .failed)

        state.chooseCustomImage(at: file)

        #expect(state.customImageStatus == .loading)
        await settle()
        door.answer(1, with: image())
        await settle()
        #expect(state.customImageStatus == .idle)
    }

    @Test("a choice of another background, or the button of the panel, ends the note")
    func movingOnEndsTheNote() async {
        let door = Door()
        let state = makeState(door: door)
        await choose(state, door: door, picture: nil)
        #expect(state.customImageStatus == .failed)

        state.setDecorationBackground(.gradient(.rose))

        #expect(state.customImageStatus == .idle)
        #expect(state.decorationStyle.background == .gradient(.rose))

        await choose(state, door: door, picture: nil, index: 1)
        #expect(state.customImageStatus == .failed)

        state.resetDecoration()

        #expect(state.customImageStatus == .idle)
        #expect(state.decorationStyle == .standard)
    }

    @Test("the note stays while Copy or Save is on: nothing of the panel changes then")
    func busyKeepsTheNote() async {
        let door = Door()
        let state = makeState(door: door)
        await choose(state, door: door, picture: nil)
        state.beginExport()

        state.setDecorationBackground(.gradient(.rose))
        state.resetDecoration()

        #expect(state.customImageStatus == .failed)
        state.endExport()
    }

    // MARK: Two requests

    @Test("of two files the later is the one that counts, whichever answers first")
    func laterFileWins() async {
        for earlierAnswersFirst in [true, false] {
            let door = Door()
            let state = makeState(door: door)
            let earlier = image(1)
            let later = image(0.5)
            state.chooseCustomImage(at: file)
            await settle()
            state.chooseCustomImage(at: file)
            await settle()

            if earlierAnswersFirst {
                door.answer(0, with: earlier)
                await settle()
                // The earlier answer is of no use, and the later is still on its way.
                #expect(state.customImage == nil)
                #expect(state.customImageStatus == .loading)
                door.answer(1, with: later)
            } else {
                door.answer(1, with: later)
                await settle()
                door.answer(0, with: earlier)
            }
            await settle()

            #expect(state.customImage === later, "earlier first: \(earlierAnswersFirst)")
            #expect(state.customImageStatus == .idle)
        }
    }

    @Test("an earlier file that is not a picture does not take back the later one that is")
    func lateFailure() async {
        let door = Door()
        let state = makeState(door: door)
        let later = image()
        state.chooseCustomImage(at: file)
        await settle()
        state.chooseCustomImage(at: file)
        await settle()
        door.answer(1, with: later)
        await settle()

        door.answer(0, with: nil)
        await settle()

        #expect(state.customImage === later)
        #expect(state.customImageStatus == .idle)
    }

    // MARK: A press on the swatch

    @Test("with a picture, the first press brings it back and the next asks for another")
    func pressBringsItBack() {
        let state = makeState(customImage: image())

        // A picture, and another background: the press is not for asking.
        #expect(!state.pressCustomBackground())
        #expect(state.decorationStyle.background == .customImage)
        // It is the background now, and the press is for changing the picture.
        #expect(state.pressCustomBackground())
        #expect(state.decorationStyle.background == .customImage)

        state.setDecorationBackground(.transparent)
        #expect(!state.pressCustomBackground())
        #expect(state.decorationStyle.background == .customImage)
    }

    @Test("nothing about the swatch changes while Copy or Save is on, and a picture waits")
    func busy() async {
        let door = Door()
        let state = makeState(door: door)
        let picture = image()
        state.setDecorationBackground(.solid(.green))
        state.beginExport()

        #expect(!state.pressCustomBackground())
        #expect(state.decorationStyle.background == .solid(.green))

        // A picture that is read meanwhile is kept, and is not made the background.
        state.chooseCustomImage(at: file)
        await settle()
        door.answer(0, with: picture)
        await settle()
        #expect(state.customImage === picture)
        #expect(state.decorationStyle.background == .solid(.green))

        state.endExport()
        #expect(!state.pressCustomBackground())
        #expect(state.decorationStyle.background == .customImage)
    }

    @Test("the button of the panel brings the style back, and keeps the picture for the swatch")
    func resetKeepsThePicture() {
        let picture = image()
        let state = makeState(customImage: picture)
        state.setDecorated(true)
        state.setDecorationBackground(.customImage)
        state.setDecorationMargin(10)
        state.setDecorationShadow(99)

        state.resetDecoration()

        #expect(state.decorationStyle == .standard)
        #expect(state.customImage === picture)
        #expect(state.isDecorated)
        #expect(!state.pressCustomBackground())
        #expect(state.decorationStyle.background == .customImage)
    }

    // MARK: What the windows share

    @Test("a window that opens after another has the picture, and the background that is it")
    func nextWindowHasThePicture() async throws {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        let door = Door()
        let first = makeState(memory: memory, door: door)
        let picture = image()
        await choose(first, door: door, picture: picture)

        let second = makeState(memory: memory)

        #expect(memory.customImage === picture)
        #expect(second.customImage === picture)
        #expect(second.decorationStyle.background == .customImage)
        second.setDecorated(true)
        #expect(second.shownDecoration?.customImage === picture)
        #expect(second.shownDecoration?.background == .customImage)
        // The picture is not what the style stores: only the choice is.
        let stored = temporary.defaults.dictionary(forKey: EditorStyleMemory.decorationKey)
        #expect(stored?["background"] as? String == "customImage")
        #expect(stored?.count == 4)
    }

    @Test("a window of another launch has no picture, and the background is the standard one")
    func nextLaunchHasNoPicture() async {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let door = Door()
        let before = EditorStyleMemory(defaults: temporary.defaults)
        let first = makeState(memory: before, door: door)
        first.setDecorationMargin(30)
        await choose(first, door: door, picture: image())
        #expect(first.decorationStyle.background == .customImage)

        // A new launch: the same preferences, and a memory that has not been given a picture.
        let after = EditorStyleMemory(defaults: temporary.defaults)
        let second = makeState(memory: after)

        #expect(after.customImage == nil)
        #expect(second.customImage == nil)
        #expect(second.decorationStyle.background == DecorationStyle.standard.background)
        // What else was remembered is kept, and the swatch asks for a picture.
        #expect(second.decorationStyle.margin == 30)
        second.setDecorated(true)
        #expect(second.shownDecoration?.background == .standard)
        #expect(second.pressCustomBackground())
    }

    @Test("the picture is written nowhere: the preferences have no key that holds it")
    func nothingIsWritten() async {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        let door = Door()
        let state = makeState(memory: memory, door: door)

        await choose(state, door: door, picture: image())

        let keys = Set(temporary.defaults.dictionaryRepresentation().keys)
            .filter { $0.hasPrefix("editor.") }
        #expect(keys == [EditorStyleMemory.decorationKey, EditorStyleMemory.customImageFolderKey])
        let stored = temporary.defaults.dictionary(forKey: EditorStyleMemory.decorationKey) ?? [:]
        #expect(Set(stored.keys) == ["background", "margin", "cornerRadius", "shadow"])
    }

    @Test("a picture that a window is given is the one it has, whatever the memory kept")
    func givenPictureWins() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        memory.customImage = image(0.5)
        let given = image(1)

        let state = makeState(memory: memory, customImage: given)

        #expect(state.customImage === given)
    }

    // MARK: The folder

    @Test("the folder of the file is remembered when it is chosen, before and whatever it holds")
    func folderIsRemembered() async {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        let door = Door()
        let state = makeState(memory: memory, door: door)
        let folder = URL(fileURLWithPath: "/tmp/pictures", isDirectory: true)
        #expect(state.customImageFolder == nil)

        state.chooseCustomImage(at: file)
        // At once, while the file is still being read.
        #expect(state.customImageFolder == folder)
        #expect(memory.customImageFolder() == folder)

        // And still when the file is not a picture.
        await settle()
        door.answer(0, with: nil)
        await settle()
        #expect(state.customImageStatus == .failed)
        #expect(state.customImageFolder == folder)
        // A launch that follows has it from the preferences.
        #expect(EditorStyleMemory(defaults: temporary.defaults).customImageFolder() == folder)
        #expect(
            makeState(memory: EditorStyleMemory(defaults: temporary.defaults)).customImageFolder
                == folder)
    }

    @Test("the folder is the one of the last file chosen")
    func folderIsTheLastOne() async {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let memory = EditorStyleMemory(defaults: temporary.defaults)
        let state = makeState(memory: memory)

        state.chooseCustomImage(at: URL(fileURLWithPath: "/tmp/one/a.png"))
        state.chooseCustomImage(at: URL(fileURLWithPath: "/tmp/two/b.png"))

        #expect(state.customImageFolder == URL(fileURLWithPath: "/tmp/two", isDirectory: true))
    }

    @Test("a window with no memory remembers no folder, and still reads the file")
    func noMemory() async {
        let door = Door()
        let state = makeState(door: door)
        let picture = image()

        await choose(state, door: door, picture: picture)

        #expect(state.customImageFolder == nil)
        #expect(state.customImage === picture)
    }
}
