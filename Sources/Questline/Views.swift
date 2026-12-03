import SwiftUI
import SceneKit
import QuestlineCore

/// Rook himself: the 3D crow, idling; he hops when a quest is done, looks at you when the card opens and
/// glitches in when his tab slides out. Renders only while the tab is out. (Falls back to the old cutout.)
struct RookView: View {
    @ObservedObject var model: Model
    let size: CGSize
    let onTap: () -> Void

    static let outTime = 0.45, total = 1.0
    /// In Questline.app the files are in Contents/Resources; under `swift run` they're in SwiftPM's resource bundle.
    /// (`Bundle.module` is only touched when the app's own copy is missing: inside the .app it would look
    /// for a build folder.)
    static func resource(_ name: String, _ ext: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: ext) ?? Bundle.module.url(forResource: name, withExtension: ext)
    }
    private static let image = (Bundle.main.image(forResource: "rook") ?? Bundle.module.image(forResource: "rook"))
        .map(Image.init(nsImage:)) ?? Image(systemName: "bird")
    static let moves: Moves? = resource("rook-moves", "json").flatMap { try? Data(contentsOf: $0) }
        .flatMap { try? JSONDecoder().decode(Moves.self, from: $0) }
    private static let rig: (scene: SCNScene, camera: SCNNode, driver: RookDriver)? = {
        guard let url = resource("rook", "usdz"), let moves, let made = RookScene.make(url: url) else { return nil }
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        return (made.scene, made.camera, RookDriver(moves: moves, outTime: outTime, total: total, still: still))
    }()

    var body: some View {
        Group {
            if let rig = Self.rig {
                SceneHost(scene: rig.scene, camera: rig.camera, driver: rig.driver, playing: model.shown)
                    .allowsHitTesting(false)   // clicks go to the tab, not SceneKit
            } else {
                Self.image.resizable().scaledToFit()
            }
        }
        .frame(width: size.width, height: size.height)
        .onChange(of: model.cheer) { if !model.reduceMotion { Self.rig?.driver.play("hop") } }
        .onChange(of: model.giftDrop) { if !model.reduceMotion { Self.rig?.driver.play("dropgift") } }
        .onChange(of: model.cardOpen) { _, open in if open && !model.reduceMotion { Self.rig?.driver.play("headsnap") } }
        .onChange(of: model.glitchStart) { _, start in Self.rig?.driver.glitch(since: start) }
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .accessibilityElement()
        .accessibilityLabel("Rook")
        .accessibilityHint("Shows your next move")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onTap() }
    }
}

/// Picks the scene time every frame on SceneKit's render thread: idle by default, a one-off move when asked,
/// the glitch (out, then back in reversed) while the tab slides out.
final class RookDriver: NSObject, SCNSceneRendererDelegate, @unchecked Sendable {
    private let moves: Moves, outTime: Double, total: Double, still: Bool
    private let lock = NSLock()
    private var oneOff: (name: String, start: CFTimeInterval)?
    private var glitchStart: CFTimeInterval?
    private var idleStart = CACurrentMediaTime()

    init(moves: Moves, outTime: Double, total: Double, still: Bool) {
        self.moves = moves; self.outTime = outTime; self.total = total; self.still = still
    }

    func play(_ name: String) { lock.withLock { oneOff = (name, CACurrentMediaTime()) } }

    func glitch(since start: Date?) {
        lock.withLock {
            glitchStart = start.map { CACurrentMediaTime() - Date().timeIntervalSince($0) }
            if start == nil { idleStart = CACurrentMediaTime() }   // back to standing: idle starts from its first frame
        }
    }

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime _: TimeInterval) {
        let now = CACurrentMediaTime()
        renderer.sceneTime = lock.withLock { time(now) }
    }

    private func time(_ now: CFTimeInterval) -> Double {
        if let g = glitchStart {   // 0 = solid, 1 = gone: out over outTime, back in over the rest
            let e = now - g
            return moves.time("glitch", at: e < outTime ? e / outTime : 1 - (e - outTime) / (total - outTime))
        }
        if let o = oneOff {
            let e = now - o.start, len = moves.length(o.name)
            if e < len { return moves.time(o.name, at: e / len) }
            oneOff = nil
            idleStart = o.start + len
        }
        return still ? moves.time("idle", at: 0) : moves.looping("idle", elapsed: now - idleStart)
    }
}

/// A see-through SceneKit view at up to 120 fps; stops drawing while `playing` is off.
struct SceneHost: NSViewRepresentable {
    let scene: SCNScene, camera: SCNNode, driver: RookDriver
    let playing: Bool

    func makeNSView(context: Context) -> SCNView {
        let v = SCNView(frame: .zero)
        v.scene = scene; v.pointOfView = camera
        v.backgroundColor = .clear; v.antialiasingMode = .multisampling4X; v.preferredFramesPerSecond = 120
        return v
    }

    func updateNSView(_ v: SCNView, context: Context) {
        v.delegate = playing ? driver : nil   // setting scene time marks the view dirty: left attached it would redraw forever
        v.isPlaying = playing
        v.rendersContinuously = playing
    }
}

/// Rook's tab on the screen edge. Tucked away, only its left 4 px show: the dark edge and a thin crimson line.
struct DockView: View {
    @ObservedObject var model: Model
    let rook: CGSize
    let onTap: () -> Void

    static func size(rook: CGSize) -> CGSize { CGSize(width: rook.width + 16, height: rook.height + 16) }
    static let perchScale: CGFloat = 1.5
    static func perched(_ rook: CGSize) -> CGSize { CGSize(width: rook.width * perchScale, height: rook.height * perchScale) }
    /// Standing on the open dock he's drawn bigger (the panel grows to match in AppDelegate.slide).
    private var r: CGSize { model.cardOpen && model.shown ? Self.perched(rook) : rook }

    var body: some View {
        ZStack(alignment: .leading) {
            Group {   // gone while he stands on the open dock's top edge
                Color.clear.glass(UnevenRoundedRectangle(topLeadingRadius: 14, bottomLeadingRadius: 14, style: .continuous))
                Capsule().fill(Color(red: 0.75, green: 0.15, blue: 0.24).opacity(0.85))   // the sliver you see
                    .frame(width: 2).padding(.vertical, 22).padding(.leading, 1)
            }
            .opacity(model.cardOpen ? 0 : 1)
            .animation(.easeOut(duration: 0.2), value: model.cardOpen)
            RookView(model: model, size: r, onTap: onTap).padding(.leading, 10)
        }
        .frame(width: Self.size(rook: r).width, height: Self.size(rook: r).height)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)   // clicking the sliver works too, not only hovering
    }
}

/// The sealed message: the one next move and three answers.
struct CardView: View {
    enum Action { case done, skip, later, saveReport, takePlan, notNow, swap(Int), swapQuest, cabinet }
    @ObservedObject var model: Model
    let act: (Action) -> Void
    let openLink: (StudyLink) -> Void
    /// Drives the entrance: the card springs out of Rook's side, its lines rise in one by one.
    @State private var shown = false

    /// The card measures its own height (AppDelegate.fitCard); only the width is fixed.
    static let width: CGFloat = 340, rowHeight: CGFloat = 34
    /// Flush against the screen's right edge: only the left corners are rounded.
    static let shape = UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: 22, style: .continuous)

    private var still: Bool { model.reduceMotion }

    var body: some View {
        Group {
            if let l = model.letter { LetterBody(letter: l, still: still, close: { act(.later) }, cabinet: { act(.cabinet) }) }
            else if let r = model.report { reportBody(r) } else { questBody }
        }
        // Unfolds out of the edge thread like a coat opening; folds back faster than it opened.
        .scaleEffect(x: shown || still ? 1 : 0.35, y: shown || still ? 1 : 0.97, anchor: .trailing)
        .opacity(shown ? 1 : 0)
        .animation(still ? .linear(duration: 0.12) : shown ? .spring(duration: 0.46, bounce: 0.12) : .easeIn(duration: 0.18), value: shown)
        .onChange(of: model.cardOpen, initial: true) { _, open in shown = open }
        .environment(\.colorScheme, .dark)
    }

    private func header(_ text: String, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 10, weight: .semibold)).foregroundStyle(Palette.ember)
            Text(text.uppercased()).font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary).kerning(1.2)
            Spacer(minLength: 0)
            SealClose { act(.later) }
        }
    }

    private func reportBody(_ r: DayReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            header("Report · " + model.reportDate.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)), icon: "moon.stars.fill")
                .rise(shown, 0, still: still)
            Text(r.done.isEmpty ? "Nothing ticked today" : "\(r.done.count) done today").font(.system(size: 15, weight: .semibold))
                .rise(shown, 1, still: still)
            ForEach(Array(r.done.prefix(3).enumerated()), id: \.offset) { i, t in
                Label(t, systemImage: "checkmark").font(.system(size: 12)).lineLimit(1).foregroundStyle(.primary.opacity(0.85))
                    .rise(shown, 2 + i, still: still)
            }
            if r.done.count > 3 { Text("+ \(r.done.count - 3) more").font(.system(size: 11)).foregroundStyle(.secondary) }
            if !r.left.isEmpty { Text("\(r.left.count) left on the list").font(.system(size: 12)).foregroundStyle(.secondary) }
            if let next = r.tomorrow {
                Text("Tomorrow, first: \(next)").font(.system(size: 12.5, weight: .medium)).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true).rise(shown, 5, still: still)
            }
            ForEach([r.xp, r.leisure, r.bestHour.map { "Your best hour: around \($0)" }].compactMap { $0 }, id: \.self) {
                Text($0).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Typed(text: "\"\(model.say)\"", still: still).italic().foregroundStyle(.secondary).font(.system(size: 12))
            HStack(spacing: 6) {
                Button { act(.saveReport) } label: { Label("Save to note", systemImage: "square.and.arrow.down") }
                    .buttonStyle(Pill(prominent: true))
                Button("Close") { act(.later) }.buttonStyle(Pill())
            }
            .rise(shown, 6, still: still)
        }
        .padding(20)
        .frame(width: Self.width, alignment: .topLeading)
        .glass(Self.shape)
    }

    private var questBody: some View {
        VStack(alignment: .leading, spacing: 16) {
            // His line and where the day stands
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top, spacing: 8) {
                    Typed(text: model.say, still: still).font(.system(size: 17, weight: .semibold))
                    Spacer(minLength: 0)
                    SealClose { act(.later) }
                }
                Text(dayLine).font(.system(size: 12)).foregroundStyle(.secondary)
                if (1...10).contains(total) {
                    HStack(spacing: 4) {
                        ForEach(0..<total, id: \.self) { i in
                            Capsule().fill(i < done ? AnyShapeStyle(.white.opacity(0.8)) : i == done ? AnyShapeStyle(Palette.crimson) : AnyShapeStyle(.white.opacity(0.12)))
                                .frame(height: 4)
                        }
                    }
                    .padding(.top, 6)
                    .animation(still ? nil : .spring(duration: 0.4), value: done)
                    .accessibilityHidden(true)
                }
            }
            .rise(shown, 0, still: still)
            if let picks = model.draft { plan(picks).rise(shown, 1, still: still) }
            else if model.planning { Label("Planning your day…", systemImage: "hourglass").font(.system(size: 13)).foregroundStyle(.secondary).rise(shown, 1, still: still) }
            else {
                nextMove.rise(shown, 1, still: still)
                rest.rise(shown, 2, still: still)
            }
            footer.rise(shown, 3, still: still)
        }
        .padding(20)
        .frame(width: Self.width, alignment: .topLeading)
        .glass(Self.shape)
        .overlay { if !still { FeatherFall(trigger: model.cheer) } }   // from where he stands on the top edge
    }

    /// His plan for today: the picks, why each, who planned it. Nothing is written until Take it.
    private func plan(_ picks: [Planner.Pick]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(model.draftWeek ? "Next week's mission" : "Today's route").font(.system(size: 19, weight: .semibold))
            ForEach(Array(picks.enumerated()), id: \.offset) { i, p in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(i + 1)").font(.system(size: 13, weight: .semibold, design: .monospaced)).foregroundStyle(Palette.ember)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(p.title).font(.system(size: 14, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                        Text(model.draftWeek ? "~\(max(1, p.minutes / 60)) h · \(p.why)" : "\(p.minutes) min · \(p.why)").font(.system(size: 11)).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Button("Swap") { act(.swap(i)) }
                        .buttonStyle(.plain).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                        .help("Replace this one with something else from your notes").accessibilityLabel("Swap \(p.title)")
                }
            }
            HStack(spacing: 6) {
                Button { act(.takePlan) } label: { Label("Take it", systemImage: "checkmark").frame(maxWidth: .infinity) }
                    .buttonStyle(Pill(prominent: true))
                Button("Not now") { act(.notNow) }.buttonStyle(Pill())
            }
            .padding(.top, 2)
            Text("Planned by \(model.draftBy)").font(.system(size: 10)).foregroundStyle(.tertiary)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(.white.opacity(0.07), lineWidth: 1))
    }

    /// The one next move: the quest, where to study it, and the three answers.
    private var nextMove: some View {
        VStack(alignment: .leading, spacing: 10) {
            Group {
                if let q = model.today.quests.first {
                    let h = Vault.headline(q.title)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(h.head).font(.system(size: 19, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                        if let rest = h.rest {
                            Text(rest).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .id(q.title).transition(still ? .opacity : .push(from: .bottom))
                } else {
                    Text(done > 0 ? "All done today." : "Nothing on the list today.").font(.system(size: 16, weight: .semibold))
                    if let plan = model.today.dayPlan {
                        Text("Today was for: \(plan)").font(.system(size: 12)).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if let m = model.estimate, !model.today.quests.isEmpty {
                Label("Usually ~\(m) min for you", systemImage: "clock").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            if !model.links.isEmpty {
                VStack(spacing: 2) {
                    ForEach(Array(model.links.enumerated()), id: \.element.url) { i, link in
                        LinkRow(link: link, height: Self.rowHeight) { openLink(link) }.rise(shown, 2 + i, still: still)
                    }
                }
                .padding(.horizontal, -6)
            }
            HStack(spacing: 6) {
                if !model.today.quests.isEmpty {
                    Button { act(.done) } label: {
                        Group {   // no tick on "Done anyway": it has to fit beside Later, Skip and Swap
                            if model.unproven == model.today.quests.first?.title { Text("Done anyway") } else { Label("Done", systemImage: "checkmark") }
                        }
                        .frame(maxWidth: .infinity)
                    }
                        .buttonStyle(Pill(prominent: true))
                }
                Button(model.today.quests.isEmpty ? "Close" : "Later") { act(.later) }.buttonStyle(Pill())
                if !model.today.quests.isEmpty {
                    Button("Skip") { act(.skip) }.buttonStyle(Pill()).disabled(model.today.quests.count < 2)
                }
                if model.today.quests.first?.file.deletingLastPathComponent().lastPathComponent == Vault.dailyFolder {
                    Button("Swap") { act(.swapQuest) }
                        .buttonStyle(Pill()).help("Replace this task in today's note with something else from your notes").accessibilityLabel("Swap this task")
                }
            }
            .padding(.top, 2)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(.white.opacity(0.07), lineWidth: 1))
        .overlay(alignment: .topTrailing) { if !still { SealStamp(trigger: model.cheer).offset(x: -4, y: -16) } }
        .animation(still ? nil : .spring(duration: 0.42, bounce: 0.15), value: model.today.quests.first?.title)
    }

    /// The rest of today: what you ticked through him (struck through), then what's still waiting.
    @ViewBuilder private var rest: some View {
        let waiting = Array(model.today.quests.dropFirst())
        if !waiting.isEmpty || !model.doneToday.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Rest of today").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                ForEach(Array(model.doneToday.suffix(2).enumerated()), id: \.offset) { _, t in row(t, done: true) }
                ForEach(Array(waiting.prefix(4).enumerated()), id: \.offset) { _, q in row(q.title, done: false) }
                if waiting.count > 4 {
                    Text("+ \(waiting.count - 4) more").font(.system(size: 12)).foregroundStyle(.secondary).padding(.leading, 12)
                }
            }
        }
    }

    private func row(_ title: String, done: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: done ? "checkmark" : "circle").font(.system(size: 10, weight: .semibold))
                .foregroundStyle(done ? AnyShapeStyle(Palette.ember) : AnyShapeStyle(.white.opacity(0.3)))
            Text(Vault.headline(title).head).font(.system(size: 13)).lineLimit(1).strikethrough(done)
                .foregroundStyle(.white.opacity(done ? 0.45 : 0.88))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(done ? 0 : 0.035)))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(done ? "Done: \(title)" : title)
    }

    private var footer: some View {
        HStack(alignment: .firstTextBaseline, spacing: 20) {
            stat("\(done)", "done today")
            if let h = model.bestHour { stat(h, "your best hour") }
            if let x = model.xp { stat(x, "XP from proof") }
            Spacer(minLength: 0)
            if let g = model.gift {   // today's gift; opens the Cabinet
                Button { act(.cabinet) } label: {
                    GiftIcon(gift: g, size: 15)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(0.07)))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(g.rare ? Color(red: 0.79, green: 0.64, blue: 0.30).opacity(0.7) : .white.opacity(0.1), lineWidth: 1))
                }
                .buttonStyle(Press())
                .transition(still ? .opacity : .move(edge: .top).combined(with: .opacity))
                .help("\(g.name): open the Cabinet")
                .accessibilityLabel("Gift: \(g.name). Open the Cabinet")
            }
        }
        .animation(still ? nil : .easeOut(duration: 0.5), value: model.gift?.id)
        .padding(.top, 12)
        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.08)).frame(height: 1) }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(.system(size: 15, weight: .semibold)).contentTransition(.numericText())
            Text(label).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }

    private var done: Int { model.doneToday.count }
    private var total: Int { done + model.today.quests.count }
    private var dayLine: String {
        let day = Date().formatted(.dateTime.weekday(.wide))
        return total == 0 ? day : "\(day), \(done) of \(total) done"
    }
}

enum Palette {
    static let crimson = Color(red: 0.70, green: 0.15, blue: 0.18)
    static let ember = Color(red: 0.93, green: 0.42, blue: 0.40)
    static let ink = Color(red: 0.05, green: 0.06, blue: 0.08)
}

/// Behind-window blur that stays lit even though the app is never frontmost.
struct Blur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow; v.blendingMode = .behindWindow; v.state = .active
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}

extension View {
    /// Dark frosted glass with a light top edge, like Control Center.
    func glass<S: Shape>(_ shape: S) -> some View {
        background(ZStack { Blur(); Palette.ink.opacity(0.72) }.clipShape(shape))
            .overlay(shape.stroke(LinearGradient(colors: [.white.opacity(0.20), .white.opacity(0.04)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 1))
    }

    /// Fades and lifts into place, `step` beats after the card opens.
    func rise(_ on: Bool, _ step: Int, still: Bool) -> some View {
        opacity(on || still ? 1 : 0)
            .offset(y: on || still ? 0 : 6)
            .animation(still ? nil : .easeOut(duration: 0.3).delay(on ? 0.06 + Double(step) * 0.04 : 0), value: on)
    }
}

/// His line appears letter by letter, as if he's saying it. Holds its full size from the start.
struct Typed: View {
    let text: String
    let still: Bool
    @State private var count = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            Text(text).opacity(0)
            Text(text.prefix(count))
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement().accessibilityLabel(text)
        .task(id: text) {
            if still { count = text.count; return }
            count = 0
            for i in 0...text.count {
                count = i
                try? await Task.sleep(for: .milliseconds(24))
                if Task.isCancelled { return }
            }
        }
    }
}

/// The wax seal, now a real close button: shows an × when you point at it, like a traffic light.
struct SealClose: View {
    let action: () -> Void
    @State private var hot = false
    var body: some View {
        Button(action: action) {
            Circle().fill(Palette.crimson).frame(width: 14, height: 14)
                .overlay(Image(systemName: "xmark").font(.system(size: 7, weight: .heavy)).foregroundStyle(.black.opacity(0.6)).opacity(hot ? 1 : 0))
                .padding(4).contentShape(Circle())
        }
        .buttonStyle(Press())
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hot = h } }
        .help("Close")
        .accessibilityLabel("Close")
    }
}

/// Pressing Done stamps a crimson seal onto the message.
struct SealStamp: View {
    let trigger: Int
    private struct Stamp { var scale = 1.7, opacity = 0.0, turn = -14.0 }
    var body: some View {
        Image(systemName: "checkmark.seal.fill").font(.system(size: 54)).foregroundStyle(Palette.crimson)
            .shadow(color: .black.opacity(0.5), radius: 8, y: 3)
            .keyframeAnimator(initialValue: Stamp(), trigger: trigger) { v, s in
                v.scaleEffect(s.scale).rotationEffect(.degrees(s.turn)).opacity(s.opacity)
            } keyframes: { _ in
                KeyframeTrack(\.scale) { CubicKeyframe(1.7, duration: 0.01); SpringKeyframe(1.0, duration: 0.22, spring: .snappy); CubicKeyframe(1.0, duration: 0.45); CubicKeyframe(1.12, duration: 0.25) }
                KeyframeTrack(\.opacity) { LinearKeyframe(0, duration: 0.01); LinearKeyframe(1, duration: 0.12); LinearKeyframe(1, duration: 0.55); LinearKeyframe(0, duration: 0.25) }
                KeyframeTrack(\.turn) { LinearKeyframe(-14, duration: 0.01); SpringKeyframe(-6, duration: 0.3) }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// A study link: what kind of place it opens, and an arrow that leans out when you point at it.
struct LinkRow: View {
    let link: StudyLink
    let height: CGFloat
    let open: () -> Void
    @State private var hot = false

    var body: some View {
        Button(action: open) {
            HStack(spacing: 8) {
                Image(systemName: kind.icon).font(.system(size: 9.5, weight: .bold)).foregroundStyle(kind.tint)
                    .frame(width: 20, height: 20)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(kind.tint.opacity(0.16)))
                Text(link.title).font(.system(size: 12.5)).lineLimit(1).foregroundStyle(.primary.opacity(hot ? 1 : 0.88))
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
                    .offset(x: hot ? 2 : 0, y: hot ? -2 : 0).opacity(hot ? 1 : 0.45)
            }
            .padding(.horizontal, 6)
            .frame(height: height)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(hot ? 0.08 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(Press())
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hot = h } }
        .help(link.url.absoluteString)
        .accessibilityLabel("Open \(link.title)")
    }

    private var kind: (icon: String, tint: Color) {
        let h = link.url.host ?? ""
        if h.contains("github") { return ("chevron.left.forwardslash.chevron.right", .white) }
        if h.contains("youtube") { return ("play.fill", Color(red: 1, green: 0.33, blue: 0.33)) }
        if h.contains("leetcode") { return ("flame.fill", .orange) }
        if h.contains("neetcode") || h.contains("takeuforward") { return ("map.fill", .teal) }
        if h.contains("swift") || h.contains("apple") { return ("swift", .orange) }
        if h.contains("geeksforgeeks") { return ("graduationcap.fill", .green) }
        return ("link", Color(red: 0.62, green: 0.85, blue: 1))
    }
}

/// Springs a little when pressed.
struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.2, bounce: 0.3), value: configuration.isPressed)
    }
}

/// The card's answers: a crimson pill for the main one, quiet glass pills for the rest.
struct Pill: ButtonStyle {
    var prominent = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .labelStyle(.titleAndIcon)
            .lineLimit(1).minimumScaleFactor(0.85)
            .padding(.horizontal, 12).frame(height: 30)
            .background(Capsule().fill(prominent
                ? AnyShapeStyle(LinearGradient(colors: [Palette.ember, Palette.crimson], startPoint: .top, endPoint: .bottom))
                : AnyShapeStyle(Color.white.opacity(configuration.isPressed ? 0.16 : 0.10))))
            .overlay(Capsule().stroke(.white.opacity(prominent ? 0.25 : 0.08), lineWidth: 0.5))
            .foregroundStyle(.white.opacity(enabled ? 1 : 0.35))
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(duration: 0.2, bounce: 0.3), value: configuration.isPressed)
    }
}

/// What he says on his own: one short line beside his head. Click it to open the message.
struct BubbleView: View {
    static let size = CGSize(width: 260, height: 40)
    @ObservedObject var model: Model
    let onTap: () -> Void
    @State private var shown = false

    var body: some View {
        Typed(text: model.bubble, still: model.reduceMotion)
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(Color.white.opacity(0.92))
            .lineLimit(1)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .glass(Capsule())
            .scaleEffect(shown || model.reduceMotion ? 1 : 0.8, anchor: .trailing)
            .opacity(shown ? 1 : 0)
            .frame(width: Self.size.width, height: Self.size.height, alignment: .trailing)
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)
            .task(id: model.bubble) {
                shown = false
                try? await Task.sleep(for: .milliseconds(16))
                withAnimation(model.reduceMotion ? .linear(duration: 0.1) : .spring(duration: 0.36, bounce: 0.3)) { shown = true }
            }
            .accessibilityLabel("Rook says: \(model.bubble)")
            .accessibilityAddTraits(.isButton)
            .environment(\.colorScheme, .dark)
    }
}
