import AppKit
import SwiftUI

/// What the shortcut recorder shows and says, worked out from the state of the page (F-009,
/// M11.10 v2). A bound shortcut is drawn as individual key caps (`caps`); an empty or recording
/// control shows a single prompt cap (`prompt`). `text` is the value VoiceOver reads.
struct RecorderLook: Equatable {
    /// The value VoiceOver reads: the combination, "Not set", or the recording prompt.
    var text: String
    /// "Not set" and the prompt are placeholders; a shortcut is not.
    var isPlaceholder: Bool
    var isRecording: Bool
    /// The individual key caps of a bound shortcut (modifiers then key); empty otherwise.
    var caps: [String]
    /// The text of the single cap shown when there are no caps (empty or recording).
    var prompt: String?
    var accessibilityLabel: String
    var accessibilityValue: String

    @MainActor
    init(
        kind: HotKeyAction, binding: HotKeyBinding?, isRecording: Bool, names: KeyNames,
        locale: Locale
    ) {
        self.isRecording = isRecording
        accessibilityLabel = SettingsText.recorderLabel(for: kind, locale: locale)
        if isRecording {
            text = RecentsText.string("settings.shortcuts.recorder.prompt", locale: locale)
            isPlaceholder = true
            caps = []
            prompt = text
        } else if let binding {
            text = names.string(for: binding)
            isPlaceholder = false
            caps = Self.caps(for: binding, names: names)
            prompt = nil
        } else {
            text = RecentsText.string("settings.shortcuts.recorder.unset", locale: locale)
            isPlaceholder = true
            caps = []
            prompt = RecentsText.string("settings.shortcuts.recorder.record", locale: locale)
        }
        accessibilityValue = text
    }

    /// The caps of a binding: each modifier in the macOS order, then the key.
    @MainActor
    static func caps(for binding: HotKeyBinding, names: KeyNames) -> [String] {
        var result: [String] = []
        if binding.modifiers.contains(.control) { result.append("⌃") }
        if binding.modifiers.contains(.option) { result.append("⌥") }
        if binding.modifiers.contains(.shift) { result.append("⇧") }
        if binding.modifiers.contains(.command) { result.append("⌘") }
        result.append(names.name(of: binding.keyCode))
        return result
    }
}

/// The control that shows the shortcut and starts recording a new one (F-009, M11.10 v2): a row of
/// light key caps (or one prompt cap), with a focus ring while recording. The whole area is one
/// button; clicking a gap between caps starts recording too. It only draws and takes the click; the
/// key presses are read by the coordinator of `ShortcutRecorderView`.
@MainActor
final class RecorderField: NSView {
    /// The size of the control. Fixed, so that going from a shortcut to the prompt does not move
    /// what is next to it.
    static let size = NSSize(width: 140, height: 28)

    var onPress: () -> Void = {}

    var look = RecorderLook(
        kind: .fullScreen, binding: nil, isRecording: false, names: .live, locale: .current
    ) {
        didSet {
            guard look != oldValue else { return }
            needsDisplay = true
            updateAccessibility()
        }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        updateAccessibility()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("RecorderField is made in code") }

    override var intrinsicContentSize: NSSize { Self.size }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) { onPress() }

    override func accessibilityPerformPress() -> Bool {
        onPress()
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        let font = NSFont.systemFont(ofSize: 12)
        let capHeight: CGFloat = 22
        let gap: CGFloat = 3
        let hPad: CGFloat = 7
        func capWidth(_ s: String) -> CGFloat {
            let w = (s as NSString).size(withAttributes: [.font: font]).width
            return max(ceil(w) + hPad * 2, capHeight)
        }
        if look.caps.isEmpty {
            let s = look.prompt ?? look.text
            let w = capWidth(s)
            drawCap(
                s, font: font, color: .secondaryLabelColor,
                rect: NSRect(x: bounds.midX - w / 2, y: bounds.midY - capHeight / 2,
                             width: w, height: capHeight))
        } else {
            let widths = look.caps.map(capWidth)
            let total = widths.reduce(0, +) + gap * CGFloat(look.caps.count - 1)
            var x = bounds.midX - total / 2
            for (s, w) in zip(look.caps, widths) {
                drawCap(
                    s, font: font, color: .labelColor,
                    rect: NSRect(x: x, y: bounds.midY - capHeight / 2, width: w, height: capHeight))
                x += w + gap
            }
        }
        if look.isRecording {
            let ring = NSBezierPath(
                roundedRect: bounds.insetBy(dx: 1.5, dy: 1.5), xRadius: 7, yRadius: 7)
            NSColor.keyboardFocusIndicatorColor.setStroke()
            ring.lineWidth = 3
            ring.stroke()
        }
    }

    private func drawCap(_ s: String, font: NSFont, color: NSColor, rect: NSRect) {
        let path = NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5)
        NSColor.unemphasizedSelectedContentBackgroundColor.setFill()
        path.fill()
        NSColor.separatorColor.setStroke()
        path.lineWidth = 1
        path.stroke()
        let attr = NSAttributedString(
            string: s, attributes: [.font: font, .foregroundColor: color])
        let sz = attr.size()
        attr.draw(at: NSPoint(x: rect.midX - sz.width / 2, y: rect.midY - sz.height / 2))
    }

    private func updateAccessibility() {
        setAccessibilityLabel(look.accessibilityLabel)
        setAccessibilityValue(look.accessibilityValue)
    }
}

/// The shortcut recorder of one row of the shortcut page: the control, and the reading of the keys
/// while it records.
struct ShortcutRecorderView: NSViewRepresentable {
    @ObservedObject var settings: ShortcutSettings
    /// The action whose shortcut this control holds.
    let kind: HotKeyAction
    var names: KeyNames = .live
    @Environment(\.locale) private var locale

    func makeCoordinator() -> Coordinator {
        Coordinator(settings: settings, kind: kind)
    }

    func makeNSView(context: Context) -> RecorderField {
        let field = RecorderField()
        field.onPress = { [settings, kind] in settings.beginRecording(kind) }
        context.coordinator.field = field
        return field
    }

    func updateNSView(_ field: RecorderField, context: Context) {
        let isRecording = settings.isRecording(kind)
        field.look = RecorderLook(
            kind: kind, binding: settings.binding(for: kind), isRecording: isRecording,
            names: names, locale: locale)
        context.coordinator.recordingChanged(to: isRecording)
    }

    static func dismantleNSView(_ field: RecorderField, coordinator: Coordinator) {
        coordinator.recordingChanged(to: false)
        // The control is gone, and so is its recording, if it was recording. The settings are not
        // changed right now: this runs while SwiftUI takes its views down, and the views observe
        // the settings, so changing them here is a change in the middle of that, which crashes.
        let settings = coordinator.settings
        let kind = coordinator.kind
        Task { @MainActor in
            // Another row may be recording: its control is not the one that went.
            if settings.isRecording(kind) { settings.cancelRecording() }
        }
    }

    /// Reads the key presses and the clicks of the app while the control records.
    ///
    /// A local monitor sees an event before the window and the menu do, and swallows the key
    /// presses: ⌘W, ⌘Q and ⌘, are shortcuts to record, not commands. Anything that is not the
    /// control being pressed ends recording with the shortcut as it was.
    @MainActor
    final class Coordinator {
        let settings: ShortcutSettings
        let kind: HotKeyAction
        weak var field: RecorderField?
        private let monitor = RecordingEventMonitor()
        private var observers: [NSObjectProtocol] = []

        init(settings: ShortcutSettings, kind: HotKeyAction) {
            self.settings = settings
            self.kind = kind
        }

        /// Whether the monitor is listening: while recording, and not otherwise.
        var isListening: Bool { monitor.isRunning }

        func recordingChanged(to isRecording: Bool) {
            if isRecording { listen() } else { stopListening() }
        }

        /// Acts on an event of the monitor. Returns true when the event is taken and goes no
        /// further: a key press is the recorder's. A click goes on to what was clicked.
        func take(_ event: NSEvent) -> Bool {
            if let input = RecorderInput(event: event) {
                settings.handle(input)
                return true
            }
            // Not a key press: a click. One on the control starts nothing new, one anywhere else
            // lets go of the keyboard.
            if !isOnControl(event) {
                settings.cancelRecording()
            }
            return false
        }

        private func isOnControl(_ event: NSEvent) -> Bool {
            guard let field, event.window === field.window else { return false }
            return field.bounds.contains(field.convert(event.locationInWindow, from: nil))
        }

        private func listen() {
            guard !monitor.isRunning else { return }
            monitor.start { [weak self] event in
                let taken = MainActor.assumeIsolated { self?.take(event) ?? false }
                return taken ? nil : event
            }
            // Leaving the app or closing the window while recording is letting go as well.
            let center = NotificationCenter.default
            let cancel: @Sendable (Notification) -> Void = { [weak self] _ in
                MainActor.assumeIsolated { self?.settings.cancelRecording() }
            }
            // Both are posted on the main thread, and no queue means the block runs right then.
            observers = [
                center.addObserver(
                    forName: NSApplication.didResignActiveNotification, object: nil, queue: nil,
                    using: cancel),
                center.addObserver(
                    forName: NSWindow.willCloseNotification, object: field?.window, queue: nil,
                    using: cancel),
            ]
        }

        private func stopListening() {
            monitor.stop()
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
        }
    }
}

#Preview("Recorder: set, unset, recording") {
    VStack(alignment: .leading, spacing: 12) {
        ShortcutRecorderView(settings: .preview(), kind: .region)
        ShortcutRecorderView(settings: .preview([:]), kind: .region)
        ShortcutRecorderView(settings: .previewRecording(.region), kind: .region)
    }
    .padding()
}

#Preview("Recorder, dark") {
    VStack(alignment: .leading, spacing: 12) {
        ShortcutRecorderView(settings: .preview(), kind: .region)
        ShortcutRecorderView(settings: .preview([:]), kind: .region)
        ShortcutRecorderView(settings: .previewRecording(.region), kind: .region)
    }
    .padding()
    .preferredColorScheme(.dark)
}

#Preview("Recorder, Simplified Chinese") {
    VStack(alignment: .leading, spacing: 12) {
        ShortcutRecorderView(settings: .preview(), kind: .region)
        ShortcutRecorderView(settings: .preview([:]), kind: .region)
        ShortcutRecorderView(settings: .previewRecording(.region), kind: .region)
    }
    .padding()
    .environment(\.locale, Locale(identifier: "zh-Hans"))
}
