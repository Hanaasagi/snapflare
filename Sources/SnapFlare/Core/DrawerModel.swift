import CoreGraphics

/// How the row of tiles is scrolled and how wide the part that shows it is.
struct DrawerViewport: Equatable, Sendable {
    var offset: CGFloat
    var width: CGFloat
}

/// The selection of the drawer, and who has it: what the keys, the wheel, the pointer and the
/// clicks do to it, as a plain value. See F-013 "选中与滚动" and "拉回式".
///
/// There is exactly one selected tile as long as there is a tile. The keyboard and the mouse
/// share the selection, and whoever moved it last has it: the buttons of a tile show only while
/// the mouse has it. The wheel only scrolls; it never moves the selection, so a selection can end
/// up out of sight. The first key after that only brings it back (`scrolledByWheel`).
struct DrawerModel: Equatable, Sendable {
    /// Who moved the selection last.
    enum Owner: Equatable, Sendable {
        case keyboard
        case mouse
    }

    /// The end of the row that a key ran into.
    enum Edge: Equatable, Sendable {
        case leading
        case trailing
    }

    /// What is to be done besides drawing the new state.
    enum Effect: Equatable, Sendable {
        /// Scroll the row so that the tile is fully visible (`DrawerGeometry.revealOffset`).
        case reveal(Int)
        /// A key ran into the end of the row: nudge the row, and do not go on around.
        case bump(Edge)
        /// What a tile is asked to do. Deleting has already taken it out of `records`.
        case copy(String)
        case edit(String)
        case pin(String)
        case delete(String)
        case close
    }

    /// How far the pointer has to travel, all in all, before it takes the selection. A pointer
    /// that has only been jostled stays out of it.
    static let takeoverDistance: CGFloat = 4

    /// The tiles, newest first.
    private(set) var records: [RecentRecord]
    /// The index of the selected tile; nil only when there is none.
    private(set) var selected: Int?
    private(set) var owner = Owner.keyboard
    /// True after the wheel has scrolled the row, until the selection moves, a key does
    /// something, or the mouse takes over. A scroll that a key caused does not set it.
    private(set) var scrolledByWheel = false
    /// Whether the selected tile is shown large (F-013 "空格预览"). It follows the selection,
    /// whoever moves it, and ends when nothing is selected or the selected tile is damaged: a
    /// tile that cannot be read has no preview, and one that is moved off does not bring it back.
    private(set) var isPeeking = false
    /// Where the pointer was last, and how far it has gone since the keyboard or the wheel
    /// last had a say.
    private var pointer: CGPoint?
    private var traveled: CGFloat = 0

    init(records: [RecentRecord]) {
        self.records = records
        selected = records.isEmpty ? nil : 0
    }

    var selectedRecord: RecentRecord? {
        selected.map { records[$0] }
    }

    // MARK: - Keys

    /// A key of the drawer. `viewport` says how the row is scrolled, which the wheel may have
    /// changed since the last key.
    mutating func press(_ command: DrawerCommand, viewport: DrawerViewport) -> [Effect] {
        defer { settlePeek() }
        // The keyboard has the drawer from now on, and the pointer has to move again to take it
        // back.
        owner = .keyboard
        traveled = 0
        if command == .close {
            // One layer at a time: the preview goes first, and the drawer on the next Esc.
            guard isPeeking else { return [.close] }
            isPeeking = false
            return []
        }
        guard let current = selected else { return [] }
        // Space again takes the preview away, wherever the row is scrolled to.
        if command == .peek, isPeeking {
            isPeeking = false
            return []
        }

        if scrolledByWheel {
            scrolledByWheel = false
            if let near = DrawerGeometry.nearestFullyVisible(
                to: current, count: records.count, offset: viewport.offset,
                viewport: viewport.width), near != current
            {
                // The selection was out of sight: this key brings it back, and does nothing else.
                selected = near
                return []
            }
        }

        let record = records[current]
        switch command {
        case .previous:
            return move(to: current - 1, edge: .leading)
        case .next:
            return move(to: current + 1, edge: .trailing)
        case .pageBack:
            return move(
                to: current - DrawerGeometry.pageStep(viewport: viewport.width), edge: .leading)
        case .pageForward:
            return move(
                to: current + DrawerGeometry.pageStep(viewport: viewport.width), edge: .trailing)
        case .first:
            return move(to: 0, edge: .leading)
        case .last:
            return move(to: records.count - 1, edge: .trailing)
        case .copy:
            return record.isDamaged ? [] : [.copy(record.id)]
        case .edit:
            return record.isDamaged ? [] : [.edit(record.id)]
        case .pin:
            return record.isDamaged ? [] : [.pin(record.id)]
        case .peek:
            isPeeking = !record.isDamaged
            return []
        case .delete:
            return delete(record.id, revealing: true)
        case .close:
            return [.close]
        }
    }

    /// Selects `target`, or the end of the row when that is beyond it, and asks to bring it into
    /// view. At the end already, the row is nudged instead: it does not wrap around.
    private mutating func move(to target: Int, edge: Edge) -> [Effect] {
        guard let current = selected else { return [] }
        let landing = min(max(target, 0), records.count - 1)
        guard landing != current else { return [.bump(edge)] }
        selected = landing
        return [.reveal(landing)]
    }

    // MARK: - Deleting

    /// Takes a record out. The tile that was next in line, an older one, is selected in its
    /// place, or the one before when the last one went. A key brings the selection into view
    /// then; a click does not scroll what the pointer is on.
    private mutating func delete(_ id: String, revealing: Bool) -> [Effect] {
        defer { settlePeek() }
        guard let index = records.firstIndex(where: { $0.id == id }) else { return [] }
        records.remove(at: index)
        if let current = selected {
            if records.isEmpty {
                selected = nil
            } else if index < current {
                selected = current - 1
            } else if index == current {
                selected = min(current, records.count - 1)
            }
        }
        guard revealing, let selected else { return [.delete(id)] }
        return [.delete(id), .reveal(selected)]
    }

    // MARK: - The pointer

    /// The pointer moved to `point` of the drawer, over the tile `index` (nil over none). The
    /// first move after the drawer opened only says where the pointer is, so a pointer that has
    /// been resting under the drawer selects nothing.
    mutating func pointerMoved(to point: CGPoint, over index: Int?) {
        defer { pointer = point }
        guard let last = pointer else { return }
        traveled += hypot(point.x - last.x, point.y - last.y)
        guard traveled >= Self.takeoverDistance else { return }
        owner = .mouse
        scrolledByWheel = false
        if let index, records.indices.contains(index), index != selected {
            selected = index
            settlePeek()
        }
    }

    /// The wheel or the trackpad scrolled the row. The selection stays where it is.
    mutating func wheelScrolled() {
        scrolledByWheel = true
        traveled = 0
    }

    /// A press on the tile `index`, on its picture or on one of its buttons. It does what the
    /// target says to that tile, whichever tile is selected.
    mutating func click(_ index: Int, on target: DrawerGeometry.Target) -> [Effect] {
        guard records.indices.contains(index) else { return [] }
        let record = records[index]
        switch target {
        case .body:
            return record.isDamaged ? [] : [.edit(record.id)]
        case .copy:
            return record.isDamaged ? [] : [.copy(record.id)]
        case .pin:
            return record.isDamaged ? [] : [.pin(record.id)]
        case .delete:
            return delete(record.id, revealing: false)
        }
    }

    // MARK: - The list changed

    /// The records changed under the drawer: something expired, or a record turned out to be
    /// damaged. The selection stays on its record, or goes to the one that took its place.
    mutating func replace(records new: [RecentRecord]) {
        defer { settlePeek() }
        let previous = selectedRecord?.id
        let index = selected
        records = new
        guard !new.isEmpty else {
            selected = nil
            return
        }
        if let previous, let kept = new.firstIndex(where: { $0.id == previous }) {
            selected = kept
        } else {
            selected = min(index ?? 0, new.count - 1)
        }
    }

    // MARK: - The preview

    /// Takes the preview away without a key having asked for it: a drag out of a tile began.
    mutating func endPeek() {
        isPeeking = false
    }

    /// A preview needs a selected tile that can be read: when the selection has none, it ends.
    private mutating func settlePeek() {
        if isPeeking, selectedRecord?.isDamaged ?? true { isPeeking = false }
    }
}
