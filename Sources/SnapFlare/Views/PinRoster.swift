/// The pins that are on screen, each with the state machine of its life (F-105).
///
/// It is bookkeeping and nothing else: the controller keeps the windows. It answers how many pins
/// there are, for the menu's "Unpin All (N)", and passes one event to every pin for the things
/// that concern all of them, such as a selection session or a change of the displays.
struct PinRoster {
    typealias ID = Int

    private var lifecycles: [ID: PinLifecycle] = [:]
    /// The numbers in the order the pins came.
    private(set) var ids: [ID] = []
    private var nextID: ID = 0

    /// The pins that count: not the ones fading out.
    var count: Int {
        lifecycles.values.filter(\.isCounted).count
    }

    /// Adds a pin, which is on screen, and returns its number. A number is never used twice.
    mutating func add() -> ID {
        let id = nextID
        nextID += 1
        lifecycles[id] = PinLifecycle()
        ids.append(id)
        return id
    }

    func lifecycle(of id: ID) -> PinLifecycle? {
        lifecycles[id]
    }

    /// Takes the pin out, once its window is gone.
    mutating func remove(_ id: ID) {
        lifecycles[id] = nil
        ids.removeAll { $0 == id }
    }

    /// Tells the event to one pin, and returns what it has to do. Nothing for an unknown pin.
    mutating func send(_ event: PinLifecycle.Event, to id: ID) -> [PinLifecycle.Effect] {
        lifecycles[id]?.handle(event) ?? []
    }

    /// Tells the event to every pin, in the order they came, and returns what each of the pins that
    /// have something to do has to do.
    mutating func broadcast(_ event: PinLifecycle.Event) -> [(
        id: ID, effects: [PinLifecycle.Effect]
    )] {
        ids.compactMap { id in
            let effects = send(event, to: id)
            return effects.isEmpty ? nil : (id, effects)
        }
    }
}
