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
        kind: HotKeyAction, binding: HotKeyBinding?, isRecording: Bool,
        recordingModifiers: HotKeyBinding.Modifiers = [], names: KeyNames, locale: Locale
    ) {
        self.isRecording = isRecording
        accessibilityLabel = SettingsText.recorderLabel(for: kind, locale: locale)
        if isRecording {
            isPlaceholder = true
            if recordingModifiers.isEmpty {
                text = RecentsText.string("settings.shortcuts.recorder.prompt", locale: locale)
                caps = []
                prompt = text
            } else {
                caps = Self.modifierCaps(recordingModifiers)
                prompt = nil
                text = caps.joined()
            }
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

    /// The caps of the modifiers held while recording (no key yet), in the macOS order.
    static func modifierCaps(_ modifiers: HotKeyBinding.Modifiers) -> [String] {
        var result: [String] = []
        if modifiers.contains(.control) { result.append("⌃") }
        if modifiers.contains(.option) { result.append("⌥") }
        if modifiers.contains(.shift) { result.append("⇧") }
        if modifiers.contains(.command) { result.append("⌘") }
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

    /// Whether the pointer rests on the field; the whole area lightens slightly on hover.
    private var isHovered = false

    /// The key-cap face: a very light gray (light) / medium gray (dark), not pure white.
    private static let capFill = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(white: 0.23, alpha: 1)
            : NSColor(red: 0.94, green: 0.94, blue: 0.96, alpha: 1)
    }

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

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) { onPress() }

    override func accessibilityPerformPress() -> Bool {
        onPress()
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        let font = NSFont.systemFont(ofSize: 13)
        let capHeight: CGFloat = 25
        let gap: CGFloat = 5
        let hPad: CGFloat = 8
        func capWidth(_ s: String) -> CGFloat {
            let w = (s as NSString).size(withAttributes: [.font: font]).width
            return max(ceil(w) + hPad * 2, capHeight)
        }
        func capsWidth(_ caps: [String]) -> CGFloat {
            caps.map(capWidth).reduce(0, +) + gap * CGFloat(max(caps.count - 1, 0))
        }
        func drawCaps(_ caps: [String]) {
            let widths = caps.map(capWidth)
            let total = widths.reduce(0, +) + gap * CGFloat(caps.count - 1)
            var x = bounds.maxX - total
            for (s, w) in zip(caps, widths) {
                drawCap(
                    s, font: font, color: .labelColor,
                    rect: NSRect(x: x, y: bounds.midY - capHeight / 2, width: w, height: capHeight),
                    raised: true)
                x += w + gap
            }
        }
        // Recording: a clean focused field (subtle accent fill + focus ring). With modifiers held,
        // their caps show live; otherwise the "press a shortcut" prompt.
        if look.isRecording {
            let rect = bounds.insetBy(dx: 2, dy: 3)
            let path = NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6)
            NSColor.controlAccentColor.withAlphaComponent(0.10).setFill()
            path.fill()
            NSColor.keyboardFocusIndicatorColor.setStroke()
            path.lineWidth = 2
            path.stroke()
            if look.caps.isEmpty {
                let attr = NSAttributedString(
                    string: look.prompt ?? look.text,
                    attributes: [.font: font, .foregroundColor: NSColor.labelColor])
                let sz = attr.size()
                attr.draw(at: NSPoint(x: rect.midX - sz.width / 2, y: rect.midY - sz.height / 2))
            } else {
                drawModifierPreview(look.caps, in: rect)
            }
            return
        }
        // The visible control hugs the right edge: the bound caps, or the single "record" prompt
        // cap. Hover draws a flat, symmetric halo around just that control (the whole reserved
        // field stays clickable): even padding on every side, no shadow, so it reads as a gentle
        // highlight rather than a raised box offset from the button.
        let contentWidth =
            look.caps.isEmpty ? capWidth(look.prompt ?? look.text) : capsWidth(look.caps)
        if isHovered {
            let pad: CGFloat = 3
            let r = NSRect(
                x: bounds.maxX - contentWidth - pad, y: bounds.midY - (capHeight + 4) / 2,
                width: contentWidth + pad * 2, height: capHeight + 4)
            NSColor.labelColor.withAlphaComponent(0.06).setFill()
            NSBezierPath(roundedRect: r, xRadius: 7, yRadius: 7).fill()
        }
        if look.caps.isEmpty {
            let s = look.prompt ?? look.text
            let w = capWidth(s)
            drawCap(
                s, font: font, color: .secondaryLabelColor,
                rect: NSRect(
                    x: bounds.maxX - w, y: bounds.midY - capHeight / 2, width: w, height: capHeight),
                raised: false)
        } else {
            drawCaps(look.caps)
        }
    }

    /// The modifier keys held while recording: plain system symbols (no cap fill, stroke, corner or
    /// shadow) centered as a group inside the focus ring, which the field draws once around them.
    /// Only a registered combination becomes raised key caps; a preview never looks like a binding.
    private func drawModifierPreview(_ symbols: [String], in rect: NSRect) {
        let font = NSFont.systemFont(ofSize: 15)
        let spacing: CGFloat = 5
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font, .foregroundColor: NSColor.labelColor,
        ]
        let sizes = symbols.map { ($0 as NSString).size(withAttributes: attrs) }
        let total = sizes.reduce(0) { $0 + $1.width } + spacing * CGFloat(symbols.count - 1)
        var x = rect.midX - total / 2
        for (s, sz) in zip(symbols, sizes) {
            (s as NSString).draw(
                at: NSPoint(x: x, y: rect.midY - sz.height / 2), withAttributes: attrs)
            x += sz.width + spacing
        }
    }

    /// One key cap. A bound key is a raised white key (soft shadow under it); the empty prompt is
    /// a flat button. The text is drawn without the shadow.
    private func drawCap(_ s: String, font: NSFont, color: NSColor, rect: NSRect, raised: Bool) {
        let path = NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5)
        if raised {
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.15)
            shadow.shadowOffset = NSSize(width: 0, height: -1.5)
            shadow.shadowBlurRadius = 2
            shadow.set()
            Self.capFill.setFill()
            path.fill()
            NSGraphicsContext.restoreGraphicsState()
            NSColor.separatorColor.setStroke()
            path.lineWidth = 0.5
            path.stroke()
        } else {
            Self.capFill.setFill()
            path.fill()
            NSColor.separatorColor.setStroke()
            path.lineWidth = 1
            path.stroke()
        }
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
            recordingModifiers: settings.recordingModifiers, names: names, locale: locale)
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
            if event.type == .flagsChanged {
                settings.setRecordingModifiers(HotKeyBinding.Modifiers(event.modifierFlags))
                return false
            }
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
