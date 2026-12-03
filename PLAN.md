# Questline (working name)

Your days, run like an RPG. A guide character who knows your plan tells you
the one next thing to do, keeps it fun, and gets smarter about you over time.
Nova, in the notch, is the guide's hands: it shows the objective and opens the stuff.

**The problem:** big plans (Swift, LeetCode, internships, Student Challenge), but at
the desk it's "what do I even do now?" and then the game or Zen wins.

**The rule:** open it, see one next move, start in under 10 seconds.
**The promise (owner, 2026-11-26):** "the only thing I have to do is study." Rook plans,
finds the material, and Nova opens it. Not an average app: Rook lives on the screen.

---

## The two characters

**The guide (new):** the brain. Plans your day, hands out quests, talks.
Short, dry, a bit of sass. Never a motivational poster. Respects rest; only calls
you out when you're dodging something.

**Chosen: Rook** (2026-11-27), a black crow messenger in a night-blue coat and low hat, one glowing eye,
a satchel with one red-sealed message. Mysterious, few words, argues once then lets you decide.
Art: Gemini concept sheet, cut out per pose (design/rook-art). Sheet: design/rook-sheet.html.
Sample: "Third video. I counted." (Kaze the fox was the first pick, replaced.)

**Rook lives on your Mac** (3D crow, SceneKit, every move baked in Blender: design/rook-art/v2):
- tucked into the right screen edge as a thin crimson line; hover or click and his tab slides out
- now and then he glides over to the window you're in, lands on its top edge, looks around and leaves; comes close with
  the cursor and he looks at you. Drag the window and he takes off; close it and he drops, flutters, catches himself
- gone in full screen and quiet while you game; clicks pass through everything but his tab
- Done: the red seal stamps, a few of his feathers drift down, and sometimes he brings a gift (see the Cabinet below)

**Nova (existing):** the hands. Lives in the notch, never plans.

## How Nova plugs in

1. **Objective in the notch:** Nova shows the current quest as one line ("▶ Closures · 40 min").
2. **"Hey Nova, what's next?":** Nova answers with the guide's pick, credited to the guide.
3. **"Start it":** Nova opens everything for the quest (Xcode with the Swift lesson,
   the LeetCode problem in Zen, the right note) and starts the timer.
4. **Activity signals:** Nova already knows when you're gaming or watching (game mode,
   movie mode). It tells Questline, so the end-of-day recap is true without you typing.
5. **Banter, now and then:** the guide says something, Nova reacts with a face. Rare,
   so it stays funny.

Link between the two: one shared file, `~/Library/Application Support/Questline/now.json`
(current quest, next quest, guide line), plus a `questline://` link to start, finish or
skip a quest. No server needed.

## What it does

- **Day in slots:** morning, college, evening, night. Each slot gets 1–3 quests.
- **Main quests** are your big goals (internships, Student Challenge on 28 Feb, Swift).
  **Side quests** are the small stuff.
- **Stats from proof, not checkboxes:** Swift XP from git commits, DSA XP from LeetCode
  solves, Focus XP from real time in Xcode. You can't fake it, so it means something.
- **End-of-day screen:** what you did, XP gained, tomorrow's first move.
  Also written into your Obsidian daily note.
- **Learns you:** how long things really take you, and when you actually focus.
  Plans fix themselves after a couple of weeks.

## Rook finds the study material

Every quest comes with the 2–3 best things to study from, already picked:
- Swift Day 7, closures: the exact Hacking with Swift page, the Swift book section,
  one short video, and the Playground exercise.
- LeetCode graphs: one problem matched to your level, plus the one explainer worth reading.
- Picks come from a trusted list first (Apple docs, Swift book, Hacking with Swift,
  NeetCode, Striver's sheet, CS50...), then a web search when the list has nothing.
- Every link is checked before you see it (opens, not a paywall, not a 3-hour video
  for a 40-minute quest). Links you liked get picked more; ones you skipped, less.
- Nova's "start it" opens them in Zen.

## Bug-free, for real

- All the logic (planner, vault reading, XP, link checking) lives in a Swift package
  with tests. A change isn't done until the tests pass.
- CI on GitHub runs the tests on every push.
- Before calling anything done, Claude runs the app and looks at it (screenshots of
  Rook on screen), not only the tests.
- Every bug found gets a test first, then the fix, so it can't come back.
- One `BUGS.md` list. Nothing new gets built while a known bug is open.

## Where the AI is

- **Planner:** plain code picks the quests (deadlines, goals, time left, energy).
  This is reliable and testable, and it doesn't make things up.
- **Learning:** a small model that predicts how long each kind of quest takes *you*
  and your best focus hours, from your own history. This is the real ML part.
- **Study links:** Claude (your subscription, run in the background) searches and
  ranks material for each quest; results are cached so the same quest doesn't search twice.
- **The voice:** an LLM writes the guide's lines. Apple's on-device model is the
  default (free, offline; Nova already uses it). A weekly "plan review" can use Claude
  for the bigger thinking.

## Where it runs

- **Mac first:** a window plus the objective in the menu bar; Nova shows it in the notch.
- **Phone (later):** a small page the Mac serves on home Wi-Fi with today's quests,
  a done button, and the end-of-day screen.
- Private: everything stays on your Mac. $0.

## Phases (smallest useful version first)

0. ~~Draw the guide.~~ Done: Rook (concept art). Walk-cycle frames still to make.
1. **Rook on screen + today.** DONE 2026-11-27: Rook tucked into the right screen edge (slides out on hover/click;
   he stood on the front window until 2026-11-27, moved off it because it got in the way), facing you, talks on his own, card with
   Done/Skip/Later from the vault, Questline.app with Quit / Open at login on right-click, end-of-day report
   (offered once after 9 pm, or right-click → End the day…; Save to note writes it into the daily note).
   Original: Kaze walks along the top of your front window and naps on
   the Dock. Reads your vault (TODAY, the plan, the daily note), builds today's quests,
   click him for the one next move. Done / Skip / Later. End-of-day screen.
2. **Study links.** Every quest gets its 2–3 checked links.
   (started 2026-11-27: trusted list for DSA, Swift, Nova code and CS core; links checked once a day in the
   background, dead ones hidden, open in Zen; non-study quests get none. DSA quests lead with your next problem
   from the DSA Training Log: first open one in your first gap, e.g. Trees → Invert Binary Tree, plus NeetCode's
   walkthrough.) DONE 2026-11-30: study quests the list doesn't cover ("Learn Figma auto layout") ask Claude
   (`claude -p` + web search, in the background, once per quest, cached in ai-links.json); its answer is parsed
   strictly and link-checked; a YouTube + web search shows until then.
3. **Nova link.** DONE 2026-11-30: Rook writes now.json; Nova answers "what's next?" ("Rook says: …") and
   "start it" opens questline://start (card + every study link in Zen). questline://done, skip, card work too.
   Nova writes nova.json (gaming/watching) every 30 s; Rook stays quiet while you game and the report counts it.
   Left out: the objective always showing in the notch, and Rook × Nova banter.
4. **Proof-based XP.** DONE 2026-11-30, in the day report: commits that day in ~/Projects/* and ~/GYROO,
   LeetCode solves from the public profile (Gyr00), minutes with Xcode in front. 10 / 20 / 1 XP each.
5. **It learns you.** DONE 2026-11-30 (simple stats, no model yet): the clock starts when you open a link or
   say "start it", stops at Done; after 3 of a kind the card says "Usually ~40 min for you". Links you open
   more go first. The report names your best hour. Left out: the weekly Claude review.
6. **Phone page.** DONE 2026-11-30: right-click Rook → Phone page (off by default). Opens a QR code; the phone
   page shows the next quest with a Done button, on your Wi-Fi only, and every request needs a secret token.
7. **The companion moments.** DONE 2026-12-03 (design/companion.html):
   - feathers drift down from where he stands when you finish a quest
   - **gifts**: the last quest of the day always earns one, any other Done sometimes (once a day, at most two a day),
     rare ones for milestones (10 DSA quests, 5 in a day, 7 days you showed up). He bows and drops it into the dock's
     footer slot; everything goes in **Rook's Cabinet** (right-click → Cabinet…), 15 gifts in all
   - **the Sunday letter**: Sunday from 7 pm he offers a sealed letter: the week's numbers from the done log and proof,
     one line about you, the gifts. Break the seal to read it; it's filed in the Cabinet
   - **over to Nova**: "start it" sends him flying from his tab into the notch; the study links open as he goes in
   - a window closed under him: he drops, flutters and flies off instead of glitching out
   Left out: gifts landing on your window (the overlay can't take a click), feathers settling on window edges,
   the 40-gift set (15 now), the objective always in Nova's notch and Rook × Nova banter (Nova work), the weekly
   Claude review (the Sunday mission and letter cover it).

Left out on purpose: streaks that guilt-trip, notifications every hour, social feeds,
badges for nothing.

## Open questions

- App name: keep "Questline" or let the guide's name be the app name?
- Do you want it to plan college hours too, or only free time?
