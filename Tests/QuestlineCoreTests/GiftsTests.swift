import Foundation
import Testing
@testable import QuestlineCore

private let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Kolkata")!; return c }()
private func at(_ day: Int, _ hour: Int = 12) -> Date { cal.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour))! }   // 30 Nov 2026 is a Monday
private func log(_ items: [(String, Date)]) -> DoneLog { var l = DoneLog(); items.forEach { l.record($0.0, at: $0.1) }; return l }
private func earn(_ c: Cabinet, _ l: DoneLog, last: Bool, chance: Double = 0.9, pick: Double = 0, now: Date) -> Gift? {
    Gifts.earn(cabinet: c, log: l, lastOfDay: last, now: now, chance: chance, pick: pick, calendar: cal)
}

@Test func lastQuestOfTheDayAlwaysEarnsAGift() {
    let l = log([("Read a chapter", at(30))])
    #expect(earn(Cabinet(), l, last: true, now: at(30))?.id == "key")
    #expect(earn(Cabinet(), l, last: false, chance: 0.9, now: at(30)) == nil)   // not last, unlucky
    #expect(earn(Cabinet(), l, last: false, chance: 0.1, pick: 0.99, now: at(30))?.id == "match")
}

@Test func commonGiftsHaveADailyBudgetAndNeverRepeat() {
    var c = Cabinet()
    c.gifts = [.init(id: "key", at: at(30, 9), note: "")]
    let l = log([("a", at(30))])
    #expect(earn(c, l, last: false, chance: 0.1, now: at(30)) == nil)      // one lucky gift a day
    #expect(earn(c, l, last: true, now: at(30))?.id == "cap")              // the last quest still earns one, not the key again
    c.gifts.append(.init(id: "cap", at: at(30, 10), note: ""))
    #expect(earn(c, l, last: true, now: at(30)) == nil)                    // two a day at most
    c.gifts = Gifts.all.filter { !$0.rare }.map { .init(id: $0.id, at: at(1), note: "") }
    #expect(earn(c, l, last: true, now: at(30)) == nil)                    // every common one found
}

@Test func milestonesEarnTheirRareGiftOnce() {
    let dsa = log((0..<10).map { ("DSA: problem \($0)", at(30, 8)) })
    #expect(earn(Cabinet(), dsa, last: false, now: at(30))?.id == "feather")
    var c = Cabinet(); c.gifts = [.init(id: "feather", at: at(30), note: "")]
    #expect(earn(c, dsa, last: false, now: at(30))?.id == "watch")         // 10 in one day is also 5 in a day
    let week = log((24...30).map { ("Something", at($0)) })
    #expect(earn(Cabinet(), week, last: false, now: at(30))?.id == "pearl")
}

@Test func letterIsDueSundayNightOncePerWeek() {
    #expect(SundayLetter.monday(cal.date(byAdding: .day, value: 6, to: at(30, 22))!, calendar: cal) == cal.startOfDay(for: at(30)))   // Sun 6 Dec → Mon 30 Nov
    #expect(SundayLetter.monday(at(30, 9), calendar: cal) == cal.startOfDay(for: at(30)))
    #expect(SundayLetter.isDue(now: cal.date(byAdding: .day, value: 6, to: at(30, 20))!, cabinet: Cabinet(), calendar: cal))
    #expect(!SundayLetter.isDue(now: cal.date(byAdding: .day, value: 6, to: at(30, 18))!, cabinet: Cabinet(), calendar: cal))
    #expect(!SundayLetter.isDue(now: at(30, 20), cabinet: Cabinet(), calendar: cal))         // Monday
    var c = Cabinet(); let sun = cal.date(byAdding: .day, value: 6, to: at(30, 20))!
    c.letters = [SundayLetter.make(log: DoneLog(), proof: Proof(), cabinet: c, now: sun, calendar: cal)]
    #expect(c.letters[0].week == "week of 30 Nov")
    #expect(!SundayLetter.isDue(now: sun, cabinet: c, calendar: cal))
}

@Test func letterTellsTheWeekFromTheLog() {
    let sun = cal.date(byAdding: .day, value: 6, to: at(30, 21))!
    let mon = at(30, 22), wed = cal.date(byAdding: .day, value: 2, to: at(30, 22))!
    let l = log([("a", mon), ("b", mon), ("c", wed), ("old", at(29))])     // Tuesday empty; Sunday 29 Nov is last week
    var c = Cabinet()
    c.gifts = [.init(id: "key", at: mon, note: ""), .init(id: "watch", at: wed, note: ""), .init(id: "cap", at: at(20), note: "")]
    let letter = SundayLetter.make(log: l, proof: Proof(commits: 2, solves: 3), cabinet: c, now: sun, calendar: cal)
    #expect(letter.lines == ["You moved 3 this week. DSA +60, Swift +20.",
                             "Tuesday you vanished. Wednesday you came back. I noticed.",
                             "Two gifts this week. The pocket watch is the good one.",
                             "— R."])
    let quiet = SundayLetter.make(log: DoneLog(), proof: Proof(), cabinet: Cabinet(), now: sun, calendar: cal)
    #expect(quiet.lines == ["Nothing ticked this week.", "I'm still here. Monday, then.", "— R."])
}

@Test func letterCountsAQuestOnceADayAndWorksAfterMidnight() {
    let mon = at(30, 22), tue = cal.date(byAdding: .day, value: 1, to: at(30, 9))!
    let l = log([("a", mon), ("a", mon.addingTimeInterval(60)), ("b", tue)])
    let sun = cal.date(byAdding: .day, value: 6, to: at(30, 21))!
    #expect(SundayLetter.make(log: l, proof: Proof(), cabinet: Cabinet(), now: sun, calendar: cal).lines.first == "You moved 2 this week.")
    let monAfterMidnight = cal.date(byAdding: .day, value: 7, to: at(30, 1))!     // Monday 7 Dec, 1 am: still Sunday night
    #expect(SundayLetter.isDue(now: monAfterMidnight, cabinet: Cabinet(), calendar: cal))
    #expect(SundayLetter.weekName(monAfterMidnight, calendar: cal) == "week of 30 Nov")
    #expect(SundayLetter.make(log: l, proof: Proof(), cabinet: Cabinet(), now: monAfterMidnight, calendar: cal).lines.first == "You moved 2 this week.")
}
