import AppKit
import SwiftUI
import QuestlineCore

@main
@MainActor
enum QuestlineApp {
    static let delegate = AppDelegate()
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)   // no Dock icon: he lives on your windows
        app.delegate = delegate
        app.run()
    }
}

/// Borderless panels can't become key by default, so SwiftUI drops some first clicks.
/// Becoming key here does not activate the app (it's a non-activating panel).
final class Panel: NSPanel { override var canBecomeKey: Bool { true } }
final class ClickHost<V: View>: NSHostingView<V> { override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true } }

/// Shared state between the controller and the two SwiftUI views.
@MainActor
final class Model: ObservableObject {
    @Published var faceLeft = false
    /// When set, Rook is glitching out (first half) and back in (second half).
    @Published var glitchStart: Date?
    @Published var cardOpen = false
    @Published var today = Today(quests: [], dayPlan: nil)
    @Published var say = ""
    let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = Model()
    let rookSize = CGSize(width: 72, height: 75)   // profile.png is 322×336
    lazy var rookPanel = panel(size: rookSize)
    lazy var cardPanel = panel(size: CGSize(width: 280, height: 210))
    var lastWindowID: Int?
    var visible = false
    var lastDone = Date.distantPast
    let vault = URL(fileURLWithPath: ProcessInfo.processInfo.environment["QUESTLINE_VAULT"]
                    ?? NSHomeDirectory() + "/THE VAULT")

    func applicationDidFinishLaunching(_ note: Notification) {
        rookPanel.contentView = ClickHost(rootView: RookView(model: model, size: rookSize, onTap: { [weak self] in self?.toggleCard() }))
        cardPanel.contentView = ClickHost(rootView: CardView(model: model, act: { [weak self] in self?.handle($0) }))
        Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { _ in
            MainActor.assumeIsolated { self.tick() }
        }
    }

    /// Borderless, see-through, never steals focus from your app, on every Space.
    func panel(size: CGSize) -> NSPanel {
        let p = Panel(contentRect: CGRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        p.hidesOnDeactivate = false
        return p
    }

    // MARK: following the front window

    func tick() {
        guard let (id, bounds) = frontWindow() else { return hide() }
        let center = CGPoint(x: bounds.midX, y: (NSScreen.screens.first?.frame.height ?? 0) - bounds.midY)
        guard let primary = NSScreen.screens.first,
              let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) ?? NSScreen.main,
              let origin = Placement.rookOrigin(window: bounds, screen: screen.frame, visible: screen.visibleFrame,
                                                primaryHeight: primary.frame.height, rook: rookSize)
        else { return hide() }

        if !visible || id != lastWindowID {
            // New window: glitch out where he is, reappear on the new one.
            lastWindowID = id
            jump(to: origin, faceLeft: origin.x + rookSize.width / 2 > screen.frame.midX)
        } else if model.glitchStart == nil {
            rookPanel.setFrameOrigin(origin)   // same window moved: just follow it
            placeCard()
        }
    }

    func jump(to origin: CGPoint, faceLeft: Bool) {
        let wasVisible = visible
        visible = true
        if model.reduceMotion || !wasVisible {
            rookPanel.setFrameOrigin(origin); model.faceLeft = faceLeft
            rookPanel.orderFrontRegardless()
            if !model.reduceMotion { model.glitchStart = Date().addingTimeInterval(-RookView.outTime) }   // glitch in only
            DispatchQueue.main.asyncAfter(deadline: .now() + RookView.total) { self.model.glitchStart = nil }
            placeCard(); return
        }
        model.glitchStart = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + RookView.outTime) {
            self.rookPanel.setFrameOrigin(origin); self.model.faceLeft = faceLeft; self.placeCard()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + RookView.total) { self.model.glitchStart = nil }
    }

    func hide() {
        guard visible else { return }
        visible = false; lastWindowID = nil
        rookPanel.orderOut(nil); cardPanel.orderOut(nil); model.cardOpen = false
    }

    /// The frontmost app's top window. Bounds need no Screen Recording permission.
    func frontWindow() -> (Int, CGRect)? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier, pid != getpid(),
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        for w in list where (w[kCGWindowOwnerPID as String] as? pid_t) == pid && (w[kCGWindowLayer as String] as? Int) == 0 {
            if let dict = w[kCGWindowBounds as String] as! CFDictionary?, let rect = CGRect(dictionaryRepresentation: dict),
               let id = w[kCGWindowNumber as String] as? Int { return (id, rect) }
        }
        return nil
    }

    // MARK: the card

    func toggleCard() {
        if model.cardOpen { return close() }
        model.today = Vault.today(vault: vault, date: Date())   // re-read every time: you may have edited the note
        model.say = model.today.quests.isEmpty ? "Nothing left on the list." : "Message for you."
        if !FileManager.default.fileExists(atPath: vault.path) { model.say = "I can't find your vault at \(vault.path)." }
        model.cardOpen = true
        placeCard()
        cardPanel.orderFrontRegardless()
    }

    func close() { model.cardOpen = false; cardPanel.orderOut(nil) }

    func handle(_ action: CardView.Action) {
        switch action {
        case .later:
            close()
        case .skip:
            guard !model.today.quests.isEmpty else { return }
            model.today.quests.append(model.today.quests.removeFirst())
            model.say = "Your call."
        case .done:
            // A fast double-click must not tick the next quest too (BUGS.md #1).
            guard Date().timeIntervalSince(lastDone) > 0.5, let q = model.today.quests.first else { return }
            lastDone = Date()
            do {
                if try Vault.markDone(q) {
                    model.today = Vault.today(vault: vault, date: Date())
                    model.say = model.today.quests.isEmpty ? "That's the list. Noted." : "Noted. Next."
                } else {
                    model.say = "That line changed in the note. I left it alone."
                    model.today = Vault.today(vault: vault, date: Date())
                }
            } catch {
                model.say = "Couldn't write the note: \(error.localizedDescription)"
            }
        }
    }

    func placeCard() {
        guard model.cardOpen, let screen = rookPanel.screen ?? NSScreen.main else { return }
        let r = rookPanel.frame, size = cardPanel.frame.size, v = screen.visibleFrame
        var x = r.maxX + 4
        if x + size.width > v.maxX { x = r.minX - size.width - 4 }
        let y = min(max(r.maxY - size.height, v.minY), v.maxY - size.height)
        cardPanel.setFrameOrigin(CGPoint(x: max(x, v.minX), y: y))
    }
}
