import Foundation

/// The phone page: today's quests and a Done button, served on your Wi-Fi while you turn it on.
/// Every request must carry the secret token, so others on the network can't read or tick anything.
public enum Phone {
    public enum Request: Equatable, Sendable { case page, done, qr, bad }

    /// From the request's first line, e.g. "GET /?t=abc HTTP/1.1".
    public static func parse(_ firstLine: String, token: String) -> Request {
        let parts = firstLine.split(separator: " ")
        guard parts.count >= 2, let c = URLComponents(string: String(parts[1])),
              c.queryItems?.first(where: { $0.name == "t" })?.value == token, !token.isEmpty else { return .bad }
        switch (parts[0], c.path) {
        case ("GET", "/"): return .page
        case ("POST", "/done"): return .done
        case ("GET", "/qr"): return .qr
        default: return .bad
        }
    }

    public static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    public static func page(_ today: Today, token: String) -> String {
        let first = today.quests.first.map { escape($0.title) }
        let rest = today.quests.dropFirst().map { "<li>\(escape($0.title))</li>" }.joined()
        return """
        <!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
        <title>Rook</title><style>body{margin:0;padding:28px 22px;background:#07080b;color:#e9e6e0;font:17px/1.5 -apple-system,system-ui,sans-serif}
        h1{font-size:13px;letter-spacing:.12em;color:#8a8f99;margin:0 0 18px}p.q{font-size:26px;font-weight:700;line-height:1.25;margin:0 0 22px}
        button{font:600 17px system-ui;padding:14px 22px;border-radius:12px;border:0;background:#b3262e;color:#fff}
        ul{padding-left:20px;color:#8a8f99;margin-top:28px}</style>
        <h1>ROOK · NEXT MOVE</h1>
        \(first.map { "<p class=q>\($0)</p><form method=post action=\"/done?t=\(token)\"><button>Done</button></form>" } ?? "<p class=q>Nothing left on the list.</p>")
        \(rest.isEmpty ? "" : "<ul>\(rest)</ul>")
        </html>
        """
    }
}
