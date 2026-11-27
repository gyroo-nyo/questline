import SwiftUI
import QuestlineCore

/// Rook himself: the concept-art cutout. Breathes, flickers rarely, glitches between windows.
struct RookView: View {
    @ObservedObject var model: Model
    let size: CGSize
    let onTap: () -> Void

    static let outTime = 0.45, total = 1.0
    private static let image = Bundle.module.image(forResource: "rook").map(Image.init(nsImage:)) ?? Image(systemName: "bird")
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
            .scaleEffect(x: model.faceLeft ? -1 : 1)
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

/// The sealed message: the one next move and three answers.
struct CardView: View {
    enum Action { case done, skip, later }
    @ObservedObject var model: Model
    let act: (Action) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(slot.uppercased()).font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundStyle(.secondary).kerning(1.2)
            if let q = model.today.quests.first {
                Text(q.title).font(.system(size: 15, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
            } else if let plan = model.today.dayPlan {
                Text("Today is for: \(plan)").font(.system(size: 14, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
            }
            Text("\"\(model.say)\"").italic().foregroundStyle(.secondary).font(.system(size: 12))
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
        .frame(width: 280, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(red: 0.086, green: 0.10, blue: 0.13)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.08)))
        .overlay(alignment: .topTrailing) {   // the one red: wax seal
            Circle().fill(Color(red: 0.70, green: 0.15, blue: 0.18)).frame(width: 18, height: 18).offset(x: -14, y: 12)
                .accessibilityHidden(true)
        }
        .environment(\.colorScheme, .dark)
        .frame(width: 280, height: 210, alignment: .top)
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
