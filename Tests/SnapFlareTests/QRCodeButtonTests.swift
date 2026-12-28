import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The button of the QR code tool (F-019, M11.3), measured and drawn in no window: how big it is
/// in each of its states, that it looks pressed when the codes are shown, that it is dimmed while
/// it cannot be used, and where it is on the two bars. What it says is tested with the texts
/// (`QRCodeText`) and how it looks is for its Previews. A click on it is sent to the editor's bar
/// in a window that is out of sight; on the bar of the editing in place it is for the L4 steps of
/// F-019, since the border that is drawn over that bar takes a click that is sent like this.
@MainActor
@Suite("QRCodeButton")
struct QRCodeButtonTests {
    private static let languages = ["en", "zh-Hans"]
    private static let states: [QRCodeScan.ButtonState] = [
        .scanning, .empty, .available(1), .available(3), .showing(3),
    ]

    private func button(_ state: QRCodeScan.ButtonState) -> QRCodeButton {
        QRCodeButton(state: state, action: {})
    }

    /// What the view asks for, in the given language, when nothing limits it.
    private func ideal(_ view: some View, language: String) -> CGSize {
        NSHostingView(
            rootView: view.environment(\.locale, Locale(identifier: language))
        ).fittingSize
    }

    private func codes(_ count: Int) -> [QRCode] {
        (0..<count).map {
            QRCode(
                payload: .text("code \($0)"),
                rect: CGRect(x: 20 + 120 * CGFloat($0), y: 20, width: 100, height: 100))
        }
    }

    // MARK: The button

    @Test("the button is as big as the other buttons of the bar, in every state and language")
    func sizedLikeTheOthers() {
        for language in Self.languages {
            let undo = ideal(
                BarButton(icon: .undo, title: "editor.action.undo", action: {}),
                language: language)
            for state in Self.states {
                #expect(ideal(button(state), language: language) == undo, "\(language) \(state)")
            }
        }
    }

    @Test("it looks pressed when the codes are shown, and in no other state")
    func pressedWhenShown() throws {
        // Left of the picture, inside the rounded corner of the button.
        func corner(_ state: QRCodeScan.ButtonState) throws -> RenderedImage.Pixel {
            let image = try #require(RenderedImage(button(state)))
            return image.pixel(column: 2, row: image.height / 2)
        }

        for state in Self.states {
            if case .showing = state {
                #expect(!(try corner(state).isEmpty), "\(state)")
            } else {
                #expect(try corner(state).isEmpty, "\(state)")
            }
        }
    }

    @Test("the number of codes is not on the button: that is for the value VoiceOver says")
    func noNumberOnTheButton() throws {
        let pairs: [(QRCodeScan.ButtonState, QRCodeScan.ButtonState)] = [
            (.available(1), .available(30)), (.showing(1), .showing(30)),
        ]
        for (few, many) in pairs {
            let first = try #require(RenderedImage(button(few)))
            let second = try #require(RenderedImage(button(many)))
            let frame = CGRect(x: 0, y: 0, width: first.width, height: first.height)

            #expect(first.differences(from: second, in: frame) == 0, "\(few)")
        }
    }

    @Test("a button that cannot be used draws the picture of the one that can, only dimmer")
    func dimmedWhileItCannotBeUsed() throws {
        let usable = try #require(RenderedImage(button(.available(2))))

        func strengths(_ image: RenderedImage) -> [Int] {
            (0..<image.height).flatMap { row in
                (0..<image.width).map { Int(image.pixel(column: $0, row: row).alpha) }
            }
        }

        for state in [QRCodeScan.ButtonState.scanning, .empty] {
            let dimmed = try #require(RenderedImage(button(state)))
            #expect(usable.width == dimmed.width && usable.height == dimmed.height)
            let pairs = Array(zip(strengths(usable), strengths(dimmed)))

            // A picture is drawn in the label color, which is itself not quite solid. "Solid" here
            // means a quarter or more.
            #expect(pairs.filter { $0.0 >= 64 }.count > 20, "the picture of the usable button")
            #expect(pairs.filter { $0.0 == 0 && $0.1 > 0 }.isEmpty, "\(state): more than usable")
            #expect(pairs.filter { $0.0 >= 64 && $0.1 < 10 }.isEmpty, "\(state): not all there")
            #expect(pairs.filter { $0.1 > $0.0 }.isEmpty, "\(state): brighter than usable")
            #expect(pairs.map(\.1).max() ?? 255 < 128, "\(state): not dimmed")
        }
    }

    @Test("while it searches and when there is nothing, the button looks the same: the tip says")
    func searchingAndNoneLookAlike() throws {
        let searching = try #require(RenderedImage(button(.scanning)))
        let none = try #require(RenderedImage(button(.empty)))
        let frame = CGRect(x: 0, y: 0, width: none.width, height: none.height)

        #expect(searching.differences(from: none, in: frame) == 0)
    }

    // MARK: On the bars

    private func mainBar(_ qr: QRCodeScan, auto: AutoMosaic? = nil, state: EditorState? = nil)
        -> some View
    {
        let state = state ?? PreviewEditor.state()
        return EditorMainBar(
            state: state, auto: auto ?? AutoMosaic(state: state, detect: { [] }), qr: qr,
            onSave: {}, onCopy: {}
        )
        .background(Color(white: 1))
    }

    /// A bar in a window that is out of sight, laid out: it tells where the buttons of its tools
    /// are, in its own coordinates, when it is.
    private struct Bench {
        let host: NSHostingView<AnyView>
        let window: NSWindow
        let frames: [EditorTool: CGRect]
    }

    private func bench(
        of bar: (@escaping ([EditorTool: CGRect]) -> Void) -> some View
    ) -> Bench {
        _ = NSApplication.shared
        let told = ToolFramesBox()
        let host = NSHostingView(rootView: AnyView(bar { told.frames = $0 }))
        let window = NSWindow(
            contentRect: CGRect(x: -30000, y: -30000, width: 900, height: 80),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        for _ in 0..<20 where told.frames.isEmpty {
            host.layoutSubtreeIfNeeded()
            RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.02))
        }
        return Bench(host: host, window: window, frames: told.frames)
    }

    /// Where the buttons of the tools are on a bar, in the coordinates of the bar.
    private func toolFrames(
        of bar: (@escaping ([EditorTool: CGRect]) -> Void) -> some View
    ) -> [EditorTool: CGRect] {
        let bench = bench(of: bar)
        defer { bench.window.orderOut(nil) }
        return bench.frames
    }

    @Test("on the editor's bar the button is right of the automatic mosaic, with no divider")
    func onTheMainBar() throws {
        let state = PreviewEditor.state()
        let quiet = QRCodeScan()
        let shown = QRCodeScan(found: codes(2), isOn: true)
        let frames = toolFrames { told in
            EditorMainBar(
                state: state, auto: AutoMosaic(state: state, detect: { [] }), qr: quiet,
                onSave: {}, onCopy: {}, onToolFrames: told)
        }
        let mosaic = try #require(frames[.mosaic])
        let crop = try #require(frames[.crop])

        // Between the mosaic tool and the crop there is room for two buttons, the automatic
        // mosaic and the codes, a gap of 4 on each side of each, and no divider (M11.7).
        #expect(
            abs(crop.minX - mosaic.maxX - (4 + 28 + 4 + 28 + 4 + 28 + 4)) < 0.5, "\(mosaic) \(crop)"
        )

        // What is drawn when the codes are shown is in that room, and is in no other place.
        let rest = try #require(RenderedImage(mainBar(quiet, state: state)))
        let pressed = try #require(RenderedImage(mainBar(shown, state: state)))
        let whole = CGRect(x: 0, y: 0, width: rest.width, height: rest.height)
        let cell = rest.changedRuns(from: pressed, in: whole)

        #expect(cell.count == 1, "\(cell)")
        let run = try #require(cell.first)
        #expect(
            Double(run.lowerBound) >= mosaic.maxX + 4 + 28 + 4 - 1
                && Double(run.upperBound) <= crop.minX - 4 + 1, "\(run) \(mosaic) \(crop)")
        #expect(run.count >= 24, "\(run)")
    }

    @Test("the automatic mosaic is right of the mosaic tool, left of the codes (M11.7)")
    func autoMosaicIsRightOfMosaic() throws {
        let state = PreviewEditor.state()
        let idle = AutoMosaic(state: state, detect: { [] })
        let detecting = PreviewEditor.auto(for: state, detecting: true)
        defer { detecting.cancel() }
        let quiet = QRCodeScan()
        let shown = QRCodeScan(found: codes(2), isOn: true)

        let rest = try #require(RenderedImage(mainBar(quiet, auto: idle, state: state)))
        let busy = try #require(RenderedImage(mainBar(quiet, auto: detecting, state: state)))
        let pressed = try #require(RenderedImage(mainBar(shown, auto: idle, state: state)))
        let whole = CGRect(x: 0, y: 0, width: rest.width, height: rest.height)
        // Save and Copy are dimmed as well while it detects: they are at the right end.
        let beforeThem = CGRect(x: 0, y: 0, width: rest.width - 140, height: rest.height)

        let autoCell = rest.changedRuns(from: busy, in: beforeThem)
        let qrCell = rest.changedRuns(from: pressed, in: whole)
        #expect(autoCell.count == 1, "\(autoCell)")
        #expect(qrCell.count == 1, "\(qrCell)")
        let auto = try #require(autoCell.first)
        let qr = try #require(qrCell.first)

        // The automatic mosaic is between the mosaic tool and the codes: its change is left of
        // the change of the codes.
        #expect(auto.upperBound < qr.lowerBound, "\(auto) \(qr)")
    }

    @Test("the editor's bar is as wide whatever the state of the button, and as high")
    func mainBarDoesNotDependOnTheState() throws {
        let scans = [
            QRCodeScan(), QRCodeScan(found: codes(1)), QRCodeScan(found: codes(40)),
            QRCodeScan(found: codes(3), isOn: true), PreviewEditor.qr(searching: true),
        ]
        defer {
            for scan in scans { scan.cancel() }
        }
        for language in Self.languages {
            let sizes = scans.map { ideal(mainBar($0), language: language) }
            #expect(Set(sizes.map(\.width)).count == 1, "\(language): \(sizes)")
            #expect(Set(sizes.map(\.height)).count == 1, "\(language): \(sizes)")
        }
    }

    private func quickBar(_ qr: QRCodeScan) -> some View {
        let state = PreviewEditor.state()
        return QuickEditBar(
            state: state, qr: qr, auto: PreviewEditor.auto(for: state),
            onPin: {}, onCancel: {}, onConfirm: {}
        )
        .background(Color(white: 1))
    }

    @Test("on the bar of the editing in place it is right of the automatic mosaic, with no divider")
    func onTheQuickEditBar() throws {
        let state = PreviewEditor.state()
        let frames = toolFrames { told in
            QuickEditBar(
                state: state, qr: QRCodeScan(), auto: PreviewEditor.auto(for: state),
                onPin: {}, onCancel: {}, onConfirm: {}, onToolFrames: told)
        }
        let mosaic = try #require(frames[.mosaic])
        let quiet = try #require(RenderedImage(quickBar(QRCodeScan())))
        let shown = try #require(
            RenderedImage(quickBar(QRCodeScan(found: codes(2), isOn: true))))
        let whole = CGRect(x: 0, y: 0, width: quiet.width, height: quiet.height)

        let cell = quiet.changedRuns(from: shown, in: whole)

        #expect(cell.count == 1, "\(cell)")
        let run = try #require(cell.first)
        // After the mosaic tool come the automatic mosaic (28) and a gap of 4, then the codes
        // (28); what is changed is inside the second button.
        #expect(
            Double(run.lowerBound) >= mosaic.maxX + 4 + 28 + 4 - 1
                && Double(run.upperBound) <= mosaic.maxX + 4 + 28 + 4 + 28 + 1, "\(run) \(mosaic)")
        #expect(run.count >= 24, "\(run)")

        // After it come a divider, undo and redo, a divider, the pin, the ✕ and the ✓: from the
        // right edge, 8 of room, 28, 4, 28, 4, 28, 4, a divider of 13 with a gap of 4, 28, 4, 28,
        // 4, and a divider of 13 with a gap of 4. That is where the button ends, and a divider
        // between it and the mosaic tool would move the mosaic tool left.
        let end = quiet.width - (8 + 28 + 4 + 28 + 4 + 28 + 4 + 13 + 4 + 28 + 4 + 28 + 4 + 13 + 4)
        #expect(
            abs(Double(end) - (mosaic.maxX + 4 + 28 + 4 + 28 + 4 + 28)) <= 1, "\(end) \(mosaic)")
    }

    /// A click on the button of the codes of a bar, which is right of the automatic mosaic,
    /// with the events of the system: to the view that is hit, and the button of SwiftUI in it.
    private func clickTheButton(
        of bar: (@escaping ([EditorTool: CGRect]) -> Void) -> some View
    ) throws {
        let bench = bench(of: bar)
        defer { bench.window.orderOut(nil) }
        let mosaic = try #require(bench.frames[.mosaic])
        let spot = bench.host.convert(
            CGPoint(x: mosaic.maxX + 4 + 28 + 4 + 14, y: mosaic.midY), to: nil)

        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try #require(
                NSEvent.mouseEvent(
                    with: type, location: spot, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: bench.window.windowNumber, context: nil, eventNumber: 0,
                    clickCount: 1, pressure: 1))
            NSApp.sendEvent(event)
            for _ in 0..<3 {
                bench.host.layoutSubtreeIfNeeded()
                RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.02))
            }
        }
    }

    @Test("a click on the button on the editor's bar shows the codes, and another takes them away")
    func clickOnTheMainBar() throws {
        let state = PreviewEditor.state()
        let scan = QRCodeScan(found: codes(2), isOn: false)
        let bar = { (told: @escaping ([EditorTool: CGRect]) -> Void) in
            EditorMainBar(
                state: state, auto: AutoMosaic(state: state, detect: { [] }), qr: scan,
                onSave: {}, onCopy: {}, onToolFrames: told)
        }

        try clickTheButton(of: bar)
        #expect(scan.isOn, "the first click shows them")
        try clickTheButton(of: bar)
        #expect(!scan.isOn, "the second takes them away")
    }

    @Test("the bar of the editing in place is as high whatever the state of the button")
    func quickBarDoesNotDependOnTheState() {
        for language in Self.languages {
            let heights = [QRCodeScan(), QRCodeScan(found: codes(2), isOn: true)].map {
                ideal(quickBar($0), language: language).height
            }
            #expect(Set(heights).count == 1, "\(language): \(heights)")
            #expect(heights.first == 40)
        }
    }
}

/// Where a bar has told that the buttons of its tools are.
@MainActor
private final class ToolFramesBox {
    var frames: [EditorTool: CGRect] = [:]
}
