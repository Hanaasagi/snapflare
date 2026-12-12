import AppKit
import UniformTypeIdentifiers

/// Where the user picks the picture of a custom background (F-005, M10.3, third round), as far as
/// the editor goes: the open panel of the system, behind a protocol so that a test puts a stand-in
/// where the panel would be shown on the screen.
@MainActor
protocol CustomImagePicking: AnyObject {
    /// Whether this picker has the open panel on the screen. The user is in the middle of a
    /// choice there, which the panel of the decoration going away would leave in the air.
    var isShowing: Bool { get }

    /// Shows the open panel, as a sheet of `window` when there is one, starting in `folder` when
    /// there is one, and where the system puts it when there is not. `onPick` is told, once, which
    /// file the user chose; it is not told when they cancel. Asked again while the panel is on the
    /// screen, the picker brings it to the front and keeps the first `onPick`.
    func show(startingIn folder: URL?, over window: NSWindow?, onPick: @escaping (URL) -> Void)

    /// Lets go of the panel, and closes it as if the user had cancelled, if this picker has it.
    func dismiss()
}

/// What the open panel is asked for, as plain data that a test can look at without a panel: only
/// pictures, one file and no folder, starting where the last picture was chosen from, with the
/// words of the language of the user.
struct CustomImagePanelRequest: Equatable {
    /// Where the panel starts; nil for where the system puts it.
    let folder: URL?
    /// What can be chosen: anything that is a picture to the system.
    let contentTypes: [UTType]
    /// The line the panel shows over the files.
    let message: String
    /// The name of the button that chooses the file.
    let prompt: String

    init(folder: URL?, locale: Locale = .current) {
        self.folder = folder
        contentTypes = [.image]
        message = RecentsText.string("editor.decorate.customImage.panel.message", locale: locale)
        prompt = RecentsText.string("editor.decorate.customImage.panel.prompt", locale: locale)
    }

    /// Sets `panel` up to ask for it.
    @MainActor
    func apply(to panel: NSOpenPanel) {
        panel.allowedContentTypes = contentTypes
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.resolvesAliases = true
        panel.message = message
        panel.prompt = prompt
        if let folder { panel.directoryURL = folder }
    }
}

/// The open panel of the system, taken for one editor window at a time: a sheet of the window, so
/// that the panel of the decoration and the canvas under it wait for the answer.
///
/// It is a thin layer on `NSOpenPanel`, and needs a screen to be tried on, so the L4 steps of
/// F-005 cover it; what is asked of the panel is `CustomImagePanelRequest`'s, and what is done
/// with the file is the editor's, and tested there.
@MainActor
final class SystemImagePicker: NSObject, CustomImagePicking {
    /// The panel that is on the screen, nil when there is none.
    private var panel: NSOpenPanel?

    var isShowing: Bool { panel != nil }

    func show(startingIn folder: URL?, over window: NSWindow?, onPick: @escaping (URL) -> Void) {
        if let panel {
            panel.makeKeyAndOrderFront(nil)
            return
        }
        let panel = NSOpenPanel()
        CustomImagePanelRequest(folder: folder).apply(to: panel)
        self.panel = panel
        let finished: @MainActor (NSApplication.ModalResponse) -> Void = {
            [weak self, weak panel] response in
            // The panel that was let go of is not this picker's any more: its answer is not told.
            guard let self, let panel, self.panel === panel else { return }
            self.panel = nil
            if response == .OK, let url = panel.url { onPick(url) }
        }
        if let window {
            panel.beginSheetModal(for: window, completionHandler: finished)
        } else {
            panel.begin(completionHandler: finished)
        }
    }

    func dismiss() {
        guard let panel else { return }
        self.panel = nil
        panel.cancel(nil)
    }
}
