import Foundation
import Testing
@testable import QuestlineCore

@Test func everyMomentHasLines() {
    for m in Lines.Moment.allCases { #expect(!(Lines.pool[m] ?? []).isEmpty, "\(m)") }
}

@Test func linesStayShortAndCalm() {
    for line in Lines.pool.values.joined() {
        #expect(!line.contains("!"), "\(line)")
        #expect(line.count <= 42, "\(line)")   // fits the bubble on one line
    }
}

@Test func neverSaysTheSameLineTwiceInARow() {
    for m in Lines.Moment.allCases {
        for last in Lines.pool[m]! {
            for roll in stride(from: 0.0, to: 1.0, by: 0.1) { #expect(Lines.pick(m, after: last, roll: roll) != last) }
        }
    }
}

@Test func rollOfOneStaysInRange() {
    #expect(Lines.pool[.done]!.contains(Lines.pick(.done, after: nil, roll: 1.0)))
}

@Test func greetingFollowsTheClock() {
    #expect(Lines.greeting(hour: 7) == .morning)
    #expect(Lines.greeting(hour: 13) == .afternoon)
    #expect(Lines.greeting(hour: 19) == .evening)
    #expect(Lines.greeting(hour: 23) == .night)
    #expect(Lines.greeting(hour: 3) == .night)
}

@Test func remarkDependsOnTheApp() {
    #expect(Lines.moment(forApp: "Xcode") == .working)
    #expect(Lines.moment(forApp: "Code") == .working)
    #expect(Lines.moment(forApp: "Zen") == .browsing)
    #expect(Lines.moment(forApp: "Brave Browser") == .browsing)
    #expect(Lines.moment(forApp: "Discord") == .chatting)
    #expect(Lines.moment(forApp: "Stremio") == .watching)
    #expect(Lines.moment(forApp: "Finder") == .idle)
    #expect(Lines.moment(forApp: nil) == .idle)
}

@Test func speaksUpRarelyAndNeverOverTheCard() {
    let t = Date()
    #expect(!Lines.shouldRemark(now: t, lastSpoke: t.addingTimeInterval(-60), cardOpen: false))
    #expect(Lines.shouldRemark(now: t, lastSpoke: t.addingTimeInterval(-200), cardOpen: false))
    #expect(!Lines.shouldRemark(now: t, lastSpoke: t.addingTimeInterval(-200), cardOpen: true))
}
