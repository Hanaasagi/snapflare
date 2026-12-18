import AppKit
import Combine
import SwiftUI

/// A list of recent screenshots for the previews of the drawer. It copies and deletes without
/// touching anything: a copy only says it has succeeded.
@MainActor
final class PreviewDrawerRecents: DrawerRecents {
    private(set) var records: [RecentRecord]
    private(set) var copiedID: String?
    private var recordsHandlers: [@MainActor ([RecentRecord]) -> Void] = []
    private var copiedHandlers: [@MainActor (String?) -> Void] = []

    init(records: [RecentRecord]) {
        self.records = records
    }

    var retention: RecentRetention { .standard }

    func prune() async {}

    /// A preview has no window to show a picture large in.
    func original(of id: String) async -> CGImage? { nil }

    func copy(_ id: String) {
        copiedID = id
        for handler in copiedHandlers { handler(id) }
    }

    func edit(_ id: String) {}

    func pin(_ id: String, from tile: CGRect) {}

    /// A preview carries nothing away.
    func dragPromise(for id: String) -> ScreenshotFilePromise? { nil }

    func delete(_ id: String) {
        records.removeAll { $0.id == id }
        for handler in recordsHandlers { handler(records) }
    }

    func observeRecords(
        _ handler: @escaping @MainActor ([RecentRecord]) -> Void
    ) -> AnyCancellable {
        recordsHandlers.append(handler)
        return AnyCancellable {}
    }

    func observeCopied(_ handler: @escaping @MainActor (String?) -> Void) -> AnyCancellable {
        copiedHandlers.append(handler)
        return AnyCancellable {}
    }
}

/// Everything else the drawer's controller needs, as nothing: no window, no keys, no watching,
/// and a clock that never runs what is scheduled on it, so that a check stays on its tile.
@MainActor
private final class PreviewDrawerWindow: DrawerWindowing {
    func rise(to frame: CGRect) {}
    func resize(to frame: CGRect) {}
    func stepAside() {}
    func fall() {}
}

@MainActor
private final class PreviewDrawerPeek: DrawerPeeking {
    func show(_ picture: CGImage, layout: PeekGeometry.Layout) {}
    func hide() {}
}

@MainActor
private final class PreviewSessionKeys: SessionKeyBackend {
    var onEvent: (@MainActor (_ id: UInt32, _ pressed: Bool) -> Void)?
    func register(_ binding: HotKeyBinding, id: UInt32) -> Bool { true }
    func unregister(id: UInt32) {}
}

@MainActor
private final class PreviewScheduler: Scheduler {
    func schedule(
        after delay: TimeInterval, every interval: TimeInterval?,
        _ action: @escaping @MainActor () -> Void
    ) -> ScheduledWork {
        ScheduledWork {}
    }
}

/// The drawer itself, the real strip and window content, in a preview: a controller on made-up
/// records, put in the state a preview wants. What the pointer, the keys and the window do is
/// not here: they are for the tests and for L4.
struct PreviewDrawerHost: NSViewRepresentable {
    /// A laptop of 1512 × 982 points, with the menu bar above 958.
    static let screen = DrawerScreen(
        frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        visible: CGRect(x: 0, y: 0, width: 1512, height: 958))

    var count: Int
    /// The records that cannot be read, counted from the newest.
    var damaged: Set<Int> = []
    /// How old the newest record is, in seconds, and how far apart the records are.
    var firstAge: TimeInterval = 20
    var spacing: TimeInterval = 540
    /// How many keys of "next" the preview presses, after scrolling by `scrolled` points.
    var presses = 0
    var scrolled: CGFloat = 0
    /// The tile the pointer rests on, which shows its buttons.
    var hovering: Int?
    /// Whether the selected tile has just been copied.
    var copied = false
    var shortcut: String? = "⌃⌥D"
    /// Whether the drawer is glass, where there is glass. The popover material that macOS 14 and 15
    /// have is `false`.
    var glass = DrawerGlass.isAvailable

    /// The size of the drawer for `count` records on the screen of the previews.
    static func size(count: Int) -> CGSize {
        DrawerGeometry.frame(count: count, screen: screen.frame, visible: screen.visible).size
    }

    func makeNSView(context: Context) -> NSView {
        makeContent()
    }

    func updateNSView(_ view: NSView, context: Context) {}

    /// The drawer's content, with its controller put in the state this preview asks for.
    func makeContent() -> DrawerContentView {
        let recents = PreviewDrawerRecents(
            records: PreviewDrawer.records(
                count: count, firstAge: firstAge, spacing: spacing, damaged: damaged))
        let screen = Self.screen
        let controller = DrawerController(
            recents: recents, windowing: PreviewDrawerWindow(), peeking: PreviewDrawerPeek(),
            keys: PreviewSessionKeys(), scheduler: PreviewScheduler(),
            triggers: DrawerTriggers(start: { _, _ in }, stop: {}),
            environment: DrawerEnvironment(
                screen: { screen }, triggerModifiers: { [.control, .option] },
                isCapturing: { false }, reduceMotion: { true },
                now: { Date.timeIntervalSinceReferenceDate }, date: { Date() },
                dismissOthers: {}))
        let content = DrawerContentView(
            controller: controller,
            thumbnails: RecentThumbnails { id in PreviewDrawer.picture(for: id) },
            shortcut: { shortcut }, glass: glass)
        content.frame = CGRect(origin: .zero, size: Self.size(count: count))
        controller.toggle()
        if scrolled != 0 { controller.wheel(by: scrolled) }
        for _ in 0..<presses { controller.press(.next) }
        if let hovering {
            let point = CGPoint(
                x: DrawerGeometry.cellFrame(hovering, offset: controller.offset).midX,
                y: DrawerGeometry.cellOriginY + DrawerGeometry.cellHeight / 2)
            controller.pointerMoved(to: CGPoint(x: point.x - 10, y: point.y), over: hovering)
            controller.pointerMoved(to: point, over: hovering)
        }
        if copied { controller.press(.copy) }
        return content
    }
}

// MARK: - Previews

private struct OnDesktop<Content: View>: View {
    let size: CGSize
    @ViewBuilder var content: Content

    var body: some View {
        content
            .frame(width: size.width, height: size.height)
            .padding(40)
            .background(
                LinearGradient(
                    colors: [
                        Color(red: 0.25, green: 0.45, blue: 0.85),
                        Color(red: 0.7, green: 0.35, blue: 0.6),
                    ],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
    }
}

/// A desktop that is as busy as one gets, stripes and dots and large letters: the worst thing a
/// drawer that you can see through meets.
private struct BusyDesktop<Content: View>: View {
    let size: CGSize
    @ViewBuilder var content: Content

    var body: some View {
        content
            .frame(width: size.width, height: size.height)
            .padding(40)
            .background {
                ZStack {
                    LinearGradient(
                        colors: [.green, .yellow, .red], startPoint: .bottomLeading,
                        endPoint: .topTrailing)
                    ForEach(0..<24, id: \.self) { index in
                        Circle()
                            .fill(
                                Color(hue: Double(index) / 24, saturation: 0.85, brightness: 0.95)
                                    .opacity(0.8)
                            )
                            .frame(width: 30 + CGFloat(index % 5) * 18)
                            .offset(
                                x: CGFloat((index * 97) % 700) - 350,
                                y: CGFloat((index * 53) % 240) - 120)
                    }
                    HStack(spacing: 14) {
                        ForEach(0..<40, id: \.self) { _ in
                            Rectangle().fill(Color.black.opacity(0.3)).frame(width: 7)
                        }
                    }
                    .rotationEffect(.degrees(30))
                    Text("Quarterly report 12:30")
                        .font(.system(size: 54, weight: .heavy))
                        .foregroundStyle(.white)
                }
                .clipped()
            }
    }
}

@MainActor
private func drawer(_ host: PreviewDrawerHost) -> some View {
    OnDesktop(size: PreviewDrawerHost.size(count: host.count)) { host }
}

@MainActor
private func drawerOnBusyDesktop(_ host: PreviewDrawerHost) -> some View {
    BusyDesktop(size: PreviewDrawerHost.size(count: host.count)) { host }
}

#Preview("1 tile") { drawer(PreviewDrawerHost(count: 1)) }
#Preview("3 tiles, the middle one selected") { drawer(PreviewDrawerHost(count: 3, presses: 1)) }
#Preview("6 tiles, the last one selected") { drawer(PreviewDrawerHost(count: 6, presses: 5)) }
#Preview("7 tiles, the row scrolls") { drawer(PreviewDrawerHost(count: 7)) }
#Preview("Hundreds of tiles, scrolled to the middle") {
    drawer(PreviewDrawerHost(count: 300, presses: 1, scrolled: 20_000))
}
#Preview("Hovering: Copy, Pin and Delete") { drawer(PreviewDrawerHost(count: 6, hovering: 2)) }
#Preview("Copied: the check") { drawer(PreviewDrawerHost(count: 6, copied: true)) }
#Preview("Damaged records") { drawer(PreviewDrawerHost(count: 6, damaged: [1, 3], presses: 1)) }
#Preview("Hovering a damaged record: only Delete") {
    drawer(PreviewDrawerHost(count: 6, damaged: [2], hovering: 2))
}
#Preview("Empty, shortcut set") { drawer(PreviewDrawerHost(count: 0)) }
#Preview("Empty, no shortcut set") { drawer(PreviewDrawerHost(count: 0, shortcut: nil)) }
#Preview("Dark") {
    drawer(PreviewDrawerHost(count: 6, presses: 1, hovering: 3))
        .environment(\.colorScheme, .dark)
}
#Preview("Glass over a busy desktop") {
    drawerOnBusyDesktop(PreviewDrawerHost(count: 6, presses: 1))
}
#Preview("Glass over a busy desktop, dark") {
    drawerOnBusyDesktop(PreviewDrawerHost(count: 6, presses: 1, hovering: 3))
        .environment(\.colorScheme, .dark)
}
#Preview("Empty, over a busy desktop") { drawerOnBusyDesktop(PreviewDrawerHost(count: 0)) }
#Preview("Empty, over a busy desktop, dark") {
    drawerOnBusyDesktop(PreviewDrawerHost(count: 0)).environment(\.colorScheme, .dark)
}
#Preview("The popover material of macOS 14 and 15") {
    drawer(PreviewDrawerHost(count: 6, presses: 1, hovering: 3, glass: false))
}
#Preview("The popover material, dark") {
    drawer(PreviewDrawerHost(count: 6, presses: 1, hovering: 3, glass: false))
        .environment(\.colorScheme, .dark)
}
#Preview("简体中文") {
    drawer(PreviewDrawerHost(count: 6, presses: 1, hovering: 3))
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
#Preview("Long English time texts") {
    drawer(
        PreviewDrawerHost(count: 6, firstAge: 6 * 86400, spacing: 3600, presses: 1)
    )
    .environment(\.locale, Locale(identifier: "en_US"))
}
