import AppKit
import Foundation
import Testing
import UniformTypeIdentifiers

@testable import SnapFlare

/// What the open panel is asked for when the user chooses the picture of a custom background
/// (F-005, M10.3, third round): only pictures, one file, starting in the folder of the last one,
/// with the name of its button in the language of the user, and no line of words over the files:
/// the user who is in the panel knows what they are choosing for. The panel itself needs a
/// screen, and is for the L4 steps of F-005; these tests look at what it is asked for.
@Suite("CustomImagePicker")
struct CustomImagePickerTests {
    private let english = Locale(identifier: "en")
    private let chinese = Locale(identifier: "zh-Hans")

    @Test("only pictures can be chosen: the formats of photographs and screenshots, no documents")
    func picturesOnly() {
        let request = CustomImagePanelRequest(folder: nil, locale: english)

        #expect(request.contentTypes == [.image])
        for type in [UTType.png, .jpeg, .heic, .tiff, .gif, .bmp, .webP] {
            #expect(
                request.contentTypes.contains { type.conforms(to: $0) }, "\(type.identifier)")
        }
        for type in [UTType.pdf, .plainText, .zip, .mpeg4Movie, .folder] {
            #expect(
                !request.contentTypes.contains { type.conforms(to: $0) }, "\(type.identifier)")
        }
    }

    @Test("the panel starts in the folder it is given, and where the system puts it with none")
    func startingFolder() {
        let folder = URL(fileURLWithPath: "/tmp/anywhere", isDirectory: true)

        #expect(CustomImagePanelRequest(folder: folder, locale: english).folder == folder)
        #expect(CustomImagePanelRequest(folder: nil, locale: english).folder == nil)
    }

    @Test(
        "the panel is set up for one picture, a file and no folder, with the button and the folder")
    @MainActor
    func setUp() {
        // A panel that is made and never shown: nothing is on the screen, and no folder is looked
        // into.
        _ = NSApplication.shared
        let folder = URL(fileURLWithPath: "/tmp/anywhere", isDirectory: true)
        let request = CustomImagePanelRequest(folder: folder, locale: english)
        let panel = NSOpenPanel()

        request.apply(to: panel)

        #expect(panel.allowedContentTypes == [.image])
        #expect(panel.canChooseFiles)
        #expect(!panel.canChooseDirectories)
        #expect(!panel.allowsMultipleSelection)
        #expect(panel.resolvesAliases)
        #expect(panel.prompt == request.prompt)
        // No line of words over the files.
        #expect(panel.message.isEmpty)
        #expect(panel.directoryURL == folder)
    }

    @Test("with no folder the panel is left to start where the system puts it")
    @MainActor
    func noFolderToStartIn() {
        _ = NSApplication.shared
        let panel = NSOpenPanel()
        let before = panel.directoryURL

        CustomImagePanelRequest(folder: nil, locale: english).apply(to: panel)

        #expect(panel.directoryURL == before)
    }

    @Test("the button is in the language of the user, and the panel has no line of words")
    func words() {
        let inEnglish = CustomImagePanelRequest(folder: nil, locale: english)
        #expect(inEnglish.prompt == "Choose")

        let inChinese = CustomImagePanelRequest(folder: nil, locale: chinese)
        #expect(inChinese.prompt == "选择")
    }

    @Test("two requests for the same folder and language are equal, and for another they are not")
    func equality() {
        let folder = URL(fileURLWithPath: "/tmp/one", isDirectory: true)
        let other = URL(fileURLWithPath: "/tmp/two", isDirectory: true)

        #expect(
            CustomImagePanelRequest(folder: folder, locale: english)
                == CustomImagePanelRequest(folder: folder, locale: english))
        #expect(
            CustomImagePanelRequest(folder: folder, locale: english)
                != CustomImagePanelRequest(folder: other, locale: english))
        #expect(
            CustomImagePanelRequest(folder: folder, locale: english)
                != CustomImagePanelRequest(folder: folder, locale: chinese))
    }
}
