import SwiftUI
import QuestlineCore

/// A gift drawn small: an SF Symbol in its own colour (the feather and the pearl are drawn here, no symbol fits).
struct GiftIcon: View {
    let gift: Gift
    var size: CGFloat = 22

    var body: some View {
        Group {
            switch gift.id {
            case "feather":
                Feather().fill(LinearGradient(colors: [.white, Color(white: 0.62)], startPoint: .top, endPoint: .bottom))
                    .frame(width: size * 0.42, height: size * 1.2).rotationEffect(.degrees(28))
            case "pearl":
                Circle().fill(RadialGradient(colors: [Color(white: 0.42), Color(white: 0.06)], center: .init(x: 0.35, y: 0.3), startRadius: 0, endRadius: size * 0.5))
                    .overlay(Circle().stroke(.white.opacity(0.25), lineWidth: 0.5)).frame(width: size * 0.8, height: size * 0.8)
            default:
                Image(systemName: gift.symbol).font(.system(size: size, weight: .medium)).foregroundStyle(tint)
            }
        }
        .frame(width: size * 1.3, height: size * 1.3)
        .accessibilityLabel(gift.name)
    }

    private var tint: Color {
        let brass = Color(red: 0.79, green: 0.64, blue: 0.30), silver = Color(red: 0.79, green: 0.81, blue: 0.84)
        switch gift.id {
        case "key", "coin", "gear", "watch": return brass
        case "marble": return Color(red: 0.45, green: 0.62, blue: 0.86)
        case "glass": return Color(red: 0.50, green: 0.78, blue: 0.70)
        case "button": return Color(red: 0.36, green: 0.45, blue: 0.66)
        case "stamp": return Color(red: 0.85, green: 0.81, blue: 0.75)
        case "match": return Palette.ember
        default: return silver
        }
    }
}

/// One of his feathers: a long blade with a spine, pointed at the top.
struct Feather: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.midX + r.width * 0.06, y: r.maxY * 0.86), control: CGPoint(x: r.maxX + r.width * 0.2, y: r.height * 0.42))
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.midX - r.width * 0.06, y: r.maxY * 0.86))
        p.addQuadCurve(to: CGPoint(x: r.midX, y: r.minY), control: CGPoint(x: r.minX - r.width * 0.2, y: r.height * 0.5))
        return p
    }
}

/// When a quest is done, a few of his feathers drift down from where he stands, slowly, and fade.
struct FeatherFall: View {
    let trigger: Int
    private struct Drift { var y = 0.0, x = 0.0, turn = 0.0, opacity = 0.0 }
    private static let feathers: [(x: CGFloat, delay: Double, size: CGFloat, turn: Double)] =
        [(46, 0.10, 24, -20), (78, 0.35, 20, 25), (28, 0.60, 18, 10), (98, 0.85, 22, -35), (62, 1.10, 17, 40)]

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(Self.feathers.enumerated()), id: \.offset) { _, f in
                Feather().fill(LinearGradient(colors: [Color(red: 0.23, green: 0.30, blue: 0.46), Color(red: 0.07, green: 0.09, blue: 0.14)], startPoint: .top, endPoint: .bottom))
                    .overlay(Feather().stroke(Color(red: 0.86, green: 0.9, blue: 0.95).opacity(0.7), lineWidth: 0.8))   // his cold rim light
                    .frame(width: f.size * 0.38, height: f.size)
                    .keyframeAnimator(initialValue: Drift(), trigger: trigger) { v, d in
                        v.rotationEffect(.degrees(f.turn + d.turn)).offset(x: f.x + d.x, y: d.y - 10).opacity(d.opacity)
                    } keyframes: { _ in
                        KeyframeTrack(\.y) { LinearKeyframe(0, duration: f.delay); CubicKeyframe(70, duration: 1.2); CubicKeyframe(150, duration: 1.4) }
                        KeyframeTrack(\.x) { LinearKeyframe(0, duration: f.delay); CubicKeyframe(12, duration: 0.9); CubicKeyframe(-8, duration: 0.9); CubicKeyframe(6, duration: 0.8) }
                        KeyframeTrack(\.turn) { LinearKeyframe(0, duration: f.delay); CubicKeyframe(30, duration: 0.9); CubicKeyframe(-15, duration: 0.9); CubicKeyframe(20, duration: 0.8) }
                        KeyframeTrack(\.opacity) { LinearKeyframe(0, duration: f.delay); LinearKeyframe(0.9, duration: 0.25); LinearKeyframe(0.9, duration: 1.2); LinearKeyframe(0, duration: 1.15) }
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The Sunday letter on the dock: a sealed envelope; breaking the seal lets his lines in one by one.
struct LetterBody: View {
    let letter: Cabinet.Letter
    let still: Bool
    let close: () -> Void
    let cabinet: () -> Void
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "envelope.fill").font(.system(size: 10, weight: .semibold)).foregroundStyle(Palette.ember)
                Text("SUNDAY · " + letter.week.uppercased()).font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary).kerning(1.2)
                Spacer(minLength: 0)
                SealClose(action: close)
            }
            if open {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(letter.lines.enumerated()), id: \.offset) { i, l in
                        Text(l).font(.system(size: l == "— R." ? 13 : 14.5, weight: l == "— R." ? .semibold : .regular))
                            .foregroundStyle(.white.opacity(l == "— R." ? 0.6 : 0.92)).fixedSize(horizontal: false, vertical: true)
                            .rise(open, i, still: still)
                    }
                }
                HStack(spacing: 6) {
                    Button("Put it in the Cabinet", action: cabinet).buttonStyle(Pill(prominent: true))
                    Button("Close", action: close).buttonStyle(Pill())
                }
            } else {
                VStack(spacing: 14) {
                    Button { withAnimation(still ? nil : .easeOut(duration: 0.35)) { open = true } } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(red: 0.85, green: 0.81, blue: 0.75))
                                .frame(width: 150, height: 96)
                            Path { p in p.move(to: CGPoint(x: 0, y: 0)); p.addLine(to: CGPoint(x: 75, y: 52)); p.addLine(to: CGPoint(x: 150, y: 0)) }
                                .stroke(.black.opacity(0.18), lineWidth: 1).frame(width: 150, height: 96)
                            Circle().fill(Palette.crimson).frame(width: 30, height: 30).offset(y: 4)
                                .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                        }
                    }
                    .buttonStyle(Press())
                    .accessibilityLabel("Break the seal")
                    Text("Sealed. Click the seal.").font(.system(size: 12)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
        }
        .padding(20)
        .frame(width: CardView.width, alignment: .topLeading)
        .glass(CardView.shape)
        .onChange(of: open) { NotificationCenter.default.post(name: .questlineCardResized, object: nil) }
    }
}

extension Notification.Name { static let questlineCardResized = Notification.Name("questlineCardResized") }

/// Rook's Cabinet: everything he brought you, and his Sunday letters. Nothing in it is ever lost.
struct CabinetView: View {
    let cabinet: Cabinet
    /// What's shown first: a gift id, or "letter:<week>".
    let first: String?
    @State private var selected: String?

    private var found: [String: Cabinet.Found] { Dictionary(cabinet.gifts.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }) }

    var body: some View {
        HStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("\(found.count) of \(Gifts.all.count) found").font(.system(size: 12)).foregroundStyle(.secondary)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 5), spacing: 10) {
                        ForEach(Gifts.all, id: \.id) { g in slot(g) }
                    }
                    if !cabinet.letters.isEmpty {
                        Text("Letters").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).padding(.top, 6)
                        ForEach(cabinet.letters.reversed(), id: \.week) { l in
                            Button { selected = "letter:" + l.week } label: {
                                Label(l.week.prefix(1).uppercased() + l.week.dropFirst(), systemImage: "envelope.fill")
                                    .font(.system(size: 13)).frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 12).padding(.vertical, 9)
                                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(selected == "letter:" + l.week ? 0.1 : 0.04)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(22)
            }
            Rectangle().fill(.white.opacity(0.08)).frame(width: 1)
            detail.frame(width: 250).padding(22)
        }
        .frame(width: 720, height: 460)
        .background(Color(red: 0.086, green: 0.094, blue: 0.122))
        .environment(\.colorScheme, .dark)
        .onAppear { selected = selected ?? first ?? cabinet.gifts.last.map(\.id) }
    }

    private func slot(_ g: Gift) -> some View {
        let have = found[g.id] != nil
        return Button { if have { selected = g.id } } label: {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(red: 0.114, green: 0.125, blue: 0.161))
                if have { GiftIcon(gift: g, size: 24).frame(maxWidth: .infinity, maxHeight: .infinity) }
                else { Text("?").font(.system(size: 20, weight: .semibold)).foregroundStyle(.white.opacity(0.18)).frame(maxWidth: .infinity, maxHeight: .infinity) }
                if g.rare { Circle().fill(Color(red: 0.79, green: 0.64, blue: 0.30)).frame(width: 6, height: 6).padding(7) }
            }
            .frame(height: 76)
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Palette.crimson, lineWidth: selected == g.id ? 2 : 0))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(have ? g.name : "Not found yet")
    }

    @ViewBuilder private var detail: some View {
        if let s = selected, s.hasPrefix("letter:"), let l = cabinet.letters.first(where: { "letter:" + $0.week == s }) {
            VStack(alignment: .leading, spacing: 8) {
                Text(l.week.prefix(1).uppercased() + l.week.dropFirst()).font(.system(size: 18, weight: .semibold))
                ForEach(Array(l.lines.enumerated()), id: \.offset) { _, line in
                    Text(line).font(.system(size: 13.5)).foregroundStyle(.white.opacity(0.88)).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if let s = selected, let g = Gifts.gift(s), let f = found[s] {
            VStack(alignment: .leading, spacing: 10) {
                GiftIcon(gift: g, size: 46).frame(maxWidth: .infinity).frame(height: 130)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(RadialGradient(colors: [Color(red: 0.137, green: 0.157, blue: 0.22), .clear], center: .center, startRadius: 0, endRadius: 110)))
                Text(g.name).font(.system(size: 18, weight: .semibold))
                Text("\u{201C}\(g.line)\u{201D}").font(.system(size: 14)).italic().fixedSize(horizontal: false, vertical: true)
                Text("Left \(f.at.formatted(.dateTime.day().month(.abbreviated))) · \(f.note)").font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(g.rare ? "Rare" : "Common").font(.system(size: 12)).foregroundStyle(g.rare ? Color(red: 0.79, green: 0.64, blue: 0.30) : .secondary)
                Spacer()
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("Nothing yet").font(.system(size: 18, weight: .semibold))
                Text("Finish a quest. Crows bring gifts to people they like. The last quest of the day always earns one.")
                    .font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer()
            }
        }
    }
}
