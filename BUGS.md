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

## Known limits (not bugs)
- The report counts quests ticked through Rook, not ones you tick in Obsidian yourself.
- Right-click menu, clicking a study link and Save to note were not clicked in testing (the test tools can't click a Dock-less app); check them by hand.
- On a maximised window there's no room above it, so Rook stands just inside the top edge, over the page.
- He hides in full screen and on windows smaller than ~3× his width.
