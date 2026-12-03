import Foundation
import Testing
@testable import QuestlineCore

private let opts = [
    Planner.Option(title: "Fix the dock bug", minutes: 45, source: "yesterday"),
    Planner.Option(title: "Nova Stage 1: What is an Intent?", minutes: 40, source: Planner.guideName),
    Planner.Option(title: "DSA: Two Sum (Arrays)", minutes: 40, source: "⚔️ DSA Training Log"),
]
private let wed = Planner.Day(weekday: "Wed", focus: "Understand Nova / Swift (no AI)", budget: 90, options: opts)

@Test func parsesAGoodReply() {
    let reply = "```\n2 | 40 | Read Router.swift, explain Intent | Today is Nova day.\n- 1 | 30 min | Fix the dock bug | Left from yesterday.\n```"
    let picks = Planner.parse(reply, options: opts)
    #expect(picks?.map(\.minutes) == [40, 30])
    #expect(picks?.first?.source == Planner.guideName)
    #expect(picks?.first?.title == "Read Router.swift, explain Intent")
    let long = Planner.parse("1 | 40 | " + String(repeating: "word ", count: 30) + "| ok", options: opts)
    #expect(long?.first?.title.count ?? 99 <= 81)
}

@Test func rejectsBadReplies() {
    #expect(Planner.parse("Sure! Here is your plan:", options: opts) == nil)
    #expect(Planner.parse("9 | 40 | x | y", options: opts) == nil)            // no such option
    #expect(Planner.parse("1 | 400 | x | y", options: opts) == nil)           // silly minutes
    #expect(Planner.parse("1 | 40 | x | y\n1 | 40 | x | y", options: opts) == nil)   // same pick twice
    #expect(Planner.parse("1 | 40 | [evil](http://x) | y", options: opts) == nil)  // no links from the model
    #expect(Planner.parse("1|10|a|b\n2|10|a|b\n3|10|a|b\n", options: opts + opts) != nil)
    #expect(Planner.parse("1|10|a|b\n2|10|a|b\n3|10|a|b\n4|10|a|b", options: opts + opts) == nil)  // more than 3
}

@Test func fallbackPutsLeftoversThenFocusFirstAndKeepsToTheTime() {
    let picks = Planner.fallback(wed)
    #expect(picks.map(\.title) == ["Fix the dock bug", "Nova Stage 1: What is an Intent?"])   // 85 of 90 min; DSA doesn't fit
    let dsaDay = Planner.Day(weekday: "Tue", focus: "DSA: 2 problems", budget: 90, options: Array(opts.dropFirst()))
    #expect(Planner.fallback(dsaDay).first?.title == "DSA: Two Sum (Arrays)")
}

@Test func readsTheGuide() {
    let guide = """
    ## 📖 READING ORDER
    ### Stage 1 · The brain's switchboard
    - [x] done one
    - [ ] What is an `Intent`?
    - [ ] 🔧 **Swift concepts:** `enum`
    ## ✍️ PROVE IT (no AI for these)
    - [ ] **Exercise 1:** add a new intent
    """
    let (q, ex) = Planner.guideOpen(guide)
    #expect(q == ["Nova Stage 1: What is an Intent?"])
    #expect(ex == "Nova Exercise 1: add a new intent")
}

@Test func fillsTodays3AndReadsBack() throws {
    let template = "# 📅 {{date:dddd, D MMM YYYY}}\n\n## 🎯 Today's 3 (pick)\n- [ ] \n- [ ] \n\n## 🔁 Every day\n- [ ] 1.5 h focused block\n"
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
    let date = Date(timeIntervalSince1970: 1_796_169_600)   // Wed 2 Dec 2026
    let note = Planner.fromTemplate(template, date: date, calendar: cal)
    #expect(note.hasPrefix("# 📅 Wednesday, 2 Dec 2026"))
    let picks = Planner.fallback(wed)
    let filled = try #require(Planner.fill(note, with: picks))
    #expect(filled.contains("## 🔁 Every day\n- [ ] 1.5 h focused block"))   // rest of the note untouched

    let vault = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let url = Vault.dailyNote(vault: vault, date: date, calendar: cal)
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try filled.write(to: url, atomically: true, encoding: .utf8)
    let today = Vault.today(vault: vault, date: date, calendar: cal)
    #expect(today.quests.map(\.title) == ["Fix the dock bug · 45 min", "Nova Stage 1: What is an Intent? · 40 min · 🤖 Nova Code Study Guide"])
}

@Test func fillKeepsTickedLinesAndNeedsTheSection() {
    let note = "## 🎯 Today's 3\n- [x] Already done\n- [ ] old\n"
    #expect(Planner.fill(note, with: [.init(title: "New", minutes: 20, source: "yesterday", why: "")]) == "## 🎯 Today's 3\n- [x] Already done\n- [ ] New · 20 min\n")
    #expect(Planner.fill("# no section", with: []) == nil)
}

@Test func aPlanThatIgnoresTheFocusIsRejected() {
    let thu = Planner.Day(weekday: "Thu", focus: "DSA: 2 problems + 30 min CS core", budget: 90, options: Array(opts.dropFirst()))
    let novaOnly = [Planner.Pick(title: "Read about intents", minutes: 35, source: Planner.guideName, why: "Fits DSA")]
    #expect(Planner.checked(novaOnly, thu) == nil)
    let withDSA = novaOnly + [Planner.Pick(title: "Solve Two Sum", minutes: 40, source: "⚔️ DSA Training Log", why: "")]
    #expect(Planner.checked(withDSA, thu) == withDSA)
}

@Test func swapGivesTheNextUnusedOptionThenRunsOut() {
    let picks = Planner.fallback(wed)   // dock bug, Nova Stage 1
    let once = Planner.swap(picks, at: 1, options: opts)
    #expect(once?.map(\.title) == ["Fix the dock bug", "DSA: Two Sum (Arrays)"])
    let twice = Planner.swap(once!, at: 1, options: opts)
    #expect(twice?.map(\.title) == ["Fix the dock bug", "Nova Stage 1: What is an Intent?"])   // wraps around
    #expect(Planner.swap(Planner.fallback(wed), at: 0, options: Array(opts.prefix(2))) == nil)  // nothing left
}

@Test func swapsATaskAlreadyInTheNote() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".md")
    let note = "## 🎯 Today's 3\n- [x] Fix the dock bug · 45 min\n- [ ] Nova Stage 1: What is an Intent? · 40 min\n"
    try note.write(to: url, atomically: true, encoding: .utf8)
    let thu = Planner.Day(weekday: "Thu", focus: "DSA: 2 problems", budget: 90, options: opts)
    let pick = try #require(Planner.replacement(thu, note: note))
    #expect(pick.title == "DSA: Two Sum (Arrays)")   // the only option not in the note yet
    let q = Quest(title: "", line: "- [ ] Nova Stage 1: What is an Intent? · 40 min", file: url)
    #expect(try Vault.replace(q, with: Planner.line(pick)))
    #expect(try String(contentsOf: url, encoding: .utf8).contains("- [ ] DSA: Two Sum (Arrays) · 40 min · [[⚔️ DSA Training Log]]"))
    #expect(try !Vault.replace(q, with: "x"))   // line gone: nothing written
}

@Test func plansNextWeeksMission() throws {
    let guide = "### Stage 2 · Speech\n- [ ] How does `SpeechTranscriber` start?\n- [ ] Who owns the audio engine?\n## ✍️ PROVE IT\n- [ ] **Exercise 2:** add a wake word\n"
    let opts = Planner.weekOptions(openMission: ["Ship Nova 1.1"], guide: guide, dsa: nil, nextApply: "Apply to Sarvam AI (careers page): remote intern")
    #expect(opts.map(\.title) == ["Ship Nova 1.1", "Finish Nova Stage 2 (2 questions left)", "Nova Exercise 2: add a wake word",
                                  "Send 5 applications, starting with Apply to Sarvam AI (careers page)"])
    let week = Planner.Day(weekday: "next week", focus: nil, budget: 900, options: opts)
    #expect(Planner.parseWeek("1 | 180 | Ship Nova 1.1 | Left from last week.\n2 | 240 | Finish Stage 2 | Next in the guide.", options: opts) == nil)  // only 2
    let picks = Planner.fallback(week, max: 5)
    #expect(picks.count == 4)   // 180 + 240 + 120 + 150 = 690 of 900

    let hub = "# 🏠\n## ⚡ THIS WEEK'S MISSION\n> Week 1 · from 15 Nov 2026 · rewrite every Sunday\n\n- [x] Pin Nova\n- [ ] Ship Nova 1.1\n\n---\n## 📅 WHAT EACH DAY IS FOR\n"
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
    let monday = Date(timeIntervalSince1970: 1_796_601_600)   // Mon 7 Dec 2026
    let out = try #require(Planner.newMission(hub, with: Array(picks.prefix(2)), starting: monday, calendar: cal))
    #expect(out == "# 🏠\n## ⚡ THIS WEEK'S MISSION\n> Week 2 · from 7 Dec 2026 · rewrite every Sunday\n\n- [x] Pin Nova\n- [ ] Ship Nova 1.1\n- [ ] Finish Nova Stage 2 (2 questions left) ([[🤖 Nova Code Study Guide]])\n\n---\n## 📅 WHAT EACH DAY IS FOR\n")
}

@Test func takingTheSameRouteAgainDoesNotDuplicateTickedTasks() {
    let note = "# Thu\n\n## 🎯 Today's 3\n- [x] Read about intents · 35 min · [[🤖 Nova Code Study Guide]]\n\n## 🔁 Every day\n"
    let picks = [Planner.Pick(title: "Read about intents", minutes: 35, source: "🤖 Nova Code Study Guide", why: ""),
                 Planner.Pick(title: "Flip a coin intent", minutes: 35, source: "🤖 Nova Code Study Guide", why: "")]
    let out = Planner.fill(note, with: picks)!
    #expect(out.components(separatedBy: "Read about intents").count == 2)    // once, still ticked
    #expect(out.contains("- [ ] Flip a coin intent"))
}

@Test func routeGivesThatWeeksOpenItems() {
    var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Kolkata")!
    let mon = c.date(from: DateComponents(year: 2026, month: 12, day: 7))!
    let text = """
    ## Week of 30 Nov 2026
    - [ ] Old thing · ~2 h
    ## Week of 7 Dec 2026
    - [ ] Nova Stage 2: the ears · ~4 h
    - [x] Already done · ~1 h
    - [ ] Send 5 applications
    ## Week of 14 Dec 2026
    - [ ] Later thing · ~3 h
    """
    let r = Planner.route(text, monday: mon, calendar: c)
    #expect(r.map(\.title) == ["Nova Stage 2: the ears", "Send 5 applications"])
    #expect(r.map(\.minutes) == [240, 180])
}
