import Foundation

/// What Rook learns about you (habits.json): how long kinds of quests take you, and which links you use.
public struct Habits: Codable, Equatable, Sendable {
    /// Quest title → when you started it (seconds since 1970).
    public var started: [String: Double] = [:]
    /// Topic → minutes the last 20 quests of that kind took.
    public var minutes: [String: [Double]] = [:]
    public var clicks: [String: Int] = [:]
    public init() {}

    /// The first start counts: opening a second link doesn't restart the clock.
    public mutating func start(_ title: String, at now: Date) {
        if started[title] == nil { started[title] = now.timeIntervalSince1970 }
    }

    /// Records how long it took, if it was started in the last 4 hours (else the start is stale: dropped).
    public mutating func finish(_ title: String, topic: String, at now: Date) {
        guard let s = started.removeValue(forKey: title) else { return }
        let m = (now.timeIntervalSince1970 - s) / 60
        guard m >= 1, m <= 240 else { return }
        minutes[topic, default: []] = Array((minutes[topic, default: []] + [m]).suffix(20))
    }

    /// Your usual time for this kind of quest (median, to 5 min), once there are 3 to go on.
    public func estimate(_ topic: String) -> Int? {
        let m = (minutes[topic] ?? []).sorted()
        guard m.count >= 3 else { return nil }
        return max(5, Int((m[m.count / 2] / 5).rounded()) * 5)
    }

    public mutating func click(_ url: URL) { clicks[url.absoluteString, default: 0] += 1 }

    /// Links you've opened more come first; ties keep their order.
    public func rank(_ links: [StudyLink]) -> [StudyLink] {
        links.enumerated().sorted { a, b in
            let (x, y) = (clicks[a.element.url.absoluteString] ?? 0, clicks[b.element.url.absoluteString] ?? 0)
            return x != y ? x > y : a.offset < b.offset
        }.map(\.element)
    }

    /// The hour you finish most quests in, once there are 5 to go on.
    public static func bestHour(_ log: DoneLog, calendar: Calendar = .current) -> Int? {
        guard log.entries.count >= 5 else { return nil }
        let hours = log.entries.map { calendar.component(.hour, from: $0.at) }
        return Dictionary(grouping: hours, by: { $0 }).max { a, b in a.value.count != b.value.count ? a.value.count < b.value.count : a.key > b.key }?.key
    }

    /// "Your best hour is around 10 pm."
    public static func hourText(_ h: Int) -> String {
        let h12 = h % 12 == 0 ? 12 : h % 12
        return "\(h12) \(h < 12 ? "am" : "pm")"
    }
}
