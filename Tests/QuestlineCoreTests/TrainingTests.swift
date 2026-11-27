import Foundation
import Testing
@testable import QuestlineCore

// Trimmed from the real ⚔️ DSA Training Log.
private let log = """
| **Strong** | Arrays, Binary Search, Two Pointers, Hash Table, Math |
| **Gaps → do next** | **Trees → Heaps → Backtracking → Graphs → DP** (Mediums) |

### 🟡 ARC 3 — Sliding Window
| # | Problem | Difficulty | Status |
|---|---|---|---|
| 1 | Best Time to Buy & Sell Stock | Easy | ✅ |
| 3 | Longest Repeating Character Replacement (#424) | Medium | ⬜ |

### 🔴 ARC 7 — Trees (Wano Arc difficulty)
> *quote*

| # | Problem | Difficulty | Status |
|---|---|---|---|
| 1 | Invert Binary Tree | Easy | ⬜ |
| 2 | Maximum Depth of Binary Tree | Easy | ✅ 15 Nov |

---

### ☠️ ARC 8 — Dynamic Programming (Final Sea)
- [ ] Climbing Stairs
- [x] House Robber
- [ ] *...unlock after Arc 1–7 complete*

## 📊 PROGRESS BOARD
| Arc | Total | Solved | % |
| Trees | 10 | 1 | 10% |
"""

@Test func readsGapsInOrder() {
    #expect(Training.gaps(in: log) == ["Trees", "Heaps", "Backtracking", "Graphs", "DP"])
}

@Test func readsArcsAndOpenProblems() {
    let arcs = Training.arcs(in: log)
    #expect(arcs.map(\.name) == ["Sliding Window", "Trees", "Dynamic Programming"])
    #expect(arcs[0].open.map(\.name) == ["Longest Repeating Character Replacement"])   // "(#424)" dropped
    #expect(arcs[1].open.map(\.name) == ["Invert Binary Tree"])
    #expect(arcs[1].open.first?.difficulty == "Easy")
    #expect(arcs[2].open.map(\.name) == ["Climbing Stairs"])   // ticked and "unlock" lines skipped
    #expect(arcs.allSatisfy { !$0.open.contains { $0.name == "Arc" || $0.name == "Problem" } })   // no headers/board rows
}

@Test func nextProblemComesFromTheFirstGap() throws {
    let next = try #require(Training.next(in: log))
    #expect(next.topic == "Trees")
    #expect(next.problem.name == "Invert Binary Tree")
}

@Test func gapWithNoArcIsSkipped() throws {
    // "Heaps" has no arc in the log; once Trees is done, DP (via its long name) is next, not a crash.
    let treesDone = log.replacingOccurrences(of: "| Invert Binary Tree | Easy | ⬜ |", with: "| Invert Binary Tree | Easy | ✅ |")
    let next = try #require(Training.next(in: treesDone))
    #expect(next.topic == "DP")
    #expect(next.problem.name == "Climbing Stairs")
}

@Test func noGapsLineFallsBackToFirstOpenArc() throws {
    let noGaps = log.replacingOccurrences(of: "| **Gaps → do next** | **Trees → Heaps → Backtracking → Graphs → DP** (Mediums) |", with: "")
    #expect(try #require(Training.next(in: noGaps)).problem.name == "Longest Repeating Character Replacement")
}

@Test func nothingOpenMeansNoPick() {
    #expect(Training.next(in: "# empty log") == nil)
}

@Test func linksForTheProblem() throws {
    let next = try #require(Training.next(in: log))
    let links = Training.links(for: next)
    #expect(links.count == 2)
    #expect(links[0].title == "Next: Invert Binary Tree · Easy")
    #expect(links[0].url.absoluteString == "https://leetcode.com/problemset/?search=Invert%20Binary%20Tree")
    #expect(links[1].url.absoluteString == "https://www.youtube.com/results?search_query=neetcode%20Invert%20Binary%20Tree")
    #expect(links.allSatisfy { $0.url.scheme == "https" })
}

@Test func findsTheLogAnywhereInTheVault() throws {
    let vault = FileManager.default.temporaryDirectory.appendingPathComponent("qt-\(UUID().uuidString)")
    let dir = vault.appendingPathComponent("⚔️ Training")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try log.write(to: dir.appendingPathComponent(Training.logName), atomically: true, encoding: .utf8)
    #expect(Training.next(vault: vault)?.problem.name == "Invert Binary Tree")
    #expect(Training.next(vault: vault.appendingPathComponent("nope")) == nil)
}
