import Foundation

/// Rook's 3D moves: frame ranges on one baked timeline (rook-moves.json, written next to rook.usdz by the Blender export).
public struct Moves: Decodable, Sendable {
    public let fps: Double
    public let moves: [String: [Int]]

    /// How long a move plays, in seconds.
    public func length(_ name: String) -> Double {
        guard let r = moves[name], r.count == 2 else { return 0 }
        return Double(r[1] - r[0]) / fps
    }

    /// Scene time `p` of the way through a move (0 = first frame, 1 = last; clamped). Frame f sits at (f − 1) / fps.
    public func time(_ name: String, at p: Double) -> Double {
        guard let r = moves[name], r.count == 2 else { return 0 }
        return (Double(r[0] - 1) + min(max(p, 0), 1) * Double(r[1] - r[0])) / fps
    }

    /// Scene time for a move that loops, `elapsed` seconds after it started.
    public func looping(_ name: String, elapsed: Double) -> Double {
        let len = length(name)
        guard len > 0 else { return time(name, at: 0) }
        let p = elapsed / len
        return time(name, at: p - p.rounded(.down))
    }
}
