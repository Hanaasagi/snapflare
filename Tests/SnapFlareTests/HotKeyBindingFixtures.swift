@testable import SnapFlare

extension HotKeyBinding {
    /// Control-Option-S, which the window capture had until the region capture reached windows
    /// (F-012): the product has no constant for it any more, because that capture has no default
    /// shortcut. A test that puts a shortcut on the window row, to see how the rows behave, takes
    /// this one.
    static let window = HotKeyBinding(keyCode: 0x01, modifiers: [.control, .option])
}
