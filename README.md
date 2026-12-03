# Questline

Rook, a crow messenger, waits tucked into the right edge of your screen and hands you the one next move from your Obsidian vault.

Only a thin crimson line shows on the edge. Move the mouse onto it (or click it) and his tab slides out; it tucks back
2 s after you leave, unless his message or a speech bubble is open. Click Rook for the message.

```bash
scripts/make-app.sh                          # builds Questline.app into ~/Applications and opens it
swift run Questline                          # or run from source; uses ~/THE VAULT
QUESTLINE_VAULT=/path/to/vault swift run Questline
swift test                                   # all logic is in QuestlineCore and tested
```

Quests come from today's daily note (`📓 Daily/YYYY-MM-DD.md`, section "Today's 3"), then the weekly mission in `🏠 TODAY.md`.
**Done** ticks that exact checkbox in the note and nothing else. See PLAN.md and BUGS.md.

Right-click Rook for **Show message**, **End the day…**, **Cabinet…**, **Open at login** (off until you turn it on) and **Quit**. Only one Rook runs at a time.

**Gifts and letters:** finishing quests earns gifts (the last one of the day always does); Sunday from 7 pm he brings a
sealed letter about your week. Both live in Rook's Cabinet (`gifts.json`). `questline://start` (Nova's "start it") sends
him flying into the notch while the quest's links open.

Each quest about DSA, Swift, Nova's code or CS core gets 2–3 links to study from (`Sources/QuestlineCore/Study.swift`).
They're checked in the background at most once a day (on launch and when you open a message) (cache: `~/Library/Application Support/Questline/links.json`);
dead ones are hidden, and links open in Zen. DSA quests lead with your next problem, read from
`⚔️ DSA Training Log.md` (first ⬜ problem in the first topic of your **Gaps → do next** row).

For testing: `QUESTLINE_SUPPORT=/some/folder` keeps all of Rook's files there instead of Application Support (use it with a
vault copy, so tests never touch your real logs or gifts); `QUESTLINE_GIFT=1` makes every Done earn a gift (within the daily
budget); `-showCabinet YES`, `-showLetter YES`, `-handOff YES` open those on launch. `QUESTLINE_CHATTY=1` lets him talk at once; `--args -showCard YES` (or `-showCard YES` after `swift run Questline`) opens the message on launch.

**End of the day:** after 9 pm he offers a report once (or right-click → End the day…): what you ticked through him,
what's left, and tomorrow's first move. **Save to note** writes it as a `## 🌙 Rook's report` section at the end of
today's daily note (replacing an earlier one); it never creates a note. The log of what you ticked is kept for 30 days in
`~/Library/Application Support/Questline/done-log.json`. `--args -showReport YES` opens it on launch.
