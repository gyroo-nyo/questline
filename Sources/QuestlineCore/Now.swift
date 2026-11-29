import Foundation

/// What Rook would have you do now, for Nova to read (Application Support/Questline/now.json).
/// Times are seconds since 1970, so Nova can read it without sharing a date format.
public struct NowFile: Codable, Equatable, Sendable {
    public var quest: String?, next: String?, line: String?
    public var updated: Double
    public init(quest: String?, next: String?, line: String?, updated: Double) {
        (self.quest, self.next, self.line, self.updated) = (quest, next, line, updated)
    }
    public init(today: Today, line: String?, now: Date) {
        self.init(quest: today.quests.first?.title, next: today.quests.dropFirst().first?.title, line: line,
                  updated: now.timeIntervalSince1970)
    }
}

/// What Nova says you're doing (nova.json, written by Nova every 30 s): "gaming", "watching" or nil.
public struct NovaSignal: Codable, Equatable, Sendable {
    public var leisure: String?
    public var at: Double
    public init(leisure: String?, at: Double) { (self.leisure, self.at) = (leisure, at) }
    /// A signal older than 90 s means Nova isn't running: treat it as nothing.
    public func active(now: Date) -> String? { now.timeIntervalSince1970 - at < 90 ? leisure : nil }
}
