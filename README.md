# SecondOpinion

**SecondOpinion is a coach for World of Warcraft: Forever** (client 1.60.x). It records your fights and your character, shows what to fix first (with the evidence), and writes a report for **your own AI** (Claude, ChatGPT, Gemini, Copilot or any other) to coach you from. It keeps the last 30 days for each character, so you and your AI can see what's getting better.

Nothing is sent anywhere. Everything stays on your computer until you decide to give it to an AI.

## Quick start (2 minutes)

1. Install it and **start the game**. After an update that says "restart once", quit and start again: a /reload isn't enough.
2. Play normally. SecondOpinion records every fight by itself.
3. Click the **spyglass by the minimap** (or type `/so`) to see how you're doing.
4. Press **Ask my AI**, then **Save the file**. Your UI reloads and chat says "report saved".
5. Give the report to your AI (see below) and ask it to coach you.

## The window

- **Your plan** (if your AI wrote you one): a checklist that ticks itself off as you do things.
- **Results**: your AI's read (how you're doing, what to change first, what changed since last time, what to try next) beside SecondOpinion's own numbers: your plan's progress, "did it help?" verdicts and your last 30 days as two small charts. It opens by itself after a reload or login when your AI has written something new.
- **Fix first, Worth doing, Going well**: each finding says what was seen (with numbers) and what to do.
- **Your fights**: a timeline of your casts (red = nothing cast), damage by spell, the last hits before a death, and your best fight against the same enemy underneath.
- **Your character**: talents against researched Forever builds, gear, action bars and macros, crafted upgrades your own characters can make, experiments, your last 7 and 30 days, and leveling pace (with SessionRecap).
- At the top, pick the period: **Since check-in**, **This session** or **Last 20** fights.

## Give the report to your AI

Each character has its own report file:

`World of Warcraft\_forever_\WTF\Account\(your account)\(a numbered folder)\(First-Last)\SavedVariables\SecondOpinion.lua`

The game writes it when you press **Save the file**, /reload or log out. Can't find it? Search your World of Warcraft folder for `SecondOpinion.lua` and pick the one inside the folder named after your character (the other one only holds settings).

### 1. An AI app that can read files on your computer (easiest)

For example the Claude desktop app, or any assistant with access to your files. Say:

> *"Read (paste the file's path) and coach me. It's a SecondOpinion report for WoW Forever: follow the instructions in it."*

### 2. A web or phone chat (ChatGPT, Claude, Gemini, Copilot...)

Upload or attach the `SecondOpinion.lua` file and say *"This is my SecondOpinion report for WoW Forever. Follow the instructions in it and coach me."*

### 3. Copy and paste

In **Ask my AI**, press **Select all**, copy (Ctrl+C) and paste it into any AI chat.

### Good questions to ask next

- *"What are the 3 things I should change first?"*
- *"Is my talent build right for leveling? What should I take next?"*
- *"Write me a one-button rotation macro for my class."*
- *"Why do I keep dying, and to what?"*
- *"Compare this week with last week. Did my changes help?"*
- *"Which crafted gear from my own characters should I make first?"*

The report tells the AI it's WoW Forever (not Classic or retail), and which numbers the game hides, so it doesn't guess.

## Get a plan back into the game

If your AI can write files, ask: *"Write me a SecondOpinion plan file."* The report explains the format to it. It makes a small folder `Interface\AddOns\SecondOpinionPlan` with your 3-7 steps. Restart the game the first time; later changes only need a /reload.

The plan shows at the top of the window. It ticks itself off when you take a talent, put a spell on a bar, wear better gear or reach a level. A macro in the plan is made with one press. Steps the game can't see, you tick yourself.

Ask for *"a plan with your read"* and your AI also writes its verdict, top 3 and what to try next. After your next /reload or login, SecondOpinion opens it on the **Results** page.

<details>
<summary>The plan file format (for AIs and tinkerers)</summary>

`SecondOpinionPlan.toc`:

```
## Interface: 16001
## Title: SecondOpinion Plan
## Dependencies: SecondOpinion
Plan.lua
```

`Plan.lua`:

```lua
SecondOpinionPlan = SecondOpinionPlan or {}
SecondOpinionPlan["First-Last"] = {
    written = "2026-12-07", by = "Claude", summary = "Tighter rotation, fewer deaths",
    read = {
        verdict = "Good start: talents are right, gear and idle time hold you back.",
        top = { { text = "Fill your head slot", why = "Empty at level 15" }, { text = "Fight more, wait less", why = "4% of your time was fighting" } },
        since = "You took Improved Judgement: damage up 6%.",
        good = "One death in 60 fights.",
        next = "Pull the next enemy while you finish this one.",
    },
    items = {
        { text = "Take Benediction 5/5", why = "Cheaper spells", talent = "Benediction", rank = 5 },
        { text = "Put Consecration on a bar", why = "For groups of enemies", spell = "Consecration" },
        { text = "Make the Opener macro", why = "One button to start", macro = "Opener", body = "/cast Judgement\n/startattack" },
        { text = "Wear a weapon of item level 20+", why = "Your sword is old", slot = "Main hand", itemLevel = 20 },
        { text = "Reach level 30", why = "Dual spec later", level = 30 },
        { text = "Open with Judgement", why = "Faster starts", experiment = "Judgement opener" },
        { text = "Read the Deadmines guide", why = "Your next dungeon" },
    },
}
```

The auto-ticks are: `talent` with `rank`, `spell` (on a bar or in a macro on a bar), `macro` with `body` (name up to 16 letters, body up to 255), `slot` with `itemLevel`, `level`, and `experiment` (compares the 15 fights after it with the 20 before). Items with none of these are ticked by hand. `read` is optional: `verdict`, `top` (up to 3, each `text` and `why`, or plain words), `since`, `good` and `next`, all shown on the Results page.

</details>

## Get better over time: the routine

1. **Play** a session.
2. **Ask my AI** and pick one or two things to change.
3. Change them, then press **Check in now**. Pressed by mistake? Press it again within a minute to undo.
4. Play at least 15 fights. SecondOpinion compares them with the 20 before and tells you if it helped (**Your character, Experiments**). Talent changes are compared by themselves too.
5. Repeat. Your AI sees the last 30 days, so it can tell you what's working.

Extra help along the way: when you target an enemy that killed you before, a line in chat says how and what to do (turn it off in Options). On the first login of a week, chat sums up last week.

## Controller and handheld

- The D-pad moves through the window and A presses.
- **B goes back**: it closes Ask my AI or Options first.
- **Y** is Ask my AI. On the Ask page, Y is Save the file.
- To open the window or Ask my AI from a controller button, assign one in Options, Key Bindings, AddOns.
- Options, **Bigger window** makes everything easier to read on a small screen.

## Commands

| Command | What it does |
|---|---|
| `/so` | Open the window |
| `/so ask` | Ask my AI |
| `/so checkin` | Start a new check-in |
| `/so results` | Your AI's read and your progress |
| `/so button` | Show or hide the minimap button |
| `/so clear` | Forget this character's fights |
| `/so errors` | Errors SecondOpinion noted, for a bug report |
| `/so logtest` | Check whether the game lets addons write to its own log files |

## Works well with

**[TalentMate](https://www.curseforge.com/wow/addons/talentmate)** (the talent builds it checks against), **[SessionRecap](https://www.curseforge.com/wow/addons/sessionrecap)** (leveling pace) and **[AltGlance](https://www.curseforge.com/wow/addons/altglance)** (your characters' professions, for crafted upgrades). All optional.

## Troubleshooting

- **"The report file wasn't saved"**: quit the game and start it again once, then press Save the file again.
- **My AI says it can't open files**: upload the file instead, or copy and paste from the window.
- **Some numbers are missing**: WoW Forever hides some combat data from addons (buffs and health during a fight, the damage meter until just after it). The report lists what it couldn't read instead of guessing.
- **Found a bug?** Type `/so errors` and paste what it shows in a [GitHub issue](https://github.com/bizzal70/SecondOpinion/issues) or a CurseForge comment.

## More from this author

Other small addons for World of Warcraft: Forever, all free:

- **[Bizzal's Forever Toolkit](https://www.curseforge.com/wow/addons/bizzals-forever-toolkit)** installs all of these at once with the CurseForge app, and shows in one window which you have, what each adds to the others, and when one needs updating.
- **[MailMate Forever](https://www.curseforge.com/wow/addons/mailmate-forever)** gives you a clean mail window: take everything in a press, and send to your own characters in a press.
- **[BagMate](https://www.curseforge.com/wow/addons/bagmate)** gives you a clean bank window and clean bags: move things in a press, put materials in all at once, and see what each of your characters keeps.
- **[GatherLog](https://www.curseforge.com/wow/addons/gatherlog)** remembers ore, herbs, fishing pools, skinning spots, chests and rares across all your characters, and guides you back to the best spots.
- **[MouseTip](https://www.curseforge.com/wow/addons/mousetip)** shows tooltips at your mouse cursor.
- **[RangeShade](https://www.curseforge.com/wow/addons/rangeshade)** shades action buttons red when your target is out of range.
- **[JunkMate](https://www.curseforge.com/wow/addons/junkmate)** sells junk and repairs at vendors, makes room for loot when your bags are full, and tidies your bank.
- **[AltGlance](https://www.curseforge.com/wow/addons/altglance)** shows all your characters at a glance: level, gold, rested and where you left them.
- **[SwiftQuest](https://www.curseforge.com/wow/addons/swiftquest)** accepts quests and hands them in as soon as you talk to the quest giver, without ever choosing a reward for you.
- **[SessionRecap](https://www.curseforge.com/wow/addons/sessionrecap)** keeps a running tally of your play session: gold, experience per hour, quests, gathering and loot.
- **[MacroKit](https://www.curseforge.com/wow/addons/macrokit)** adds ready-made macros for your class and spec, for all nine classes, and never overwrites your own.
- **[ZoomPad](https://www.curseforge.com/wow/addons/zoompad)** puts big + and - buttons on screen that zoom the camera, made for the Steam Deck touchscreen.
- **[GamepadMacros](https://www.curseforge.com/wow/addons/gamepadmacros)** adds ready-made macros for controller and Steam Deck players: heal yourself, use a quest item, save and wear gear, leave a group, emotes.
- **[FDR - Flight Data Recorder](https://www.curseforge.com/wow/addons/fdr-flight-data-recorder)** times every flight-master flight and counts your next one down to landing.
- **[AuctionMate](https://www.curseforge.com/wow/addons/auctionmate)** prices what you sell at the auction house just under the lowest listing, and warns before you post far too low.
- **[TalentMate](https://www.curseforge.com/wow/addons/talentmate)** picks a leveling talent build for your class and the tree you want, from Forever community guides, and says which talent to take with each new point, and why.
- **[CooldownMate](https://www.curseforge.com/wow/addons/cooldownmate)** shows only your abilities on cooldown, in one bar you can drag anywhere, with a countdown. It works with macros and in fights.
