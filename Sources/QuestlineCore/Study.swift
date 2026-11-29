import Foundation

/// One thing to study from, shown under a quest.
public struct StudyLink: Codable, Equatable, Sendable {
    public let title: String
    public let url: URL
    public init(title: String, url: URL) { (self.title, self.url) = (title, url) }
}

/// Picks the 2–3 best things to study from for a quest: a trusted list first; study quests the list
/// doesn't cover get Claude's picks (AIPicks, fetched by the app) or, until then, a search.
public enum Study {
    public enum Topic: String, CaseIterable, Sendable { case dsa, swift, nova, csCore }

    /// Quests that are about doing, not studying. Checked first, so "applications with the Nova link"
    /// isn't mistaken for a Nova study quest.
    static let notStudy = ["intern", "application", "apply", "launch", "show hn", "upload", "pin ", "pitch",
                           "email", "resume", "post ", "buy "]
    static let words: [(Topic, [String])] = [
        (.nova, ["nova"]),
        (.swift, ["swift", "xcode", "closure", "playground"]),
        (.csCore, ["cs core", "dbms", "operating system", "computer network", "networks"]),
        (.dsa, ["dsa", "leetcode", "problem", "algorithm", "graph", "tree", "heap", "dynamic programming",
                "binary search", "array", "linked list"]),
    ]

    public static func topic(for title: String) -> Topic? {
        let t = " " + title.lowercased() + " "
        if notStudy.contains(where: t.contains) { return nil }
        return words.first { $0.1.contains(where: t.contains) }?.0
    }

    /// Words that make a quest a study quest even when no topic matches ("Learn Figma auto layout").
    static let studyWords = ["learn", "study", "read", "revise", "revision", "course", "chapter", "lecture",
                             "tutorial", "practice", "understand", "notes on"]

    /// A study quest the trusted list has nothing for: gets Claude's picks or a search.
    public static func isUncovered(_ title: String) -> Bool {
        let t = " " + title.lowercased() + " "
        return topic(for: title) == nil && !notStudy.contains(where: t.contains) && studyWords.contains(where: t.contains)
    }

    public static func links(for title: String) -> [StudyLink] {
        topic(for: title).flatMap { catalog[$0] } ?? (isUncovered(title) ? search(title) : [])
    }

    /// A YouTube and a web search for the quest: always works, never stale.
    public static func search(_ title: String) -> [StudyLink] {
        func url(_ base: String, _ key: String) -> URL {
            var c = URLComponents(string: base)!
            c.queryItems = [URLQueryItem(name: key, value: title)]
            return c.url!
        }
        return [StudyLink(title: "YouTube: \(title)", url: url("https://www.youtube.com/results", "search_query")),
                StudyLink(title: "Search the web", url: url("https://www.google.com/search", "q"))]
    }

    /// Same, but a DSA quest leads with your next problem from the training log (when there is one),
    /// then the roadmap.
    public static func links(for title: String, next: Training.Next?) -> [StudyLink] {
        guard topic(for: title) == .dsa, let next else { return links(for: title) }
        return Array((Training.links(for: next) + (catalog[.dsa] ?? [])).prefix(3))
    }

    // Trusted sources only. DSA leans on the weak spots (trees, graphs, heaps, DP) via the roadmaps.
    public static let catalog: [Topic: [StudyLink]] = [
        .dsa: [
            link("NeetCode roadmap", "https://neetcode.io/roadmap"),
            link("Striver's A2Z sheet", "https://takeuforward.org/strivers-a2z-dsa-course/strivers-a2z-dsa-course-sheet-2"),
            link("LeetCode: Top Interview 150", "https://leetcode.com/studyplan/top-interview-150/"),
        ],
        .swift: [
            link("100 Days of SwiftUI", "https://www.hackingwithswift.com/100/swiftui"),
            link("The Swift book", "https://docs.swift.org/swift-book/documentation/the-swift-programming-language/"),
            link("Apple's SwiftUI tutorials", "https://developer.apple.com/tutorials/swiftui"),
        ],
        .nova: [
            link("Nova's code on GitHub", "https://github.com/gyroo-nyo/nova"),
            link("Swift book: Concurrency", "https://docs.swift.org/swift-book/documentation/the-swift-programming-language/concurrency/"),
            link("Apple's Speech framework docs", "https://developer.apple.com/documentation/speech"),
        ],
        .csCore: [
            link("Operating systems (GfG)", "https://www.geeksforgeeks.org/operating-systems/"),
            link("DBMS (GfG)", "https://www.geeksforgeeks.org/dbms/"),
            link("Computer networks (GfG)", "https://www.geeksforgeeks.org/computer-network-tutorials/"),
        ],
    ]

    private static func link(_ title: String, _ url: String) -> StudyLink { StudyLink(title: title, url: URL(string: url)!) }
}

// MARK: - Claude's picks

/// For study quests the trusted list doesn't cover, the app asks Claude (`claude -p`, the owner's
/// subscription, in the background) for the best pages. Its answer is untrusted text: only https
/// links in the asked-for shape get through, and every one is link-checked before it's shown.
public enum AIPicks {
    public static func prompt(for quest: String) -> String {
        """
        I'm a 2nd-year CS student. Today's study task: "\(quest)".
        Search the web and pick the 3 best free resources to learn it in under an hour \
        (official docs, well-known tutorials, one short video). No paywalls, no listicles.
        Answer with exactly 3 lines and nothing else, each: Title | https://link
        """
    }

    public static func parse(_ text: String) -> [StudyLink] {
        let found = text.components(separatedBy: "\n").compactMap { line -> StudyLink? in
            let parts = line.components(separatedBy: " | ")
            guard parts.count == 2 else { return nil }
            let title = parts[0].trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "-*•0123456789. "))
            let raw = parts[1].trimmingCharacters(in: .whitespaces)
            guard !title.isEmpty, title.count <= 80, let url = URL(string: raw), url.scheme == "https", url.host != nil else { return nil }
            return StudyLink(title: title, url: url)
        }
        return Array(found.prefix(3))
    }
}

// MARK: - checking links

public enum LinkStatus: String, Codable, Sendable { case ok, blocked, dead }

public struct LinkCache: Codable, Equatable, Sendable {
    public struct Entry: Codable, Equatable, Sendable {
        public var status: LinkStatus
        public var checked: Date
        public init(status: LinkStatus, checked: Date) { (self.status, self.checked) = (status, checked) }
    }
    public var entries: [String: Entry] = [:]
    public init() {}

    /// Links to show: everything except ones last found dead. Never-checked links show (works offline).
    public func visible(_ links: [StudyLink]) -> [StudyLink] {
        links.filter { entries[$0.url.absoluteString]?.status != .dead }
    }

    /// Checked at most once a day.
    public func needsCheck(_ url: URL, now: Date) -> Bool {
        guard let e = entries[url.absoluteString] else { return true }
        return now.timeIntervalSince(e.checked) >= 24 * 3600
    }
}

public enum LinkCheck {
    /// HTTP status → what it means for a person clicking it. nil = no answer (DNS, connection).
    /// Sites that block bots (403/405/429) or have a bad moment (5xx) still work in a browser.
    public static func classify(_ status: Int?) -> LinkStatus {
        guard let s = status else { return .dead }
        if s == 404 || s == 410 { return .dead }
        if s == 403 || s == 405 || s == 429 || s >= 500 { return .blocked }
        return .ok
    }

    /// Checks `urls` with `fetch` (returns the status code, nil on no answer) and records the results.
    /// If nothing answers at all, you're offline: the cache is left as it was.
    public static func run(_ urls: [URL], cache: LinkCache, now: Date,
                           fetch: @escaping @Sendable (URL) async -> Int?) async -> LinkCache {
        var results: [(URL, Int?)] = []
        await withTaskGroup(of: (URL, Int?).self) { group in
            for u in urls { group.addTask { (u, await fetch(u)) } }
            for await r in group { results.append(r) }
        }
        guard results.contains(where: { $0.1 != nil }) else { return cache }
        var out = cache
        for (u, s) in results { out.entries[u.absoluteString] = .init(status: classify(s), checked: now) }
        return out
    }
}
