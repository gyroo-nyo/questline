import AppKit
import CoreImage.CIFilterBuiltins
import Network
import ServiceManagement
import SwiftUI
import QuestlineCore

@main
@MainActor
enum QuestlineApp {
    static let delegate = AppDelegate()
    static func main() {
        // One Rook at a time, whether started from the app or `swift run` (the lock goes when the process does).
        guard SingleInstance.acquire() else {
            FileHandle.standardError.write(Data("Questline is already running (right-click Rook → Quit to stop it).\n".utf8))
            exit(0)
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)   // no Dock icon: he lives on your windows
        app.delegate = delegate
        app.run()
    }
}

/// Borderless panels can't become key by default, so SwiftUI drops some first clicks.
/// Becoming key here does not activate the app (it's a non-activating panel).
final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
    /// AppKit pulls windows back on screen; the tucked tab must stay mostly off the edge.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override func animationResizeTime(_ newFrame: NSRect) -> TimeInterval { 0.22 }
}
final class ClickHost<V: View>: NSHostingView<V> {
    /// The right-click menu, built fresh each time so its ticks are current.
    var contextMenu: (() -> NSMenu)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func menu(for event: NSEvent) -> NSMenu? { contextMenu?() }
}

/// An exclusive lock file in Application Support. A second copy can't take it, so it quits.
enum SingleInstance {
    nonisolated(unsafe) static var fd: Int32 = -1
    static func acquire() -> Bool {
        let dir = AppDelegate.support
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fd = open(dir.appendingPathComponent("running.lock").path, O_CREAT | O_RDWR, 0o644)
        return fd >= 0 && flock(fd, LOCK_EX | LOCK_NB) == 0
    }
}

/// Shared state between the controller and the two SwiftUI views.
@MainActor
final class Model: ObservableObject {
    /// When set, Rook is glitching out (first half) and back in (second half).
    @Published var glitchStart: Date?
    @Published var cardOpen = false
    @Published var today = Today(quests: [], dayPlan: nil)
    @Published var say = ""
    /// What he's saying out loud in the bubble, when the card is closed.
    @Published var bubble = ""
    /// Things to study from for the quest on the card (already checked, dead ones left out).
    @Published var links: [StudyLink] = []
    /// When set, the card shows the end-of-day report instead of a quest.
    @Published var report: DayReport?
    @Published var reportDate = Date()
    /// Goes up by one each time a quest is done: the seal stamps, Rook hops.
    @Published var cheer = 0
    /// Rook's tab is slid out: he only renders then.
    @Published var shown = false
    /// Your usual minutes for this kind of quest, once he's seen a few.
    @Published var estimate: Int?
    /// Ticked through him today, and the hour you usually get things done (for the open dock).
    @Published var doneToday: [String] = []
    @Published var bestHour: String?
    @Published var xp: String?
    /// Rook's plan for today, waiting for Take it; who made it; and whether he's still thinking.
    @Published var draft: [Planner.Pick]?
    @Published var draftBy = ""
    @Published var planning = false
    /// The draft is next week's mission (goes to 🏠 TODAY), not today's route.
    @Published var draftWeek = false
    /// The task Rook found no proof for: the next Done on it ticks anyway (logged "no proof").
    @Published var unproven: String?
    /// The gift he brought today (the dock's footer slot), and a counter that plays his drop on the dock.
    @Published var gift: Gift?
    @Published var giftDrop = 0
    /// When set, the card is this Sunday letter.
    @Published var letter: Cabinet.Letter?
    let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = Model()
    let rookSize = CGSize(width: 72, height: 100)   // fits the 3D crow's beak, tail and hop height
    lazy var rookPanel = panel(size: tabSize)
    var tabSize: CGSize { DockView.size(rook: rookSize) }
    /// Bigger while he stands on the open dock.
    var perchedSize: CGSize { DockView.size(rook: DockView.perched(rookSize)) }
    lazy var cardPanel = panel(size: CGSize(width: CardView.width, height: 200))
    lazy var bubblePanel = panel(size: BubbleView.size)
    // He waits a bit before his first remark (QUESTLINE_CHATTY=1 lets him talk at once, for testing).
    var lastSpoke = ProcessInfo.processInfo.environment["QUESTLINE_CHATTY"] == "1" ? .distantPast : Date()
    var lastLine: String?
    var bubbleToken = 0
    var linkCache = LinkCache()
    var checkingLinks = false
    var doneLog = DoneLog()
    var doneLogFile: URL { supportDir.appendingPathComponent("done-log.json") }
    /// The bubble offering the report (or the Sunday letter) was the last thing he said: clicking it opens that.
    var bubbleOffersReport = false
    var bubbleOffersLetter = false
    var letterOfferedFor: String?
    /// Every gift he brought and every Sunday letter (gifts.json); shown in the Cabinet window.
    var cabinet = Cabinet()
    var cabinetWindow: NSWindow?
    var reportOfferedFor: String?
    let supportDir = AppDelegate.support
    /// Application Support/Questline; QUESTLINE_SUPPORT points test runs elsewhere so they never touch your real logs.
    nonisolated static var support: URL {
        ProcessInfo.processInfo.environment["QUESTLINE_SUPPORT"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Questline")
    }
    var cacheFile: URL { supportDir.appendingPathComponent("links.json") }
    /// The tab is slid out (else only the sliver shows).
    var isOut = false
    var hovering = false
    var hoverToken = 0
    /// Always true now that he lives on the screen edge (kept for the talking guards).
    let visible = true
    var lastDone = Date.distantPast
    /// "Plan next week" from the menu: the week plan even when it isn't Sunday.
    var weekWanted = false
    // Phases 2–6: Claude's picks, the Nova link, XP, what he learns, the phone page.
    var aiLinks: [String: [StudyLink]] = [:]
    var asking = Set<String>()
    var habits = Habits()
    var activity = Activity()
    var novaLeisure: String?
    var lastNow: NowFile?
    /// Visits: at most one every 20 min, and only sometimes (QUESTLINE_VISIT=1: every switch, 15 s apart, and one at launch).
    let visitTest = ProcessInfo.processInfo.environment["QUESTLINE_VISIT"] == "1"
    lazy var lastVisit = visitTest ? Date.distantPast : Date()
    lazy var visitor: Visitor? = {
        guard let url = RookView.resource("rook", "usdz"), let moves = RookView.moves, let screen = NSScreen.screens.first,
              let v = Visitor(url: url, moves: moves, screen: screen) else { return nil }
        v.onEnd = { [unowned self] in lastVisit = Date() }
        return v
    }()
    /// Skipped today, so re-reading the vault keeps them at the back.
    var skipped: [String] = []
    var skippedDay = ""
    var phone: NWListener?
    func file(_ name: String) -> URL { supportDir.appendingPathComponent(name) }
    let vault = URL(fileURLWithPath: ProcessInfo.processInfo.environment["QUESTLINE_VAULT"]
                    ?? NSHomeDirectory() + "/THE VAULT")

    func applicationDidFinishLaunching(_ note: Notification) {
        let rookHost = ClickHost(rootView: DockView(model: model, rook: rookSize, onTap: { [weak self] in self?.toggleCard() }))
        rookHost.contextMenu = { [weak self] in self?.menu() ?? NSMenu() }
        rookPanel.contentView = rookHost
        slide(out: false, animated: false)
        rookPanel.orderFrontRegardless()
        // shortcut: polls the pointer (tracking areas didn't fire on this hosting view); cheap at 5×/s.
        Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { _ in
            MainActor.assumeIsolated {
                let inside = self.rookPanel.frame.contains(NSEvent.mouseLocation)
                if inside != self.hovering { self.hover(inside) }
            }
        }
        // Screens plugged in or out, or the Dock moved: stay on the edge.
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { self.slide(out: self.isOut, animated: false) }
        }
        // Switching apps is a good moment for a remark.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                guard self.visitor?.busy != true else { return }   // a visit leaves by itself when you switch
                self.remark(gap: 120)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.visitMaybe() }   // let the new window settle
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { self.visitor?.interrupt(.vanish) }
        }
        if visitTest { DispatchQueue.main.asyncAfter(deadline: .now() + 4) { self.visitMaybe() } }
        cardPanel.contentView = ClickHost(rootView: CardView(model: model, act: { [weak self] in self?.handle($0) },
                                                             openLink: { [weak self] in self?.open($0) }))
        loadLinkCache()
        checkLinks()
        // `-showCard YES` opens the message on launch (for screenshots and testing).
        if UserDefaults.standard.bool(forKey: "showReport") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.showReport() }
        } else if UserDefaults.standard.bool(forKey: "showCard") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { if !self.model.cardOpen { self.toggleCard() } }
        }
        bubblePanel.contentView = ClickHost(rootView: BubbleView(model: model, onTap: { [weak self] in self?.bubbleTapped() }))
        doneLog = load("done-log.json") ?? DoneLog()
        cabinet = load("gifts.json") ?? Cabinet()
        model.gift = todaysGift()
        NotificationCenter.default.addObserver(forName: .questlineCardResized, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { self.fitCard() }
        }
        // Test hooks: -showCabinet YES, -showLetter YES, -handOff YES (QUESTLINE_GIFT=1 makes every Done lucky).
        let hook = { (k: String, run: @escaping () -> Void) in
            if UserDefaults.standard.bool(forKey: k) { DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: run) }
        }
        hook("showCabinet") { self.showCabinet() }
        hook("showLetter") { self.showLetter() }
        hook("handOff") { _ = self.handOff() }
        aiLinks = load("ai-links.json") ?? [:]
        habits = load("habits.json") ?? Habits()
        activity = load("activity.json") ?? Activity()
        model.today = readToday()
        writeNow()
        if UserDefaults.standard.bool(forKey: "phoneOn") { setPhone(on: true, announce: false) }
        // Every 20 s: count Xcode/game time, keep now.json fresh for Nova, and maybe say something.
        Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { _ in
            MainActor.assumeIsolated { self.tick(20) }
        }
    }

    /// Borderless, see-through, never steals focus from your app, on every Space.
    func panel(size: CGSize) -> NSPanel {
        let p = Panel(contentRect: CGRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true   // native window shadow, follows the rounded shape
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        p.hidesOnDeactivate = false
        p.becomesKeyOnlyIfNeeded = true   // clicks work, but your typing never lands here (BUGS.md #3)
        return p
    }

    // MARK: the edge tab

    func hover(_ inside: Bool) {
        hovering = inside
        hoverToken += 1
        if inside { return slide(out: true) }
        let token = hoverToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { if self.hoverToken == token { self.settle() } }
    }

    /// Out while you're on him, his card is open or he's talking; otherwise tucked away.
    func settle() { slide(out: hovering || model.cardOpen || bubblePanel.isVisible) }

    /// Where the tab sits when slid out: the card and bubble open beside that, even mid-slide.
    var outFrame: CGRect {
        let v = NSScreen.screens.first?.visibleFrame ?? .zero
        return CGRect(origin: Dock.origin(visible: v, tab: tabSize, out: true), size: tabSize)
    }

    func slide(out: Bool, animated: Bool = true) {
        guard let screen = NSScreen.screens.first else { return }   // the menu-bar screen
        if out, visitor?.busy == true { visitor?.interrupt(.vanish) }   // you want his tab: the visiting Rook vanishes
        let wasOut = isOut
        isOut = out
        model.shown = out
        // With the dock open he stands on its top edge instead of sitting in his tab.
        let origin = out && model.cardOpen ? perch : Dock.origin(visible: screen.visibleFrame, tab: tabSize, out: out)
        if out && !wasOut && !model.reduceMotion {
            model.glitchStart = Date().addingTimeInterval(-RookView.outTime)   // glitch in as he arrives
            DispatchQueue.main.asyncAfter(deadline: .now() + RookView.total) { self.model.glitchStart = nil }
        }
        let frame = CGRect(origin: origin, size: out && model.cardOpen ? perchedSize : tabSize)
        // (Panel.animationResizeTime sets the speed: 0.22 s.)
        rookPanel.setFrame(frame, display: true, animate: animated && !model.reduceMotion && rookPanel.frame != frame)
    }

    /// His toes sit this far above the bottom of his (perched, 1.5×) tab panel: 8 pt margin + 13.5 pt inside his view, scaled.
    static let feet: CGFloat = 8 + 13.5 * DockView.perchScale
    /// Where his tab panel goes so he stands on the open dock's top edge, a little in from its left.
    var perch: CGPoint { CGPoint(x: cardPanel.frame.minX + 12, y: cardPanel.frame.maxY - Self.feet) }

    // MARK: the card

    func toggleCard() {
        if model.cardOpen { return close() }
        model.report = nil
        model.letter = nil
        model.gift = todaysGift()
        model.unproven = nil
        model.today = readToday()   // re-read every time: you may have edited the note
        model.say = line(model.today.quests.isEmpty ? .empty : Lines.greeting(hour: Calendar.current.component(.hour, from: Date())))
        offerPlan()
        refreshLinks()
        checkLinks()   // no-op unless a day has passed (he may run for weeks as a login item)
        if !FileManager.default.fileExists(atPath: vault.path) { model.say = "I can't find your vault at \(vault.path)." }
        model.doneToday = doneLog.titles(on: Date())
        model.bestHour = Habits.bestHour(doneLog).map(Habits.hourText)
        model.xp = nil
        let xcode = Int((activity.days[Self.dayKey(Date())]?.xcode ?? 0) / 60)
        Task {
            let proof = Proof(commits: await Self.commits(on: Date()), solves: await Self.solves(on: Date()), xcodeMinutes: xcode)
            let x = XP.points(proof), total = x.swift + x.dsa + x.focus
            model.xp = total > 0 ? "+\(total)" : nil
        }
        model.cardOpen = true
        hideBubble()
        placeCard()   // and he moves onto it
        cardPanel.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.cardPanel.invalidateShadow() }   // after the entrance
    }

    func close() {
        model.cardOpen = false   // the card plays its exit, then the panel goes
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            if !self.model.cardOpen { self.cardPanel.orderOut(nil); self.model.report = nil; self.model.letter = nil }
        }
        settle()
    }

    func handle(_ action: CardView.Action) {
        switch action {
        case .saveReport:
            saveReport()
        case .takePlan:
            takePlan()
        case .notNow:
            dismissPlan()
        case .swap(let i):
            swapPick(i)
        case .swapQuest:
            swapQuest()
        case .cabinet:
            showCabinet()
        case .later:
            let wasReport = model.report != nil || model.letter != nil
            close()
            if !wasReport { speak(line(.later)) }
        case .skip:
            guard model.today.quests.count > 1 else { return }
            let title = model.today.quests[0].title
            if skippedDay != Self.dayKey(Date()) { skipped = []; skippedDay = Self.dayKey(Date()) }
            skipped.removeAll { $0 == title }; skipped.append(title)
            model.today = model.today.skipping([title])
            model.say = line(.skip)
            refreshLinks()
            writeNow()
        case .done:
            // A fast double-click must not tick the next quest too (BUGS.md #1).
            guard Date().timeIntervalSince(lastDone) > 0.5, let q = model.today.quests.first else { return }
            lastDone = Date()
            if model.unproven == q.title { return finish(q, proven: false) }
            guard Proof.missing(for: q.title, Proof()) != nil else { return finish(q, proven: true) }
            model.say = "Checking your proof…"
            let xcode = Int((activity.days[Self.dayKey(Date())]?.xcode ?? 0) / 60)
            Task {
                let proof = Proof(commits: await Self.commits(on: Date()), solves: await Self.solves(on: Date()), xcodeMinutes: xcode)
                guard model.today.quests.first == q else { return }   // the note changed while we checked
                if let why = Proof.missing(for: q.title, proof) {
                    model.unproven = q.title
                    model.say = why + " Done anyway?"
                    fitCard()
                } else {
                    finish(q, proven: true)
                }
                if !model.cardOpen { speak(model.say) }
            }
        }
    }

    /// Ticks the quest in the note. Without proof it still ticks, but the day log says so.
    func finish(_ q: Quest, proven: Bool) {
        defer { writeNow() }
        model.unproven = nil
        do {
            if try Vault.markDone(q) {
                logDone(proven ? q.title : q.title + " (no proof)")
                model.doneToday = doneLog.titles(on: Date())
                habits.finish(q.title, topic: Self.topicKey(q.title), at: Date()); save(habits, "habits.json")
                model.cheer += 1
                model.today = readToday()
                model.say = line(model.today.quests.isEmpty ? .doneLast : .done)
                refreshLinks()
                bring(after: q.title, last: model.today.quests.isEmpty)
            } else {
                model.say = "That line changed in the note. I left it alone."
                model.today = readToday()
                refreshLinks()
            }
        } catch {
            model.say = "Couldn't write the note: \(error.localizedDescription)"
        }
    }

    /// Sizes the card to what it shows (after SwiftUI has laid out the new content).
    func fitCard() {
        DispatchQueue.main.async {
            guard let view = self.cardPanel.contentView else { return }
            view.layoutSubtreeIfNeeded()
            self.cardPanel.setContentSize(CGSize(width: CardView.width, height: view.fittingSize.height))
            self.placeCard()
            self.cardPanel.invalidateShadow()
        }
    }

    func placeCard() {
        guard model.cardOpen, let screen = NSScreen.screens.first else { return }
        // The dock opens flush to the right edge, centred on his tab, with room above it for him to stand.
        let r = outFrame, size = cardPanel.frame.size, v = screen.visibleFrame
        let y = max(min(r.midY - size.height / 2, v.maxY - size.height - perchedSize.height + Self.feet), v.minY + 8)
        cardPanel.setFrameOrigin(CGPoint(x: v.maxX - size.width, y: y))
        slide(out: true)
    }

    // MARK: every 20 seconds

    func tick(_ seconds: Double) {
        novaLeisure = (load("nova.json") as NovaSignal?)?.active(now: Date())
        let xcode = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.dt.Xcode"
        if xcode || novaLeisure != nil {
            activity.add(seconds, xcode: xcode, leisure: novaLeisure, day: Self.dayKey(Date()))
            activity.prune(keep: Set((0..<30).map { Self.dayKey(Date().addingTimeInterval(Double(-$0) * 86400)) }))
            save(activity, "activity.json")
        }
        if !model.cardOpen { model.today = readToday() }   // you may tick things in Obsidian
        writeNow()
        // He keeps quiet while you're gaming (Nova knows): never in your way.
        if novaLeisure != "gaming", !offerLetter(), !offerReport() { remark(gap: 300) }
    }

    /// Today's quests from the vault, with what you skipped today at the back.
    func readToday() -> Today {
        Vault.today(vault: vault, date: Date()).skipping(skippedDay == Self.dayKey(Date()) ? skipped : [])
    }

    func load<T: Decodable>(_ name: String) -> T? {
        (try? Data(contentsOf: file(name))).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    func save<T: Encodable>(_ value: T, _ name: String) {
        try? FileManager.default.createDirectory(at: supportDir, withIntermediateDirectories: true)
        try? JSONEncoder().encode(value).write(to: file(name), options: .atomic)
    }

    // MARK: the Nova link

    /// now.json, for Nova's "what's next". Written only when it changes.
    func writeNow() {
        var n = NowFile(today: model.today, line: lastLine, now: Date())
        n.updated = lastNow?.updated ?? n.updated
        guard n != lastNow else { return }
        n.updated = Date().timeIntervalSince1970
        lastNow = n
        save(n, "now.json")
    }

    /// questline://start opens the card and every study link; done/skip act on the top quest; card toggles.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where url.scheme == "questline" {
            if !model.cardOpen { model.today = readToday() }
            switch url.host {
            case "start":
                guard let q = model.today.quests.first else { speak(line(.empty)); continue }
                habits.start(q.title, at: Date()); save(habits, "habits.json")
                if model.cardOpen || !handOff() {   // no flight: the card opens instead
                    if !model.cardOpen { toggleCard() }
                    model.links.forEach(openInBrowser)
                }
            case "done", "skip":
                let wasOpen = model.cardOpen
                handle(url.host == "done" ? .done : .skip)
                if !wasOpen { speak(model.say) }
            case "card": toggleCard()
            default: break
            }
        }
    }

    // MARK: talking

    /// Maybe fly over to the window you're in. Never while you game, the card or a bubble is open, or in full screen.
    func visitMaybe() {
        guard let visitor, !visitor.busy, !model.reduceMotion, novaLeisure != "gaming", !model.cardOpen, !bubblePanel.isVisible,
              !isOut, Date().timeIntervalSince(lastVisit) >= (visitTest ? 15 : 20 * 60), visitTest || Double.random(in: 0..<1) < 0.35,
              let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != getpid(),
              let screen = NSScreen.screens.first, let w = Visitor.frontWindow(pid: app.processIdentifier) else { return }
        // QUESTLINE_VISIT_AT=x,y: land on that spot whatever the window (testing without moving anyone's windows).
        let forced = ProcessInfo.processInfo.environment["QUESTLINE_VISIT_AT"].map { $0.split(separator: ",").compactMap { Double($0) } }
            .flatMap { $0.count == 2 ? CGPoint(x: $0[0], y: $0[1]) : nil }
        guard let perch = forced ?? Visit.perch(window: w.frame, screen: screen.frame, visible: screen.visibleFrame, bird: Visitor.bird) else {
            if visitTest { FileHandle.standardError.write(Data("visit: no room on \(app.localizedName ?? "?") window \(w.frame)\n".utf8)) }
            return
        }
        lastVisit = Date()
        let tab = Dock.origin(visible: screen.visibleFrame, tab: tabSize, out: false)
        visitor.start(on: w, perch: perch, from: CGPoint(x: screen.visibleFrame.maxX + 60, y: tab.y + 20))
    }

    /// A fresh line for the moment (never the one he just said).
    func line(_ m: Lines.Moment) -> String {
        let l = Lines.pick(m, after: lastLine, roll: Double.random(in: 0..<1))
        lastLine = l; lastSpoke = Date()
        return l
    }

    /// A remark about the app you're in, if he hasn't spoken for `gap` seconds.
    func remark(gap: TimeInterval) {
        guard visible, model.glitchStart == nil, novaLeisure != "gaming", visitor?.busy != true,
              Lines.shouldRemark(now: Date(), lastSpoke: lastSpoke, cardOpen: model.cardOpen, gap: gap) else { return }
        speak(line(Lines.moment(forApp: NSWorkspace.shared.frontmostApplication?.localizedName)))
    }

    /// Show a line in the bubble beside his head for a few seconds.
    func speak(_ text: String) {
        guard visible, !model.cardOpen else { return }
        model.bubble = text
        bubbleOffersReport = false
        bubbleOffersLetter = false
        bubbleToken += 1
        let token = bubbleToken
        slide(out: true)
        placeBubble()
        bubblePanel.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.bubblePanel.invalidateShadow() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { if self.bubbleToken == token { self.hideBubble() } }
    }

    func hideBubble() {
        bubbleToken += 1
        guard bubblePanel.isVisible else { return }
        bubblePanel.orderOut(nil)
        settle()
    }

    func placeBubble() {
        guard bubblePanel.isVisible || !model.bubble.isEmpty, let screen = NSScreen.screens.first else { return }
        let r = outFrame, size = bubblePanel.frame.size, v = screen.visibleFrame
        var x = r.maxX + 2
        if x + size.width > v.maxX { x = r.minX - size.width - 2 }
        let y = min(max(r.maxY - size.height - 6, v.minY), v.maxY - size.height)
        bubblePanel.setFrameOrigin(CGPoint(x: max(x, v.minX), y: y))
    }

    // MARK: right-click menu

    func menu() -> NSMenu {
        let m = NSMenu()
        m.addItem(withTitle: model.cardOpen ? "Hide message" : "Show message", action: #selector(menuToggleCard), keyEquivalent: "").target = self
        m.addItem(brainMenu())
        m.addItem(withTitle: "End the day…", action: #selector(menuReport), keyEquivalent: "").target = self
        if SundayLetter.isDue(now: Date(), cabinet: cabinet) {
            m.addItem(withTitle: "Sunday letter…", action: #selector(menuLetter), keyEquivalent: "").target = self
        }
        m.addItem(withTitle: "Cabinet…", action: #selector(menuCabinet), keyEquivalent: "").target = self
        let ph = m.addItem(withTitle: "Phone page", action: #selector(togglePhone), keyEquivalent: "")
        ph.target = self
        ph.state = phone != nil ? .on : .off
        if Bundle.main.bundleIdentifier != nil {   // only a real .app can be a login item
            let login = m.addItem(withTitle: "Open at login", action: #selector(toggleLogin), keyEquivalent: "")
            login.target = self
            login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        }
        m.addItem(.separator())
        m.addItem(withTitle: "Quit Questline", action: #selector(quit), keyEquivalent: "").target = self
        return m
    }

    @objc func menuToggleCard() { toggleCard() }
    @objc func menuReport() { showReport() }
    @objc func menuCabinet() { showCabinet() }
    @objc func menuLetter() { showLetter() }
    @objc func togglePhone() { setPhone(on: phone == nil) }
    @objc func quit() { NSApp.terminate(nil) }

    /// Off by default. Reports what macOS actually did, not what we asked for.
    @objc func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            return speak("macOS said no: \(error.localizedDescription)")
        }
        switch service.status {
        case .enabled: speak("I'll be here when you log in.")
        case .requiresApproval: speak("Allow me in Login Items settings.")
        default: speak("I won't start at login.")
        }
    }

    // MARK: study links

    /// Links for the quest on the card; resizes the card to fit them.
    func refreshLinks() {
        model.links = model.today.quests.first.map { q in
            let own = Vault.links(in: q.line)   // links you wrote in the note win
            if !own.isEmpty { return own }
            if Study.isUncovered(q.title) {
                // Claude's checked picks when he has them; a search until then (asked in the background).
                if aiLinks[q.title] == nil { askClaude(q.title) }
                let picks = linkCache.visible(aiLinks[q.title] ?? [])
                return picks.isEmpty ? Study.search(q.title) : habits.rank(picks)
            }
            // The training log is only read for DSA quests (it's re-read each time: you update it as you solve).
            let next = Study.topic(for: q.title) == .dsa ? Training.next(vault: vault) : nil
            return habits.rank(linkCache.visible(Study.links(for: q.title, next: next)))
        } ?? []
        model.estimate = model.today.quests.first.flatMap { habits.estimate(Self.topicKey($0.title)) }
        fitCard()
        placeCard()
    }

    nonisolated static func topicKey(_ title: String) -> String { Study.topic(for: title)?.rawValue ?? "other" }

    /// Asks Claude (your subscription) for the best pages for a quest the list doesn't cover, once per quest.
    /// The answer is parsed strictly (AIPicks.parse) and link-checked before it's shown.
    func askClaude(_ quest: String) {
        let claude = NSHomeDirectory() + "/.local/bin/claude"
        guard !asking.contains(quest), FileManager.default.isExecutableFile(atPath: claude) else { return }
        asking.insert(quest)
        let dir = supportDir, cache = linkCache
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        Task.detached {
            let out = await Self.run(claude, ["-p", AIPicks.prompt(for: quest), "--allowedTools", "WebSearch"], cwd: dir, timeout: 150)
            let picks = AIPicks.parse(out ?? "")
            let checked = picks.isEmpty ? cache : await LinkCheck.run(picks.map(\.url), cache: cache, now: Date(), fetch: Self.status)
            await MainActor.run {
                self.asking.remove(quest)
                guard out != nil else { return }   // Claude didn't answer (offline, timed out): ask again next time
                self.aiLinks[quest] = picks
                self.save(self.aiLinks, "ai-links.json")
                self.linkCache = checked
                self.save(checked, "links.json")
                if self.model.cardOpen, self.model.report == nil, self.model.today.quests.first?.title == quest { self.refreshLinks() }
            }
        }
    }

    /// Runs a program and returns what it printed, or nil if it failed or took longer than `timeout`.
    nonisolated static func run(_ path: String, _ args: [String], cwd: URL? = nil, timeout: TimeInterval = 30) async -> String? {
        await withCheckedContinuation { done in
            let p = Process(), pipe = Pipe()
            p.executableURL = URL(fileURLWithPath: path)
            p.arguments = args
            p.currentDirectoryURL = cwd
            p.standardOutput = pipe
            p.standardError = FileHandle.nullDevice
            p.standardInput = FileHandle.nullDevice
            DispatchQueue.global().async {
                guard (try? p.run()) != nil else { return done.resume(returning: nil) }
                let killer = DispatchWorkItem { p.terminate() }
                DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                killer.cancel()
                done.resume(returning: p.terminationStatus == 0 ? String(decoding: data, as: UTF8.self) : nil)
            }
        }
    }

    func loadLinkCache() {
        if let data = try? Data(contentsOf: cacheFile), let c = try? JSONDecoder().decode(LinkCache.self, from: data) { linkCache = c }
    }

    /// Once a day, in the background: the card never waits on the network.
    func checkLinks() {
        let now = Date(), cache = linkCache
        let urls = Study.catalog.values.joined().map(\.url).filter { cache.needsCheck($0, now: now) }
        guard !urls.isEmpty, !checkingLinks else { return }
        checkingLinks = true
        let file = cacheFile, dir = supportDir
        Task.detached {
            let updated = await LinkCheck.run(urls, cache: cache, now: now, fetch: Self.status)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? JSONEncoder().encode(updated).write(to: file, options: .atomic)
            await MainActor.run { self.linkCache = updated; self.checkingLinks = false }
        }
    }

    /// A browser-like GET; only the status line matters. nil when nothing answers.
    nonisolated static func status(_ url: URL) async -> Int? {
        var req = URLRequest(url: url, timeoutInterval: 12)
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
                     forHTTPHeaderField: "User-Agent")
        guard let (bytes, response) = try? await URLSession.shared.bytes(for: req) else { return nil }
        bytes.task.cancel()
        return (response as? HTTPURLResponse)?.statusCode
    }

    /// A link clicked on the card: counts toward "links you use" and starts the quest's clock.
    func open(_ link: StudyLink) {
        habits.click(link.url)
        if let q = model.today.quests.first { habits.start(q.title, at: Date()) }
        save(habits, "habits.json")
        openInBrowser(link)
    }

    /// Opens in Zen if it's installed, else the default browser.
    func openInBrowser(_ link: StudyLink) {
        if let zen = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "app.zen-browser.zen") {
            NSWorkspace.shared.open([link.url], withApplicationAt: zen, configuration: NSWorkspace.OpenConfiguration())
        } else {
            NSWorkspace.shared.open(link.url)
        }
    }

    // MARK: end of the day

    /// After midnight it's still "tonight": the report is for the day that's ending.
    func dayEnding(_ now: Date = Date()) -> Date {
        Calendar.current.component(.hour, from: now) < 5 ? now.addingTimeInterval(-6 * 3600) : now
    }

    func logDone(_ title: String) {
        doneLog.record(title, at: Date())
        doneLog.prune(now: Date())
        try? FileManager.default.createDirectory(at: supportDir, withIntermediateDirectories: true)
        try? JSONEncoder().encode(doneLog).write(to: doneLogFile, options: .atomic)
    }

    func showReport() {
        let day = dayEnding()
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: day) ?? day
        let r = Report.make(log: doneLog, today: Vault.today(vault: vault, date: day),
                            tomorrowPlan: Vault.today(vault: vault, date: tomorrow).dayPlan, date: day)
        model.report = r
        model.reportDate = day
        model.report?.leisure = Activity.leisureLine(activity.days[Self.dayKey(day)])
        model.report?.bestHour = Habits.bestHour(doneLog).map(Habits.hourText)
        let xcode = Int((activity.days[Self.dayKey(day)]?.xcode ?? 0) / 60)
        Task {
            let proof = Proof(commits: await Self.commits(on: day), solves: await Self.solves(on: day), xcodeMinutes: xcode)
            if model.report != nil, model.reportDate == day { model.report?.xp = XP.line(proof); fitCard() }
        }
        model.links = []
        model.letter = nil
        model.say = line(r.done.isEmpty ? .reportQuiet : .reportGood)
        reportOfferedFor = Self.dayKey(day)
        openCard()
    }

    /// Opens the dock on whatever the model holds (report or letter).
    func openCard() {
        fitCard()
        model.cardOpen = true
        hideBubble()
        placeCard()   // and he moves onto it
        cardPanel.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.cardPanel.invalidateShadow() }   // after the entrance
    }

    func saveReport() {
        guard let r = model.report else { return }
        do {
            model.say = line(try Report.write(r, vault: vault, date: model.reportDate) ? .saved : .noNote)
        } catch {
            model.say = "Couldn't write the note: \(error.localizedDescription)"
        }
    }

    /// Once a night, after 9 pm, he offers the report. Returns true if he did.
    func offerReport() -> Bool {
        let day = dayEnding(), key = Self.dayKey(day)
        guard Report.isEvening(hour: Calendar.current.component(.hour, from: Date())), reportOfferedFor != key,
              visible, !model.cardOpen, model.glitchStart == nil else { return false }
        reportOfferedFor = key
        speak(line(.offerReport))
        bubbleOffersReport = true
        return true
    }

    /// Commits that day in every git repo under ~/Projects, plus Nova's (~/GYROO).
    nonisolated static func commits(on day: Date) async -> Int {
        let fm = FileManager.default, home = NSHomeDirectory()
        let projects = ((try? fm.contentsOfDirectory(atPath: home + "/Projects")) ?? []).map { home + "/Projects/" + $0 } + [home + "/GYROO"]
        let start = Calendar.current.startOfDay(for: day), end = start.addingTimeInterval(86400)
        var hashes = Set<String>()
        for repo in projects where fm.fileExists(atPath: repo + "/.git") {
            let out = await run("/usr/bin/git", ["-C", repo, "log", "--all", "--no-merges", "--format=%H",
                                                 "--since=\(Int(start.timeIntervalSince1970))", "--until=\(Int(end.timeIntervalSince1970))"])
            hashes.formUnion((out ?? "").split(separator: "\n").map(String.init))
        }
        return hashes.count
    }

    /// Problems accepted on LeetCode that day, from the public profile (QUESTLINE_LEETCODE overrides the username).
    nonisolated static func solves(on day: Date) async -> Int { await solves(on: [day]) }

    /// One fetch of your recent solves, counted for each of `days`.
    nonisolated static func solves(on days: [Date]) async -> Int {
        let user = ProcessInfo.processInfo.environment["QUESTLINE_LEETCODE"] ?? "Gyr00"
        var req = URLRequest(url: URL(string: "https://leetcode.com/graphql")!, timeoutInterval: 12)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: [
            "query": "query($u:String!){recentAcSubmissionList(username:$u,limit:20){titleSlug timestamp}}", "variables": ["u": user]])
        guard let (data, _) = try? await URLSession.shared.data(for: req) else { return 0 }
        return days.map { XP.solves(leetcode: data, on: $0) }.reduce(0, +)
    }

    // MARK: the phone page

    /// Off by default: it opens a port on your Wi-Fi. Every request needs the secret token.
    func setPhone(on: Bool, announce: Bool = true) {
        UserDefaults.standard.set(on, forKey: "phoneOn")
        phone?.cancel(); phone = nil
        guard on else { if announce { speak("Phone page off.") }; return }
        guard let l = try? NWListener(using: .tcp, on: 7777) else { return speak("Port 7777 is busy.") }
        l.newConnectionHandler = { c in MainActor.assumeIsolated { self.serve(c) } }
        l.start(queue: .main)
        phone = l
        if announce, let u = phoneURL(path: "/qr") { NSWorkspace.shared.open(u); speak("Scan the code with your phone.") }
    }

    var phoneToken: String {
        if let t = UserDefaults.standard.string(forKey: "phoneToken") { return t }
        let t = String((0..<20).map { _ in "abcdefghijkmnpqrstuvwxyz23456789".randomElement()! })
        UserDefaults.standard.set(t, forKey: "phoneToken")
        return t
    }

    func phoneURL(path: String) -> URL? {
        Self.lanIP().flatMap { URL(string: "http://\($0):7777\(path)?t=\(phoneToken)") }
    }

    func serve(_ c: NWConnection) {
        c.start(queue: .main)
        c.receive(minimumIncompleteLength: 1, maximumLength: 8192) { data, _, _, _ in
            MainActor.assumeIsolated {
                let first = String(decoding: data ?? Data(), as: UTF8.self).components(separatedBy: "\r\n").first ?? ""
                var status = "200 OK", type = "text/html; charset=utf-8", body = "", extra = ""
                switch Phone.parse(first, token: self.phoneToken) {
                case .page:
                    if !self.model.cardOpen { self.model.today = self.readToday() }
                    body = Phone.page(self.model.today, token: self.phoneToken)
                case .done:
                    if !self.model.cardOpen { self.model.today = self.readToday() }
                    self.handle(.done)
                    status = "303 See Other"; extra = "Location: /?t=\(self.phoneToken)\r\n"
                case .qr:
                    let link = self.phoneURL(path: "/")?.absoluteString ?? ""
                    body = "<!doctype html><meta charset=utf-8><title>Rook on your phone</title><body style='font:16px system-ui;text-align:center;padding:40px'>"
                        + "<p>Scan with your phone (same Wi-Fi):</p><img width=260 src='data:image/png;base64,\(Self.qrPNG(link)?.base64EncodedString() ?? "")'>"
                        + "<p style='color:#888;font-size:13px'>\(Phone.escape(link))</p>"
                case .bad:
                    status = "404 Not Found"; type = "text/plain"; body = "Not found"
                }
                let head = "HTTP/1.1 \(status)\r\nContent-Type: \(type)\r\nContent-Length: \(body.utf8.count)\r\nCache-Control: no-store\r\n\(extra)Connection: close\r\n\r\n"
                c.send(content: Data((head + body).utf8), completion: .contentProcessed { _ in c.cancel() })
            }
        }
    }

    /// This Mac's address on the Wi-Fi/Ethernet (first IPv4 on en*).
    static func lanIP() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }
        for p in sequence(first: list, next: { $0?.pointee.ifa_next }) {
            guard let a = p?.pointee, let addr = a.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET),
                  String(cString: a.ifa_name).hasPrefix("en") else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                return String(cString: host)
            }
        }
        return nil
    }

    static func qrPNG(_ text: String) -> Data? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8)
        guard let img = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
              let cg = CIContext().createCGImage(img, from: img.extent) else { return nil }
        return NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
    }

    func bubbleTapped() { bubbleOffersLetter ? showLetter() : bubbleOffersReport ? showReport() : toggleCard() }

    // MARK: gifts, the Cabinet, the Sunday letter, the hand-off to Nova

    /// The latest gift found today, for the dock's footer slot.
    func todaysGift() -> Gift? {
        cabinet.gifts.last { Calendar.current.isDateInToday($0.at) }.flatMap { Gifts.gift($0.id) }
    }

    /// After a Done: maybe a gift. It goes straight into the Cabinet; on the dock he bows and drops it into the slot.
    func bring(after title: String, last: Bool) {
        let now = Date(), lucky = ProcessInfo.processInfo.environment["QUESTLINE_GIFT"] == "1"
        guard let g = Gifts.earn(cabinet: cabinet, log: doneLog, lastOfDay: last, now: now,
                                 chance: lucky ? 0 : .random(in: 0..<1), pick: .random(in: 0..<1)) else { return }
        cabinet.gifts.append(.init(id: g.id, at: now, note: last ? "after your last quest" : "after " + Vault.headline(title).head))
        save(cabinet, "gifts.json")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {   // after the seal stamps
            self.model.giftDrop += 1
            self.model.gift = g
            if self.model.cardOpen, self.model.report == nil, self.model.letter == nil {
                self.model.say = "\(g.name). \(g.line)"
                self.fitCard()
            } else {
                self.speak("Left you something. \(g.name).")
            }
        }
    }

    func showCabinet() {
        let first = model.letter.map { "letter:" + $0.week }
        if model.letter != nil { close() }
        let w = cabinetWindow ?? {
            let w = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 720, height: 460), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = "Rook's Cabinet"
            w.titlebarAppearsTransparent = true
            w.appearance = NSAppearance(named: .darkAqua)
            w.backgroundColor = NSColor(red: 0.086, green: 0.094, blue: 0.122, alpha: 1)
            w.isReleasedWhenClosed = false
            w.center()
            // Closed: give the keyboard back to the app you were in (he never keeps focus).
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in
                MainActor.assumeIsolated { NSApp.deactivate() }
            }
            cabinetWindow = w
            return w
        }()
        w.contentView = NSHostingView(rootView: CabinetView(cabinet: cabinet, first: first))   // fresh: what's in it now
        NSApp.activate()
        w.makeKeyAndOrderFront(nil)
    }

    /// Sunday from 7 pm, once a week: he offers the letter. Returns true if he did.
    func offerLetter() -> Bool {
        let week = SundayLetter.weekName(Date())
        guard SundayLetter.isDue(now: Date(), cabinet: cabinet), letterOfferedFor != week, visible, !model.cardOpen,
              model.glitchStart == nil else { return false }
        letterOfferedFor = week
        speak("A letter for you. Sealed.")
        bubbleOffersLetter = true
        return true
    }

    /// Writes this week's letter from the log and proof (commits, solves, Xcode time since Monday), files it in the
    /// Cabinet and shows it sealed on the dock.
    func showLetter() {
        let now = Date(), start = SundayLetter.monday(now)
        let days = (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: start) }.filter { $0 <= now }
        let xcode = Int(days.compactMap { activity.days[Self.dayKey($0)]?.xcode }.reduce(0, +) / 60)
        Task {
            var commits = 0
            for d in days { commits += await Self.commits(on: d) }
            let proof = Proof(commits: commits, solves: await Self.solves(on: days), xcodeMinutes: xcode)
            let letter = SundayLetter.make(log: doneLog, proof: proof, cabinet: cabinet, now: now)
            cabinet.letters.removeAll { $0.week == letter.week }
            cabinet.letters.append(letter)
            save(cabinet, "gifts.json")
            letterOfferedFor = letter.week
            model.report = nil
            model.links = []
            model.letter = letter
            openCard()
        }
    }

    /// Over to Nova ("start it"): he glides up into the notch with the sealed message and is gone;
    /// the quest's study links open as he arrives. False when he can't fly now (the caller opens the card instead).
    func handOff() -> Bool {
        guard let visitor, !visitor.busy, !model.reduceMotion, let screen = NSScreen.screens.first else { return false }
        hideBubble()
        if isOut { slide(out: false) }   // one Rook at a time: the tab tucks away as he flies
        model.today = readToday()
        refreshLinks()
        let links = model.links, v = screen.visibleFrame
        let tab = Dock.origin(visible: v, tab: tabSize, out: false)
        // He flies in a straight line into the notch and out past the top edge (no landing pose, no pop). The end point
        // is set so his body (it rides above his feet while gliding) crosses the top-centre of the screen.
        let from = CGPoint(x: v.maxX + 60, y: tab.y + 20), end = screen.frame.maxY + 20, mid = v.maxY - Visitor.height * 0.4
        let x = from.x + (screen.frame.midX - from.x) * (end - from.y) / max(1, mid - from.y)
        guard let arrive = visitor.start(on: nil, perch: CGPoint(x: x, y: end), from: from) else { return false }
        lastVisit = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + arrive) { links.forEach(self.openInBrowser) }
        return true
    }

    static func dayKey(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return "\(c.year!)-\(c.month!)-\(c.day!)"
    }
}
