import AppKit
import SwiftUI

/// What the shortcut recorder shows and says, worked out from the state of the page (F-009).
struct RecorderLook: Equatable {
    /// What is written in the control.
    var text: String
    /// "Not set" and the prompt are drawn in the secondary color, a shortcut in the primary one.
    var isPlaceholder: Bool
    var isRecording: Bool
    /// What VoiceOver calls the control, and what it says it holds.
    var accessibilityLabel: String
    var accessibilityValue: String

    /// - Parameter kind: The capture whose shortcut the control holds, which is what VoiceOver
    ///   calls the control.
    @MainActor
    init(
        kind: ScreenshotCaptureKind, binding: HotKeyBinding?, isRecording: Bool, names: KeyNames,
        locale: Locale
    ) {
        self.isRecording = isRecording
        accessibilityLabel = SettingsText.recorderLabel(for: kind, locale: locale)
        if isRecording {
            text = RecentsText.string("settings.shortcuts.recorder.prompt", locale: locale)
            isPlaceholder = true
        } else if let binding {
            text = names.string(for: binding)
            isPlaceholder = false
        } else {
            text = RecentsText.string("settings.shortcuts.recorder.unset", locale: locale)
            isPlaceholder = true
        }
        accessibilityValue = text
    }
}

/// The control that shows the shortcut and starts recording a new one (F-009): a rounded rectangle
/// drawn here, with a ring around it while recording. It only draws and takes the click; the key
/// presses are read by the coordinator of `ShortcutRecorderView`.
@MainActor
final class RecorderField: NSView {
    /// The size of the control. Fixed, so that going from a shortcut to the prompt does not move
    /// what is next to it.
    static let size = NSSize(width: 150, height: 24)

    /// Called when the user clicks the control.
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

    /// A click that brings the window to the front is a click on the control as well.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        onPress()
    }

    override func accessibilityPerformPress() -> Bool {
        onPress()
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        // Room inside the bounds for the ring.
        let shape = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 2, dy: 2), xRadius: 6, yRadius: 6)
        NSColor.controlBackgroundColor.setFill()
        shape.fill()
        if look.isRecording {
            NSColor.keyboardFocusIndicatorColor.setStroke()
            shape.lineWidth = 3
        } else {
            NSColor.separatorColor.setStroke()
            shape.lineWidth = 1
        }
        shape.stroke()

        let text = NSAttributedString(
            string: look.text,
            attributes: [
                .font: NSFont.systemFont(ofSize: NSFont.systemFontSize),
                .foregroundColor: look.isPlaceholder
                    ? NSColor.secondaryLabelColor : NSColor.labelColor,
            ])
        let size = text.size()
        text.draw(
            at: NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2))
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
    /// The capture whose shortcut this control holds.
    let kind: ScreenshotCaptureKind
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
        let kind: ScreenshotCaptureKind
        weak var field: RecorderField?
        private let monitor = RecordingEventMonitor()
        private var observers: [NSObjectProtocol] = []

        init(settings: ShortcutSettings, kind: ScreenshotCaptureKind) {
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
