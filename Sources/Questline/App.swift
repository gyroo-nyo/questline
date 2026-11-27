import AppKit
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
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Questline")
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
    let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = Model()
    let rookSize = CGSize(width: 48, height: 100)   // rook.png (front view) is 166×344
    lazy var rookPanel = panel(size: DockView.size(rook: rookSize))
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
    /// The bubble offering the report was the last thing he said (so clicking it opens the report).
    var bubbleOffersReport = false
    var reportOfferedFor: String?
    let supportDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Questline")
    var cacheFile: URL { supportDir.appendingPathComponent("links.json") }
    /// The tab is slid out (else only the sliver shows).
    var isOut = false
    var hovering = false
    var hoverToken = 0
    /// Always true now that he lives on the screen edge (kept for the talking guards).
    let visible = true
    var lastDone = Date.distantPast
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
            MainActor.assumeIsolated { self.remark(gap: 120) }
        }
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
        doneLog = (try? Data(contentsOf: doneLogFile)).flatMap { try? JSONDecoder().decode(DoneLog.self, from: $0) } ?? DoneLog()
        // Every so often he says something about what you're doing.
        Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { _ in
            MainActor.assumeIsolated { if !self.offerReport() { self.remark(gap: 300) } }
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
        return CGRect(origin: Dock.origin(visible: v, tab: rookPanel.frame.size, out: true), size: rookPanel.frame.size)
    }

    func slide(out: Bool, animated: Bool = true) {
        guard let screen = NSScreen.screens.first else { return }   // the menu-bar screen
        let wasOut = isOut
        isOut = out
        let origin = Dock.origin(visible: screen.visibleFrame, tab: rookPanel.frame.size, out: out)
        if out && !wasOut && !model.reduceMotion {
            model.glitchStart = Date().addingTimeInterval(-RookView.outTime)   // glitch in as he arrives
            DispatchQueue.main.asyncAfter(deadline: .now() + RookView.total) { self.model.glitchStart = nil }
        }
        let frame = CGRect(origin: origin, size: rookPanel.frame.size)
        // (Panel.animationResizeTime sets the speed: 0.22 s.)
        rookPanel.setFrame(frame, display: true, animate: animated && !model.reduceMotion && wasOut != out)
    }

    // MARK: the card

    func toggleCard() {
        if model.cardOpen { return close() }
        model.report = nil
        model.today = Vault.today(vault: vault, date: Date())   // re-read every time: you may have edited the note
        model.say = line(model.today.quests.isEmpty ? .empty : Lines.greeting(hour: Calendar.current.component(.hour, from: Date())))
        refreshLinks()
        checkLinks()   // no-op unless a day has passed (he may run for weeks as a login item)
        if !FileManager.default.fileExists(atPath: vault.path) { model.say = "I can't find your vault at \(vault.path)." }
        model.cardOpen = true
        hideBubble()
        slide(out: true)
        placeCard()
        cardPanel.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.cardPanel.invalidateShadow() }   // after the entrance
    }

    func close() {
        model.cardOpen = false   // the card plays its exit, then the panel goes
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            if !self.model.cardOpen { self.cardPanel.orderOut(nil); self.model.report = nil }
        }
        settle()
    }

    func handle(_ action: CardView.Action) {
        switch action {
        case .saveReport:
            saveReport()
        case .later:
            let wasReport = model.report != nil
            close()
            if !wasReport { speak(line(.later)) }
        case .skip:
            guard !model.today.quests.isEmpty else { return }
            model.today.quests.append(model.today.quests.removeFirst())
            model.say = line(.skip)
            refreshLinks()
        case .done:
            // A fast double-click must not tick the next quest too (BUGS.md #1).
            guard Date().timeIntervalSince(lastDone) > 0.5, let q = model.today.quests.first else { return }
            lastDone = Date()
            do {
                if try Vault.markDone(q) {
                    logDone(q.title)
                    model.cheer += 1
                    model.today = Vault.today(vault: vault, date: Date())
                    model.say = line(model.today.quests.isEmpty ? .doneLast : .done)
                    refreshLinks()
                } else {
                    model.say = "That line changed in the note. I left it alone."
                    model.today = Vault.today(vault: vault, date: Date())
                    refreshLinks()
                }
            } catch {
                model.say = "Couldn't write the note: \(error.localizedDescription)"
            }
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
        let r = outFrame, size = cardPanel.frame.size, v = screen.visibleFrame
        var x = r.maxX + 4
        if x + size.width > v.maxX { x = r.minX - size.width - 4 }
        let y = min(max(r.maxY - size.height, v.minY), v.maxY - size.height)
        cardPanel.setFrameOrigin(CGPoint(x: max(x, v.minX), y: y))
    }

    // MARK: talking

    /// A fresh line for the moment (never the one he just said).
    func line(_ m: Lines.Moment) -> String {
        let l = Lines.pick(m, after: lastLine, roll: Double.random(in: 0..<1))
        lastLine = l; lastSpoke = Date()
        return l
    }

    /// A remark about the app you're in, if he hasn't spoken for `gap` seconds.
    func remark(gap: TimeInterval) {
        guard visible, model.glitchStart == nil,
              Lines.shouldRemark(now: Date(), lastSpoke: lastSpoke, cardOpen: model.cardOpen, gap: gap) else { return }
        speak(line(Lines.moment(forApp: NSWorkspace.shared.frontmostApplication?.localizedName)))
    }

    /// Show a line in the bubble beside his head for a few seconds.
    func speak(_ text: String) {
        guard visible, !model.cardOpen else { return }
        model.bubble = text
        bubbleOffersReport = false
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
        m.addItem(withTitle: "End the day…", action: #selector(menuReport), keyEquivalent: "").target = self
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
            // The training log is only read for DSA quests (it's re-read each time: you update it as you solve).
            let next = Study.topic(for: q.title) == .dsa ? Training.next(vault: vault) : nil
            return linkCache.visible(Study.links(for: q.title, next: next))
        } ?? []
        fitCard()
        placeCard()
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

    /// Opens in Zen if it's installed, else the default browser.
    func open(_ link: StudyLink) {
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
        model.links = []
        model.say = line(r.done.isEmpty ? .reportQuiet : .reportGood)
        reportOfferedFor = Self.dayKey(day)
        fitCard()
        model.cardOpen = true
        hideBubble()
        slide(out: true)
        placeCard()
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

    func bubbleTapped() { bubbleOffersReport ? showReport() : toggleCard() }

    static func dayKey(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return "\(c.year!)-\(c.month!)-\(c.day!)"
    }
}
