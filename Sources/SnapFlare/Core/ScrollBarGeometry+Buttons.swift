extension ScrollBarGeometry.Button {
    /// Whether the user can press the button while the capture is in `phase`. Once Done is
    /// pressed the picture is being put together, and the only way out is Cancel.
    func isEnabled(in phase: ScrollPhase) -> Bool {
        phase != .finishing || self == .cancel
    }
}
