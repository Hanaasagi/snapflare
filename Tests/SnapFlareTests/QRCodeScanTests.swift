import Combine
import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

/// The search for the QR codes of a picture and the state of the button that follows from it
/// (F-019, M11.3).
@MainActor
@Suite("QRCodeScan")
struct QRCodeScanTests {
    // MARK: Helpers

    /// Holds a search until the test lets it go, so that "while it searches" can be looked at.
    private actor Gate {
        private var isOpen = false
        private var waiting: [CheckedContinuation<Void, Never>] = []

        func wait() async {
            if isOpen { return }
            await withCheckedContinuation { waiting.append($0) }
        }

        func open() {
            isOpen = true
            for continuation in waiting { continuation.resume() }
            waiting.removeAll()
        }
    }

    private actor Counter {
        private(set) var value = 0
        func increment() { value += 1 }
    }

    private func code(_ text: String, _ x: Double, _ y: Double) -> QRCode {
        QRCode(
            payload: QRPayload(decoded: text), rect: CGRect(x: x, y: y, width: 100, height: 100))
    }

    private var three: [QRCode] {
        [code("a", 10, 10), code("b", 200, 10), code("c", 10, 300)]
    }

    /// A scan whose search finds `codes` once `gate` is opened.
    private func searching(finding codes: [QRCode], gate: Gate = Gate(), counter: Counter? = nil)
        -> QRCodeScan
    {
        QRCodeScan(detect: {
            await counter?.increment()
            await gate.wait()
            return codes
        })
    }

    /// A scan that has found `codes`.
    private func finished(_ codes: [QRCode]) async -> QRCodeScan {
        let gate = Gate()
        let scan = searching(finding: codes, gate: gate)
        scan.start()
        await gate.open()
        await scan.search?.value
        return scan
    }

    // MARK: The state of the button

    @Test(
        "the button follows from whether it searches, how many codes can be seen and whether they are shown",
        arguments: [
            (true, 0, false, QRCodeScan.ButtonState.scanning),
            (true, 3, false, .scanning),
            (true, 3, true, .scanning),
            (false, 0, false, .empty),
            (false, 0, true, .empty),
            (false, 3, false, .available(3)),
            (false, 1, true, .showing(1)),
            (false, 3, true, .showing(3)),
        ])
    func buttonStateTable(
        isScanning: Bool, visible: Int, isOn: Bool, expected: QRCodeScan.ButtonState
    ) {
        #expect(
            QRCodeScan.buttonState(isScanning: isScanning, visible: visible, isOn: isOn)
                == expected)
    }

    @Test("the button can be used when there is something to show or to hide")
    func enabled() {
        #expect(!QRCodeScan.ButtonState.scanning.isEnabled)
        #expect(!QRCodeScan.ButtonState.empty.isEnabled)
        #expect(QRCodeScan.ButtonState.available(2).isEnabled)
        #expect(QRCodeScan.ButtonState.showing(2).isEnabled)
        #expect(QRCodeScan.ButtonState.scanning.count == 0)
        #expect(QRCodeScan.ButtonState.empty.count == 0)
        #expect(QRCodeScan.ButtonState.available(2).count == 2)
        #expect(QRCodeScan.ButtonState.showing(5).count == 5)
    }

    @Test("a window with nothing to search with has a button of a picture with no codes")
    func noSearch() {
        let scan = QRCodeScan()

        scan.start()

        #expect(scan.buttonState == .empty)
        #expect(!scan.isScanning)
        #expect(scan.search == nil)
        scan.toggle()
        #expect(scan.buttonState == .empty)
        #expect(!scan.isOn)
    }

    @Test("a scan that is given its codes has no search to make, and is as it is after one")
    func givenCodes() {
        let scan = QRCodeScan(found: three)
        #expect(scan.buttonState == .available(3))
        scan.start()
        #expect(!scan.isScanning)
        #expect(scan.search == nil)

        #expect(QRCodeScan(found: three, isOn: true).buttonState == .showing(3))
        #expect(QRCodeScan(found: []).buttonState == .empty)
        #expect(PreviewEditor.qr(three).buttonState == .available(3))
        #expect(PreviewEditor.qr(three, isOn: true).buttonState == .showing(3))
        let searching = PreviewEditor.qr(searching: true)
        defer { searching.cancel() }
        #expect(searching.buttonState == .scanning)
    }

    // MARK: What is seen

    @Test(
        "all the codes are seen when no part is kept, and the ones inside the kept part otherwise")
    func visible() {
        let codes = three

        #expect(QRCodeScan.visible(codes, in: nil) == codes)
        #expect(
            QRCodeScan.visible(codes, in: CGRect(x: 0, y: 0, width: 400, height: 150))
                == [codes[0], codes[1]])
        #expect(
            QRCodeScan.visible(codes, in: CGRect(x: 0, y: 0, width: 150, height: 150))
                == [codes[0]])
        #expect(
            QRCodeScan.visible(codes, in: CGRect(x: 500, y: 500, width: 50, height: 50)).isEmpty)
    }

    @Test("a code that the kept part cuts is not seen")
    func cutCodeIsNotSeen() {
        let cut = [code("a", 10, 10)]

        #expect(QRCodeScan.visible(cut, in: CGRect(x: 0, y: 0, width: 60, height: 200)).isEmpty)
        #expect(QRCodeScan.visible(cut, in: CGRect(x: 0, y: 0, width: 110, height: 200)).count == 1)
    }

    // MARK: The search

    @Test("while it searches the button is dimmed; when it has found codes they can be shown")
    func search() async {
        let gate = Gate()
        let scan = searching(finding: three, gate: gate)
        #expect(scan.buttonState == .empty, "before it begins there is nothing")

        scan.start()
        #expect(scan.isScanning)
        #expect(scan.buttonState == .scanning)
        scan.toggle()
        #expect(!scan.isOn, "a tap while it searches does nothing")

        await gate.open()
        await scan.search?.value

        #expect(!scan.isScanning)
        #expect(scan.codes == three)
        #expect(scan.buttonState == .available(3))
        #expect(scan.search == nil)
    }

    @Test("a picture without codes ends in a dimmed button that says so")
    func searchFindsNothing() async {
        let scan = await finished([])

        #expect(scan.buttonState == .empty)
        scan.toggle()
        #expect(!scan.isOn)
    }

    @Test("the search is made once, however often it is asked to begin")
    func startsOnce() async {
        let gate = Gate()
        let counter = Counter()
        let scan = searching(finding: three, gate: gate, counter: counter)

        scan.start()
        scan.start()
        await gate.open()
        await scan.search?.value
        scan.start()
        await scan.search?.value

        #expect(await counter.value == 1)
        #expect(scan.codes == three)
    }

    @Test("what a search finds after the window is closed is thrown away")
    func cancel() async {
        let gate = Gate()
        let scan = searching(finding: three, gate: gate)
        scan.start()
        let late = scan.search

        scan.cancel()
        #expect(!scan.isScanning, "the button is not left searching")
        await gate.open()
        await late?.value

        #expect(scan.codes.isEmpty)
        #expect(scan.buttonState == .empty)
        scan.start()
        #expect(!scan.isScanning, "it does not begin again in a closed window")
    }

    // MARK: Showing

    @Test("a tap shows the codes and the next one hides them")
    func toggle() async {
        let scan = await finished(three)

        scan.toggle()
        #expect(scan.isOn)
        #expect(scan.buttonState == .showing(3))
        scan.toggle()
        #expect(!scan.isOn)
        #expect(scan.buttonState == .available(3))
    }

    // MARK: The part that is kept

    @Test("a code that the crop takes away is not counted, and is again when the crop is undone")
    func cropTakesCodesAway() async {
        let scan = await finished(three)
        scan.toggle()

        scan.setRegion(CGRect(x: 0, y: 0, width: 400, height: 150))
        #expect(scan.buttonState == .showing(2))
        #expect(scan.visibleCodes == [three[0], three[1]])

        scan.setRegion(nil)
        #expect(scan.buttonState == .showing(3))
    }

    @Test(
        "when the crop takes all the codes away the button is dimmed, and the choice to show stays")
    func cropTakesAllAway() async {
        let scan = await finished(three)
        scan.toggle()

        scan.setRegion(CGRect(x: 600, y: 600, width: 50, height: 50))
        #expect(scan.buttonState == .empty)
        scan.toggle()
        #expect(scan.isOn, "a tap on a dimmed button does nothing")

        scan.setRegion(nil)
        #expect(scan.buttonState == .showing(3), "they are shown again when they come back")
    }

    @Test("the part that is kept is told to the views only when it changes")
    func regionPublishesChanges() {
        let scan = QRCodeScan()
        var changes = 0
        let subscription = scan.objectWillChange.sink { changes += 1 }
        defer { subscription.cancel() }

        scan.setRegion(nil)
        #expect(changes == 0)
        scan.setRegion(CGRect(x: 0, y: 0, width: 10, height: 10))
        #expect(changes == 1)
        scan.setRegion(CGRect(x: 0, y: 0, width: 10, height: 10))
        #expect(changes == 1)
        scan.setRegion(nil)
        #expect(changes == 2)
    }

    // MARK: The system's detector

    @Test("a scan made for a picture searches that picture with the system's detector")
    func live() async throws {
        let picture = QRTestImages.picture(
            size: CGSize(width: 400, height: 300),
            codes: [.init("https://example.com/live", at: CGPoint(x: 100, y: 60))])
        let scan = QRCodeScan.live(image: picture.image, scale: 1)

        scan.start()
        await scan.search?.value

        #expect(scan.buttonState == .available(1))
        #expect(scan.codes.first?.payload.url == URL(string: "https://example.com/live"))
    }

    @Test("the codes of a picture of two pixels to the point are in points")
    func liveInPoints() async throws {
        let picture = QRTestImages.picture(
            size: CGSize(width: 800, height: 600),
            codes: [.init("https://example.com/points", at: CGPoint(x: 200, y: 120), module: 8)])
        let scan = QRCodeScan.live(image: picture.image, scale: 2)

        scan.start()
        await scan.search?.value

        let code = try #require(scan.codes.first)
        let box = picture.boxes[0]
        // Where the box is in points: half of where it is in pixels, to within a module or two
        // (the box of the picture has the quiet zone, the one that was found does not).
        #expect(abs(code.rect.midX - box.midX / 2) < 8)
        #expect(abs(code.rect.midY - box.midY / 2) < 8)
        #expect(abs(code.rect.width - box.width / 2) < 12)
    }

    @Test("a picture with no code ends in a dimmed button")
    func liveWithoutCodes() async {
        let picture = QRTestImages.picture(size: CGSize(width: 200, height: 100), codes: [])
        let scan = QRCodeScan.live(image: picture.image, scale: 1)

        scan.start()
        await scan.search?.value

        #expect(scan.buttonState == .empty)
    }
}
