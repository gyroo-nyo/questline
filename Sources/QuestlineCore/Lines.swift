import Foundation

/// What Rook says. Short, dry, never an exclamation mark.
public enum Lines {
    public enum Moment: Sendable, CaseIterable {
        case morning, afternoon, evening, night   // opening a message with a quest in it
        case empty, done, doneLast, skip, later
        case browsing, working, chatting, watching, idle   // unprompted, by the app you're in
        case reportGood, reportQuiet, offerReport, saved, noNote   // the end of the day
    }

    public static let pool: [Moment: [String]] = [
        .morning: ["Morning. One thing first.", "Early. Good. Here's the move.", "Sun's barely up. This one."],
        .afternoon: ["Afternoon. Still on the board.", "Midday. This won't do itself.", "Half the day's gone. This next."],
        .evening: ["Evening. One more before the night.", "Light's going. Finish this.", "Still time for this one."],
        .night: ["Late. One small one, then sleep.", "Night shift. Keep it short.", "Quiet hours. Good for this."],
        .empty: ["Nothing left on the list.", "Board's clear. Rest.", "No messages. Enjoy it."],
        .done: ["Noted. Next.", "Clean.", "One down.", "Good. Keep moving.", "That's how it's done."],
        .doneLast: ["That's the list. Noted.", "All of it. Not bad.", "Nothing left. I'm impressed. Slightly."],
        .skip: ["Your call.", "Fine. This one, then.", "Moving it back."],
        .later: ["I'll hold it.", "It'll keep. Not forever.", "I'll be around."],
        .browsing: ["Still browsing.", "The quest is still waiting.", "Tabs don't count as work.", "Find what you came for?"],
        .working: ["Good. Keep at it.", "That looks like work.", "Don't stop now.", "Quiet. You're focused. I'll wait."],
        .chatting: ["Talking again.", "Five minutes. Then back.", "They can wait. The quest can't."],
        .watching: ["Watching. I'll wait.", "One episode. I'm counting."],
        .idle: ["Still here.", "Your move.", "Tap me when you're ready.", "I'm watching the board."],
        .reportGood: ["Good day. Rest.", "That's a day's work.", "Not bad. Not bad at all."],
        .reportQuiet: ["Quiet day. Tomorrow's another.", "Nothing logged. It happens. Once.", "Rest. We go again tomorrow."],
        .offerReport: ["Day's nearly done. Want the report?", "Night. Let's close the day."],
        .saved: ["Written into today's note.", "It's in the note. Sleep."],
        .noNote: ["No daily note today. Nothing written.", "Make today's note first. Then I'll write."],
    ]

    /// The greeting for the hour, when a message has a quest in it.
    public static func greeting(hour: Int) -> Moment {
        switch hour {
        case 5..<12: .morning
        case 12..<17: .afternoon
        case 17..<22: .evening
        default: .night
        }
    }

    /// The unprompted kind of remark for the app in front.
    public static func moment(forApp name: String?) -> Moment {
        let n = (name ?? "").lowercased()
        let has = { (words: [String]) in words.contains(where: n.contains) }
        if has(["xcode", "code", "terminal", "iterm", "pycharm", "intellij", "playground", "obsidian"]) { return .working }
        if has(["zen", "safari", "chrome", "firefox", "brave", "arc", "edge", "opera"]) { return .browsing }
        if has(["discord", "whatsapp", "telegram", "messages", "slack", "instagram"]) { return .chatting }
        if has(["stremio", "iina", "vlc", "quicktime", "netflix", " tv"]) || n == "tv" { return .watching }
        return .idle
    }

    /// A line for the moment that isn't the one he just said.
    public static func pick(_ m: Moment, after last: String?, roll: Double) -> String {
        let all = pool[m] ?? ["..."]
        let options = all.count > 1 ? all.filter { $0 != last } : all
        return options[min(options.count - 1, Int(roll * Double(options.count)))]
    }

    /// Whether he speaks up on his own: not while a message is open, and not more than once
    /// every `gap` seconds.
    public static func shouldRemark(now: Date, lastSpoke: Date, cardOpen: Bool, gap: TimeInterval = 180) -> Bool {
        !cardOpen && now.timeIntervalSince(lastSpoke) >= gap
    }
}
