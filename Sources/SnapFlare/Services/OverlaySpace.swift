import AppKit
import os

/// The system calls behind `OverlaySpace`. A protocol so that tests can stand in for the system.
@MainActor
protocol OverlaySpaceBackend {
    /// Creates a Space that belongs to no desktop, sets its level and shows it. Nil when the
    /// system refuses.
    func createSpace(level: Int32) -> UInt64?
    /// Moves the window into `space` and takes it out of every desktop.
    func add(windowNumber: Int, to space: UInt64)
    /// Hides and destroys `space`. A window still in it goes back to the desktops.
    func destroy(space: UInt64)
}

/// A Space of the app's own that belongs to no desktop (ADR-014).
///
/// A window in it takes no part in desktop switches: it does not slide away with the old desktop
/// and does not come back later, which is how the Dock and the menu bar behave. Nothing in the
/// public API does that, so the system calls behind it are private, and the app that uses them
/// cannot go to the Mac App Store. The panel keeps its public window properties as well; they
/// still decide whether it shows over a full-screen app.
///
/// The app has two, at different levels: the thumbnails' and the pins' (ADR-022). Each is made
/// when its first window comes and destroyed when the app quits.
@MainActor
final class OverlaySpace {
    /// The level of the thumbnails' Space. At 100 a window in it never dropped out of sight around
    /// a desktop change in the probe (ADR-014). The price is that the Space covers every desktop
    /// window, system menus included, which a thumbnail that stays four seconds can afford. Do not
    /// go higher: 200 and above are the system's own shields, and 400 draws over the lock screen.
    static let thumbnailLevel: Int32 = 100

    /// The level of the pins' Space (ADR-022). At 0 the Space lies below the menu bar and the menus
    /// of the system, which a pin that stays on screen has to respect. The price: a window in it
    /// can drop out of sight for about 0.2 s around a desktop change (twice in the ADR-014 probe,
    /// for 202 ms and 13 ms). If that shows, ADR-022 decision 6 moves the pins to the thumbnails'
    /// level: this constant, and the window level the pins' panels ask for.
    static let pinLevel: Int32 = 0

    /// The thumbnails' Space. The system keeps a Space until the user logs out, unless it is
    /// destroyed.
    static let shared = OverlaySpace(backend: SkyLightBackend.load(), level: thumbnailLevel)

    /// The pins' Space.
    static let pins = OverlaySpace(backend: SkyLightBackend.load(), level: pinLevel)

    /// The level the Space is shown at.
    let level: Int32

    private enum State {
        case notCreated
        case created(UInt64)
        /// The system calls are missing, or the system refused to create the Space. Not tried
        /// again: the windows then keep their public window properties.
        case unavailable
        case destroyed
    }

    private let backend: (any OverlaySpaceBackend)?
    private var state = State.notCreated
    private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "overlay-space")

    /// - Parameters:
    ///   - backend: Nil when the system calls could not be found.
    ///   - level: The level the Space is shown at, which decides what covers what.
    init(backend: (any OverlaySpaceBackend)?, level: Int32) {
        self.backend = backend
        self.level = level
    }

    /// Moves the window into the Space and takes it out of every desktop. The Space is created
    /// when the first window comes. Call this after the window is on screen.
    ///
    /// - Returns: Whether the window is in the Space now. When it is not, the window stays where
    ///   it is and only its public window properties apply.
    @discardableResult
    func add(windowNumber: Int) -> Bool {
        guard let space = spaceID(), let backend else { return false }
        backend.add(windowNumber: windowNumber, to: space)
        return true
    }

    /// Destroys the Space, if there is one. Call it when the app quits.
    func destroy() {
        if case .created(let space) = state {
            backend?.destroy(space: space)
            #if DEBUG
                log.info("overlay Space \(space) destroyed")
            #endif
        }
        state = .destroyed
    }

    private func spaceID() -> UInt64? {
        switch state {
        case .created(let space):
            return space
        case .unavailable, .destroyed:
            return nil
        case .notCreated:
            if let space = createSpace() {
                state = .created(space)
                return space
            }
            state = .unavailable
            return nil
        }
    }

    /// Asks the backend for the Space. When it cannot be had, says why in the log: the user would
    /// otherwise only see the thumbnail slide away with the desktop again.
    private func createSpace() -> UInt64? {
        guard let backend else {
            log.error(
                """
                overlay Space (level \(self.level)) is not available, the system calls were not \
                found; its windows keep the public window properties
                """)
            return nil
        }
        #if DEBUG
            let clock = ContinuousClock()
            let start = clock.now
        #endif
        guard let space = backend.createSpace(level: level) else {
            log.error(
                """
                overlay Space (level \(self.level)) could not be created, \
                its windows keep the public window properties
                """)
            return nil
        }
        #if DEBUG
            log.info(
                """
                overlay Space \(space) (level \(self.level)) created in \
                \((clock.now - start).milliseconds, format: .fixed(precision: 1)) ms
                """)
        #endif
        return space
    }
}

#if DEBUG
    extension Duration {
        fileprivate var milliseconds: Double {
            Double(components.seconds) * 1000 + Double(components.attoseconds) / 1e15
        }
    }
#endif

/// The real system calls: private SkyLight functions, looked up at run time.
///
/// Nothing links against them. On a macOS that no longer has one of them the app still starts,
/// `load()` finds nothing, and the thumbnail keeps its public window properties. That is also
/// the only file that names a private symbol.
struct SkyLightBackend: OverlaySpaceBackend {
    private typealias MainConnectionFunction = @convention(c) () -> UInt32
    private typealias CreateFunction = @convention(c) (UInt32, Int32, Int32) -> UInt64
    private typealias SetLevelFunction = @convention(c) (UInt32, UInt64, Int32) -> Void
    private typealias SpacesFunction = @convention(c) (UInt32, CFArray) -> Void
    private typealias DestroyFunction = @convention(c) (UInt32, UInt64) -> Void
    private typealias AddWindowsFunction = @convention(c) (UInt32, UInt64, CFArray, Int32) -> Void

    private let mainConnection: MainConnectionFunction
    private let create: CreateFunction
    private let setLevel: SetLevelFunction
    private let show: SpacesFunction
    private let hide: SpacesFunction
    private let destroySpace: DestroyFunction
    private let addWindows: AddWindowsFunction

    /// Looks the calls up. Creates no Space and touches no window. The library is never closed
    /// again: the calls have to stay valid until the app quits.
    static func load() -> SkyLightBackend? {
        guard
            let library = dlopen(
                "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
        else { return nil }

        func symbol<Function>(_ name: String, as type: Function.Type) -> Function? {
            dlsym(library, name).map { unsafeBitCast($0, to: type) }
        }

        guard
            let mainConnection = symbol("SLSMainConnectionID", as: MainConnectionFunction.self),
            let create = symbol("SLSSpaceCreate", as: CreateFunction.self),
            let setLevel = symbol("SLSSpaceSetAbsoluteLevel", as: SetLevelFunction.self),
            let show = symbol("SLSShowSpaces", as: SpacesFunction.self),
            let hide = symbol("SLSHideSpaces", as: SpacesFunction.self),
            let destroySpace = symbol("SLSSpaceDestroy", as: DestroyFunction.self),
            let addWindows = symbol(
                "SLSSpaceAddWindowsAndRemoveFromSpaces", as: AddWindowsFunction.self)
        else { return nil }

        return SkyLightBackend(
            mainConnection: mainConnection, create: create, setLevel: setLevel, show: show,
            hide: hide, destroySpace: destroySpace, addWindows: addWindows)
    }

    func createSpace(level: Int32) -> UInt64? {
        let connection = mainConnection()
        // The second argument is 1, the value a working caller was seen to use; others were not
        // tried. The system returns 0 when it refuses.
        let space = create(connection, 1, 0)
        guard space != 0 else { return nil }
        setLevel(connection, space, level)
        show(connection, [NSNumber(value: space)] as CFArray)
        return space
    }

    func add(windowNumber: Int, to space: UInt64) {
        // With 7 the call takes the window out of every desktop it is in, as well as putting it
        // into `space` (checked on macOS 26.6.2, ADR-014).
        addWindows(mainConnection(), space, [NSNumber(value: windowNumber)] as CFArray, 7)
    }

    func destroy(space: UInt64) {
        let connection = mainConnection()
        hide(connection, [NSNumber(value: space)] as CFArray)
        destroySpace(connection, space)
    }
}
