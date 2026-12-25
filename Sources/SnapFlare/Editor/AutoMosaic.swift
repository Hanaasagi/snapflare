import Combine
import Foundation

/// The automatic mosaic of one editor window (F-103, M6.2): the detection that is under way or
/// over, and what the user sees of it (the button on the main bar, the veil over the picture, the
/// short note at the bottom).
///
/// What the user sees follows from a few facts, and none of it is kept twice: the button from
/// "is it detecting" and the regions in the state, the veil from "is it detecting" and the time
/// since it began. While it detects, the Copy and the Save of the editor do not work: they ask
/// `isDetecting`, and a picture leaves the editor only after the user could see the regions. Who
/// began the detection does not matter: a tap on the button and an editor that opened before the
/// result was there are the same thing, with the same veil.
@MainActor
final class AutoMosaic: ObservableObject {
    /// The short note at the bottom of the editor.
    enum Toast: Equatable {
        /// Regions were put on: how many.
        case applied(Int)
        /// Detection finished and found nothing.
        case nothingFound
        /// Detection found something, and the mosaics that are there cover all of it.
        case alreadyCovered
        /// Detection failed; the picture is as it was.
        case failed
    }

    /// What the button on the main bar is. It is worked out, not kept.
    enum ButtonState: Equatable {
        /// No regions, not detecting: a tap detects.
        case idle
        /// Detecting: the button is dimmed and a tap does nothing. The capsule on the picture says
        /// what is going on, and it has the Stop.
        case detecting
        /// Regions that nobody touched are on the picture, so many: a tap takes them off.
        case hasRegions(Int)

        init(isDetecting: Bool, regions: Int) {
            if isDetecting {
                self = .detecting
            } else {
                self = regions > 0 ? .hasRegions(regions) : .idle
            }
        }

        /// Whether the button can be used: in every state but detecting.
        var isEnabled: Bool { self != .detecting }
    }

    /// What finds the regions: the detector, or what an earlier detection of the same picture
    /// left. It runs off the main thread, and ends with `CancellationError` when it is cancelled.
    typealias Detect = @Sendable () async throws -> [SensitiveRegion]

    /// How long a detection has to take before the veil shows: one that is quicker than this is
    /// over before anyone could read what the veil says.
    static let veilDelay: Duration = .milliseconds(200)

    /// How long the note stays.
    static let toastDuration: Duration = .seconds(3)

    let state: EditorState
    /// Where the lever position and the custom combination are remembered; nil remembers nothing.
    private let memory: EditorStyleMemory?
    /// Whether the four-position card is open. The state owns it, as it owns the tool cards;
    /// this is only a read of that state. The button's pressed look is still the regions on the
    /// picture; the card is the control panel.
    var isCardOpen: Bool { state.isSmartCardOpen }
    /// Whether the lever has the keyboard, so arrows change the position instead of nudging.
    @Published var leverFocused = false

    /// Whether the picture is being detected: from the start until the regions are on, or until
    /// it failed or was stopped. A result that came while the user was dragging or typing is
    /// not over yet; it goes on when the drag or the typing ends. The Copy and the Save of the
    /// editor do not work meanwhile, and the button on the bar is dimmed.
    @Published private(set) var isDetecting = false

    /// Whether the veil is on the picture: only while it detects, and only after `veilDelay`.
    @Published private(set) var isVeilShown = false

    /// The note at the bottom, until it goes. A note that says what the one before said is
    /// published again: it is a new note all the same, which the picture shows by fading it in
    /// again.
    @Published private(set) var toast: Toast?
    /// Whether the last detection failed, until another detection begins or succeeds. The card
    /// shows it even after the short note is gone.
    @Published private(set) var didFail = false

    /// The detection that is under way, for a test to wait for.
    private(set) var detection: Task<Void, Never>?

    /// The wait before the veil shows, for a test to wait for.
    private(set) var veilTimer: Task<Void, Never>?

    /// The time that the note stays, for a test to wait for.
    private(set) var toastTimer: Task<Void, Never>?

    private let detect: Detect
    private let sleep: @Sendable (Duration) async -> Void
    /// What the last detection found, kept so that a tap after "clear" puts the same regions on
    /// again without detecting again. A failure is not kept; nothing was found out.
    private var lastRegions: [SensitiveRegion]?
    /// The history revision a detection started at; a result after undo/redo is thrown away.
    private var detectionRevision = 0
    /// Which detection is the current one. A stop and a close make the next number, so that
    /// whatever the one before reports late is known and thrown away.
    private var generation = 0
    private var subscriptions: Set<AnyCancellable> = []

    init(
        state: EditorState,
        detect: @escaping Detect,
        memory: EditorStyleMemory? = nil,
        sleep: @escaping @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        self.state = state
        self.detect = detect
        self.memory = memory
        self.sleep = sleep
        if let memory {
            state.initializeSmart(memory.smartInitialSettings())
        }
        // Another tool or a selected object takes the card's place: there is one control card.
        state.$tool.dropFirst().sink { [weak self] _ in
            MainActor.assumeIsolated { self?.closeCard() }
        }
        .store(in: &subscriptions)
        state.$selection.dropFirst().sink { [weak self] selected in
            MainActor.assumeIsolated {
                if selected != nil { self?.closeCard() }
            }
        }
        .store(in: &subscriptions)
        state.canvasPresses.sink { [weak self] in
            MainActor.assumeIsolated { self?.closeCard() }
        }
        .store(in: &subscriptions)
        state.$isSmartCardOpen.dropFirst().sink { [weak self] open in
            MainActor.assumeIsolated { self?.cardOpenChanged(open) }
        }
        .store(in: &subscriptions)
    }

    /// Whether an output must wait: a detection is under way for categories the lever covers.
    /// Off, or a custom combination with nothing selected, does not hold the picture.
    var blocksOutput: Bool {
        isDetecting && !state.smartSelectedCategories.isEmpty
    }

    private var customFallback: Set<SensitiveCategory> {
        memory?.smartCustomFallback() ?? SmartPreset.standard.categories(custom: nil)
    }

    var buttonState: ButtonState {
        ButtonState(isDetecting: isDetecting, regions: state.autoRegionCount)
    }

    // MARK: What the user does

    /// The button on the main bar: opens or closes the card. The first open detects when there
    /// is nothing cached and the lever is not off. Clearing is the off position, not the button.
    func buttonTapped() {
        guard buttonState.isEnabled else { return }
        state.pressSmartCard()
    }

    /// Opens the card. What opening means (focus, first detection) is the state subscription's.
    func openCard() {
        state.setSmartCardOpen(true)
    }

    /// Closes the card, keeping the effect. What closing means is the state subscription's.
    func closeCard() {
        state.setSmartCardOpen(false)
    }

    /// The one place that reacts to the card opening or closing, whoever asked for it.
    private func cardOpenChanged(_ open: Bool) {
        if open {
            leverFocused = true
            if state.smartTargets.isEmpty, state.smartSettings.preset.isNonOff, !isDetecting {
                start()
            }
        } else {
            if state.isSmartLeverDragging {
                state.endSmartLeverDrag(commit: false)
            }
            leverFocused = false
        }
    }

    /// Chooses a position of the lever. Off cancels the detection and takes the smart regions off;
    /// the other positions reuse the cached targets, and detect when there are none.
    func selectPreset(_ preset: SmartPreset) {
        guard state.selectSmartPreset(preset, customFallback: customFallback) else { return }
        afterPresetCommit()
    }

    /// Toggles one category of the custom combination.
    func toggleCategory(_ category: SensitiveCategory) {
        guard state.toggleSmartCategory(category) else { return }
        memory?.rememberSmartPreset(.custom)
        memory?.rememberSmartCustom(state.smartSettings.custom ?? [])
        if state.smartTargets.isEmpty, !isDetecting { start() }
    }

    /// A lever drag begins.
    func beginLeverDrag() {
        state.beginSmartLeverDrag()
    }

    /// A lever drag previews a position, without memory and without a step of the history.
    func previewLever(_ index: Int) {
        let preset = Self.preset(at: index)
        state.previewSmartPreset(preset, customFallback: customFallback)
    }

    /// A lever drag is released: one step, then memory.
    func commitLeverDrag() {
        state.endSmartLeverDrag(commit: true)
        afterPresetCommit()
    }

    /// Esc during a lever drag: restore the position before the drag.
    func cancelLeverDrag() {
        state.endSmartLeverDrag(commit: false)
    }

    /// Arrows while the lever has the keyboard.
    func moveLever(by delta: Int) {
        let all = SmartPreset.allCases
        guard let index = all.firstIndex(of: state.smartSettings.preset) else { return }
        let next = min(max(index + delta, 0), all.count - 1)
        selectPreset(all[next])
    }

    static func preset(at index: Int) -> SmartPreset {
        let all = SmartPreset.allCases
        return all[min(max(index, 0), all.count - 1)]
    }

    private func afterPresetCommit() {
        let preset = state.smartSettings.preset
        if preset == .off {
            stop()
        } else {
            memory?.rememberSmartPreset(preset)
            if preset == .custom {
                memory?.rememberSmartCustom(state.smartSettings.custom ?? [])
            }
            if state.smartTargets.isEmpty, !isDetecting { start() }
        }
    }

    /// Puts regions on: the ones the last detection found, or when there are none, detects. Does
    /// nothing while it detects. The regions that are known go on at once, as the tap asks for: a
    /// text that is being typed ends first, for a click on the bar is a click outside the text. A
    /// drag that is going on is waited for, not cut into.
    func start() {
        guard !isDetecting else { return }
        if let lastRegions {
            let mine = generation
            let revision = state.smartRevision
            state.endTextEditing()
            state.whenIdle { [weak self] in
                guard let self, mine == self.generation,
                    revision == self.state.smartRevision, self.state.autoRegionCount == 0
                else { return }
                self.put(lastRegions)
            }
        } else {
            detectAfresh()
        }
    }

    /// Stops the detection. What the detector finds after this is thrown away: it may take a
    /// moment to notice that it was told to stop.
    func stop() {
        guard isDetecting else { return }
        generation += 1
        detection?.cancel()
        endDetecting()
    }

    /// The window is closing: the detection, the wait and the note are over.
    func cancel() {
        stop()
        toastTimer?.cancel()
        toastTimer = nil
        toast = nil
        state.setSmartCardOpen(false)
        leverFocused = false
        subscriptions.removeAll()
    }

    /// The picture that is kept has changed (the selection of a quick edit, M11.7): a detection
    /// of the old one is of no use, and what it found is not kept for a second tap.
    func pictureChanged() {
        stop()
        lastRegions = nil
    }

    /// The picture has changed and the old automatic regions are not of the new one: take them
    /// off too, and let the note go. What the user made or changed stays.
    func reset() {
        pictureChanged()
        toastTimer?.cancel()
        toastTimer = nil
        toast = nil
        state.resetSmartTargets()
    }

    // MARK: Detecting

    private func detectAfresh() {
        didFail = false
        generation += 1
        let mine = generation
        detectionRevision = state.smartRevision
        isDetecting = true
        let detect = self.detect
        let sleep = self.sleep
        veilTimer = Task { [weak self] in
            await sleep(Self.veilDelay)
            guard !Task.isCancelled else { return }
            self?.showVeil(for: mine)
        }
        detection = Task { [weak self] in
            let outcome: Result<[SensitiveRegion], any Error>
            do {
                outcome = .success(try await detect())
            } catch {
                outcome = .failure(error)
            }
            self?.receive(outcome, from: mine)
        }
    }

    private func showVeil(for mine: Int) {
        guard mine == generation, isDetecting else { return }
        isVeilShown = true
    }

    private func receive(_ outcome: Result<[SensitiveRegion], any Error>, from mine: Int) {
        guard mine == generation, detectionRevision == state.smartRevision else { return }
        switch outcome {
        case .success(let regions):
            // What the user is doing is not interrupted: a drag or a text that is being typed is
            // over first. Until then the button, the veil, the Copy and the Save are as they were.
            state.whenIdle { [weak self] in
                guard let self, mine == self.generation,
                    self.detectionRevision == self.state.smartRevision
                else { return }
                self.put(regions)
            }
        case .failure:
            didFail = true
            endDetecting()
            show(.failed)
        }
    }

    /// Puts the regions on the picture and says how it went. Whatever has covered them since is
    /// left as it is; so is what is there.
    private func put(_ regions: [SensitiveRegion]) {
        didFail = false
        lastRegions = regions
        state.setSmartTargets(SmartMosaicModel.targets(from: regions))
        let added = state.autoRegionCount
        endDetecting()
        if regions.isEmpty {
            show(.nothingFound)
        } else {
            show(added > 0 ? .applied(added) : .alreadyCovered)
        }
    }

    /// Whatever there is to end ends; what is not on is not published again.
    private func endDetecting() {
        if isDetecting { isDetecting = false }
        if isVeilShown { isVeilShown = false }
        veilTimer?.cancel()
        veilTimer = nil
        detection = nil
    }

    // MARK: The note

    private func show(_ toast: Toast) {
        toastTimer?.cancel()
        self.toast = toast
        let sleep = self.sleep
        toastTimer = Task { [weak self] in
            await sleep(Self.toastDuration)
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }
}
