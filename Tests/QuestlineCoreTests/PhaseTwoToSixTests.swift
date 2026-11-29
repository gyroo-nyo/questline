import Foundation
import Testing
@testable import QuestlineCore

// Study quests the trusted list doesn't cover get a search (and, in the app, Claude's picks).
@Test func uncoveredStudyQuestsGetSearch() {
    #expect(Study.isUncovered("Learn Figma auto layout"))
    #expect(Study.links(for: "Learn Figma auto layout").map(\.url.host) == ["www.youtube.com", "www.google.com"])
    #expect(Study.links(for: "Learn Figma auto layout")[0].url.absoluteString.contains("Figma%20auto%20layout"))
    #expect(!Study.isUncovered("Swift Day 7: closures"))          // the catalog covers it
    #expect(!Study.isUncovered("Read the internship email"))      // not study
    #expect(Study.links(for: "Call mom").isEmpty)
}

@Test func aiPicksKeepOnlyCleanHttpsLines() {
    let text = """
    Sure! Here you go:
    1. Figma docs: Auto layout | https://help.figma.com/hc/en-us/articles/360040451373
    - A video | http://insecure.example.com/x
    Bad line without link
    • Short video | https://www.youtube.com/watch?v=abc
    Third | javascript:alert(1)
    Fourth | https://example.com/4
    Fifth | https://example.com/5
    """
    let picks = AIPicks.parse(text)
    #expect(picks.map(\.title) == ["Figma docs: Auto layout", "Short video", "Fourth"])
    #expect(picks.allSatisfy { $0.url.scheme == "https" })
}

@Test func nowFileAndNovaSignal() throws {
    let q = Quest(title: "A", line: "- [ ] A", file: URL(fileURLWithPath: "/x"))
    let q2 = Quest(title: "B", line: "- [ ] B", file: URL(fileURLWithPath: "/x"))
    let n = NowFile(today: Today(quests: [q, q2], dayPlan: nil), line: "Go.", now: Date(timeIntervalSince1970: 100))
    #expect(n.quest == "A" && n.next == "B" && n.updated == 100)
    #expect(try JSONDecoder().decode(NowFile.self, from: JSONEncoder().encode(n)) == n)
    let s = NovaSignal(leisure: "gaming", at: 1000)
    #expect(s.active(now: Date(timeIntervalSince1970: 1060)) == "gaming")
    #expect(s.active(now: Date(timeIntervalSince1970: 1100)) == nil)   // Nova stopped writing: stale
}

@Test func xpFromProof() {
    #expect(XP.line(Proof()) == nil)
    #expect(XP.line(Proof(commits: 3, solves: 1, xcodeMinutes: 45)) == "Swift +30 (3 commits) · DSA +20 (1 solve) · Focus +45 (45 min in Xcode)")
}

@Test func leetcodeSolvesCountDistinctProblemsThatDay() throws {
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
    let day = cal.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 12))!
    let t = Int(day.timeIntervalSince1970)
    let json = """
    {"data":{"recentAcSubmissionList":[
      {"titleSlug":"two-sum","timestamp":"\(t)"},{"titleSlug":"two-sum","timestamp":"\(t + 60)"},
      {"titleSlug":"invert-binary-tree","timestamp":"\(t + 600)"},{"titleSlug":"old","timestamp":"\(t - 86400)"}]}}
    """
    #expect(XP.solves(leetcode: Data(json.utf8), on: day, calendar: cal) == 2)
    #expect(XP.solves(leetcode: Data("not json".utf8), on: day, calendar: cal) == 0)
}

@Test func activityAddsUpAndReads() {
    var a = Activity()
    for _ in 0..<240 { a.add(20, xcode: false, leisure: "gaming", day: "d") }   // 80 min
    a.add(20, xcode: true, leisure: nil, day: "d")
    #expect(Activity.leisureLine(a.days["d"]) == "Gaming 1 h 20 min")
    #expect(a.days["d"]?.xcode == 20)
    a.prune(keep: ["other"])
    #expect(a.days.isEmpty)
}

@Test func habitsLearnDurationsAndLinks() {
    var h = Habits()
    let t0 = Date(timeIntervalSince1970: 0)
    for mins in [30.0, 40, 50] {
        h.start("Q", at: t0)
        h.start("Q", at: t0.addingTimeInterval(300))   // a second start doesn't reset the clock
        h.finish("Q", topic: "dsa", at: t0.addingTimeInterval(mins * 60))
    }
    #expect(h.estimate("dsa") == 40)
    h.start("Stale", at: t0); h.finish("Stale", topic: "dsa", at: t0.addingTimeInterval(5 * 3600))
    #expect(h.minutes["dsa"]?.count == 3)   // a 5-hour "quest" is a forgotten start, not data
    #expect(h.estimate("swift") == nil)

    let a = StudyLink(title: "a", url: URL(string: "https://a.com")!), b = StudyLink(title: "b", url: URL(string: "https://b.com")!)
    h.click(b.url)
    #expect(h.rank([a, b]) == [b, a])
    #expect(Habits().rank([a, b]) == [a, b])
}

@Test func bestHourNeedsEnoughData() {
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
    var log = DoneLog()
    for h in [22, 22, 22, 9, 10] { log.record("x", at: cal.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: h))!) }
    #expect(Habits.bestHour(log, calendar: cal) == 22)
    #expect(Habits.hourText(22) == "10 pm" && Habits.hourText(0) == "12 am" && Habits.hourText(12) == "12 pm")
    log.entries.removeLast()
    #expect(Habits.bestHour(log, calendar: cal) == nil)
}

@Test func phoneNeedsTheToken() {
    #expect(Phone.parse("GET /?t=s3cret HTTP/1.1", token: "s3cret") == .page)
    #expect(Phone.parse("POST /done?t=s3cret HTTP/1.1", token: "s3cret") == .done)
    #expect(Phone.parse("GET /qr?t=s3cret HTTP/1.1", token: "s3cret") == .qr)
    #expect(Phone.parse("GET / HTTP/1.1", token: "s3cret") == .bad)
    #expect(Phone.parse("POST /done?t=wrong HTTP/1.1", token: "s3cret") == .bad)
    #expect(Phone.parse("GET /done?t=s3cret HTTP/1.1", token: "s3cret") == .bad)   // ticking needs POST
    #expect(Phone.parse("garbage", token: "") == .bad)
}

@Test func phonePageEscapesQuestText() {
    let q = Quest(title: "<script>x</script> & co", line: "", file: URL(fileURLWithPath: "/x"))
    let html = Phone.page(Today(quests: [q], dayPlan: nil), token: "t")
    #expect(!html.contains("<script>") && html.contains("&lt;script&gt;"))
    #expect(Phone.page(Today(quests: [], dayPlan: nil), token: "t").contains("Nothing left"))
}

@Test func reportShowsTheExtraLines() {
    let r = DayReport(done: ["A"], left: [], tomorrow: nil, xp: "Swift +10 (1 commit)", leisure: "Gaming 20 min", bestHour: "10 pm")
    let md = Report.markdown(r)
    #expect(md.contains("- XP: Swift +10 (1 commit)") && md.contains("- Off-quest: Gaming 20 min") && md.contains("around 10 pm"))
    #expect(!Report.markdown(DayReport(done: [], left: [], tomorrow: nil)).contains("XP"))
}

@Test func skippedQuestsStayAtTheBack() {
    let qs = ["A", "B", "C"].map { Quest(title: $0, line: "- [ ] \($0)", file: URL(fileURLWithPath: "/x")) }
    let t = Today(quests: qs, dayPlan: nil)
    #expect(t.skipping(["A"]).quests.map(\.title) == ["B", "C", "A"])
    #expect(t.skipping(["A", "B"]).quests.map(\.title) == ["C", "A", "B"])
    #expect(t.skipping(["gone"]).quests.map(\.title) == ["A", "B", "C"])
}
