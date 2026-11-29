import Foundation

/// What you ticked through Rook, kept for 30 days (in Application Support, never in the vault).
public struct DoneLog: Codable, Equatable, Sendable {
    public struct Entry: Codable, Equatable, Sendable {
        public let title: String
        public let at: Date
    }
    public var entries: [Entry] = []
    public init() {}

    public mutating func record(_ title: String, at date: Date) { entries.append(Entry(title: title, at: date)) }

    /// Titles done on `date`'s day, first time each, in order.
    public func titles(on date: Date, calendar: Calendar = .current) -> [String] {
        var seen = Set<String>()
        return entries.filter { calendar.isDate($0.at, inSameDayAs: date) && seen.insert($0.title).inserted }.map(\.title)
    }

    public mutating func prune(now: Date) { entries.removeAll { now.timeIntervalSince($0.at) > 30 * 86400 } }
}

public struct DayReport: Equatable, Sendable {
    public var done: [String], left: [String]
    /// The first move for tomorrow: what's left, else tomorrow's slot from the plan.
    public var tomorrow: String?
    /// Optional extra lines: XP from proof, time gaming/watching (from Nova), your best hour.
    public var xp: String?, leisure: String?, bestHour: String?
    public init(done: [String], left: [String], tomorrow: String?, xp: String? = nil, leisure: String? = nil, bestHour: String? = nil) {
        (self.done, self.left, self.tomorrow, self.xp, self.leisure, self.bestHour) = (done, left, tomorrow, xp, leisure, bestHour)
    }
}

extension Array {
    func appending(_ e: Element?) -> [Element] { e.map { self + [$0] } ?? self }
}

public enum Report {
    public static let heading = "## 🌙 Rook's report"

    public static func make(log: DoneLog, today: Today, tomorrowPlan: String?, date: Date, calendar: Calendar = .current) -> DayReport {
        let left = today.quests.map(\.title)
        return DayReport(done: log.titles(on: date, calendar: calendar), left: left, tomorrow: left.first ?? tomorrowPlan)
    }

    /// 9 pm until 5 am: when he offers the report.
    public static func isEvening(hour: Int) -> Bool { hour >= 21 || hour < 5 }

    public static func markdown(_ r: DayReport) -> String {
        [heading,
         "- Done: " + (r.done.isEmpty ? "nothing logged" : r.done.joined(separator: " · ")),
         "- Left: " + (r.left.isEmpty ? "nothing" : r.left.joined(separator: " · ")),
         "- Tomorrow, first: " + (r.tomorrow ?? "your call")]
            .appending(r.xp.map { "- XP: " + $0 }).appending(r.leisure.map { "- Off-quest: " + $0 })
            .appending(r.bestHour.map { "- Your best hour: around " + $0 }).joined(separator: "\n")
    }

    /// Writes the report into that day's daily note: replaces an earlier report, else adds it at the end.
    /// Returns false (and writes nothing) when there's no daily note: it never creates notes.
    @discardableResult
    public static func write(_ r: DayReport, vault: URL, date: Date, calendar: Calendar = .current) throws -> Bool {
        let file = Vault.dailyNote(vault: vault, date: date, calendar: calendar)
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return false }
        var lines = text.components(separatedBy: "\n")
        if let start = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == heading }) {
            let end = lines[(start + 1)...].firstIndex { $0.hasPrefix("## ") || $0.hasPrefix("---") } ?? lines.endIndex
            lines.removeSubrange(start..<end)
        }
        while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
        let body = lines.joined(separator: "\n") + "\n\n" + markdown(r) + "\n"
        try body.write(to: file, atomically: true, encoding: .utf8)
        return true
    }
}
