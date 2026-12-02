import Foundation
import Testing
@testable import QuestlineCore

private let moves = try! JSONDecoder().decode(Moves.self, from: Data(#"{"fps": 60, "moves": {"idle": [1, 145], "glitch": [740, 771]}}"#.utf8))

@Test func frameOneIsTimeZero() {
    #expect(moves.time("idle", at: 0) == 0)
    #expect(moves.time("glitch", at: 1) == 770.0 / 60)
}

@Test func progressIsClampedToTheMove() {
    #expect(moves.time("glitch", at: -3) == 739.0 / 60)
    #expect(moves.time("glitch", at: 9) == 770.0 / 60)
}

@Test func loopingWrapsBackToTheStart() {
    let len = moves.length("idle")                         // 144 frames = 2.4 s
    #expect(abs(len - 2.4) < 1e-9)
    #expect(abs(moves.looping("idle", elapsed: len + 0.5) - 0.5) < 1e-9)
    #expect(moves.looping("idle", elapsed: 0) == 0)
}

@Test func unknownMoveIsHarmless() {
    #expect(moves.time("nope", at: 0.5) == 0)
    #expect(moves.length("nope") == 0)
}
