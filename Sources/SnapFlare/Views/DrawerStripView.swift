import AppKit
import SwiftUI

/// The row of tiles of the drawer, and everything the pointer does on it. See F-013 (TD-6).
///
/// The row is not an `NSScrollView`. Where it is scrolled to belongs to `DrawerController`, which
/// also moves it for the keys and glides it, so that nothing else moves it and nothing fights
/// over it. This view puts each tile where the controller says it is, scrolls by what the wheel
/// says, and tells the controller what the pointer does.
///
/// A tile is drawn by SwiftUI (`DrawerTileContent`) in a pooled `NSHostingView`, and only the
/// tiles that are in view, and one more on each side, have one. A week of screenshots is hundreds
/// of records, and none of them costs anything until it scrolls in. The hosting views take no
/// events: this view is the one target for the pointer, so a click never depends on what SwiftUI
/// does in a window that is never key.
///
/// It is also where a drag out of the drawer comes from: a press on a picture that travels far
/// enough starts a drag session, and the controller is told when the session begins and ends.
@MainActor
final class DrawerStripView: NSView, NSViewToolTipOwner, NSDraggingSource {
    /// What is under a point of the drawer: a tile, and what a press there means.
    struct Hit: Equatable {
        let index: Int
        let target: DrawerGeometry.Target
    }

    /// How far one notch of a mouse wheel scrolls the row, in points. A trackpad reports points.
    static let wheelStep: CGFloat = 12
    /// How wide the fade is at an edge past which the row goes on.
    static let fadeWidth: CGFloat = 28
    /// How many tiles outside the view have a hosting view, on each side.
    private static let overscan = 1
    /// How many tiles outside the view have their pictures decoded ahead, on each side.
    private static let lookahead = 6

    /// What a tile was last given to draw, so that it is given something only when that changes.
    private struct Look: Equatable {
        var id: String
        var picture: ObjectIdentifier?
        var isSelected: Bool
        var buttons: DrawerGeometry.Buttons
        var isChecked: Bool
        /// The captions change by the minute.
        var minute: Int
    }

    private typealias Tile = NSHostingView<LanguageRoot<DrawerTileContent>>

    private let controller: DrawerController
    private let thumbnails: RecentThumbnails
    private var locale: Locale
    private let now: @MainActor () -> Date

    private var tiles: [Int: Tile] = [:]
    private var looks: [Int: Look] = [:]
    private var spare: [Tile] = []
    /// The pictures that are asked for and have not arrived.
    private var tickets: [String: RecentThumbnails.Ticket] = [:]
    /// The pictures that could not be decoded. They are not asked for again until the drawer
    /// opens again.
    private var failed: Set<String> = []
    private var prefetched: Range<Int>?
    private var wasOpen = false
    /// Where the pointer is, while it is over the drawer.
    private var pointer: CGPoint?
    /// What a press began on, until it ends or turns into a drag.
    private var pressed: Hit?
    /// Where the press began, to tell a click from the start of a drag.
    private var pressStart: CGPoint?
    private var link: CADisplayLink?
    private let fadeMask = CAGradientLayer()
    private var toolTipTag: NSView.ToolTipTag?

    /// How wide the fades at the two ends are now: nothing where the row cannot scroll that way.
    private(set) var fades: (leading: CGFloat, trailing: CGFloat) = (0, 0)

    /// Starts the drag session of a press that turned into a drag, with what it carries. Nil
    /// means the real one; tests replace it, because a real session needs the screen.
    var startDrag: ((_ event: NSEvent, _ item: NSDraggingItem) -> Void)?

    /// - Parameters:
    ///   - locale: What the tooltips and VoiceOver speak in.
    ///   - now: The time that the captions count from.
    init(
        controller: DrawerController, thumbnails: RecentThumbnails, locale: Locale = .current,
        now: @escaping @MainActor () -> Date = { Date() }
    ) {
        self.controller = controller
        self.thumbnails = thumbnails
        self.locale = locale
        self.now = now
        super.init(frame: .zero)
        wantsLayer = true
        fadeMask.startPoint = CGPoint(x: 0, y: 0.5)
        fadeMask.endPoint = CGPoint(x: 1, y: 0.5)
        fadeMask.colors = [CGFloat(0), 1, 1, 0].map { CGColor(gray: 0, alpha: $0) }
        layer?.mask = fadeMask
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    // MARK: - What is drawn

    /// The tiles that have a hosting view now, in order.
    var tileIndexes: [Int] { tiles.keys.sorted() }

    /// Where the hosting view of a tile is, for a tile that has one.
    func slotFrame(_ index: Int) -> CGRect? { tiles[index]?.frame }

    /// What a tile was last given to draw, for a tile that has a hosting view.
    func shown(at index: Int) -> DrawerTileContent? { tiles[index]?.rootView.content }

    /// Speaks the app's language for the tooltips and VoiceOver, which are asked again
    /// on hover and on demand (F-009, ADR-057). The tiles themselves follow LanguageRoot.
    func applyLocale(_ locale: Locale) {
        self.locale = locale
    }

    /// Puts the tiles where the controller says the row is, and gives each what to show. It is
    /// called whenever something that is drawn changes, and for every frame of an animation.
    func update() {
        let records = controller.records
        let offset = controller.offset
        let shift = controller.nudgeShift()
        if controller.isOpen && !wasOpen { opened() }
        wasOpen = controller.isOpen

        let range = DrawerGeometry.visibleRange(
            count: records.count, offset: offset, viewport: bounds.width, overscan: Self.overscan)
        for index in tiles.keys where !range.contains(index) { retire(index) }
        let minute = Int(now().timeIntervalSince1970 / 60)
        for index in range {
            let record = records[index]
            let hosting = tile(at: index, record: record)
            hosting.frame = DrawerGeometry.cellFrame(index, offset: offset)
                .offsetBy(dx: shift, dy: 0)
                .insetBy(dx: -DrawerGeometry.rowInset, dy: -DrawerGeometry.rowInset)
            let picture = picture(of: record)
            let look = Look(
                id: record.id, picture: picture.map(ObjectIdentifier.init),
                isSelected: controller.selected == index, buttons: controller.buttons(for: index),
                isChecked: controller.checked == record.id, minute: minute)
            if looks[index] != look {
                looks[index] = look
                hosting.rootView = LanguageRoot {
                    DrawerTileContent(
                        record: record, picture: picture, isSelected: look.isSelected,
                        buttons: look.buttons, isChecked: look.isChecked, now: now())
                }
            }
        }
        prefetch(around: range, records: records)
        updateFade(count: records.count, offset: offset)
        followPointer()
        updateLink()
    }

    private func opened() {
        failed.removeAll()
        pointer = nil
        pressed = nil
    }

    // MARK: Tiles

    private func tile(at index: Int, record: RecentRecord) -> Tile {
        if let tile = tiles[index] { return tile }
        let tile =
            spare.popLast()
            ?? {
                let hosting = Tile(
                    rootView: LanguageRoot {
                        DrawerTileContent(record: record, picture: nil, now: now())
                    })
                // The frame is the strip's to set, and no event is the tile's to take.
                hosting.sizingOptions = []
                addSubview(hosting)
                return hosting
            }()
        tile.isHidden = false
        tiles[index] = tile
        return tile
    }

    private func retire(_ index: Int) {
        guard let tile = tiles.removeValue(forKey: index) else { return }
        if let id = looks.removeValue(forKey: index)?.id,
            let ticket = tickets.removeValue(forKey: id)
        {
            thumbnails.cancel(ticket)
        }
        tile.isHidden = true
        spare.append(tile)
    }

    // MARK: Pictures

    /// The picture of a record, if it is decoded. If it is not, it is asked for, and `update`
    /// runs again when it comes.
    private func picture(of record: RecentRecord) -> CGImage? {
        guard !record.isDamaged else { return nil }
        if let image = thumbnails.image(for: record.id) { return image }
        if tickets[record.id] == nil, !failed.contains(record.id) {
            let id = record.id
            tickets[id] = thumbnails.request(id) { [weak self] image in
                self?.arrived(image, for: id)
            }
        }
        return nil
    }

    private func arrived(_ image: CGImage?, for id: String) {
        tickets[id] = nil
        if image == nil { failed.insert(id) }
        update()
    }

    /// Asks for the pictures a little beyond the view as well, so that a scroll finds them done.
    private func prefetch(around range: Range<Int>, records: [RecentRecord]) {
        let wanted =
            max(
                0, range.lowerBound - Self.lookahead)..<min(
                records.count, range.upperBound + Self.lookahead)
        guard wanted != prefetched else { return }
        prefetched = wanted
        thumbnails.prefetch(records[wanted].filter { !$0.isDamaged }.map(\.id))
    }

    // MARK: Fade

    /// The row fades out at an edge past which it goes on, and ends sharply where it ends.
    private func updateFade(count: Int, offset: CGFloat) {
        let maxOffset = DrawerGeometry.maxOffset(count: count, viewport: bounds.width)
        fades = (
            leading: offset > 0.5 ? Self.fadeWidth : 0,
            trailing: offset < maxOffset - 0.5 ? Self.fadeWidth : 0
        )
        let row = max(1, bounds.width - 2 * DrawerGeometry.sideInset)
        // The mask belongs to no view, so it would animate its changes.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fadeMask.frame = CGRect(
            x: DrawerGeometry.sideInset, y: 0, width: row, height: bounds.height)
        fadeMask.locations = [
            0, NSNumber(value: Double(fades.leading / row)),
            NSNumber(value: Double(1 - fades.trailing / row)), 1,
        ]
        CATransaction.commit()
    }

    // MARK: Animation

    /// Frames are drawn while the row glides or nudges, and not otherwise.
    private func updateLink() {
        if controller.isAnimating, window != nil {
            guard link == nil else { return }
            let link = displayLink(target: self, selector: #selector(step(_:)))
            link.add(to: .main, forMode: .common)
            self.link = link
        } else if let link {
            link.invalidate()
            self.link = nil
        }
    }

    @objc private func step(_ link: CADisplayLink) {
        controller.tick()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateLink()
    }

    // MARK: - Layout

    override func layout() {
        super.layout()
        if let toolTipTag { removeToolTip(toolTipTag) }
        toolTipTag = bounds.isEmpty ? nil : addToolTip(bounds, owner: self, userData: nil)
        update()
    }

    // MARK: - Events

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// A press on the drawer never moves its window.
    override var mouseDownCanMoveWindow: Bool { false }

    /// Everything inside is this view's: the tiles are only pictures.
    override func hitTest(_ point: NSPoint) -> NSView? {
        bounds.contains(convert(point, from: superview)) ? self : nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(
            NSTrackingArea(
                rect: .zero,
                options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) {
        mouseMoved(with: event)
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        pointer = point
        controller.pointerMoved(to: point, over: tileIndex(at: point))
    }

    override func mouseExited(with event: NSEvent) {
        pointer = nil
        controller.hoverChanged(to: nil)
    }

    override func scrollWheel(with event: NSEvent) {
        // A vertical wheel scrolls the row too. The wheel and the trackpad scroll the content
        // along with the fingers, so the row moves the other way from the delta.
        let horizontal = event.scrollingDeltaX
        let vertical = event.scrollingDeltaY
        var delta = abs(horizontal) >= abs(vertical) ? horizontal : vertical
        if !event.hasPreciseScrollingDeltas { delta *= Self.wheelStep }
        controller.wheel(by: -delta)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        pressStart = point
        pressed = hit(at: point)
    }

    /// A press on a picture that travels far enough is a drag out of the drawer, and is no click
    /// any more, whether or not there is anything to drag. A press on a button is never a drag.
    override func mouseDragged(with event: NSEvent) {
        guard let start = pressStart, let hit = pressed, hit.target == .body else { return }
        guard ThumbnailGeometry.isDrag(from: start, to: convert(event.locationInWindow, from: nil))
        else { return }
        pressed = nil
        pressStart = nil
        guard let promise = controller.dragPromise(forTile: hit.index) else { return }
        let item = dragItem(for: hit.index, promise: promise)
        if let startDrag {
            startDrag(event, item)
        } else {
            beginDraggingSession(with: [item], event: event, source: self)
        }
    }

    /// A click is a press and a release on the same thing: the same tile, and the same button or
    /// none.
    override func mouseUp(with event: NSEvent) {
        defer {
            pressed = nil
            pressStart = nil
        }
        guard let pressed, hit(at: convert(event.locationInWindow, from: nil)) == pressed else {
            return
        }
        controller.click(on: pressed.index, target: pressed.target)
    }

    /// A right click does nothing, and does not reach anything behind.
    override func rightMouseDown(with event: NSEvent) {}
    override func otherMouseDown(with event: NSEvent) {}

    // MARK: Hit testing

    /// The tile under a point, if the point is in the row and not in the insets of the drawer: a
    /// tile that is cut off by the edge of the row cannot be hit where it is cut off.
    private func tileIndex(at point: CGPoint) -> Int? {
        guard point.x >= DrawerGeometry.sideInset,
            point.x <= bounds.width - DrawerGeometry.sideInset
        else { return nil }
        return DrawerGeometry.index(
            at: point, offset: controller.offset, count: controller.records.count)
    }

    /// What a press at `point` would hit: a tile and its button, with the buttons the tile shows.
    func hit(at point: CGPoint) -> Hit? {
        guard let index = tileIndex(at: point) else { return nil }
        let cell = DrawerGeometry.cellFrame(index, offset: controller.offset)
        let local = CGPoint(x: point.x - cell.minX, y: point.y - cell.minY)
        return Hit(
            index: index,
            target: DrawerGeometry.target(at: local, buttons: controller.buttons(for: index)))
    }

    /// When the row scrolls under a pointer that rests, or a tile goes, the tile under the pointer
    /// is another one.
    private func followPointer() {
        guard let pointer else { return }
        let index = tileIndex(at: pointer)
        if index != controller.hovered { controller.hoverChanged(to: index) }
    }

    // MARK: - Dragging out

    /// What the drag carries and what follows the pointer: the promise of the file, and the
    /// picture of the tile without its buttons, ring and time, shown where the picture is.
    func dragItem(for index: Int, promise: NSFilePromiseProvider) -> NSDraggingItem {
        let item = NSDraggingItem(pasteboardWriter: promise)
        let frame = controller.pictureFrame(ofTile: index)
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        let picture =
            controller.records.indices.contains(index)
            ? thumbnails.image(for: controller.records[index].id) : nil
        item.setDraggingFrame(
            frame,
            contents: DrawerPicture.dragImage(of: picture, scale: scale)
                ?? NSImage(size: frame.size))
        return item
    }

    /// A drag out only ever copies: nothing is moved or deleted, wherever it is dropped.
    static func sourceOperationMask(for context: NSDraggingContext) -> NSDragOperation {
        .copy
    }

    /// The session began, and the controller makes room for it. The pointer is forgotten: it is
    /// not where it was when the press began, and when the drawer comes back no tile is hovered
    /// until the pointer moves again.
    func dragWillBegin() {
        pointer = nil
        controller.dragBegan()
    }

    /// The session ended: whether something took what was dropped, or nothing did.
    func dragDidEnd(operation: NSDragOperation) {
        controller.dragEnded(accepted: !operation.isEmpty)
    }

    func draggingSession(
        _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        Self.sourceOperationMask(for: context)
    }

    func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) {
        dragWillBegin()
    }

    func draggingSession(
        _ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation
    ) {
        dragDidEnd(operation: operation)
    }

    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }

    // MARK: - Tooltips

    /// What is under the pointer: a button says what it does, a tile says its whole text.
    func toolTip(at point: NSPoint) -> String {
        guard let hit = hit(at: point), controller.records.indices.contains(hit.index) else {
            return ""
        }
        switch hit.target {
        case .copy: return DrawerText.copyHelp(locale: locale)
        case .pin: return DrawerText.pinHelp(locale: locale)
        case .delete: return DrawerText.deleteHelp(locale: locale)
        case .body:
            return DrawerText.tooltip(
                of: controller.records[hit.index], now: now(), locale: locale)
        }
    }

    func view(
        _ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint,
        userData data: UnsafeMutableRawPointer?
    ) -> String {
        toolTip(at: point)
    }

    // MARK: - Accessibility

    /// A tile for VoiceOver: pressing it edits, and Copy, Pin and Delete are its actions.
    /// VoiceOver finds them without hovering.
    private final class TileElement: NSAccessibilityElement {
        var press: () -> Void = {}

        override func accessibilityPerformPress() -> Bool {
            press()
            return true
        }
    }

    override func isAccessibilityElement() -> Bool { true }

    override func accessibilityRole() -> NSAccessibility.Role? { .list }

    override func accessibilityLabel() -> String? { DrawerText.accessibilityLabel(locale: locale) }

    override func accessibilityChildren() -> [Any]? {
        let records = controller.records
        let date = now()
        return records.indices.map { index in
            let record = records[index]
            let element = TileElement()
            element.setAccessibilityRole(.button)
            element.setAccessibilityLabel(
                DrawerText.tileLabel(of: record, now: date, locale: locale))
            element.setAccessibilityParent(self)
            element.setAccessibilityFrameInParentSpace(
                DrawerGeometry.cellFrame(index, offset: controller.offset))
            element.setAccessibilitySelected(controller.selected == index)
            element.press = { [weak controller] in controller?.click(on: index, target: .body) }
            var actions: [NSAccessibilityCustomAction] = []
            if !record.isDamaged {
                actions.append(
                    NSAccessibilityCustomAction(
                        name: DrawerText.actionName(.copy, locale: locale)
                    ) { [weak controller] in
                        controller?.click(on: index, target: .copy)
                        return true
                    })
                actions.append(
                    NSAccessibilityCustomAction(
                        name: DrawerText.actionName(.pin, locale: locale)
                    ) { [weak controller] in
                        controller?.click(on: index, target: .pin)
                        return true
                    })
            }
            actions.append(
                NSAccessibilityCustomAction(
                    name: DrawerText.actionName(.delete, locale: locale)
                ) { [weak controller] in
                    controller?.click(on: index, target: .delete)
                    return true
                })
            element.setAccessibilityCustomActions(actions)
            return element
        }
    }
}
