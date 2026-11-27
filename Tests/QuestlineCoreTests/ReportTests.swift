import Foundation
import Testing
@testable import QuestlineCore

private var utc: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
private let day = ISO8601DateFormatter().date(from: "2026-11-27T12:00:00Z")!
private func at(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }
private func quest(_ t: String) -> Quest { Quest(title: t, line: "- [ ] \(t)", file: URL(fileURLWithPath: "/x.md")) }

@Test func logKeepsOnlyThatDayWithoutRepeats() {
    var log = DoneLog()
    log.record("Yesterday thing", at: at("2026-11-26T20:00:00Z"))
    log.record("Swift Day 7", at: at("2026-11-27T09:00:00Z"))
    log.record("Number of Islands", at: at("2026-11-27T15:00:00Z"))
    log.record("Swift Day 7", at: at("2026-11-27T16:00:00Z"))   // ticked again after an edit
    #expect(log.titles(on: day, calendar: utc) == ["Swift Day 7", "Number of Islands"])
}

@Test func logForgetsAfterThirtyDays() {
    var log = DoneLog()
    log.record("old", at: at("2026-10-01T10:00:00Z"))
    log.record("new", at: at("2026-11-27T10:00:00Z"))
    log.prune(now: day)
    #expect(log.entries.map(\.title) == ["new"])
}

@Test func reportSaysWhatsDoneLeftAndNext() {
    var log = DoneLog()
    log.record("Swift Day 7", at: at("2026-11-27T09:00:00Z"))
    let today = Today(quests: [quest("5 DSA problems"), quest("Pick launch day")], dayPlan: "x")
    let r = Report.make(log: log, today: today, tomorrowPlan: "DSA: 2 problems · 1.5 h", date: day, calendar: utc)
    #expect(r.done == ["Swift Day 7"])
    #expect(r.left == ["5 DSA problems", "Pick launch day"])
    #expect(r.tomorrow == "5 DSA problems")   // what's left comes first
}

@Test func emptyListFallsBackToTomorrowsPlan() {
    let r = Report.make(log: DoneLog(), today: Today(quests: [], dayPlan: nil), tomorrowPlan: "DSA: 2 problems · 1.5 h",
                        date: day, calendar: utc)
    #expect(r.tomorrow == "DSA: 2 problems · 1.5 h")
    #expect(r.done.isEmpty)
}

@Test func markdownSection() {
    let r = DayReport(done: ["A", "B"], left: ["C"], tomorrow: "C")
    #expect(Report.markdown(r) == """
    ## 🌙 Rook's report
    - Done: A · B
    - Left: C
    - Tomorrow, first: C
    """)
    #expect(Report.markdown(DayReport(done: [], left: [], tomorrow: nil)).contains("- Done: nothing logged"))
}

private func note(_ text: String) throws -> (URL, URL) {
    let vault = FileManager.default.temporaryDirectory.appendingPathComponent("qr-\(UUID().uuidString)")
    let dir = vault.appendingPathComponent(Vault.dailyFolder)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let file = dir.appendingPathComponent("2026-11-27.md")
    try text.write(to: file, atomically: true, encoding: .utf8)
    return (vault, file)
}

@Test func writesReportAtTheEndOfTheDailyNote() throws {
    let (vault, file) = try note("# Friday\n\n## 🎯 Today's 3\n- [x] A\n")
    #expect(try Report.write(DayReport(done: ["A"], left: [], tomorrow: "B"), vault: vault, date: day, calendar: utc))
    let text = try String(contentsOf: file, encoding: .utf8)
    #expect(text.hasPrefix("# Friday\n\n## 🎯 Today's 3\n- [x] A\n"))   // nothing above touched
    #expect(text.hasSuffix("## 🌙 Rook's report\n- Done: A\n- Left: nothing\n- Tomorrow, first: B\n"))
}

@Test func savingTwiceReplacesTheOldReport() throws {
    let (vault, file) = try note("# Friday\n\n## 🌙 Rook's report\n- Done: old\n\n## 📝 Log\nkeep me\n")
    #expect(try Report.write(DayReport(done: ["new"], left: [], tomorrow: nil), vault: vault, date: day, calendar: utc))
    let text = try String(contentsOf: file, encoding: .utf8)
    #expect(!text.contains("old"))
    #expect(text.contains("- Done: new"))
    #expect(text.contains("## 📝 Log\nkeep me"))                 // the section after it survives
    #expect(text.components(separatedBy: "Rook's report").count == 2)   // exactly one report
}

@Test func noDailyNoteMeansNothingWritten() throws {
    let vault = FileManager.default.temporaryDirectory.appendingPathComponent("qr-\(UUID().uuidString)")
    #expect(try !Report.write(DayReport(done: [], left: [], tomorrow: nil), vault: vault, date: day, calendar: utc))
    #expect(!FileManager.default.fileExists(atPath: vault.path))   // never creates notes or folders
}

@Test func eveningStartsAtNine() {
    #expect(!Report.isEvening(hour: 20))
    #expect(Report.isEvening(hour: 21))
    #expect(Report.isEvening(hour: 23))
    #expect(Report.isEvening(hour: 2))    // still "tonight" after midnight
    #expect(!Report.isEvening(hour: 5))
}
