import Foundation

/// XP from proof, not checkboxes: commits (Swift), LeetCode solves (DSA), time in Xcode (Focus).
public struct Proof: Equatable, Sendable {
    public var commits = 0, solves = 0, xcodeMinutes = 0
    public init(commits: Int = 0, solves: Int = 0, xcodeMinutes: Int = 0) {
        (self.commits, self.solves, self.xcodeMinutes) = (commits, solves, xcodeMinutes)
    }
}

extension Proof {
    /// What's missing before Done on this task counts: nil when it's backed (or there's nothing to check).
    /// DSA tasks want a LeetCode solve today; Nova/Swift tasks a commit or 10+ min in Xcode.
    public static func missing(for title: String, _ p: Proof) -> String? {
        let t = title.lowercased()
        if t.contains("dsa") || t.contains("leetcode") { return p.solves > 0 ? nil : "No LeetCode solve today yet." }
        if ["nova", "swift", "xcode"].contains(where: t.contains) { return p.commits > 0 || p.xcodeMinutes >= 10 ? nil : "No commit or Xcode time today yet." }
        return nil
    }
}

public enum XP {
    public static func points(_ p: Proof) -> (swift: Int, dsa: Int, focus: Int) { (p.commits * 10, p.solves * 20, p.xcodeMinutes) }

    /// "Swift +30 (3 commits) · DSA +40 (2 solves) · Focus +45 (45 min in Xcode)", or nil with nothing to show.
    public static func line(_ p: Proof) -> String? {
        let x = points(p)
        var parts: [String] = []
        if p.commits > 0 { parts.append("Swift +\(x.swift) (\(p.commits) commit\(p.commits == 1 ? "" : "s"))") }
        if p.solves > 0 { parts.append("DSA +\(x.dsa) (\(p.solves) solve\(p.solves == 1 ? "" : "s"))") }
        if p.xcodeMinutes > 0 { parts.append("Focus +\(x.focus) (\(p.xcodeMinutes) min in Xcode)") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// Distinct problems accepted on `day`, from LeetCode's public `recentAcSubmissionList` answer.
    public static func solves(leetcode json: Data, on day: Date, calendar: Calendar = .current) -> Int {
        struct Answer: Decodable {
            struct D: Decodable { let recentAcSubmissionList: [S]? }
            struct S: Decodable { let titleSlug: String; let timestamp: String }
            let data: D?
        }
        let list = (try? JSONDecoder().decode(Answer.self, from: json))?.data?.recentAcSubmissionList ?? []
        return Set(list.filter { s in
            Double(s.timestamp).map { calendar.isDate(Date(timeIntervalSince1970: $0), inSameDayAs: day) } ?? false
        }.map(\.titleSlug)).count
    }
}

/// Seconds per day spent in Xcode, gaming and watching (activity.json), kept 30 days.
public struct Activity: Codable, Equatable, Sendable {
    public struct Day: Codable, Equatable, Sendable { public var xcode = 0.0, gaming = 0.0, watching = 0.0 }
    public var days: [String: Day] = [:]
    public init() {}

    public mutating func add(_ seconds: Double, xcode: Bool, leisure: String?, day key: String) {
        var d = days[key] ?? Day()
        if xcode { d.xcode += seconds }
        if leisure == "gaming" { d.gaming += seconds } else if leisure == "watching" { d.watching += seconds }
        days[key] = d
    }

    public mutating func prune(keep keys: Set<String>) { days = days.filter { keys.contains($0.key) } }

    /// "Gaming 1 h 20 min · Watching 45 min", or nil when it was neither.
    public static func leisureLine(_ d: Day?) -> String? {
        guard let d else { return nil }
        func t(_ s: Double) -> String { let m = Int(s / 60); return m >= 60 ? "\(m / 60) h \(m % 60) min" : "\(m) min" }
        var parts: [String] = []
        if d.gaming >= 60 { parts.append("Gaming \(t(d.gaming))") }
        if d.watching >= 60 { parts.append("Watching \(t(d.watching))") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
