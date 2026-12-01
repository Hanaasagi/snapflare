import Foundation

/// What a session needs of the exporter. The real one is `EditorExporter`; a test passes one that
/// fails when it is told to, since a full clipboard or a picture too large to draw cannot be made
/// to happen to the real one.
@MainActor
protocol EditorExporting {
    var suggestedFileName: String { get }
    var suggestedFolder: URL { get }
    func copy(_ shot: Shot, annotations: [Annotation]) async throws
    func save(_ shot: Shot, annotations: [Annotation], to url: URL) async throws
}

extension EditorExporter: EditorExporting {}

/// What an editor window does when the user copies, saves or closes (F-005): the flows, apart
/// from the window itself. The window and the system are reached through `Hooks`, so a test
/// records the sheets and the alerts instead of showing them.
///
/// Copy and Save are the only ways out with the picture, and both close the window when they
/// have worked. When they have not, the window stays as it was, annotations and all, and the
/// user is told.
///
/// While the automatic mosaic detects (F-103), Copy and Save wait for it, so that what leaves
/// the editor is the picture with the regions on; the controller of the detection lets them go.
@MainActor
final class EditorSession {
    struct Hooks {
        /// Closes the window, without asking.
        var closeWindow: () -> Void
        /// Closes the way the close button does: the window asks first when it has to. ⌘W.
        var performClose: () -> Void
        var showAlert: (CaptureAlert) -> Void
        /// Shows the save panel as a sheet on the window and calls the completion with the file
        /// the user chose, or with nil when the user cancelled.
        var chooseFile:
            (_ suggestedName: String, _ folder: URL, _ completion: @escaping (URL?) -> Void) -> Void
        /// Asks as a sheet whether to throw the annotations away, and calls the completion with
        /// the answer: true to discard them.
        var confirmDiscard: (_ completion: @escaping (_ discard: Bool) -> Void) -> Void
        /// Whether a sheet is on the window now.
        var hasSheet: () -> Bool
        /// Whether an input method is composing in the text view that has the keyboard.
        var isComposing: () -> Bool = { false }
    }

    let state: EditorState
    private let shot: Shot
    private let exporter: any EditorExporting
    private let hooks: Hooks
    private let auto: AutoMosaic?

    /// The copy or the save that is under way, for a test to wait for.
    private(set) var exportTask: Task<Void, Never>?

    init(
        shot: Shot, state: EditorState, exporter: any EditorExporting, hooks: Hooks,
        auto: AutoMosaic? = nil
    ) {
        self.shot = shot
        self.state = state
        self.exporter = exporter
        self.hooks = hooks
        self.auto = auto
        auto?.perform = { [weak self] export in
            switch export {
            case .copy: self?.copy()
            case .save: self?.save()
            }
        }
    }

    /// The keyboard shortcuts of the window, wired to this session.
    var commands: EditorCommands {
        EditorCommands(
            state: state, hasSheet: hooks.hasSheet,
            copy: { [weak self] in self?.copy() },
            save: { [weak self] in self?.save() },
            close: { [weak self] in self?.hooks.performClose() },
            isComposing: hooks.isComposing)
    }

    // MARK: Copy and save

    /// The Copy button: the picture with the annotations goes on the clipboard, and the window
    /// closes. Does nothing while another copy or save is under way, or a sheet is open. A text
    /// that is being typed is part of the picture: the export ends the typing first. While the
    /// automatic mosaic detects, it waits for the regions and goes when they are on.
    func copy() {
        guard !state.isBusy, !hooks.hasSheet() else { return }
        // Before the wait: regions that waited for the typing are on when it is over.
        state.endTextEditing()
        if waitsForDetection(.copy) { return }
        export { exporter, shot, annotations in
            try await exporter.copy(shot, annotations: annotations)
        }
    }

    /// The Save button: asks where, as a sheet, and then writes the picture there as a PNG file
    /// and closes the window. Cancelling the panel changes nothing. A text that is being typed
    /// is over before the panel is asked: the words stay, as they do when the user clicks away.
    /// While the automatic mosaic detects, the panel is asked when the regions are on.
    func save() {
        guard !state.isBusy, !hooks.hasSheet() else { return }
        state.endTextEditing()
        if waitsForDetection(.save) { return }
        hooks.chooseFile(exporter.suggestedFileName, exporter.suggestedFolder) { [weak self] url in
            guard let self, let url, !self.state.isBusy else { return }
            self.export { exporter, shot, annotations in
                try await exporter.save(shot, annotations: annotations, to: url)
            }
        }
    }

    /// Whether the export waits for a detection that is under way, and so is not done now. The
    /// last one asked for is the one that waits.
    private func waitsForDetection(_ export: AutoMosaic.Export) -> Bool {
        auto?.queueIfDetecting(export) ?? false
    }

    /// Runs `work` on the picture as it is now. The editor is busy meanwhile.
    private func export(
        _ work: @escaping @MainActor (any EditorExporting, Shot, [Annotation]) async throws -> Void
    ) {
        state.beginExport()
        let annotations = state.annotations
        exportTask = Task {
            do {
                try await work(exporter, shot, annotations)
                state.endExport()
                hooks.closeWindow()
            } catch {
                state.endExport()
                hooks.showAlert(Self.alert(for: error))
            }
        }
    }

    private static func alert(for error: any Error) -> CaptureAlert {
        switch error {
        case EditorExporter.Failure.renderFailed: .renderFailed
        case let failure as SaveFailure: .editorSaveFailed(failure)
        // A clipboard that refuses the picture, and anything else: the alert of a failed copy.
        default: .captureFailed(error)
        }
    }

    // MARK: Closing

    /// The window is asked to close, by its close button or by ⌘W. Returns whether it may close
    /// now. With annotations that were not copied or saved it asks first, and closes by itself
    /// when the answer is to discard them.
    ///
    /// A copy or a save under way, or a sheet already open, keeps the window as it is. A text
    /// that is being typed is over first, so that the words that were typed are annotations that
    /// can be lost, and an empty one is nothing.
    func windowShouldClose() -> Bool {
        guard !state.isBusy, !hooks.hasSheet() else { return false }
        state.endTextEditing()
        guard state.hasAnnotations else { return true }
        hooks.confirmDiscard { [weak self] discard in
            if discard { self?.hooks.closeWindow() }
        }
        return false
    }
}
