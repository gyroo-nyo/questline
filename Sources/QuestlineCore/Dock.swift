import CoreGraphics

/// Rook's tab on the right edge of the screen: tucked away it shows only a sliver.
public enum Dock {
    public static let sliver: CGFloat = 4

    /// The tab's origin (AppKit coordinates) in the screen's visible area, vertically centred.
    public static func origin(visible: CGRect, tab: CGSize, out: Bool) -> CGPoint {
        CGPoint(x: visible.maxX - (out ? tab.width : sliver), y: (visible.midY - tab.height / 2).rounded())
    }
}
