import Foundation

/// Sunday: next week's mission, planned the same way as a day (options from your notes → the model picks → rules if not).
extension Planner {
    public static let missionSection = "THIS WEEK'S MISSION"
    static let applyName = "🎯 Where to Apply"

    /// This week's open mission items, the next Nova guide stage + exercise, the next DSA problems, the next application.
    public static func weekOptions(openMission: [String], guide: String?, dsa: Training.Next?, nextApply: String?) -> [Option] {
        var out = openMission.map { Option(title: $0, minutes: 180, source: "weekly mission") }
        if let guide {
            let (questions, exercise) = guideOpen(guide)
            if let stage = questions.first?.components(separatedBy: ": ").first {
                let n = questions.filter { $0.hasPrefix(stage + ":") }.count
                out.append(Option(title: "Finish \(stage) (\(n) question\(n == 1 ? "" : "s") left)", minutes: 240, source: guideName))
            }
            exercise.map { out.append(Option(title: $0, minutes: 120, source: guideName)) }
        }
        if let dsa { out.append(Option(title: "5 DSA problems, starting with \(dsa.problem.name) (\(dsa.topic))", minutes: 200, source: "⚔️ DSA Training Log")) }
        out.append(Option(title: nextApply.map { "Send 5 applications, starting with \(Vault.headline($0).head)" }
                          ?? "Find 5 new places to apply and add them to Next up", minutes: 150, source: applyName))
        return out
    }

    /// Everything the week plan needs, read from the vault. Budget = the weekly hours your hub says (~15 h).
    public static func week(vault: URL) -> Day {
        let hub = (try? String(contentsOf: vault.appendingPathComponent(Vault.todayFile), encoding: .utf8)) ?? ""
        let open = Vault.unchecked(in: hub, section: missionSection).map { Vault.clean(String($0.trimmingCharacters(in: .whitespaces).dropFirst(5))) }
        let guide = FileManager.default.enumerator(at: vault, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])?
            .compactMap { $0 as? URL }.first { $0.lastPathComponent == guideName + ".md" }
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        let apply = (try? String(contentsOf: vault.appendingPathComponent(Vault.applyFile), encoding: .utf8))
            .flatMap { Vault.unchecked(in: $0, section: "Next up").first }
            .map { Vault.clean(String($0.trimmingCharacters(in: .whitespaces).dropFirst(5))) }
        let opts = weekOptions(openMission: open, guide: guide, dsa: Training.next(vault: vault), nextApply: apply)
        return Day(weekday: "next week", focus: nil, budget: 900, options: opts)
    }

    public static func weekPrompt(_ day: Day) -> String {
        let list = day.options.enumerated().map { "\($0.offset + 1). \($0.element.title) (~\($0.element.minutes / 60) h, from \($0.element.source))" }
        return """
        You plan next week's mission for a CS student who wants an on-device AI internship. They have about 15 hours this week.
        Options:
        \(list.joined(separator: "\n"))
        Pick 3 to 5 options for the week: finish unfinished items first, then mix Nova study, DSA practice and applications.
        For each pick, write the goal as a plain sentence they can check off at the end of the week, in normal English, no quotes or code.
        Reply with only one line per pick, nothing else, in this format:
        number | minutes for the whole week | goal (max 70 characters) | why this week (max 80 characters)
        Example line: 3 | 200 | Solve 5 DSA problems, starting with Valid Anagram | Keeps the daily DSA habit going.
        """
    }

    public static func parseWeek(_ reply: String, options: [Option]) -> [Pick]? {
        parse(reply, options: options, picks: 3...5, minutes: 30...900)
    }

    /// The hub with the new mission: done items stay ticked, open ones are replaced, "> Week 1 · from …" moves on.
    public static func newMission(_ hub: String, with picks: [Pick], starting monday: Date, calendar: Calendar = .current) -> String? {
        guard var text = fill(hub, with: picks, section: missionSection, line: weekLine) else { return nil }
        if let r = text.range(of: #"Week (\d+) · from [^·\n]*"#, options: .regularExpression) {
            let n = Int(text[r].dropFirst(5).prefix { $0.isNumber }) ?? 0
            text.replaceSubrange(r, with: "Week \(n + 1) · from \(weekLabel(monday, calendar: calendar)) ")
        }
        return text
    }

    /// "7 Dec 2026", as the mission's "> Week 2 · from …" line writes it.
    public static func weekLabel(_ monday: Date, calendar: Calendar = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = calendar; f.timeZone = calendar.timeZone
        f.dateFormat = "d MMM yyyy"
        return f.string(from: monday)
    }
}
