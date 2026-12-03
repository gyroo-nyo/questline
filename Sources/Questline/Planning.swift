import AppKit
import QuestlineCore
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Who plans your day. You pick in the right-click menu; anything that fails falls back to the rules.
enum Brain: String, CaseIterable {
    case rules, apple, claude, gemini, local

    var name: String {
        switch self {
        case .rules: "Rules only (no AI)"
        case .apple: "Apple Intelligence (on this Mac)"
        case .claude: "Claude (cloud)"
        case .gemini: "Gemini via Antigravity (cloud)"
        case .local: "Local model, Ollama (on this Mac)"
        }
    }
    var short: String { ["rules": "Rook's rules", "apple": "Apple", "claude": "Claude", "gemini": "Gemini", "local": "Ollama"][rawValue]! }

    static let claudePath = NSHomeDirectory() + "/.local/bin/claude"
    // Gemini CLI stopped serving personal (incl. AI Pro) accounts on 18 Jun 2026; Antigravity CLI replaced it.
    static let geminiPath = NSHomeDirectory() + "/.local/bin/agy"
    static let ollamaPath = "/opt/homebrew/bin/ollama"

    /// Installed on this Mac (a cloud one may still fail if you're logged out: then the rules plan).
    var isPresent: Bool {
        let fm = FileManager.default
        switch self {
        case .rules: return true
        case .apple:
            #if canImport(FoundationModels)
            if #available(macOS 26, *) { return SystemLanguageModel.default.availability == .available }
            #endif
            return false
        case .claude: return fm.isExecutableFile(atPath: Self.claudePath)
        case .gemini: return fm.isExecutableFile(atPath: Self.geminiPath)
        case .local: return fm.isExecutableFile(atPath: Self.ollamaPath)
        }
    }

    static var chosen: Brain {
        get {
            if let b = UserDefaults.standard.string(forKey: "brain").flatMap(Brain.init), b.isPresent { return b }
            return Brain.apple.isPresent ? .apple : .rules
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "brain") }
    }

    /// The model's answer, or nil (not installed, logged out, offline, too slow).
    func ask(_ prompt: String) async -> String? {
        switch self {
        case .rules: return nil
        case .apple:
            #if canImport(FoundationModels)
            if #available(macOS 26, *) { return try? await LanguageModelSession().respond(to: prompt).content }
            #endif
            return nil
        case .claude: return await AppDelegate.run(Self.claudePath, ["-p", prompt], timeout: 90)
        case .gemini: return await AppDelegate.run(Self.geminiPath, ["-p", prompt], timeout: 90)
        case .local: return await Self.ollama(prompt)
        }
    }

    /// Ollama's HTTP API; uses the first model you've pulled.
    static func ollama(_ prompt: String) async -> String? {
        let base = URL(string: "http://localhost:11434/api/")!
        struct Tags: Decodable { struct M: Decodable { let name: String }; let models: [M] }
        struct Answer: Decodable { let response: String }
        guard let (t, _) = try? await URLSession.shared.data(from: base.appendingPathComponent("tags")),
              let model = (try? JSONDecoder().decode(Tags.self, from: t))?.models.first?.name else { return nil }
        var req = URLRequest(url: base.appendingPathComponent("generate"), timeoutInterval: 120)
        req.httpMethod = "POST"
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["model": model, "prompt": prompt, "stream": false])
        guard let (d, _) = try? await URLSession.shared.data(for: req) else { return nil }
        return (try? JSONDecoder().decode(Answer.self, from: d))?.response
    }
}

/// Today's draft, kept so reopening the dock doesn't ask the model again.
struct PlanDraft: Codable {
    let day: String, by: String
    var picks: [Planner.Pick]
    var dismissed = false
    var options: [Planner.Option]? = nil   // what Swap can offer; nil in drafts saved before Swap existed
}

extension AppDelegate {
    var dailyURL: URL { Vault.dailyNote(vault: vault, date: Date()) }

    var draftFile: String { model.draftWeek ? "week-draft.json" : "plan-draft.json" }

    /// The Monday after today.
    var nextMonday: Date {
        Calendar.current.nextDate(after: Date(), matching: DateComponents(weekday: 2), matchingPolicy: .nextTime)!
    }

    /// Sunday (or asked from the menu), the hub's mission isn't for next week yet, and you didn't say Not now to it.
    func weekDue() -> Bool {
        if weekWanted { return true }
        guard Calendar.current.component(.weekday, from: Date()) == 1 else { return false }
        let hub = (try? String(contentsOf: vault.appendingPathComponent(Vault.todayFile), encoding: .utf8)) ?? ""
        if hub.contains("from " + Planner.weekLabel(nextMonday)) { return false }
        let d: PlanDraft? = load("week-draft.json")
        return !(d?.day == "week-" + Self.dayKey(nextMonday) && d?.dismissed == true)
    }

    /// Sunday: next week's mission. Otherwise, when your daily note has no open quests yet: today's route
    /// (once a day, unless you said Not now).
    func offerPlan() {
        let week = weekDue()
        let day = week ? "week-" + Self.dayKey(nextMonday) : Self.dayKey(Date())
        guard model.report == nil, week || !model.today.quests.contains(where: { $0.file == dailyURL }),
              FileManager.default.fileExists(atPath: vault.path) else { model.draft = nil; return }
        model.draftWeek = week
        if let d: PlanDraft = load(draftFile), d.day == day {
            model.draft = d.dismissed ? nil : d.picks
            model.draftBy = d.by
            return
        }
        guard !model.planning else { return }
        model.planning = true
        model.draft = nil
        let brain = Brain.chosen, vault = vault, habits = habits, file = draftFile, monday = nextMonday
        Task.detached {
            let plan = week ? Planner.week(vault: vault, monday: monday) : Planner.day(vault: vault, date: Date(), estimate: { habits.estimate(AppDelegate.topicKey($0)) })
            guard !plan.options.isEmpty else {
                await MainActor.run { self.model.planning = false }
                return
            }
            // A week already planned in Rook's Route is given as it is: no model, no reshuffle.
            if week, plan.options.allSatisfy({ $0.source == Planner.routeName }) {
                let picks = plan.options.map { Planner.Pick(title: $0.title, minutes: $0.minutes, source: $0.source, why: "planned in your route") }
                await MainActor.run {
                    self.model.planning = false
                    self.save(PlanDraft(day: day, by: "your 3-week route", picks: picks, options: plan.options), file)
                    guard self.model.cardOpen, self.model.report == nil, self.model.draftWeek == week else { return }
                    self.model.draft = picks
                    self.model.draftBy = "your 3-week route"
                    self.fitCard()
                    self.placeCard()
                }
                return
            }
            let prompt = week ? Planner.weekPrompt(plan) : Planner.prompt(plan)
            let reply = await brain.ask(prompt)
            let parsed = Planner.checked(reply.flatMap { week ? Planner.parseWeek($0, options: plan.options) : Planner.parse($0, options: plan.options) }, plan)
            if ProcessInfo.processInfo.environment["QUESTLINE_DEBUG"] == "1" { NSLog("%@", "PROMPT:\n\(prompt)\nREPLY:\n\(reply ?? "nil")") }
            let picks = parsed ?? Planner.fallback(plan, max: week ? 5 : 3)
            let by = parsed != nil ? brain.short : brain == .rules ? Brain.rules.short : "Rook's rules (\(brain.short) \(reply == nil ? "didn't answer" : "answer was off"))"
            await MainActor.run {
                self.model.planning = false
                self.save(PlanDraft(day: day, by: by, picks: picks, options: plan.options), file)
                guard self.model.cardOpen, self.model.report == nil, self.model.draftWeek == week else { return }
                self.model.draft = picks
                self.model.draftBy = by
                self.fitCard()
                self.placeCard()
            }
        }
    }

    /// Take it: the plan goes into today's daily note (made from your Obsidian template if it doesn't exist yet).
    func takePlan() {
        guard let picks = model.draft else { return }
        if model.draftWeek { return takeWeek(picks) }
        let url = dailyURL
        let existing = try? String(contentsOf: url, encoding: .utf8)
        let base = existing ?? Planner.fromTemplate(template() ?? "# {{date:dddd, D MMM YYYY}}\n\n## 🎯 Today's 3\n", date: Date())
        let text = Planner.fill(base, with: picks) ?? base + "\n## 🎯 Today's 3\n" + picks.map(Planner.line).joined(separator: "\n") + "\n"
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            return speak("I couldn't write your note: \(error.localizedDescription)")
        }
        if var d: PlanDraft = load(draftFile) { d.dismissed = true; save(d, draftFile) }   // taken: never offered again today
        model.draft = nil
        model.today = readToday()
        model.say = "It's in your note. Start with the first."
        refreshLinks()
        writeNow()
    }

    /// Next week's mission goes into 🏠 TODAY: done items stay ticked, open ones are replaced.
    func takeWeek(_ picks: [Planner.Pick]) {
        let url = vault.appendingPathComponent(Vault.todayFile)
        guard let hub = try? String(contentsOf: url, encoding: .utf8),
              let text = Planner.newMission(hub, with: picks, starting: nextMonday) else {
            return speak("I can't find THIS WEEK'S MISSION in your TODAY note.")
        }
        do { try text.write(to: url, atomically: true, encoding: .utf8) } catch {
            return speak("I couldn't write your note: \(error.localizedDescription)")
        }
        if var d: PlanDraft = load("week-draft.json") { d.dismissed = true; save(d, "week-draft.json") }
        weekWanted = false
        model.draft = nil
        model.today = readToday()
        model.say = "Next week is set. It's in your TODAY note."
        refreshLinks()
        writeNow()
        fitCard()
    }

    func swapPick(_ i: Int) {
        guard var d: PlanDraft = load(draftFile), let picks = model.draft else { return }
        // Drafts saved before Swap existed have no options: read them from the vault now.
        let options = d.options ?? (model.draftWeek ? Planner.week(vault: vault, monday: nextMonday)
            : Planner.day(vault: vault, date: Date(), estimate: { self.habits.estimate(Self.topicKey($0)) })).options
        d.options = options
        guard let swapped = Planner.swap(picks, at: i, options: options) else {
            model.say = "Nothing else in your notes to swap in."   // the card is open, so say it there, not in a bubble
            return fitCard()
        }
        model.say = "Swapped in: \(swapped[i].title)"
        d.picks = swapped
        save(d, draftFile)
        model.draft = swapped
        fitCard()
    }

    /// The task on the card (from today's note) becomes the best unused option; the note line is rewritten.
    func swapQuest() {
        guard let q = model.today.quests.first, q.file == dailyURL else { return }
        let vault = vault, habits = habits
        Task.detached {
            let day = Planner.day(vault: vault, date: Date(), estimate: { habits.estimate(AppDelegate.topicKey($0)) })
            let note = (try? String(contentsOf: q.file, encoding: .utf8)) ?? ""
            let pick = Planner.replacement(day, note: note)
            let indent = String(q.line.prefix { $0 == " " || $0 == "\t" })
            let ok = pick.map { (try? Vault.replace(q, with: indent + Planner.line($0))) == true } ?? false
            await MainActor.run {
                self.model.today = self.readToday()
                self.model.say = pick == nil ? "That's all your notes have for today." : ok ? "Swapped. \(pick!.why)" : "That line changed in the note. I left it alone."
                self.refreshLinks()
                self.fitCard()
            }
        }
    }

    func dismissPlan() {
        if var d: PlanDraft = load(draftFile) { d.dismissed = true; save(d, draftFile) }
        weekWanted = false
        model.draft = nil
        close()
    }

    /// Your Obsidian daily-note template, if you set one.
    func template() -> String? {
        struct Settings: Decodable { let template: String? }
        guard let data = try? Data(contentsOf: vault.appendingPathComponent(".obsidian/daily-notes.json")),
              let path = (try? JSONDecoder().decode(Settings.self, from: data))?.template, !path.isEmpty else { return nil }
        return try? String(contentsOf: vault.appendingPathComponent(path + ".md"), encoding: .utf8)
    }

    // MARK: menu

    func brainMenu() -> NSMenuItem {
        let item = NSMenuItem(title: "Plans made by", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for b in Brain.allCases where b.isPresent {
            let i = sub.addItem(withTitle: b.name, action: #selector(pickBrain(_:)), keyEquivalent: "")
            i.target = self
            i.representedObject = b.rawValue
            i.state = Brain.chosen == b ? .on : .off
        }
        sub.addItem(.separator())
        sub.addItem(withTitle: "Plan today again", action: #selector(replan), keyEquivalent: "").target = self
        sub.addItem(withTitle: "Plan next week", action: #selector(planWeek), keyEquivalent: "").target = self
        item.submenu = sub
        return item
    }

    @objc func pickBrain(_ sender: NSMenuItem) {
        guard let b = (sender.representedObject as? String).flatMap(Brain.init) else { return }
        Brain.chosen = b
        speak(b == .rules ? "Just me, then." : "\(b.short) plans from now on.")
    }

    /// Throws away today's draft (not your note) and asks again.
    /// Throws away the week draft (not your note) and plans next week now, whatever the day.
    @objc func planWeek() {
        try? FileManager.default.removeItem(at: file("week-draft.json"))
        weekWanted = true
        if !model.cardOpen { toggleCard() } else { offerPlan() }
    }

    @objc func replan() {
        try? FileManager.default.removeItem(at: file("plan-draft.json"))
        if !model.cardOpen { toggleCard() } else { offerPlan() }
    }
}
