# Questline

Rook, a crow messenger, lives on your Mac's windows and hands you the one next move from your Obsidian vault.

```bash
swift run Questline                          # uses ~/THE VAULT
QUESTLINE_VAULT=/path/to/vault swift run Questline
swift test                                   # all logic is in QuestlineCore and tested
```

Quests come from today's daily note (`📓 Daily/YYYY-MM-DD.md`, section "Today's 3"), then the weekly mission in `🏠 TODAY.md`.
**Done** ticks that exact checkbox in the note and nothing else. See PLAN.md and BUGS.md.
