import Combine
import Foundation

/// The automatic mosaic of one editor window (F-103, M6.2): the detection that is under way or
/// over, what the user sees of it (the button on the main bar, the veil over the picture, the
/// short note at the bottom), and the Copy or Save that waits for it.
///
/// What the user sees follows from a few facts, and none of it is kept twice: the button from
/// "is it detecting" and the regions in the state, the veil from "is it detecting" and the time
/// since it began, the words on the veil from what waits. Who began the detection does not
/// matter: a tap on the button and an editor that opened before the result was there are the
/// same thing, with the same veil.
@MainActor
final class AutoMosaic: ObservableObject {
    /// What the user asked of the editor while it detects, to be done when the regions are on.
    enum Export: Equatable {
        case copy
        case save
    }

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
        /// Detecting: a tap stops it.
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

        /// The most the number on the button says: there is only so much room.
        static let badgeLimit = 99

        /// The number on the button; more than `badgeLimit` is "99+".
        var badge: String? {
            guard case .hasRegions(let count) = self else { return nil }
            return count > Self.badgeLimit ? "\(Self.badgeLimit)+" : "\(count)"
        }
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

    /// Whether the picture is being detected: from the start until the regions are on, or until
    /// it failed or was stopped. A result that came while the user was dragging or typing is
    /// not over yet; it goes on when the drag or the typing ends.
    @Published private(set) var isDetecting = false

    /// Whether the veil is on the picture: only while it detects, and only after `veilDelay`.
    @Published private(set) var isVeilShown = false

    /// The Copy or the Save that waits for the detection, and goes when the regions are on.
    @Published private(set) var queued: Export?

    /// The note at the bottom, until it goes. A note that says what the one before said is
    /// published again: it is a new note all the same, which the picture shows by fading it in
    /// again.
    @Published private(set) var toast: Toast?

    /// What lets the queued Copy or Save go. The session that does them sets it.
    var perform: @MainActor (Export) -> Void = { _ in }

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
    /// Which detection is the current one. A stop and a close make the next number, so that
    /// whatever the one before reports late is known and thrown away.
    private var generation = 0

    init(
        state: EditorState,
        detect: @escaping Detect,
        sleep: @escaping @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        self.state = state
        self.detect = detect
        self.sleep = sleep
    }

    var buttonState: ButtonState {
        ButtonState(isDetecting: isDetecting, regions: state.autoRegionCount)
    }

    // MARK: What the user does

    /// The button on the main bar: stops the detection, takes the regions off, or puts them on.
    func buttonTapped() {
        switch buttonState {
        case .detecting: stop()
        case .hasRegions: state.clearAutoRegions()
        case .idle: start()
        }
    }

    /// Puts regions on: the ones the last detection found, or when there are none, detects. Does
    /// nothing while it detects. The regions that are known go on at once, as the tap asks for: a
    /// text that is being typed ends first, for a click on the bar is a click outside the text. A
    /// drag that is going on is waited for, not cut into.
    func start() {
        guard !isDetecting else { return }
        if let lastRegions {
            state.endTextEditing()
            state.whenIdle { [weak self] in
                // A second tap that waited too is the same wish: the first has put them on.
                guard let self, self.state.autoRegionCount == 0 else { return }
                self.put(lastRegions)
            }
        } else {
            detectAfresh()
        }
    }

    /// Stops the detection, and with it the Copy or Save that waited. What the detector finds
    /// after this is thrown away: it may take a moment to notice that it was told to stop.
    func stop() {
        guard isDetecting else { return }
        generation += 1
        detection?.cancel()
        endDetecting()
        queued = nil
    }

    /// The window is closing: the detection, the wait and the note are over.
    func cancel() {
        stop()
        toastTimer?.cancel()
        toastTimer = nil
        toast = nil
    }

    /// Holds a Copy or a Save until the regions are on, when it is detecting. Returns whether it
    /// did; when it did not, the caller does the Copy or the Save now. The last one asked for is
    /// the one that waits.
    func queueIfDetecting(_ export: Export) -> Bool {
        guard isDetecting else { return false }
        queued = export
        return true
    }

    // MARK: Detecting

    private func detectAfresh() {
        generation += 1
        let mine = generation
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
        guard mine == generation else { return }
        switch outcome {
        case .success(let regions):
            // What the user is doing is not interrupted: a drag or a text that is being typed is
            // over first. Until then the button, the veil and the Copy or Save that waits are
            // as they were.
            state.whenIdle { [weak self] in
                guard let self, mine == self.generation else { return }
                self.put(regions)
                self.runQueued()
            }
        case .failure:
            endDetecting()
            queued = nil
            show(.failed)
        }
    }

    /// Puts the regions on the picture and says how it went. Whatever has covered them since is
    /// left as it is; so is what is there.
    private func put(_ regions: [SensitiveRegion]) {
        lastRegions = regions
        let added = state.addAutoRegions(regions.map(\.rect))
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

    private func runQueued() {
        guard let export = queued else { return }
        queued = nil
        perform(export)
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
