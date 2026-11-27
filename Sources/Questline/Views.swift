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
            UnevenRoundedRectangle(topLeadingRadius: 12, bottomLeadingRadius: 12)
                .fill(Color(red: 0.086, green: 0.10, blue: 0.13))
                .overlay(UnevenRoundedRectangle(topLeadingRadius: 12, bottomLeadingRadius: 12).stroke(Color.white.opacity(0.08)))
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

    static let width: CGFloat = 280, rowHeight: CGFloat = 28
    static func size(links: Int) -> CGSize {
        CGSize(width: width, height: 210 + (links > 0 ? 22 + CGFloat(links) * rowHeight : 0))
    }

    /// Tall enough for the lines this report has, no empty gap.
    static func reportSize(_ r: DayReport) -> CGSize {
        let shown = CGFloat(min(r.done.count, 3))
        return CGSize(width: width, height: 205 + shown * 24 + (r.done.count > 3 ? 22 : 0) - (r.left.isEmpty ? 24 : 0))
    }

    var body: some View {
        if let r = model.report { reportBody(r) } else { questBody }
    }

    private func reportBody(_ r: DayReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Report · " + model.reportDate.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                .textCase(.uppercase).font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundStyle(.secondary).kerning(1.2)
            Text(r.done.isEmpty ? "Nothing ticked today" : "\(r.done.count) done today").font(.system(size: 15, weight: .semibold))
            ForEach(Array(r.done.prefix(3).enumerated()), id: \.offset) { _, t in
                Label(t, systemImage: "checkmark").font(.system(size: 12)).lineLimit(1).foregroundStyle(.primary.opacity(0.85))
            }
            if r.done.count > 3 { Text("+ \(r.done.count - 3) more").font(.system(size: 11)).foregroundStyle(.secondary) }
            if !r.left.isEmpty { Text("\(r.left.count) left on the list").font(.system(size: 12)).foregroundStyle(.secondary) }
            if let next = r.tomorrow {
                Text("Tomorrow, first: \(next)").font(.system(size: 12.5, weight: .medium)).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("\"\(model.say)\"").italic().foregroundStyle(.secondary).font(.system(size: 12))
            Spacer(minLength: 0)
            Divider()
            HStack(spacing: 6) {
                Button("Save to note") { act(.saveReport) }.keyboardShortcut(.defaultAction)
                Button("Close") { act(.later) }
            }
            .controlSize(.small)
        }
        .padding(14)
        .frame(width: Self.width, height: Self.reportSize(r).height, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(red: 0.086, green: 0.10, blue: 0.13)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.08)))
        .environment(\.colorScheme, .dark)
    }

    private var questBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(slot.uppercased()).font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundStyle(.secondary).kerning(1.2)
            if let q = model.today.quests.first {
                Text(q.title).font(.system(size: 15, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
            } else if let plan = model.today.dayPlan {
                Text("Today is for: \(plan)").font(.system(size: 14, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
            }
            Text("\"\(model.say)\"").italic().foregroundStyle(.secondary).font(.system(size: 12))
            if !model.links.isEmpty {
                Text("STUDY FROM").font(.system(size: 9.5, weight: .medium, design: .monospaced)).foregroundStyle(.secondary).kerning(1.1)
                    .padding(.top, 2)
                ForEach(model.links, id: \.url) { link in
                    Button { openLink(link) } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .semibold))
                            Text(link.title).font(.system(size: 12.5)).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .frame(height: Self.rowHeight - 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color(red: 0.62, green: 0.85, blue: 1))
                    .help(link.url.absoluteString)
                    .accessibilityLabel("Open \(link.title)")
                }
            }
            Divider()
            HStack(spacing: 6) {
                if !model.today.quests.isEmpty {
                    Button("Done") { act(.done) }.keyboardShortcut(.defaultAction)
                    Button("Skip") { act(.skip) }.disabled(model.today.quests.count < 2)
                }
                Button("Later") { act(.later) }
            }
            .controlSize(.small)
        }
        .padding(14)
        .frame(width: Self.width, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(red: 0.086, green: 0.10, blue: 0.13)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.08)))
        .overlay(alignment: .topTrailing) {   // the one red: wax seal
            Circle().fill(Color(red: 0.70, green: 0.15, blue: 0.18)).frame(width: 18, height: 18).offset(x: -14, y: 12)
                .accessibilityHidden(true)
        }
        .environment(\.colorScheme, .dark)
        .frame(width: Self.width, height: Self.size(links: model.links.count).height, alignment: .top)
    }

    private var slot: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<12: "Message · morning"
        case 12..<17: "Message · afternoon"
        case 17..<22: "Message · evening"
        default: "Message · night"
        }
    }
}

/// What he says on his own: one short line beside his head. Click it to open the message.
struct BubbleView: View {
    static let size = CGSize(width: 260, height: 40)
    @ObservedObject var model: Model
    let onTap: () -> Void

    var body: some View {
        Text(model.bubble)
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(Color.white.opacity(0.92))
            .lineLimit(1)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(Capsule().fill(Color(red: 0.086, green: 0.10, blue: 0.13)))
            .overlay(Capsule().stroke(Color.white.opacity(0.10)))
            .frame(width: Self.size.width, height: Self.size.height, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)
            .accessibilityLabel("Rook says: \(model.bubble)")
            .accessibilityAddTraits(.isButton)
            .environment(\.colorScheme, .dark)
    }
}
