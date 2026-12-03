import Foundation

/// Rook plans the day. Your notes propose the options (`candidates`), the model you picked chooses
/// and orders up to 3 (`prompt` → `parse`), and plain rules choose when there's no model or its answer is off (`fallback`).
/// Sources only ever come from your own notes, so a model can't invent a link.
public enum Planner {
    public struct Option: Codable, Equatable, Sendable {
        public let title: String, minutes: Int, source: String   // source: a note name
        public init(title: String, minutes: Int, source: String) { (self.title, self.minutes, self.source) = (title, minutes, source) }
    }
    public struct Pick: Codable, Equatable, Sendable {
        public let title: String, minutes: Int, source: String, why: String
        public init(title: String, minutes: Int, source: String, why: String) { (self.title, self.minutes, self.source, self.why) = (title, minutes, source, why) }
    }
    public struct Day: Sendable {
        public let weekday: String, focus: String?, budget: Int, options: [Option]
        public init(weekday: String, focus: String?, budget: Int, options: [Option]) { (self.weekday, self.focus, self.budget, self.options) = (weekday, focus, budget, options) }
    }

    public static let guideName = "🤖 Nova Code Study Guide"
    public static let section = "Today's 3"

    // MARK: - options from your notes

    /// Yesterday's leftovers, the weekly mission, the next 2 open questions in the Nova study guide,
    /// the next PROVE IT exercise, and the next DSA problem. No duplicates, at most 8.
    public static func options(leftovers: [String], mission: [String], guide: String?, dsa: Training.Next?, estimate: (String) -> Int?) -> [Option] {
        var out: [Option] = []
        func add(_ title: String, _ fallback: Int, _ source: String) {
            guard !title.isEmpty, !out.contains(where: { $0.title == title }) else { return }
            out.append(Option(title: title, minutes: estimate(title) ?? fallback, source: source))
        }
        leftovers.forEach { add($0, 45, "yesterday") }
        mission.forEach { add($0, 45, "weekly mission") }
        if let guide {
            let (questions, exercise) = guideOpen(guide)
            questions.prefix(2).forEach { add($0, 40, guideName) }
            exercise.map { add($0, 45, guideName) }
        }
        if let dsa { add("DSA: \(dsa.problem.name) (\(dsa.topic))", 40, "⚔️ DSA Training Log") }
        return Array(out.prefix(8))
    }

    /// Open guide items: reading questions as "Nova Stage 1: What is an Intent? ...", and the first open exercise.
    /// Skips the "🔧 Swift concepts" lines (they're reminders, not tasks).
    static func guideOpen(_ text: String) -> (questions: [String], exercise: String?) {
        var stage = "", questions: [String] = [], exercise: String?
        for raw in text.components(separatedBy: "\n") {
            let t = raw.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("## ") { stage = ""; continue }
            if t.hasPrefix("### Stage") { stage = Vault.clean(String(t.dropFirst(4))).components(separatedBy: " · ").first ?? ""; continue }
            guard t.hasPrefix("- [ ]") else { continue }
            let item = Vault.clean(String(t.dropFirst(5))).replacingOccurrences(of: "`", with: "")
            if item.isEmpty || item.contains("🔧") { continue }
            if !stage.isEmpty { questions.append("Nova \(stage): \(item)") }
            else if item.hasPrefix("Exercise"), exercise == nil { exercise = "Nova " + shorten(item, 70) }
        }
        return (questions, exercise)
    }

    /// Everything the planner needs, read from the vault. Yesterday = the most recent earlier daily note in the last 7 days.
    public static func day(vault: URL, date: Date, estimate: (String) -> Int?, calendar: Calendar = .current) -> Day {
        let hub = (try? String(contentsOf: vault.appendingPathComponent(Vault.todayFile), encoding: .utf8)) ?? ""
        let weekday = Vault.weekday(date, calendar)
        var focus: String?, budget = 90
        for line in hub.components(separatedBy: "\n") {
            let cols = line.split(separator: "|", omittingEmptySubsequences: false).map { Vault.clean(String($0)) }
            if cols.count >= 4, cols[1] == weekday {
                focus = cols[3]
                if let h = Double(cols[2].replacingOccurrences(of: "h", with: "").trimmingCharacters(in: .whitespaces)) { budget = Int(h * 60) }
                break
            }
        }
        var leftovers: [String] = []
        for back in 1...7 {
            guard let d = calendar.date(byAdding: .day, value: -back, to: date),
                  let text = try? String(contentsOf: Vault.dailyNote(vault: vault, date: d, calendar: calendar), encoding: .utf8) else { continue }
            leftovers = Vault.unchecked(in: text, section: section).map { Vault.clean(String($0.trimmingCharacters(in: .whitespaces).dropFirst(5))) }
            break
        }
        let mission = Vault.unchecked(in: hub, section: "THIS WEEK'S MISSION").map { Vault.clean(String($0.trimmingCharacters(in: .whitespaces).dropFirst(5))) }
        let guide = FileManager.default.enumerator(at: vault, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])?
            .compactMap { $0 as? URL }.first { $0.lastPathComponent == guideName + ".md" }
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        let opts = options(leftovers: leftovers, mission: mission, guide: guide, dsa: Training.next(vault: vault), estimate: estimate)
        return Day(weekday: weekday, focus: focus, budget: budget, options: opts)
    }

    // MARK: - the model

    public static func prompt(_ day: Day) -> String {
        let list = day.options.enumerated().map { "\($0.offset + 1). \($0.element.title) (~\($0.element.minutes) min, from \($0.element.source))" }
        return """
        You plan one study day for a CS student. Today is \(day.weekday). Time: \(day.budget) min.
        \(day.focus.map { "Today's focus from their weekly plan: \($0)." } ?? "")
        Options:
        \(list.joined(separator: "\n"))
        Pick 2 or 3 options that fit the focus, in the order to do them, using most of the \(day.budget) min. Prefer yesterday's leftovers.
        For each pick, write the task as a plain instruction the student can start right away, in normal English, no quotes or code.
        Reply with only one line per pick, nothing else, in this format:
        number | minutes | task (max 60 characters) | why it's today (max 80 characters)
        Example line: 4 | 30 | Solve Valid Anagram on LeetCode | It's the next open problem in your log.
        """
    }

    /// Strict: any bad line means nil, so the rules plan instead.
    public static func parse(_ reply: String, options: [Option], picks range: ClosedRange<Int> = 1...3, minutes: ClosedRange<Int> = 10...180) -> [Pick]? {
        var picks: [Pick] = [], used = Set<Int>()
        for raw in reply.components(separatedBy: "\n") {
            var t = raw.trimmingCharacters(in: .whitespaces)
            if t.isEmpty || t.hasPrefix("```") { continue }
            while let f = t.first, "-*•".contains(f) { t = String(t.dropFirst()).trimmingCharacters(in: .whitespaces) }
            let cols = t.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard cols.count == 4,
                  let n = Int(cols[0].trimmingCharacters(in: CharacterSet(charactersIn: ".)"))), (1...options.count).contains(n), !used.contains(n),
                  let m = Int(cols[1].replacingOccurrences(of: "min", with: "").trimmingCharacters(in: .whitespaces)), minutes.contains(m),
                  !cols[2].isEmpty, !cols[2].contains("[")
            else { return nil }
            used.insert(n)
            picks.append(Pick(title: shorten(cols[2], 80), minutes: m, source: options[n - 1].source, why: String(cols[3].prefix(100))))
        }
        return range.contains(picks.count) ? picks : nil
    }

    /// Long tasks are cut at a word, not thrown away (small local models ramble).
    static func shorten(_ s: String, _ max: Int) -> String {
        guard s.count > max else { return s }
        let cut = s.prefix(max)
        return (cut.lastIndex(of: " ").map { String(cut[..<$0]) } ?? String(cut)) + "…"
    }

    /// The model's picks must include something for today's focus when your notes have one (small models ignore it).
    public static func checked(_ picks: [Pick]?, _ day: Day) -> [Pick]? {
        guard let picks else { return nil }
        let words = focusWords(day.focus)
        let onFocus = Set(day.options.filter { o in words.contains { o.title.lowercased().contains($0) } }.map(\.source))
        return onFocus.isEmpty || picks.contains(where: { onFocus.contains($0.source) }) ? picks : nil
    }

    static func focusWords(_ focus: String?) -> [String] {
        (focus ?? "").lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init).filter { $0.count >= 3 && $0 != "min" }
    }

    /// No model: leftovers first, then options that match today's focus, then the rest, until the time is used (max 3).
    public static func fallback(_ day: Day, max: Int = 3) -> [Pick] {
        let words = focusWords(day.focus)
        func score(_ o: Option) -> Int {
            if o.source == "yesterday" { return 0 }
            return words.contains(where: { o.title.lowercased().contains($0) }) ? 1 : 2
        }
        var picks: [Pick] = [], used = 0
        for o in day.options.enumerated().sorted(by: { (score($0.element), $0.offset) < (score($1.element), $1.offset) }).map(\.element) {
            guard picks.count < max, picks.isEmpty || used + o.minutes <= day.budget else { continue }
            used += o.minutes
            let why = o.source == "yesterday" ? "Left over from yesterday." : score(o) == 1 ? "Fits today's focus." : "Next on your \(o.source)."
            picks.append(Pick(title: o.title, minutes: o.minutes, source: o.source, why: why))
        }
        return picks
    }

    /// Swap one pick for the next option from your notes not already in the plan (after the swapped one, wrapping).
    /// Nil when there's nothing else to offer.
    public static func swap(_ picks: [Pick], at i: Int, options: [Option]) -> [Pick]? {
        guard picks.indices.contains(i) else { return nil }
        let taken = Set(picks.map(\.title))
        let start = (options.firstIndex { $0.title == picks[i].title } ?? -1) + 1
        let order = options[min(start, options.count)...] + options[..<min(start, options.count)]
        guard let o = order.first(where: { !taken.contains($0.title) && $0.title != picks[i].title }) else { return nil }
        var out = picks
        out[i] = Pick(title: o.title, minutes: o.minutes, source: o.source, why: "Swapped in from your \(o.source).")
        return out
    }

    /// For a task already in your note: the best option whose title isn't anywhere in the note yet (rules order).
    /// shortcut: a model-reworded task isn't recognised, so its original can come back; match by source if that bites.
    public static func replacement(_ day: Day, note: String) -> Pick? {
        let unused = day.options.filter { !note.contains($0.title) }
        return fallback(Day(weekday: day.weekday, focus: day.focus, budget: 0, options: unused)).first
    }

    // MARK: - writing the note (only after you press Take it)

    /// "- [ ] Read Router.swift · 40 min · [[🤖 Nova Code Study Guide]]"
    public static func line(_ p: Pick) -> String {
        let note = ["yesterday", "weekly mission"].contains(p.source) ? "" : " · [[\(p.source)]]"
        return "- [ ] \(p.title) · \(p.minutes) min\(note)"
    }

    /// Mission style, like the lines you wrote: "- [ ] 5 DSA problems ([[⚔️ DSA Training Log]])"
    public static func weekLine(_ p: Pick) -> String {
        p.source == "weekly mission" ? "- [ ] \(p.title)" : "- [ ] \(p.title) ([[\(p.source)]])"
    }

    /// Puts the picks into the note's Today's 3 section, keeping everything else.
    /// Ticked lines already there are kept; empty and unticked ones are replaced. Nil if the note has no such section.
    public static func fill(_ note: String, with picks: [Pick], section: String = section, line: (Pick) -> String = line) -> String? {
        var lines = note.components(separatedBy: "\n")
        guard let h = lines.firstIndex(where: { $0.hasPrefix("## ") && $0.contains(section) }) else { return nil }
        var end = h + 1
        while end < lines.count, !lines[end].hasPrefix("## "), !lines[end].hasPrefix("---") { end += 1 }
        let body = Array(lines[(h + 1)..<end])
        func box(_ l: String) -> Bool { l.trimmingCharacters(in: .whitespaces).hasPrefix("- [") }
        let first = body.firstIndex(where: box) ?? 0   // the list goes where the old one was (after a "> Week 1" line)
        let kept = body.filter { $0.trimmingCharacters(in: .whitespaces).hasPrefix("- [x]") }
        let fresh = picks.filter { p in !kept.contains { $0.contains(p.title) } }   // already ticked today: not added again
        lines.replaceSubrange((h + 1)..<end, with: body[..<first].filter { !box($0) } + kept + fresh.map(line) + body[first...].filter { !box($0) })
        return lines.joined(separator: "\n")
    }

    /// A new daily note from your Obsidian template: `{{date:...}}` and `{{date}}` filled in, the rest left as is.
    public static func fromTemplate(_ template: String, date: Date, calendar: Calendar = .current) -> String {
        var out = template
        while let open = out.range(of: "{{date"), let close = out.range(of: "}}", range: open.upperBound..<out.endIndex) {
            let inner = out[open.upperBound..<close.lowerBound]
            let format = inner.hasPrefix(":") ? momentToICU(String(inner.dropFirst())) : "yyyy-MM-dd"
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = calendar; f.timeZone = calendar.timeZone
            f.dateFormat = format
            out.replaceSubrange(open.lowerBound..<close.upperBound, with: f.string(from: date))
        }
        return out
    }

    /// shortcut: covers the tokens your template uses (dddd D MMM YYYY etc.), extend if the template changes.
    static func momentToICU(_ s: String) -> String {
        [("dddd", "EEEE"), ("ddd", "EEE"), ("YYYY", "yyyy"), ("DD", "dd"), ("D", "d")].reduce(s) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }
}
