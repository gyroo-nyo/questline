import CoreGraphics

/// Rook's visit: he glides in from his tab, lands on the top edge of the window you're in, looks around,
/// turns, takes off and glides back. All coordinates are AppKit screen points; `at` is where his feet are.
public struct VisitPlan: Sendable {
    public struct Frame: Equatable, Sendable {
        public let time: Double       // scene time on the baked timeline
        public let at: CGPoint        // his feet
        public let facing: Double     // 0 = facing left (arriving), 1 = facing right (leaving)
        public let done: Bool
    }

    public let moves: Moves
    public let from: CGPoint, perch: CGPoint, to: CGPoint
    public let glideIn: Double, glideOut: Double
    /// Seconds into the visit when his window moved: he turns and takes off instead of finishing the look-around.
    public var leaveAt: Double?
    /// Seconds into the visit when he should vanish where he is (you switched apps or Spaces, or wanted his tab).
    public var glitchAt: Double?
    /// Seconds into the visit when his window closed under him: he drops, flutters, catches himself and flies off.
    public var droppedAt: Double?
    /// Seconds into the visit when your cursor came close: his one look-around happens then instead of later.
    public private(set) var lookAt: Double?
    /// The one move he makes on the perch (a look around, or dropping a gift), and the idle loops before and after it.
    public var beat = "headsnap"
    public var rest = 2.0
    /// How high his flight path bows (points). 0 for a straight line: up to the notch, an arc would leave the screen.
    public var arc: CGFloat = 60

    static let turn = 0.6, glitchTime = 0.5, fall: CGFloat = 24

    /// How a visit is cut short.
    public enum Exit: Sendable { case vanish, fly, drop }

    /// Leave early: vanish where he is (always wins), fly off (his window moved) or drop (it closed under him).
    /// Before he has landed, anything makes him vanish.
    public mutating func leave(_ how: Exit, at e: Double) {
        guard glitchAt == nil else { return }
        if how == .vanish || e < glideIn { glitchAt = e; return }
        guard leaveAt == nil, droppedAt == nil else { return }
        if how == .fly { leaveAt = e } else { droppedAt = e }
    }

    public init(moves: Moves, from: CGPoint, perch: CGPoint, to: CGPoint, speed: Double = 360) {
        self.moves = moves; self.from = from; self.perch = perch; self.to = to
        let loop = moves.length("glide")
        glideIn = Self.glideTime(distance: Self.distance(from, perch), speed: speed, loop: loop)
        glideOut = Self.glideTime(distance: Self.distance(perch, to), speed: speed, loop: loop)
    }

    /// Whole glide loops, so the glide always ends on the frame where landing (and the loop) begins.
    static func glideTime(distance: Double, speed: Double, loop: Double) -> Double {
        guard loop > 0 else { return 0 }
        return max(1, (distance / speed / loop).rounded()) * loop
    }

    static func distance(_ a: CGPoint, _ b: CGPoint) -> Double { Double(hypot(b.x - a.x, b.y - a.y)) }

    var perchStart: Double { glideIn + moves.length("land") }

    var fullPerchEnd: Double { perchStart + moves.length("idle") * rest * 2 + moves.length(beat) }

    /// When the drop starts, if his window closed while he was standing on it.
    var dropStart: Double? {
        guard let d = droppedAt else { return nil }
        let s = max(d, perchStart)
        return s < fullPerchEnd ? s : nil
    }

    var perchEnd: Double {
        if let s = dropStart { return s + moves.length("startled") }
        guard let l = leaveAt, l < fullPerchEnd else { return fullPerchEnd }
        return max(l, perchStart) + Self.turn
    }

    /// Where he takes off from: the perch, or a little below it after a drop.
    var liftOff: CGPoint { dropStart == nil ? perch : CGPoint(x: perch.x, y: perch.y - Self.fall) }

    /// The cursor is close to him on his perch (AppKit points).
    public func sees(_ cursor: CGPoint) -> Bool { Self.distance(cursor, CGPoint(x: perch.x, y: perch.y + 30)) < 120 }

    /// Look now, if he's standing on the perch and hasn't looked yet. The look starts mid-breath: the idle loop
    /// only shades, his outline doesn't move (measured), so there's no pop.
    public mutating func look(at e: Double) {
        let p = e - perchStart
        guard lookAt == nil, leaveAt == nil, droppedAt == nil, glitchAt == nil, p >= 0, p < moves.length("idle") * rest else { return }
        lookAt = e
    }

    public var length: Double { perchEnd + moves.length("takeoff") + glideOut }

    public func frame(_ e: Double) -> Frame {
        if let g = glitchAt, e >= g {
            var calm = self; calm.glitchAt = nil
            let at = calm.frame(g), p = (e - g) / Self.glitchTime
            return Frame(time: moves.time("glitch", at: p), at: at.at, facing: at.facing, done: p >= 1)
        }
        let idle = moves.length("idle"), snap = moves.length(beat), take = moves.length("takeoff")
        let end = perchEnd
        if e < glideIn {
            return Frame(time: moves.looping("glide", elapsed: e), at: Self.flight(from, perch, e / glideIn, arriving: true, arc: arc), facing: 0, done: false)
        }
        if e < perchStart {
            return Frame(time: moves.time("land", at: (e - glideIn) / moves.length("land")), at: perch, facing: 0, done: false)
        }
        if let s = dropStart, e >= s, e < end {   // flutters as he falls, turning to fly off
            let q = (e - s) / moves.length("startled")
            return Frame(time: moves.time("startled", at: q), at: CGPoint(x: perch.x, y: perch.y - Self.fall * (1 - (1 - q) * (1 - q))),
                         facing: Self.smooth(q), done: false)
        }
        if e < end {
            let p = e - perchStart, look = lookAt.map { $0 - perchStart } ?? idle * rest
            let t = p < look ? moves.looping("idle", elapsed: p)
                : p < look + snap ? moves.time(beat, at: (p - look) / snap)
                : moves.looping("idle", elapsed: p - look - snap)
            return Frame(time: t, at: perch, facing: Self.smooth((e - (end - Self.turn)) / Self.turn), done: false)
        }
        if e < end + take {
            return Frame(time: moves.time("takeoff", at: (e - end) / take), at: liftOff, facing: 1, done: false)
        }
        let g = e - end - take
        return Frame(time: moves.looping("glide", elapsed: min(g, glideOut)), at: Self.flight(liftOff, to, g / glideOut, arriving: false, arc: arc),
                     facing: 1, done: g >= glideOut)
    }

    static func smooth(_ x: Double) -> Double { let t = min(max(x, 0), 1); return t * t * (3 - 2 * t) }

    /// A calm flight on a shallow arc: slows into the landing, eases out of the take-off.
    static func flight(_ a: CGPoint, _ b: CGPoint, _ t: Double, arriving: Bool, arc: CGFloat = 60) -> CGPoint {
        let u = min(max(t, 0), 1)
        let k = arriving ? 1 - (1 - u) * (1 - u) : u * u
        let lift = min(arc, CGFloat(distance(a, b) * 0.12)) * CGFloat(sin(.pi * k))
        return CGPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k + lift)
    }
}

public enum Visit {
    /// How far below a window's top edge the bottom of a typical toolbar or tab strip sits.
    public static let toolbar: CGFloat = 52

    /// Where he lands on `window` (AppKit coords): its top edge, toward the right end. A window whose top is too close
    /// to the menu bar (maximized) has no room above it, so he stands inside its top-right corner, on the toolbar's
    /// bottom line. Nil when the window can't hold him: too small, full screen, or not on this screen.
    public static func perch(window: CGRect, screen: CGRect, visible: CGRect, bird: CGSize) -> CGPoint? {
        guard window.width >= 300, window.height >= 200, window.size != screen.size,
              screen.contains(CGPoint(x: window.midX, y: window.maxY - 1)) else { return nil }
        if window.maxY + bird.height > visible.maxY {
            return CGPoint(x: min(window.maxX, visible.maxX) - bird.width / 2 - 16, y: window.maxY - max(toolbar, bird.height))   // hat stays inside
        }
        let x = min(window.maxX - 110, window.minX + window.width * 0.8)
        return CGPoint(x: min(max(x, visible.minX + bird.width), visible.maxX - bird.width), y: window.maxY)
    }
}
