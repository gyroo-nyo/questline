# Bugs

Rule: a known open bug blocks new features. Every fix gets a test first when the logic is in QuestlineCore.

## Open
_None._

## Fixed
1. **One click on Done ticked two quests; some clicks on Rook/card did nothing** (2026-11-27).
   Borderless panels can't become key, so SwiftUI handled first clicks unreliably.
   Fix: `Panel.canBecomeKey = true` + `ClickHost.acceptsFirstMouse`, and Done ignores a second press within 0.5 s.
   Checked by clicking the live app 6× open/close, single Done (1 tick), fast double Done (1 tick).
2. **Quest titles kept a hidden `\r` from Windows line endings** (2026-11-27).
   Test: `keepsWindowsLineEndings`.
3. **After one click on the card, your typing in other apps went to the card; Return pressed Done** (2026-11-27).
   A clicked non-activating panel became the key window while your app stayed in front, so keystrokes
   (and Return, Done's shortcut) went to Rook: one test ticked 3 extra quests on a vault copy.
   Fix: `becomesKeyOnlyIfNeeded` (the panels never take the keyboard; there are no text fields) and no Return
   shortcut on Done / Save to note. Checked live: one Done click = 1 tick, a Return afterwards = 0 ticks.

## Known limits (not bugs)
- Hover effects on link rows and the seal's × were not checked live.
- The report counts quests ticked through Rook, not ones you tick in Obsidian yourself.
- Right-click menu, clicking a study link and Save to note were not clicked in testing (the test tools can't click a Dock-less app); check them by hand.
- He lives on the menu-bar screen only. With a second display to the right of it, the tucked tab's hidden part
  sits on that display's left edge.
- Gifts are shown on the dock, not dropped on your window: the visit overlay never takes a click, so "click to keep it"
  can't work there. Every gift goes straight into the Cabinet.
- The Sunday letter is offered once per app run by a bubble; until 5 am Monday it is also in the right-click menu (Sunday letter…). It is written when you open it.
- Not clicked in testing: the Cabinet's gift and letter rows, the footer gift slot, Done → gift from a click (tested through
  the phone page's Done instead), the window-closed drop (logic tested in VisitTests, not seen live).
- During a visit his look reacts to your cursor up to 0.25 s late (it rides the 4×/s window check), and the look is
  the baked head snap: he doesn't aim at the cursor's side.
