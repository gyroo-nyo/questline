import Foundation

/// Reads the vault's DSA Training Log to pick the next problem: the first unsolved one in your
/// first weak topic ("Gaps → do next"), so DSA quests get a real problem, not just a roadmap.
public enum Training {
    public static let logName = "⚔️ DSA Training Log.md"

    public struct Problem: Equatable, Sendable { public let name: String, difficulty: String? }
    public struct Arc: Equatable, Sendable { public let name: String; public var open: [Problem] }
    public struct Next: Equatable, Sendable { public let topic: String, problem: Problem }

    /// Short names in the gaps line → words in arc headings.
    static let aliases = ["dp": "dynamic programming", "heaps": "heap", "graphs": "graph", "trees": "tree"]

    /// "Trees → Heaps → …" from the `Gaps → do next` row.
    public static func gaps(in text: String) -> [String] {
        guard let row = text.components(separatedBy: "\n").first(where: { $0.contains("Gaps") && $0.contains("→") }) else { return [] }
        let cols = row.split(separator: "|").map { $0.replacingOccurrences(of: "**", with: "").trimmingCharacters(in: .whitespaces) }
        guard let list = cols.last(where: { $0.contains("→") && !$0.lowercased().hasPrefix("gaps") }) else { return [] }
        return list.components(separatedBy: "→").map {
            $0.replacingOccurrences(of: #"\(.*\)"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        }.filter { !$0.isEmpty }
    }

    /// Every `### … ARC n — Name` section with its unsolved problems (⬜ table rows, `- [ ]` items).
    public static func arcs(in text: String) -> [Arc] {
        var arcs: [Arc] = []
        for line in text.components(separatedBy: "\n") {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("#") {
                if t.hasPrefix("### "), let dash = t.range(of: "— ") ?? t.range(of: "- "), t.uppercased().contains("ARC") {
                    let name = t[dash.upperBound...].replacingOccurrences(of: #"\s*\(.*\)$"#, with: "", options: .regularExpression)
                    arcs.append(Arc(name: name.trimmingCharacters(in: .whitespaces), open: []))
                } else if t.hasPrefix("## ") || t.hasPrefix("### ") {
                    arcs.append(Arc(name: "", open: []))   // another section: stop collecting into the last arc
                }
                continue
            }
            guard !arcs.isEmpty, !arcs[arcs.count - 1].name.isEmpty, let p = openProblem(t) else { continue }
            arcs[arcs.count - 1].open.append(p)
        }
        return arcs.filter { !$0.name.isEmpty }
    }

    static func openProblem(_ t: String) -> Problem? {
        if t.hasPrefix("- [ ]") {
            let name = String(t.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            return name.isEmpty || name.hasPrefix("*") ? nil : Problem(name: name, difficulty: nil)
        }
        let cols = t.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard cols.count >= 5, cols.last(where: { !$0.isEmpty }) == "⬜" else { return nil }
        let name = cols[2].replacingOccurrences(of: #"\s*\(#\d+\)"#, with: "", options: .regularExpression)
        return name.isEmpty ? nil : Problem(name: name, difficulty: cols[3].isEmpty ? nil : cols[3])
    }

    /// The first unsolved problem in the first gap that has an arc with something left;
    /// with no gaps line, the first arc with something left.
    public static func next(in text: String) -> Next? {
        let arcs = arcs(in: text).filter { !$0.open.isEmpty }
        for gap in gaps(in: text) {
            let key = gap.lowercased(), word = aliases[key] ?? key
            if let arc = arcs.first(where: { $0.name.lowercased().contains(word) }) { return Next(topic: gap, problem: arc.open[0]) }
        }
        return arcs.first.map { Next(topic: $0.name, problem: $0.open[0]) }
    }

    /// Finds the log anywhere in the vault (it's usually in "⚔️ Training").
    public static func next(vault: URL) -> Next? {
        guard let files = FileManager.default.enumerator(at: vault, includingPropertiesForKeys: nil,
                                                         options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return nil }
        for case let url as URL in files where url.lastPathComponent == logName {
            return (try? String(contentsOf: url, encoding: .utf8)).flatMap { next(in: $0) }
        }
        return nil
    }

    /// The problem on LeetCode, and NeetCode's walkthrough of it. Search links, so a name that
    /// doesn't match LeetCode's exact title still lands somewhere useful.
    public static func links(for next: Next) -> [StudyLink] {
        let p = next.problem, q = p.name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? p.name
        return [
            StudyLink(title: "Next: \(p.name)" + (p.difficulty.map { " · \($0)" } ?? ""), url: URL(string: "https://leetcode.com/problemset/?search=\(q)")!),
            StudyLink(title: "NeetCode's walkthrough", url: URL(string: "https://www.youtube.com/results?search_query=neetcode%20\(q)")!),
        ]
    }
}
