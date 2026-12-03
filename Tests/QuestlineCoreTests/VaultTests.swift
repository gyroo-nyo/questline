import Foundation
import Testing
@testable import QuestlineCore

private let hub = """
# 🏠 TODAY

## ⚡ THIS WEEK'S MISSION
> Week 1

- [x] Pin Nova + upload social preview ([[🚀 Nova Launch Kit]])
- [ ] Track A: read Nova's **Router**
- [ ] 5 DSA problems ([[⚔️ DSA Training Log|DSA log]])

---

## 📅 WHAT EACH DAY IS FOR (~15 h/week)

| Day | Time | Do this |
|---|---|---|
| **Mon** | 1.5 h | Understand Nova / Swift (**no AI**) |
| **Tue** | 1.5 h | DSA: 2 problems |

- [ ] not in a quest section
"""

private let daily = """
# 📅 Friday, 27 Nov 2026

## 🎯 Today's 3 (pick from the day's slot + weekly mission)
- [ ] Swift Day 7: closures
- [x] Number of Islands
- [ ]
  - [ ] indented one

## 🔁 Every day
- [ ] 1.5 h focused block done (phone away)
"""

private func makeVault(daily dailyText: String? = daily) throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("qv-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir.appendingPathComponent(Vault.dailyFolder), withIntermediateDirectories: true)
    try hub.write(to: dir.appendingPathComponent(Vault.todayFile), atomically: true, encoding: .utf8)
    if let dailyText {
        try dailyText.write(to: dir.appendingPathComponent(Vault.dailyFolder).appendingPathComponent("2026-11-27.md"), atomically: true, encoding: .utf8)
    }
    return dir
}

private let friday = ISO8601DateFormatter().date(from: "2026-11-27T12:00:00Z")!
private var utc: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }

@Test func dailyFirstThenWeekly() throws {
    let today = Vault.today(vault: try makeVault(), date: friday, calendar: utc)
    #expect(today.quests.map(\.title) == [
        "Swift Day 7: closures", "indented one",
        "Track A: read Nova's Router", "5 DSA problems (DSA log)",
    ])
}

@Test func skipsBlankTicksAndOtherSections() throws {
    let titles = Vault.today(vault: try makeVault(), date: friday, calendar: utc).quests.map(\.title)
    #expect(!titles.contains(""))
    #expect(!titles.contains("Number of Islands"))
    #expect(!titles.contains { $0.contains("focused block") || $0.contains("not in a quest") })
}

@Test func missingDailyNoteStillGivesWeekly() throws {
    let today = Vault.today(vault: try makeVault(daily: nil), date: friday, calendar: utc)
    #expect(today.quests.count == 2)
}

@Test func missingVaultIsEmptyNotACrash() {
    let today = Vault.today(vault: URL(fileURLWithPath: "/nope/\(UUID())"), date: friday, calendar: utc)
    #expect(today == Today(quests: [], dayPlan: nil))
}

@Test func dayPlanForWeekday() {
    #expect(Vault.dayPlan(in: hub, weekday: "Tue") == "DSA: 2 problems · 1.5 h")
    #expect(Vault.dayPlan(in: hub, weekday: "Mon") == "Understand Nova / Swift (no AI) · 1.5 h")
    #expect(Vault.dayPlan(in: hub, weekday: "Sat") == nil)
}

@Test func markDoneTicksOnlyThatLine() throws {
    let vault = try makeVault()
    let q = Vault.today(vault: vault, date: friday, calendar: utc).quests[0]
    #expect(try Vault.markDone(q))
    let after = try String(contentsOf: q.file, encoding: .utf8)
    #expect(after == daily.replacingOccurrences(of: "- [ ] Swift Day 7", with: "- [x] Swift Day 7"))
    #expect(Vault.today(vault: vault, date: friday, calendar: utc).quests.first?.title == "indented one")
}

@Test func markDoneKeepsIndentAndWeeklyFile() throws {
    let vault = try makeVault()
    let quests = Vault.today(vault: vault, date: friday, calendar: utc).quests
    #expect(try Vault.markDone(quests[1]))
    #expect(try String(contentsOf: quests[1].file, encoding: .utf8).contains("  - [x] indented one"))
    #expect(try Vault.markDone(quests[2]))
    let hubAfter = try String(contentsOf: quests[2].file, encoding: .utf8)
    #expect(hubAfter == hub.replacingOccurrences(of: "- [ ] Track A", with: "- [x] Track A"))
}

@Test func markDoneRefusesWhenLineChanged() throws {
    let vault = try makeVault()
    let q = Vault.today(vault: vault, date: friday, calendar: utc).quests[0]
    let edited = daily.replacingOccurrences(of: "Swift Day 7: closures", with: "Swift Day 7: closures + optionals")
    try edited.write(to: q.file, atomically: true, encoding: .utf8)
    #expect(try Vault.markDone(q) == false)
    #expect(try String(contentsOf: q.file, encoding: .utf8) == edited)   // untouched
}

@Test func keepsWindowsLineEndings() throws {
    let vault = try makeVault(daily: daily.replacingOccurrences(of: "\n", with: "\r\n"))
    let q = Vault.today(vault: vault, date: friday, calendar: utc).quests[0]
    #expect(q.title == "Swift Day 7: closures")
    #expect(try Vault.markDone(q))
    let after = try String(contentsOf: q.file, encoding: .utf8)
    #expect(after.contains("- [x] Swift Day 7: closures\r\n"))
    #expect(!after.contains("\r\r"))
}

@Test func nextApplicationComesLastOneAtATime() throws {
    let dir = try makeVault()
    let apply = dir.appendingPathComponent(Vault.applyFile)
    try FileManager.default.createDirectory(at: apply.deletingLastPathComponent(), withIntermediateDirectories: true)
    try "## ⏭️ Next up\n- [x] Apply to A\n- [ ] Apply to B\n- [ ] Apply to C\n".write(to: apply, atomically: true, encoding: .utf8)
    let q = Vault.today(vault: dir, date: friday, calendar: utc).quests
    #expect(q.last?.title == "Apply to B")
    #expect(q.filter { $0.file == apply }.count == 1)
    try Vault.markDone(q.last!)
    #expect(Vault.today(vault: dir, date: friday, calendar: utc).quests.last?.title == "Apply to C")
}

@Test func linksWrittenInALineBecomeRooksLinks() {
    let line = "- [ ] Apply to JOMO: iOS intern, closes 19 Dec [Listing](https://jobfound.org/job/x) [Site](https://jomo.app)"
    #expect(Vault.links(in: line).map(\.title) == ["Listing", "Site"])
    #expect(Vault.links(in: line).first?.url.absoluteString == "https://jobfound.org/job/x")
    #expect(Vault.clean(String(line.dropFirst(5))) == "Apply to JOMO: iOS intern, closes 19 Dec")
    #expect(Vault.links(in: "- [ ] [[🎯 Where to Apply]]").isEmpty)
}

@Test func headlineSplitsAtFirstColon() {
    let h = Vault.headline("Email Reliance Games (Pune): CV to jobs@x.com, subject: Intern")
    #expect(h.head == "Email Reliance Games (Pune)")
    #expect(h.rest == "CV to jobs@x.com, subject: Intern")
    #expect(Vault.headline("Note: short").rest == nil)          // head too short to stand alone
    #expect(Vault.headline("Solve 2 DSA problems").head == "Solve 2 DSA problems")
}

@Test func headlineMovesPlanTailsUnderTheTitle() {
    let h = Vault.headline("Add a new intent like \"flip a coin\" · 35 min · 🤖 Nova Code Study Guide")
    #expect(h.head == "Add a new intent like \"flip a coin\"")
    #expect(h.rest == "35 min · 🤖 Nova Code Study Guide")
    #expect(Vault.headline("Email Reliance Games (Pune): CV to jobs · 20 min").rest == "CV to jobs · 20 min")
    #expect(Vault.headline(" · odd").head == " · odd")
}
