import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The button of the QR code tool (F-019, M11.3), measured and drawn in no window: how big it is
/// in each of its states, that it looks pressed when the codes are shown, that it is dimmed while
/// it cannot be used, and where it is on the two bars. What it says is tested with the texts
/// (`QRCodeText`), how it looks is for its Previews, and the click on it for the L4 steps of F-019.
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

    @Test("on the editor's bar the button is next to the automatic mosaic, after it, a gap away")
    func onTheMainBar() throws {
        let state = PreviewEditor.state()
        let idle = AutoMosaic(state: state, detect: { [] })
        // A detection that does not end: the button of the automatic mosaic is dimmed.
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

        let mosaicCell = rest.changedRuns(from: busy, in: beforeThem)
        let qrCell = rest.changedRuns(from: pressed, in: whole)

        #expect(mosaicCell.count == 1, "\(mosaicCell)")
        #expect(qrCell.count == 1, "\(qrCell)")
        guard let first = mosaicCell.first, let second = qrCell.first else { return }
        // The pictures are in the middle of their cells, which are 28 wide with 4 between them.
        let step =
            Double(second.lowerBound + second.upperBound - first.lowerBound - first.upperBound) / 2
        #expect(abs(step - 32) <= 2, "\(first) \(second)")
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
        QuickEditBar(state: PreviewEditor.state(), qr: qr, onCancel: {}, onConfirm: {})
            .background(Color(white: 1))
    }

    @Test("on the bar of the editing in place it is after undo and redo, before the ✕ and the ✓")
    func onTheQuickEditBar() throws {
        let quiet = try #require(RenderedImage(quickBar(QRCodeScan())))
        let shown = try #require(
            RenderedImage(quickBar(QRCodeScan(found: codes(2), isOn: true))))
        let whole = CGRect(x: 0, y: 0, width: quiet.width, height: quiet.height)

        let cell = quiet.changedRuns(from: shown, in: whole)

        #expect(cell.count == 1, "\(cell)")
        guard let run = cell.first else { return }
        // From the right: 8 of room, the ✓ and the ✕ of 28 with a gap of 4, a gap of 4, a divider
        // of 13 with a gap of 4. The cell is 28 wide, and what is changed is inside it.
        let right = quiet.width - 8 - 28 - 4 - 28 - 4 - 13 - 4
        #expect(run.lowerBound >= right - 28 - 1 && run.upperBound <= right + 1, "\(run)")
        #expect(run.count >= 24, "\(run)")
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
