import AppKit

/// The text input of a text annotation that is being typed (F-005, ADR-021): a plain text view
/// that sits on the canvas, over the box of the text, and has the words drawn as they are in the
/// picture.
///
/// It is transparent and has no frame of its own, so what the user sees is the words in the place
/// where they will stay. It is set up with the same TextKit 1 stack that `TextLayout` measures and
/// draws with, and the same room round the words, so the screen and the exported picture agree on
/// where each word is. The words are plain text, whatever is pasted, and nothing the system
/// offers to correct, complete or replace is on.
///
/// The view tells the editor what changes, and the editor tells it where to be and how to look;
/// it does not know about annotations, the canvas or the window.
@MainActor
final class EditorTextView: NSTextView {
    /// The editing keys of ⌘ that the view takes by itself.
    enum Shortcut: Equatable {
        case undo
        case redo
        case cut
        case copy
        case paste
        case selectAll
    }

    /// Said after every change of the words, with all of them: typed, pasted, cut, undone or
    /// done again.
    var onTextChange: (@MainActor (String) -> Void)?
    /// Said when Esc is pressed outside of a composition. The view itself does nothing with it.
    var onEscape: (@MainActor () -> Void)?

    /// What the typed words are undone and done again with. Each view has its own, because the
    /// history of one text is of no use to the next, and the window's would be shared by all.
    private let history = UndoManager()
    private var look: AnnotationStyle

    /// The language the accessibility label speaks. Defaults to the app language; a test pins a
    /// locale of its own, as the other event views do (F-025).
    var locale: Locale = LanguageStore.shared.snapshot.uiLocale {
        didSet { updateAccessibilityLabel() }
    }

    init(text: String, style: AnnotationStyle) {
        look = style
        let storage = NSTextStorage(string: text)
        let manager = NSLayoutManager()
        let container = NSTextContainer(size: TextLayout.containerSize)
        container.lineFragmentPadding = 0
        container.widthTracksTextView = false
        container.heightTracksTextView = false
        manager.addTextContainer(container)
        storage.addLayoutManager(manager)
        super.init(frame: .zero, textContainer: container)

        isRichText = false
        importsGraphics = false
        allowsImageEditing = false
        allowsUndo = true
        drawsBackground = false
        isHorizontallyResizable = false
        isVerticallyResizable = false
        focusRingType = .none

        // The words are what the user types, so nothing is made better, or different, for them.
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticTextReplacementEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isAutomaticLinkDetectionEnabled = false
        isAutomaticDataDetectionEnabled = false
        isAutomaticTextCompletionEnabled = false
        isContinuousSpellCheckingEnabled = false
        isGrammarCheckingEnabled = false
        smartInsertDeleteEnabled = false
        usesFontPanel = false
        usesRuler = false
        inlinePredictionType = .no
        if #available(macOS 15.0, *) {
            writingToolsBehavior = .none
        }

        updateAccessibilityLabel()
        showLook()
    }

    /// Tells VoiceOver what the view is, in `locale`.
    private func updateAccessibilityLabel() {
        setAccessibilityLabel(
            String(localized: "editor.text.a11y", bundle: .snapflare(matching: locale)))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    /// Sets the look of the words typed so far, of the words typed next, and of the caret. The
    /// same look again changes nothing: the canvas asks at every key that is typed, and the words,
    /// which an input method may be composing, are not touched for nothing.
    func apply(_ style: AnnotationStyle) {
        guard style != look else { return }
        look = style
        showLook()
    }

    private func showLook() {
        let attributes = TextLayout.attributes(for: look)
        typingAttributes = attributes
        if let storage = textStorage, storage.length > 0 {
            storage.setAttributes(attributes, range: NSRange(location: 0, length: storage.length))
        }
        insertionPointColor = attributes[.foregroundColor] as? NSColor ?? .textColor
        textContainerInset = TextLayout.padding(for: look.textSize)
    }

    // MARK: What it says

    override func didChangeText() {
        super.didChangeText()
        onTextChange?(string)
    }

    /// Esc ends the typing, which is the editor's to do; while an input method is composing, it
    /// belongs to the input method.
    override func cancelOperation(_ sender: Any?) {
        guard !hasMarkedText() else { return }
        onEscape?()
    }

    override var undoManager: UndoManager? { history }

    /// Only the words of what is pasted, never its styles, pictures or files.
    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] { [.string] }

    // MARK: The keys

    /// The editing shortcut a key press is, or nil. Only ⌘ with the key, and ⇧⌘ with Z.
    static func shortcut(for event: EditorKeyEvent) -> Shortcut? {
        switch (event.modifiers, event.characters.lowercased()) {
        case ([.command], "z"): .undo
        case ([.command, .shift], "z"): .redo
        case ([.command], "x"): .cut
        case ([.command], "c"): .copy
        case ([.command], "v"): .paste
        case ([.command], "a"): .selectAll
        default: nil
        }
    }

    /// The window lets these keys through while a text is typed. The view acts on them by itself,
    /// so that typing does not depend on there being an Edit menu with these keys in it. An input
    /// method that is composing has its keys.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.type == .keyDown, !hasMarkedText(),
            let shortcut = Self.shortcut(for: EditorKeyEvent(event))
        else { return super.performKeyEquivalent(with: event) }
        switch shortcut {
        case .undo: history.undo()
        case .redo: history.redo()
        case .cut: cut(nil)
        case .copy: copy(nil)
        case .paste: paste(nil)
        case .selectAll: selectAll(nil)
        }
        return true
    }
}
