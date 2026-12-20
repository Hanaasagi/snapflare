import Combine
import CoreGraphics
import Foundation

/// The QR codes of one picture (F-019, M11.3): the search for them, what it found, and whether the
/// user has asked to see them. The button on the bar and the badges over the picture both draw what
/// this says, and none of it is kept twice: the state of the button follows from "is it searching",
/// the codes that are in the part of the picture that is kept, and "are they shown".
///
/// The search begins when the editor opens (`start()`), once, in the picture that was captured,
/// off the main thread. It is a search of the whole picture; what is kept of it is the business of
/// `region`, so that cropping away a code takes its badge away, and bringing the crop back brings
/// it again, with no second search.
@MainActor
final class QRCodeScan: ObservableObject {
    /// What the button on a bar is. It is worked out, not kept.
    enum ButtonState: Equatable {
        /// The search is under way: the button is dimmed, and a tap does nothing.
        case scanning
        /// There is no code in what is kept of the picture: dimmed, a tap does nothing.
        case empty
        /// So many codes can be shown: a tap shows them.
        case available(Int)
        /// So many codes are shown: the button looks pressed, and a tap hides them.
        case showing(Int)

        /// Whether the button can be used.
        var isEnabled: Bool {
            switch self {
            case .available, .showing: true
            case .scanning, .empty: false
            }
        }

        /// How many codes it is about; none for the two that are dimmed.
        var count: Int {
            switch self {
            case .available(let count), .showing(let count): count
            case .scanning, .empty: 0
            }
        }
    }

    /// What finds the codes of the picture. It runs off the main thread; a picture that cannot
    /// be searched is a picture with no codes.
    typealias Detect = @Sendable () async -> [QRCode]

    /// Whether the search is under way.
    @Published private(set) var isScanning = false
    /// What the search found, in the points of the picture, in reading order: all the picture's.
    @Published private(set) var codes: [QRCode] = []
    /// The part of the picture that is kept, in its points; nil is all of it. A code is shown only
    /// when all of it is in this part.
    @Published private(set) var region: CGRect?
    /// Whether the user asked to see the codes: the button is on. It stays when no code is in the
    /// region, and is in force again when one is.
    @Published private(set) var isOn = false

    /// Sends after each change of what is published, when the change is made: `objectWillChange`
    /// sends before it, so a view that must look at the new state cannot ask it there.
    let changed = PassthroughSubject<Void, Never>()

    /// The search that is under way, for a test to wait for.
    private(set) var search: Task<Void, Never>?

    private let detect: Detect?
    /// Which search is the current one: closing the window makes the next number, so that what an
    /// earlier search reports late is known and thrown away.
    private var generation = 0
    private var hasStarted = false

    /// - Parameter detect: What finds the codes of the picture. Without it there is nothing to
    ///   search: the button is the one of a picture with no codes. That is what a window that
    ///   has no search to run (a preview, most tests) is given.
    init(detect: Detect? = nil) {
        self.detect = detect
    }

    /// A scan whose search is over, and found `codes`; the codes are shown when `isOn`. What a
    /// preview and a test of the views ask for, so that they need not wait for a search.
    init(found codes: [QRCode], isOn: Bool = false) {
        detect = nil
        hasStarted = true
        self.codes = codes
        self.isOn = isOn
    }

    // MARK: What is seen

    /// The codes of `codes` that are in `region`, which is what the badges are for.
    nonisolated static func visible(_ codes: [QRCode], in region: CGRect?) -> [QRCode] {
        guard let region else { return codes }
        return codes.filter { QRCodeGeometry.isKept($0.rect, in: region) }
    }

    /// The state of the button for those facts, which are what a change tells.
    nonisolated static func buttonState(
        isScanning: Bool, visible: Int, isOn: Bool
    ) -> ButtonState {
        if isScanning { return .scanning }
        if visible == 0 { return .empty }
        return isOn ? .showing(visible) : .available(visible)
    }

    /// The codes that are in the part of the picture that is kept.
    var visibleCodes: [QRCode] { Self.visible(codes, in: region) }

    var buttonState: ButtonState {
        Self.buttonState(isScanning: isScanning, visible: visibleCodes.count, isOn: isOn)
    }

    // MARK: What happens

    /// Begins the search, once; does nothing when there is nothing to search with, or it has begun.
    func start() {
        guard !hasStarted, let detect else { return }
        hasStarted = true
        generation += 1
        let mine = generation
        isScanning = true
        changed.send()
        search = Task { [weak self] in
            let found = await detect()
            self?.receive(found, from: mine)
        }
    }

    /// The window is closing: what the search finds after this is thrown away.
    func cancel() {
        generation += 1
        search?.cancel()
        search = nil
        if isScanning {
            isScanning = false
            changed.send()
        }
    }

    private func receive(_ found: [QRCode], from mine: Int) {
        guard mine == generation else { return }
        codes = found
        isScanning = false
        search = nil
        changed.send()
    }

    /// The button: shows the badges, or hides them. Does nothing while it is dimmed.
    func toggle() {
        guard buttonState.isEnabled else { return }
        isOn.toggle()
        changed.send()
    }

    /// Tells which part of the picture is kept now: the crop of the editor, the selection of the
    /// editing in place. Nothing is published when it is the same.
    func setRegion(_ region: CGRect?) {
        guard self.region != region else { return }
        self.region = region
        changed.send()
    }
}

extension QRCodeScan {
    /// A scan of `image`, which is the picture as it was captured, with the system's detector.
    /// `scale` is how many pixels of it are a point. A picture the detector cannot search is a
    /// picture with no codes: the button is dimmed, as for any picture without one.
    static func live(image: CGImage, scale: CGFloat) -> QRCodeScan {
        QRCodeScan(detect: {
            (try? VisionQRDetector.detect(in: image, scale: scale)) ?? []
        })
    }
}
