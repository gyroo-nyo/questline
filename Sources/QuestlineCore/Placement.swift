import CoreGraphics

/// Where Rook stands: feet on the top edge of the front window.
public enum Placement {
    /// - Parameters:
    ///   - window: front window bounds as CGWindowList gives them (top-left origin, primary screen).
    ///   - screen / visible: that window's screen in AppKit coordinates (bottom-left origin).
    ///   - primaryHeight: height of the primary screen, to flip y.
    /// - Returns: Rook's origin in AppKit coordinates, or nil when he should hide
    ///   (full screen, or a window too small to stand on).
    public static func rookOrigin(window: CGRect, screen: CGRect, visible: CGRect,
                                  primaryHeight: CGFloat, rook: CGSize, along: CGFloat = 0.72) -> CGPoint? {
        let w = CGRect(x: window.minX, y: primaryHeight - window.maxY, width: window.width, height: window.height)
        if abs(w.minX - screen.minX) < 2, abs(w.minY - screen.minY) < 2,
           abs(w.width - screen.width) < 2, abs(w.height - screen.height) < 2 { return nil }   // full screen: leave you alone
        if w.width < rook.width * 3 || w.height < rook.height * 1.5 { return nil }         // popups, palettes
        var x = w.minX + along * (w.width - rook.width)
        x = min(max(x, visible.minX), visible.maxX - rook.width)
        // A maximised window's top is under the menu bar; then he stands just inside it.
        let y = min(w.maxY - 2, visible.maxY - rook.height)
        return CGPoint(x: x, y: y)
    }
}
