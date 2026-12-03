import Foundation

/// Crows bring gifts to people they like. One may follow a Done, the last quest of the day always earns one,
/// and rare ones mark milestones Rook can see in the done log. Nothing is ever lost: it all goes in the Cabinet.
public struct Gift: Equatable, Sendable {
    public let id: String, name: String, symbol: String, line: String
    public let rare: Bool
}

/// gifts.json: every gift found and every Sunday letter, kept for good.
public struct Cabinet: Codable, Equatable, Sendable {
    public struct Found: Codable, Equatable, Sendable {
        public let id: String
        public let at: Date
        public let note: String
        public init(id: String, at: Date, note: String) { (self.id, self.at, self.note) = (id, at, note) }
    }
    public struct Letter: Codable, Equatable, Sendable {
        public let week: String
        public let at: Date
        public let lines: [String]
        public init(week: String, at: Date, lines: [String]) { (self.week, self.at, self.lines) = (week, at, lines) }
    }
    public var gifts: [Found] = []
    public var letters: [Letter] = []
    public init() {}

    public func has(_ id: String) -> Bool { gifts.contains { $0.id == id } }
}

public enum Gifts {
    public static let all: [Gift] = [
        Gift(id: "key", name: "Brass key", symbol: "key.fill", line: "Found it near a train line. Don't ask what it opens.", rare: false),
        Gift(id: "cap", name: "Bottle cap", symbol: "smallcircle.filled.circle", line: "Someone's victory. Now yours.", rare: false),
        Gift(id: "marble", name: "Marble", symbol: "circle.fill", line: "It rolled. I didn't.", rare: false),
        Gift(id: "coin", name: "Old coin", symbol: "centsign.circle.fill", line: "Older than both of us. Spend it on nothing.", rare: false),
        Gift(id: "button", name: "Coat button", symbol: "circle.grid.2x2.fill", line: "Off a coat like mine. Not mine.", rare: false),
        Gift(id: "glass", name: "Sea glass", symbol: "drop.fill", line: "The sea took its edges. Took a while.", rare: false),
        Gift(id: "pull", name: "Ring pull", symbol: "link", line: "Shiny. That's the whole reason.", rare: false),
        Gift(id: "die", name: "A die", symbol: "die.face.5.fill", line: "Lands on five more than it should.", rare: false),
        Gift(id: "clip", name: "Paper clip", symbol: "paperclip", line: "Held something important once.", rare: false),
        Gift(id: "stamp", name: "Old stamp", symbol: "envelope.fill", line: "Off a letter that never arrived.", rare: false),
        Gift(id: "gear", name: "Tiny gear", symbol: "gearshape.fill", line: "Fell out of a clock. The clock's fine.", rare: false),
        Gift(id: "match", name: "Spent match", symbol: "flame.fill", line: "It did its one job.", rare: false),
        Gift(id: "feather", name: "Silver feather", symbol: "feather", line: "Ten DSA quests. You earned one of mine.", rare: true),
        Gift(id: "watch", name: "Pocket watch", symbol: "stopwatch.fill", line: "Five in one day. Keep the time.", rare: true),
        Gift(id: "pearl", name: "Black pearl", symbol: "circle.fill", line: "Seven days you showed up. They're rare. So is this.", rare: true),
    ]

    public static func gift(_ id: String) -> Gift? { all.first { $0.id == id } }

    /// What a Done earns, if anything. `log` already holds this Done. A milestone reached for the first time earns its
    /// rare gift; otherwise the last quest of the day always earns a common one, and any other Done does 1 time in 4
    /// (`chance` < 0.25), once a day. At most two common gifts a day; none once every common one is found.
    /// `pick` (0..<1) chooses which unfound one.
    public static func earn(cabinet: Cabinet, log: DoneLog, lastOfDay: Bool, now: Date, chance: Double, pick: Double,
                            calendar: Calendar = .current) -> Gift? {
        let days = Set(log.entries.map { calendar.startOfDay(for: $0.at) })
        let today = log.titles(on: now, calendar: calendar)
        let dsa = log.entries.filter { Study.topic(for: $0.title) == .dsa }.count
        let milestones = [("feather", dsa >= 10), ("watch", today.count >= 5), ("pearl", days.count >= 7)]
        if let id = milestones.first(where: { $0.1 && !cabinet.has($0.0) })?.0 { return gift(id) }
        let commonToday = cabinet.gifts.filter { calendar.isDate($0.at, inSameDayAs: now) && gift($0.id)?.rare == false }.count
        guard commonToday < 2, lastOfDay || (commonToday == 0 && chance < 0.25) else { return nil }
        let left = all.filter { !$0.rare && !cabinet.has($0.id) }
        guard !left.isEmpty else { return nil }
        return left[min(left.count - 1, Int(max(0, pick) * Double(left.count)))]
    }
}

/// Sunday night: the week, sealed, in his voice. Numbers come from the done log and proof, never made up.
public enum SundayLetter {
    /// Until 5 am it's still last night (as for the day report): Monday 1 am is Sunday night.
    static func night(_ now: Date, calendar: Calendar) -> Date {
        calendar.component(.hour, from: now) < 5 ? now.addingTimeInterval(-6 * 3600) : now
    }

    /// Monday 00:00 of `now`'s week (weeks start Monday, whatever the locale says).
    public static func monday(_ now: Date, calendar: Calendar = .current) -> Date {
        let day = calendar.startOfDay(for: night(now, calendar: calendar))
        let back = (calendar.component(.weekday, from: day) + 5) % 7   // Mon 0 … Sun 6
        return calendar.date(byAdding: .day, value: -back, to: day)!
    }

    /// "week of 1 Dec"
    public static func weekName(_ now: Date, calendar: Calendar = .current) -> String {
        let m = monday(now, calendar: calendar)
        let f = DateFormatter(); f.calendar = calendar; f.timeZone = calendar.timeZone
        f.locale = Locale(identifier: "en_GB"); f.dateFormat = "d MMM"
        return "week of " + f.string(from: m)
    }

    /// Sunday from 7 pm (until 5 am), and this week's letter isn't written yet.
    public static func isDue(now: Date, cabinet: Cabinet, calendar: Calendar = .current) -> Bool {
        let n = night(now, calendar: calendar)
        return calendar.component(.weekday, from: n) == 1 && calendar.component(.hour, from: n) >= 19
            && !cabinet.letters.contains { $0.week == weekName(now, calendar: calendar) }
    }

    public static func make(log: DoneLog, proof: Proof, cabinet: Cabinet, now: Date, calendar: Calendar = .current) -> Cabinet.Letter {
        let start = monday(now, calendar: calendar)
        let week = log.entries.filter { $0.at >= start && $0.at <= now }
        let names = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
        // Each quest counts once a day, as in the day report (a title ticked twice is one move).
        var dayLog = DoneLog(); dayLog.entries = week
        let perDay = (0..<7).map { dayLog.titles(on: calendar.date(byAdding: .day, value: $0, to: start)!, calendar: calendar).count }
        let moved = perDay.reduce(0, +)
        var lines: [String] = []

        let x = XP.points(proof)
        let xp = [("DSA", x.dsa), ("Swift", x.swift), ("Focus", x.focus)].filter { $0.1 > 0 }.map { "\($0.0) +\($0.1)" }
        lines.append(moved == 0 ? "Nothing ticked this week." : "You moved \(moved) this week." + (xp.isEmpty ? "" : " " + xp.joined(separator: ", ") + "."))
        if let h = Habits.bestHour(dayLog, calendar: calendar) { lines.append("Your best hour was around \(Habits.hourText(h)).") }
        if moved == 0 {
            lines.append("I'm still here. Monday, then.")
        } else if let gap = (0..<6).first(where: { perDay[$0] == 0 && perDay[$0 + 1] > 0 && perDay[..<$0].contains { $0 > 0 } }) {
            lines.append("\(names[gap]) you vanished. \(names[gap + 1]) you came back. I noticed.")
        } else if !perDay.contains(0) {
            lines.append("Not one empty day. I noticed.")
        } else if let best = perDay.indices.max(by: { perDay[$0] < perDay[$1] }) {
            lines.append("\(names[best]) was the good one.")
        }
        let gifts = cabinet.gifts.filter { $0.at >= start && $0.at <= now }.compactMap { Gifts.gift($0.id) }
        if let best = gifts.first(where: \.rare) ?? gifts.last {
            let n = ["No", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten"]
            let count = gifts.count < n.count ? n[gifts.count] : "\(gifts.count)"
            lines.append("\(count) gift\(gifts.count == 1 ? "" : "s") this week." + (gifts.count > 1 ? " The \(best.name.lowercased()) is the good one." : ""))
        }
        lines.append("— R.")
        return Cabinet.Letter(week: weekName(now, calendar: calendar), at: now, lines: lines)
    }
}
