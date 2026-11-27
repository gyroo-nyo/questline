import CoreGraphics
import Testing
@testable import QuestlineCore

private let visible = CGRect(x: 0, y: 40, width: 1440, height: 860)   // Dock at the bottom
private let tab = CGSize(width: 64, height: 116)

@Test func tuckedShowsOnlyTheSliver() {
    let o = Dock.origin(visible: visible, tab: tab, out: false)
    #expect(visible.maxX - o.x == Dock.sliver)
}

@Test func outShowsTheWholeTabOnScreen() {
    let o = Dock.origin(visible: visible, tab: tab, out: true)
    #expect(o.x + tab.width == visible.maxX)
    #expect(o.x >= visible.minX)
}

@Test func centredInTheVisibleArea() {
    let o = Dock.origin(visible: visible, tab: tab, out: true)
    #expect(o.y == 412)                                   // 40 + 430 − 58
    #expect(o.y >= visible.minY && o.y + tab.height <= visible.maxY)
}

@Test func dockOnTheRightKeepsHimClearOfIt() {
    let besideDock = CGRect(x: 0, y: 0, width: 1380, height: 900)   // visibleFrame stops short of a right-side Dock
    #expect(Dock.origin(visible: besideDock, tab: tab, out: true).x + tab.width == 1380)
}
