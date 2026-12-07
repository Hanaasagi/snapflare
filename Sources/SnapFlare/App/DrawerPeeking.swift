import CoreGraphics

/// What puts the preview of a tile on screen and takes it away (F-013 "空格预览"): a window of
/// its own, beside the drawer, which `DrawerController` tells what to show and where. A protocol,
/// so that a test of the drawer can watch it; `PeekWindowController` is the real one.
@MainActor
protocol DrawerPeeking: AnyObject {
    /// Shows `picture` in a window as `layout` says. When a preview is on screen already, the
    /// picture and the window change at once, with no fade in between.
    func show(_ picture: CGImage, layout: PeekGeometry.Layout)
    /// Takes the preview away and lets go of the picture. Does nothing when there is none.
    func hide()
}
