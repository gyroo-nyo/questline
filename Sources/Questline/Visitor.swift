import AppKit
import SceneKit
import QuestlineCore

/// A visit: Rook flies out of his tab, perches on the top edge of the window you're in, looks around, flies back.
/// He's drawn in a see-through panel over the whole menu-bar screen that never takes a click or focus.
@MainActor
final class Visitor {
    struct Window { let number: Int; let pid: pid_t; let frame: CGRect }   // frame in AppKit coordinates

    static let height: CGFloat = 60                              // toes to hat on screen
    static let bird = CGSize(width: 72, height: 68)              // room he needs on a window edge (hat clearance included)

    private let overlay: RookScene.Overlay
    private let driver: VisitDriver
    private let panel: NSPanel
    private let view: SCNView
    private var watch: Timer?
    private var target: Window?
    private(set) var busy = false
    var onEnd: () -> Void = {}

    init?(url: URL, moves: Moves, screen: NSScreen) {
        guard let o = RookScene.overlay(url: url, size: screen.frame.size, height: Self.height) else { return nil }
        overlay = o
        driver = VisitDriver(overlay: o, moves: moves, origin: screen.frame.origin)
        panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
        panel.ignoresMouseEvents = true                          // every click goes to your windows underneath
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        view = SCNView(frame: CGRect(origin: .zero, size: screen.frame.size))
        view.scene = o.scene; view.pointOfView = o.camera
        view.backgroundColor = .clear; view.antialiasingMode = .multisampling2X; view.preferredFramesPerSecond = 120
        panel.contentView = view
        driver.onDone = { [weak self] in Task { @MainActor in self?.end() } }
    }

    /// The front window of `pid` (bounds only: reading window titles would need Screen Recording).
    static func frontWindow(pid: pid_t) -> Window? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]],
              let mainHeight = NSScreen.screens.first?.frame.height else { return nil }
        for w in list where (w[kCGWindowOwnerPID as String] as? pid_t) == pid && (w[kCGWindowLayer as String] as? Int) == 0
            && (w[kCGWindowAlpha as String] as? Double ?? 1) > 0 {
            guard let b = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b),
                  let n = w[kCGWindowNumber as String] as? Int else { continue }
            return Window(number: n, pid: pid, frame: CGRect(x: r.minX, y: mainHeight - r.maxY, width: r.width, height: r.height))
        }
        return nil
    }

    /// Flies out to `perch` and back. `beat` is his one move there (a look around, or dropping a gift). With no window
    /// it's the hand-off to Nova: he glides up to the notch and vanishes into it. Returns the seconds until he arrives.
    @discardableResult
    func start(on window: Window?, perch: CGPoint, from tab: CGPoint, beat: String = "headsnap") -> Double? {
        guard !busy else { return nil }
        busy = true; target = window
        var plan = VisitPlan(moves: driver.moves, from: tab, perch: perch, to: tab)
        plan.beat = beat
        if beat == "dropgift" { plan.rest = 1 }
        if window == nil { plan.glitchAt = plan.glideIn; plan.arc = 0 }
        driver.begin(plan)
        view.delegate = driver; view.isPlaying = true; view.rendersContinuously = true
        panel.orderFrontRegardless()
        watch = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        // Whatever happens, the overlay is gone within 40 s (a visit is about 20).
        DispatchQueue.main.asyncAfter(deadline: .now() + 40) { [weak self] in if self?.busy == true { self?.end() } }
        return plan.glideIn
    }

    /// Leave now: vanish where he is, fly off (his window moved) or drop (it closed under him).
    func interrupt(_ how: VisitPlan.Exit) {
        guard busy else { return }
        driver.interrupt(how)
    }

    /// Don't shake the perch: switching apps makes him vanish; moving his window sends him off; closing it drops him.
    private func check() {
        guard let t = target else { return }
        driver.cursor(NSEvent.mouseLocation)   // he sees you: your cursor close by brings his look forward
        guard let front = NSWorkspace.shared.frontmostApplication?.processIdentifier, front > 0 else { return }   // mid-switch blip
        let now = front == t.pid ? Self.frontWindow(pid: t.pid) : nil
        let why = front != t.pid ? "app switched" : now?.number != t.number ? "window gone or behind" : now?.frame != t.frame ? "window moved" : nil
        guard let why else { return }
        if ProcessInfo.processInfo.environment["QUESTLINE_VISIT"] == "1" {
            FileHandle.standardError.write(Data("visit: leaving, \(why) (front pid \(front), window \(now.map { "\($0.number) \($0.frame)" } ?? "none"))\n".utf8))
        }
        interrupt(why == "app switched" ? .vanish : why == "window moved" ? .fly : .drop)
    }

    /// The one way a visit ends: overlay hidden, drawing stopped, everything unblocked.
    private func end() {
        guard busy else { return }
        watch?.invalidate(); watch = nil; target = nil
        view.isPlaying = false; view.rendersContinuously = false
        view.delegate = nil   // or the scene-time updates would keep it redrawing a screen-sized view forever
        panel.orderOut(nil)
        busy = false
        onEnd()
    }
}

/// Moves him along the visit on SceneKit's render thread: scene time, where his feet are, which way he faces.
final class VisitDriver: NSObject, SCNSceneRendererDelegate, @unchecked Sendable {
    let moves: Moves
    private let overlay: RookScene.Overlay
    private let origin: CGPoint
    private let lock = NSLock()
    private var plan: VisitPlan?
    private var start: CFTimeInterval = 0
    private var finished = false
    var onDone: @Sendable () -> Void = {}

    init(overlay: RookScene.Overlay, moves: Moves, origin: CGPoint) {
        self.overlay = overlay; self.moves = moves; self.origin = origin
    }

    func begin(_ p: VisitPlan) { lock.withLock { plan = p; start = CACurrentMediaTime(); finished = false } }

    func interrupt(_ how: VisitPlan.Exit) {
        lock.withLock {
            guard var p = plan else { return }
            p.leave(how, at: CACurrentMediaTime() - start)
            plan = p
        }
    }

    func cursor(_ at: CGPoint) {
        lock.withLock {
            guard var p = plan, p.sees(at) else { return }
            p.look(at: CACurrentMediaTime() - start)
            plan = p
        }
    }

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime _: TimeInterval) {
        let (f, report): (VisitPlan.Frame?, Bool) = lock.withLock {
            guard let p = plan else { return (nil, false) }
            let f = p.frame(CACurrentMediaTime() - start)
            let report = f.done && !finished
            if f.done { finished = true }
            return (f, report)
        }
        guard let f else { return }
        renderer.sceneTime = f.time
        overlay.orient.simdOrientation = simd_slerp(overlay.left, overlay.right, Float(f.facing))
        overlay.mover.simdPosition = SIMD3(Float(f.at.x - origin.x), Float(f.at.y - origin.y) + overlay.feet, 0)
        overlay.mover.isHidden = f.done   // gone the moment it ends, even if hiding the panel waits on a busy main thread
        if report { onDone() }
    }
}
