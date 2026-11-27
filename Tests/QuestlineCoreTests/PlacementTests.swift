import CoreGraphics
import Testing
@testable import QuestlineCore

// A 1440×900 primary screen; menu bar 25 pt, Dock 70 pt.
private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
private let visible = CGRect(x: 0, y: 70, width: 1440, height: 805)
private let rook = CGSize(width: 70, height: 73)

private func place(_ w: CGRect) -> CGPoint? {
    Placement.rookOrigin(window: w, screen: screen, visible: visible, primaryHeight: 900, rook: rook)
}

@Test func standsOnTopEdge() throws {
    // CG: top-left origin. A window whose top is 200 pt below the top of the screen.
    let p = try #require(place(CGRect(x: 100, y: 200, width: 800, height: 500)))
    let feetY: CGFloat = 900 - 200 - 2, x: CGFloat = 100 + 0.72 * (800 - 70)
    #expect(p.y == feetY)               // feet on the edge, AppKit y
    #expect(abs(p.x - x) < 0.001)
}

@Test func maximisedWindowKeepsHimBelowMenuBar() throws {
    let p = try #require(place(CGRect(x: 0, y: 25, width: 1440, height: 805)))
    #expect(p.y + rook.height <= visible.maxY)
}

@Test func hidesInFullScreen() {
    #expect(place(CGRect(x: 0, y: 0, width: 1440, height: 900)) == nil)
}

@Test func hidesOnTinyWindows() {
    #expect(place(CGRect(x: 300, y: 300, width: 180, height: 400)) == nil)
    #expect(place(CGRect(x: 300, y: 300, width: 600, height: 90)) == nil)
}

@Test func staysOnScreenForWindowsHangingOffTheEdge() throws {
    let p = try #require(place(CGRect(x: 1200, y: 300, width: 800, height: 400)))
    #expect(p.x + rook.width <= visible.maxX)
}
