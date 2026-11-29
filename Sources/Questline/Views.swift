import SwiftUI
import QuestlineCore

/// Rook himself: the concept-art cutout. Breathes, flickers rarely, glitches in when his tab slides out.
struct RookView: View {
    @ObservedObject var model: Model
    let size: CGSize
    let onTap: () -> Void

    static let outTime = 0.45, total = 1.0
    /// In Questline.app the art is in Contents/Resources; under `swift run` it's in SwiftPM's resource bundle.
    /// (`Bundle.module` is only touched when the app's own copy is missing: inside the .app it would look
    /// for a build folder.)
    private static let image = (Bundle.main.image(forResource: "rook") ?? Bundle.module.image(forResource: "rook"))
        .map(Image.init(nsImage:)) ?? Image(systemName: "bird")
    private let bands = 7

    var body: some View {
        TimelineView(.animation(paused: model.reduceMotion && model.glitchStart == nil)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let k = glitchAmount(at: ctx.date, t: t)
            ZStack {
                if k == 0 {
                    rook.scaleEffect(x: 1, y: model.reduceMotion ? 1 : 1 + sin(t * 1.55) * 0.006, anchor: .bottom)
                } else {
                    ForEach(0..<bands, id: \.self) { i in slice(i, t: t, k: k) }
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .keyframeAnimator(initialValue: 0.0, trigger: model.reduceMotion ? 0 : model.cheer) { v, y in v.offset(y: y) } keyframes: { _ in
            SpringKeyframe(-7, duration: 0.16, spring: .snappy)
            SpringKeyframe(0, duration: 0.45, spring: .bouncy)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .accessibilityElement()
        .accessibilityLabel("Rook")
        .accessibilityHint("Shows your next move")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onTap() }
    }

    private var rook: some View { Self.image.resizable().frame(width: size.width, height: size.height) }

    /// 0 = solid, 1 = gone. Out over `outTime`, back in over the rest. Otherwise a rare 1-frame flicker.
    private func glitchAmount(at now: Date, t: Double) -> Double {
        if let start = model.glitchStart {
            let e = now.timeIntervalSince(start)
            return e < Self.outTime ? e / Self.outTime : max(0, 1 - (e - Self.outTime) / (Self.total - Self.outTime))
        }
        return !model.reduceMotion && (t / 11.3).truncatingRemainder(dividingBy: 1) < 0.012 ? 0.12 : 0
    }

    private func slice(_ i: Int, t: Double, k: Double) -> some View {
        let frame = floor(t * 20), h = size.height / CGFloat(bands)
        let r1 = hash(Double(i) * 13.1 + frame * 1.7), r2 = hash(Double(i) * 3.3 + frame * 5.1 + 7)
        let amp = (2 + sin(.pi * k) * 14) / 100 * size.width
        let dx = r1 > 0.45 ? (r1 - 0.45) * 1.8 * amp * (hash(frame * 0.3 + Double(i)) > 0.5 ? 1 : -1) : 0
        return rook
            .mask(alignment: .top) { Rectangle().frame(height: h).offset(y: CGFloat(i) * h) }
            .shadow(color: Color(red: 0.5, green: 0.7, blue: 1).opacity(0.55), radius: 0, x: -1.5, y: 0)
            .shadow(color: Color(red: 0.75, green: 0.15, blue: 0.24).opacity(0.45), radius: 0, x: 1.5, y: 0)
            .offset(x: dx)
            .opacity(r2 > k * 0.95 ? 1 : 0)
    }

    private func hash(_ n: Double) -> Double { let v = sin(n * 127.1 + 311.7) * 43758.5453; return v - floor(v) }
}

/// Rook's tab on the screen edge. Tucked away, only its left 4 px show: the dark edge and a thin crimson line.
struct DockView: View {
    @ObservedObject var model: Model
    let rook: CGSize
    let onTap: () -> Void

    static func size(rook: CGSize) -> CGSize { CGSize(width: rook.width + 16, height: rook.height + 16) }

    var body: some View {
        ZStack(alignment: .leading) {
            Color.clear.glass(UnevenRoundedRectangle(topLeadingRadius: 14, bottomLeadingRadius: 14, style: .continuous))
            Capsule().fill(Color(red: 0.75, green: 0.15, blue: 0.24).opacity(0.85))   // the sliver you see
                .frame(width: 2).padding(.vertical, 22).padding(.leading, 1)
            RookView(model: model, size: rook, onTap: onTap).padding(.leading, 10)
        }
        .frame(width: Self.size(rook: rook).width, height: Self.size(rook: rook).height)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)   // clicking the sliver works too, not only hovering
    }
}

/// The sealed message: the one next move and three answers.
struct CardView: View {
    enum Action { case done, skip, later, saveReport }
    @ObservedObject var model: Model
    let act: (Action) -> Void
    let openLink: (StudyLink) -> Void
    /// Drives the entrance: the card springs out of Rook's side, its lines rise in one by one.
    @State private var shown = false

    /// The card measures its own height (AppDelegate.fitCard); only the width is fixed.
    static let width: CGFloat = 280, rowHeight: CGFloat = 28

    private var still: Bool { model.reduceMotion }

    var body: some View {
        Group {
            if let r = model.report { reportBody(r) } else { questBody }
        }
        .scaleEffect(shown || still ? 1 : 0.94, anchor: .topTrailing)
        .offset(x: shown || still ? 0 : 10)
        .opacity(shown ? 1 : 0)
        .animation(still ? .linear(duration: 0.12) : .spring(duration: 0.38, bounce: 0.22), value: shown)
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
        .padding(14)
        .frame(width: Self.width, alignment: .topLeading)
        .glass(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var questBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            header(slot.text, icon: slot.icon).rise(shown, 0, still: still)
            Group {
                if let q = model.today.quests.first {
                    Text(q.title).font(.system(size: 15, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                        .id(q.title).transition(still ? .opacity : .push(from: .bottom))
                } else if let plan = model.today.dayPlan {
                    Text("Today is for: \(plan)").font(.system(size: 14, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                }
            }
            .rise(shown, 1, still: still)
            if let m = model.estimate, !model.today.quests.isEmpty {
                Label("Usually ~\(m) min for you", systemImage: "clock").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Typed(text: "\"\(model.say)\"", still: still).italic().foregroundStyle(.secondary).font(.system(size: 12))
                .rise(shown, 2, still: still)
            if !model.links.isEmpty {
                Text("STUDY FROM").font(.system(size: 9.5, weight: .medium, design: .monospaced)).foregroundStyle(.secondary).kerning(1.1)
                    .padding(.top, 2).rise(shown, 3, still: still)
                VStack(spacing: 2) {
                    ForEach(Array(model.links.enumerated()), id: \.element.url) { i, link in
                        LinkRow(link: link, height: Self.rowHeight - 2) { openLink(link) }.rise(shown, 4 + i, still: still)
                    }
                }
                .padding(.horizontal, -6)
            }
            HStack(spacing: 6) {
                if !model.today.quests.isEmpty {
                    Button { act(.done) } label: { Label("Done", systemImage: "checkmark") }
                        .buttonStyle(Pill(prominent: true))
                    Button("Skip") { act(.skip) }.buttonStyle(Pill()).disabled(model.today.quests.count < 2)
                }
                Button("Later") { act(.later) }.buttonStyle(Pill())
            }
            .rise(shown, 7, still: still)
        }
        .padding(14)
        .padding(.top, 2).padding(.bottom, -2)
        .frame(width: Self.width, alignment: .topLeading)
        .glass(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay { if !still { SealStamp(trigger: model.cheer) } }
        .animation(still ? nil : .spring(duration: 0.42, bounce: 0.15), value: model.today.quests.first?.title)
    }

    private var slot: (text: String, icon: String) {
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<12: ("Message · morning", "sunrise.fill")
        case 12..<17: ("Message · afternoon", "sun.max.fill")
        case 17..<22: ("Message · evening", "sunset.fill")
        default: ("Message · night", "moon.stars.fill")
        }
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
            .padding(.horizontal, 12).frame(height: 26)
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
