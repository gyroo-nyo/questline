import CoreGraphics
import Foundation
import Testing
@testable import QuestlineCore

private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
private let visible = CGRect(x: 0, y: 70, width: 1440, height: 805)    // menu bar 25, Dock 70
private let bird = CGSize(width: 50, height: 50)
private let moves = try! JSONDecoder().decode(Moves.self, from: Data(#"""
{"fps": 60, "moves": {"idle": [1, 145], "headsnap": [165, 222], "takeoff": [304, 361], "glide": [381, 477],
 "land": [497, 548], "glitch": [740, 771]}}
"""#.utf8))
private let plan = VisitPlan(moves: moves, from: CGPoint(x: 1500, y: 450), perch: CGPoint(x: 900, y: 700), to: CGPoint(x: 1500, y: 450))

@Test func perchesOnTheTopEdgeTowardTheRight() {
    let w = CGRect(x: 200, y: 150, width: 900, height: 550)
    let p = Visit.perch(window: w, screen: screen, visible: visible, bird: bird)
    #expect(p == CGPoint(x: 920, y: 700))
}

@Test func noPerchOnSmallOrFullScreenWindows() {
    #expect(Visit.perch(window: CGRect(x: 0, y: 0, width: 250, height: 400), screen: screen, visible: visible, bird: bird) == nil)
    #expect(Visit.perch(window: screen, screen: screen, visible: visible, bird: bird) == nil)
}

@Test func maximizedWindowGetsTheTopRightCorner() {
    let p = Visit.perch(window: visible, screen: screen, visible: visible, bird: bird)
    #expect(p == CGPoint(x: 1440 - 25 - 16, y: 875 - Visit.toolbar))
    #expect(p!.y + bird.height <= visible.maxY)            // his hat stays inside the window
}

@Test func glidesAreWholeLoops() {
    let loop = moves.length("glide")
    for g in [plan.glideIn, plan.glideOut] {
        let n = g / loop
        #expect(abs(n - n.rounded()) < 1e-9 && n >= 1)
    }
}

/// Every hand-off lands on the same baked frame the next move starts from (the poses there were measured equal in Blender).
@Test func handOffsMeetOnTheSeamFrames() {
    let land0 = moves.time("land", at: 0), glide0 = moves.time("glide", at: 0)
    #expect(abs(plan.frame(plan.glideIn - 1e-6).time - glide0) < 0.01 || abs(plan.frame(plan.glideIn - 1e-6).time - moves.time("glide", at: 1)) < 0.01)
    #expect(plan.frame(plan.glideIn).time == land0)
    #expect(plan.frame(plan.perchStart).time == moves.time("idle", at: 0))
    let end = plan.perchEnd
    #expect(abs(plan.frame(end - 1e-6).time - moves.time("idle", at: 0)) < 0.01 || abs(plan.frame(end - 1e-6).time - moves.time("idle", at: 1)) < 0.01)
    #expect(plan.frame(end).time == moves.time("takeoff", at: 0))
    let lift = plan.frame(end + moves.length("takeoff") + 1e-6).time     // take-off's last frame is the glide's first pose
    #expect(abs(lift - glide0) < 0.01)
}

@Test func positionNeverJumps() {
    var last = plan.frame(0).at
    var e = 1.0 / 120
    while e < plan.length {
        let f = plan.frame(e)
        #expect(hypot(f.at.x - last.x, f.at.y - last.y) < 12, "jump at \(e)")
        last = f.at; e += 1.0 / 120
    }
    #expect(plan.frame(plan.length + 0.01).done)
}

@Test func turnsAroundBeforeLeaving() {
    #expect(plan.frame(plan.perchStart + 1).facing == 0)
    #expect(plan.frame(plan.perchEnd).facing == 1)
}

@Test func movedWindowCutsTheLookShort() {
    var p = plan; p.leaveAt = p.perchStart + 1
    #expect(p.perchEnd == p.perchStart + 1 + 0.6)
    #expect(p.length < plan.length)
}

@Test func glitchVanishesWhereHeIs() {
    var p = plan; p.glitchAt = 1
    let at = plan.frame(1).at
    #expect(p.frame(1.2).at == at)
    #expect(p.frame(1.5).done)
    #expect(p.frame(1.5).time == moves.time("glitch", at: 1))
}

@Test func seesTheCursorOnlyCloseToHim() {
    #expect(plan.sees(CGPoint(x: 900, y: 730)))           // at his head
    #expect(plan.sees(CGPoint(x: 1000, y: 700)))
    #expect(!plan.sees(CGPoint(x: 1100, y: 700)))
}

@Test func cursorCloseBringsTheLookForward() {
    var p = plan
    let soon = p.perchStart + 1
    p.look(at: soon)
    #expect(p.frame(soon).time == moves.time("headsnap", at: 0))
    #expect(p.frame(soon + moves.length("headsnap") / 2).time == moves.time("headsnap", at: 0.5))
    #expect(p.perchEnd == plan.perchEnd)                 // the visit lasts just as long
    p.look(at: soon + 3)                                  // one look per visit
    #expect(p.frame(soon + 3).time != moves.time("headsnap", at: 0))
}

@Test func cursorIgnoredWhileFlyingOrAfterTheLook() {
    var p = plan
    p.look(at: 1)                                         // still gliding in
    #expect(p.lookAt == nil)
    p.look(at: p.perchStart + moves.length("idle") * 2 + 0.1)   // the scheduled look already started
    #expect(p.lookAt == nil)
}
