import Foundation
import Testing
@testable import QuestlineCore

// Real quest titles from the vault.
@Test func dsaQuestsGetDSALinks() {
    for title in ["5 DSA problems (⚔️ DSA Training Log)", "DSA: 2 problems", "1 DSA + weekly review + plan next week",
                  "Solve 2 LeetCode problems on graphs"] {
        #expect(Study.topic(for: title) == .dsa, "\(title)")
        #expect((2...3).contains(Study.links(for: title).count), "\(title)")
    }
}

@Test func novaQuestsGetSwiftAndNovaLinks() {
    for title in ["Track A: read Nova's Router + speech pipeline, explain them in my own words",
                  "Understand Nova / Swift (no AI)"] {
        #expect(Study.topic(for: title) == .nova, "\(title)")
        #expect(!Study.links(for: title).isEmpty)
    }
}

@Test func swiftQuestsGetSwiftLinks() {
    #expect(Study.topic(for: "Swift Day 7: closures") == .swift)
    #expect(Study.topic(for: "Finish a SwiftUI tutorial") == .swift)
}

@Test func csCoreGetsCSLinks() {
    #expect(Study.topic(for: "30 min CS core") == .csCore)
    #expect(Study.topic(for: "Revise DBMS normal forms") == .csCore)
}

@Test func nonStudyQuestsGetNoLinks() {
    for title in ["Send 10 internship applications with the Nova link", "Pick launch day for Show HN",
                  "Pin Nova + upload social preview", "Internship applications / freelance pitches", "Buy milk"] {
        #expect(Study.links(for: title).isEmpty, "\(title)")
    }
}

@Test func catalogIsSane() {
    var seen = Set<String>()
    for (topic, links) in Study.catalog {
        #expect((1...3).contains(links.count), "\(topic)")
        for l in links {
            #expect(l.url.scheme == "https", "\(l.url)")
            #expect(!l.title.isEmpty)
            #expect(seen.insert(l.url.absoluteString).inserted, "duplicate \(l.url)")
        }
    }
    #expect(Set(Study.catalog.keys) == Set(Study.Topic.allCases))
}

@Test func noAIToolsInStudyLinks() {
    // Some quests are "no AI" on purpose; none of the links may be an AI assistant.
    let ai = ["chatgpt", "openai", "claude", "gemini", "copilot", "perplexity", "bard"]
    for l in Study.catalog.values.joined() {
        let host = l.url.host ?? ""
        #expect(!ai.contains(where: host.contains), "\(l.url)")
    }
}

// MARK: link checks

@Test func statusClassification() {
    #expect(LinkCheck.classify(200) == .ok)
    #expect(LinkCheck.classify(301) == .ok)
    #expect(LinkCheck.classify(403) == .blocked)   // Cloudflare and friends: fine for a person
    #expect(LinkCheck.classify(405) == .blocked)
    #expect(LinkCheck.classify(429) == .blocked)
    #expect(LinkCheck.classify(503) == .blocked)   // a bad moment, not a dead page
    #expect(LinkCheck.classify(404) == .dead)
    #expect(LinkCheck.classify(410) == .dead)
    #expect(LinkCheck.classify(nil) == .dead)      // DNS or connection failure
}

private let a = URL(string: "https://a.example/one")!, b = URL(string: "https://b.example/two")!

@Test func checkRecordsResults() async {
    let now = Date()
    let cache = await LinkCheck.run([a, b], cache: .init(), now: now) { $0 == a ? 200 : 404 }
    #expect(cache.entries[a.absoluteString]?.status == .ok)
    #expect(cache.entries[b.absoluteString]?.status == .dead)
}

@Test func offlineChangesNothing() async {
    // Every link failing at once means no internet, not dead links.
    var old = LinkCache()
    old.entries[a.absoluteString] = .init(status: .ok, checked: Date(timeIntervalSince1970: 0))
    let cache = await LinkCheck.run([a, b], cache: old, now: Date()) { _ in nil }
    #expect(cache == old)
}

@Test func onlyFreshDeadLinksAreHidden() {
    let now = Date()
    let links = [StudyLink(title: "A", url: a), StudyLink(title: "B", url: b)]
    var cache = LinkCache()
    #expect(cache.visible(links) == links)              // never checked: show (works offline)
    cache.entries[b.absoluteString] = .init(status: .dead, checked: now)
    #expect(cache.visible(links) == [links[0]])
    cache.entries[a.absoluteString] = .init(status: .blocked, checked: now)
    #expect(cache.visible(links) == [links[0]])         // blocked still shows
}

@Test func cacheExpiresAfterADay() {
    let now = Date()
    var cache = LinkCache()
    #expect(cache.needsCheck(a, now: now))
    cache.entries[a.absoluteString] = .init(status: .ok, checked: now.addingTimeInterval(-3600))
    #expect(!cache.needsCheck(a, now: now))
    cache.entries[a.absoluteString] = .init(status: .ok, checked: now.addingTimeInterval(-25 * 3600))
    #expect(cache.needsCheck(a, now: now))
}

@Test func cacheRoundTripsThroughJSON() throws {
    var cache = LinkCache()
    cache.entries[a.absoluteString] = .init(status: .blocked, checked: Date(timeIntervalSince1970: 1_800_000_000))
    let back = try JSONDecoder().decode(LinkCache.self, from: JSONEncoder().encode(cache))
    #expect(back == cache)
}

@Test func dsaQuestLeadsWithTheNextProblem() {
    let next = Training.Next(topic: "Trees", problem: .init(name: "Invert Binary Tree", difficulty: "Easy"))
    let links = Study.links(for: "5 DSA problems", next: next)
    #expect(links.count == 3)
    #expect(links[0].title.hasPrefix("Next: Invert Binary Tree"))
    #expect(links[2] == Study.catalog[.dsa]![0])                                  // then the roadmap
    #expect(Study.links(for: "Swift Day 7: closures", next: next) == Study.catalog[.swift]!)   // only DSA changes
    #expect(Study.links(for: "5 DSA problems", next: nil) == Study.catalog[.dsa]!)             // no log: as before
}
