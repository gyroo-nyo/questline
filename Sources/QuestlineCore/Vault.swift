import Foundation

/// One thing to do, taken from an unchecked `- [ ]` line in the vault.
public struct Quest: Equatable, Sendable {
    /// Text shown to the user (wiki links unwrapped, bold removed).
    public let title: String
    /// The exact source line, used to tick it off without touching anything else.
    public let line: String
    public let file: URL
}

public struct Today: Equatable, Sendable {
    public var quests: [Quest]
    /// What this weekday is for, from the table in 🏠 TODAY (e.g. "DSA: 2 problems · 1.5 h").
    public var dayPlan: String?
    public init(quests: [Quest], dayPlan: String?) { self.quests = quests; self.dayPlan = dayPlan }

    /// Quests you skipped go to the back, in the order you skipped them (kept when the vault is re-read).
    public func skipping(_ skipped: [String]) -> Today {
        var t = self
        for title in skipped { if let i = t.quests.firstIndex(where: { $0.title == title }) { t.quests.append(t.quests.remove(at: i)) } }
        return t
    }
}

/// Reads and ticks quests in the Obsidian vault.
/// Sources, in order: today's daily note ("Today's 3"), the weekly mission in 🏠 TODAY, then the next job application.
public enum Vault {
    public static let todayFile = "🏠 TODAY.md"
    public static let dailyFolder = "📓 Daily"
    public static let applyFile = "🧭 Plan/🎯 Where to Apply.md"

    public static func dailyNote(vault: URL, date: Date, calendar: Calendar = .current) -> URL {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        let name = String(format: "%04d-%02d-%02d.md", c.year!, c.month!, c.day!)
        return vault.appendingPathComponent(dailyFolder).appendingPathComponent(name)
    }

    public static func today(vault: URL, date: Date, calendar: Calendar = .current) -> Today {
        var quests: [Quest] = []
        let daily = dailyNote(vault: vault, date: date, calendar: calendar)
        if let text = try? String(contentsOf: daily, encoding: .utf8) {
            quests += unchecked(in: text, section: "Today's 3").map { quest($0, daily) }
        }
        let hub = vault.appendingPathComponent(todayFile)
        var plan: String?
        if let text = try? String(contentsOf: hub, encoding: .utf8) {
            quests += unchecked(in: text, section: "THIS WEEK'S MISSION").map { quest($0, hub) }
            plan = dayPlan(in: text, weekday: weekday(date, calendar))
        }
        // Only the first open application, so Done there brings up the next one.
        let apply = vault.appendingPathComponent(applyFile)
        if let text = try? String(contentsOf: apply, encoding: .utf8) {
            quests += unchecked(in: text, section: "Next up").prefix(1).map { quest($0, apply) }
        }
        return Today(quests: quests, dayPlan: plan)
    }

    /// Ticks the quest's checkbox. Returns false (and writes nothing) if that exact line is gone,
    /// e.g. the note was edited since it was read.
    @discardableResult
    public static func markDone(_ q: Quest) throws -> Bool {
        guard let box = q.line.range(of: "- [ ]") else { return false }
        return try replace(q, with: q.line.replacingCharacters(in: box, with: "- [x]"))
    }

    /// Swaps the quest's line for another. Same rule as markDone: false (nothing written) if that exact line is gone.
    @discardableResult
    public static func replace(_ q: Quest, with newLine: String) throws -> Bool {
        let text = try String(contentsOf: q.file, encoding: .utf8)
        var lines = text.components(separatedBy: "\n")
        guard let i = lines.firstIndex(of: q.line) else { return false }
        lines[i] = newLine
        try lines.joined(separator: "\n").write(to: q.file, atomically: true, encoding: .utf8)
        return true
    }

    // MARK: - parsing

    /// Unchecked, non-empty `- [ ]` lines inside the `##` section whose heading contains `section`.
    static func unchecked(in text: String, section: String) -> [String] {
        var inside = false, found: [String] = []
        for line in text.components(separatedBy: "\n") {
            let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.hasPrefix("## ") { inside = t.contains(section); continue }
            if t.hasPrefix("---") { inside = false; continue }
            guard inside, t.hasPrefix("- [ ]") else { continue }
            if !clean(String(t.dropFirst(5))).isEmpty { found.append(line) }
        }
        return found
    }

    /// The row for `weekday` ("Mon") in a table like `| **Mon** | 1.5 h | Do this |`.
    static func dayPlan(in text: String, weekday: String) -> String? {
        for line in text.components(separatedBy: "\n") {
            let cols = line.split(separator: "|", omittingEmptySubsequences: false).map { clean(String($0)) }
            if cols.count >= 4, cols[1] == weekday { return "\(cols[3]) · \(cols[2])" }
        }
        return nil
    }

    /// Removes markdown the user doesn't need to see: `[[a|b]]` → b, `[[a]]` → a, `**`, and `[text](url)` (shown as links instead).
    static func clean(_ s: String) -> String {
        var out = s.replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: #"\s*\[[^\]]+\]\(https?://[^)\s]+\)"#, with: "", options: .regularExpression)
        while let open = out.range(of: "[["), let close = out.range(of: "]]", range: open.upperBound..<out.endIndex) {
            let inner = out[open.upperBound..<close.lowerBound]
            let shown = inner.split(separator: "|", maxSplits: 1).last.map(String.init) ?? ""
            out.replaceSubrange(open.lowerBound..<close.upperBound, with: shown)
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func quest(_ line: String, _ file: URL) -> Quest {
        let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
        return Quest(title: clean(String(t.dropFirst(5))), line: line, file: file)
    }

    /// `[text](https://…)` links written in a quest line, in order.
    /// Card display only: "Do X (where): details" -> ("Do X (where)", "details"). Done still uses the full title.
    public static func headline(_ title: String) -> (head: String, rest: String?) {
        // " · 35 min · guide" tails from plan lines go under the title too.
        let parts = title.components(separatedBy: " · "), first = parts[0]
        guard !first.trimmingCharacters(in: .whitespaces).isEmpty else { return (title, nil) }
        var head = first, rest: [String] = []
        if let r = first.range(of: ": "), first.distance(from: first.startIndex, to: r.lowerBound) >= 12 {
            head = String(first[..<r.lowerBound])
            let x = first[r.upperBound...].trimmingCharacters(in: .whitespaces)
            if !x.isEmpty { rest.append(x) }
        }
        rest += parts.dropFirst().filter { !$0.isEmpty }
        return (head, rest.isEmpty ? nil : rest.joined(separator: " · "))
    }

    public static func links(in line: String) -> [StudyLink] {
        let re = try! NSRegularExpression(pattern: #"\[([^\]]+)\]\((https?://[^)\s]+)\)"#)
        return re.matches(in: line, range: NSRange(line.startIndex..., in: line)).compactMap { m in
            guard let t = Range(m.range(at: 1), in: line), let u = Range(m.range(at: 2), in: line), let url = URL(string: String(line[u])) else { return nil }
            return StudyLink(title: String(line[t]), url: url)
        }
    }

    static func weekday(_ date: Date, _ calendar: Calendar) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = calendar; f.timeZone = calendar.timeZone
        f.dateFormat = "EEE"
        return f.string(from: date)
    }
}
