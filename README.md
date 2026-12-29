# SecondOpinion

**SecondOpinion is a coach for World of Warcraft: Forever** (client 1.60.x). It watches your fights and your character, tells you what to fix first (with the numbers to back it up), and writes a report for **your own AI** (ChatGPT, Claude, Gemini, Copilot or any other). Paste the AI's answer back in, and the game shows its advice as a checklist that ticks itself off as you play.

Nothing is sent anywhere. Everything stays on your computer until you choose to give it to an AI.

## How it works: the loop

1. **Play.** SecondOpinion records every fight by itself. You don't press anything.
2. **Ask my AI.** Copy your report into any AI chat.
3. **Paste the answer back.** The AI's read shows on the **Results** page and its steps become your plan.
4. **Change something, and tell SecondOpinion.** Press **I changed something**. After 15 fights it tells you whether it helped.

Then repeat. Your AI sees your last 30 days each time, so it can tell you what's working.

## Your first 5 minutes

1. Install it and **start the game**. (After an update that adds files, quit and start again once: a /reload isn't enough.)
2. Fight a few enemies.
3. Click the **spyglass by the minimap**, or type `/so`. With fewer than 3 fights, the window shows a short "Getting started" guide. After that it shows what to fix first.
4. **No AI? No problem.** Pick **Get a plan from SecondOpinion** in the list (or type `/so plan`). You get up to 5 steps from your last 20 fights (talents to take, gear to wear, a spell to put on a bar, habits it watches for 15 fights), each with why. They tick themselves as you play, with a line in chat when one does.

## Talk to your AI (any AI chat works)

1. Press **Ask my AI** at the bottom of the window (`/so ask`; **Y** on a controller).
2. Press **Copy**, then **Ctrl+C**. On a phone or a free chat that cuts long messages, press **Short version** first: about 5 KB with the same facts in summary.
3. Open your AI's chat in a browser or app, paste (**Ctrl+V**) and send. What to ask is already at the top of what you copied: there's nothing to type.
4. When the AI answers, copy **its whole answer**.
5. Back in the game, press **Paste my AI's answer** (on the Ask page or Results page, or `/so paste`). Click in the box, press **Ctrl+V** and press **Use this plan**.

That's it. The Results page now shows your AI's read beside SecondOpinion's own numbers, and the plan sits at the top of the window.

**Past plans.** When a new plan replaces one, SecondOpinion keeps the old one with which steps got done and how your fights went since it arrived (the newest 5; **Past plans** under Your character). The next report gives your AI the last 3, so it can see what worked instead of guessing.

**What gets read.** Only the block at the end of the answer that starts `SO-PLAN` and ends `END`. It's read as plain text: nothing in it can run as code. If the AI left it out, ask: *"Please add the SO-PLAN block from the report's 'How to answer' section."* If a step names a talent or spell SecondOpinion doesn't know, it says so and suggests the closest name.

**Prefer a file?** Press **Other ways**, then **Save (reloads)** on the Ask page, and **Reload now** on the card. The UI reloads and chat says "report saved". The report is then in:

`World of Warcraft\_forever_\WTF\Account\(your account)\(a numbered folder)\(First-Last)\SavedVariables\SecondOpinion.lua`

Upload that file to a web chat, or give its path to an AI app that can read files on your computer. (Search for `SecondOpinion.lua` and pick the one inside the folder named after your character: the other one only holds settings.) An AI that can write files can also save the plan straight into the game; see the format section at the end.

### Good things to ask

- *"What are the 3 things I should change first?"*
- *"Is my talent build right for leveling? What should I take next?"*
- *"Write me a one-button rotation macro for my class."*
- *"Why do I keep dying, and to what?"*
- *"Compare this week with last week. Did my changes help?"*
- *"Which crafted gear from my own characters should I make first?"*

The report tells the AI that this is WoW Forever (not Classic or retail) and which numbers the game hides, so it doesn't guess.

## Did it help? "I changed something"

Whenever you change something (a talent, a new macro, a different opener, new gear), press **I changed something** (`/so change`).

- SecondOpinion compares the **15 fights after** the press with the **20 before**, then tells you on the **Results** page and under **Your character, Experiments**: better, worse or no clear change.
- Talent changes are noticed and compared by themselves, even without the press.
- Pressed it by mistake? It turns into **Undo** for a minute.
- The window's numbers start from your last change ("Since my change"), so you see what the change did. Pick **This session** or **Last 20 fights** at the top to see more.

## Your AI picks your gear

When your plan has gear goals ("Chest, item level 18 or better"), SecondOpinion points out gear that meets them wherever you come across it:

- **At the auction house** (with [AuctionMate](https://www.curseforge.com/wow/addons/auctionmate)): your report lists the gear for sale on your realm that fits each goal, with what each item changes, its usual price and how much gold you have. Your AI picks the best for your talents and budget. Paste its answer back, and AuctionMate's Upgrades tab shows those picks first, marked **AI pick**.
- **Quest rewards:** chat tells you which reward meets your plan, so you choose the right one.
- **Loot:** a new item in your bags that meets your plan gets one chat line telling you to equip it.
- **Any item tooltip** (bags, loot, quest rewards, vendors, links in chat) says which goal the item meets, what you wear now, and what it adds for your talents.
- **Your bags** (with [BagMate](https://www.curseforge.com/wow/addons/bagmate)) group that gear first, under "For your plan".

Only gear you can wear now and that is better for your talents counts. It's never a step back: nothing with less of your main stat (Strength for a Retribution paladin) or lighter armor than you wear there (leather for a paladin in mail).

## What's in the window

- **Your plan**: the steps your AI wrote. These tick themselves off: taking a talent, putting a spell on a bar, wearing better gear in a slot, reaching a level, making a macro (one press makes it for you). Steps the game can't see (habits) are watched for 15 fights and ticked with what changed. You never tick a step yourself.
- **Results**: your AI's read (how you're doing, what to change first, what changed since last time, what to try next) beside **SecondOpinion measured**: your plan's progress, the "did it help?" answers and two small charts of your last 30 days. It opens by itself after a reload or login when there's something new, and the button says **Results (new)**.
- **Fix first, Worth doing, Going well**: SecondOpinion's own findings. Under each one is its evidence in a few words; choose it to see what was seen, with numbers, and what to do.
- **Your fights**: a timeline of your casts (red means you could have pressed something but didn't), damage by spell, the last hits before a death, and your best fight against the same enemy.
- **Your character**: talents against researched Forever builds, gear, action bars and macros, crafted upgrades your own characters can make, experiments, your last 7 and 30 days, and leveling pace (with SessionRecap).

**How idle time is counted.** Idle is time in a fight when you could have pressed something but didn't. The global cooldown after each press doesn't count, and neither does waiting for your cooldowns when everything you use was cooling down. So a high idle number really means time you could win back.

Lost? **Help** at the top of the window explains all this in the game, with the controller buttons.

Also: when you target an enemy that killed you before, a line in chat says how and what to do (turn it off in Options). On the first login of a week, chat sums up last week.

## Controller and handheld

With the game's controller menus on, a line under the window says what each button does right now, with pictures that match your controller (Xbox, PlayStation or Nintendo). This page uses the Xbox names: on a PlayStation controller A is Cross, B is Circle, X is Square and Y is Triangle, and on a Nintendo one A and B, and X and Y, are the other way around.

- The D-pad moves through the window and **A** presses.
- **B goes back**: it closes the Ask, Paste or Options page first.
- **Y** opens Ask my AI. On the Ask page, Y is Save (reloads); on the Paste page, Y is Use this plan.
- **Copy and paste without a keyboard:** see SO Bridge below. Without it, use the on-screen keyboard, or **Save (reloads)** and give your AI the file.

### SO Bridge: no keyboard needed

The game doesn't let addons use the clipboard, so a small free helper does it from outside. It runs on the same computer or handheld as the game, watches the clipboard only for 2 hours after you press Copy for me, and sends nothing anywhere.

- **Windows (PC, Legion Go, ROG Ally):** download [so_bridge.ps1](https://github.com/bizzal70/SecondOpinion/blob/main/tools/so_bridge.ps1), then run `powershell -ExecutionPolicy Bypass -File so_bridge.ps1 -SOBridgeLoop -SOBridgeFolder "C:\Program Files (x86)\World of Warcraft\_forever_"`.
- **Steam Deck and Linux (new, not yet tried on a Deck):** download [so_bridge.py](https://github.com/bizzal70/SecondOpinion/blob/main/tools/so_bridge.py), then in Desktop Mode run `python3 so_bridge.py "/path/to/World of Warcraft/_forever_"`.

Start it before the game (the first time, restart the game). Then:

1. **Y** (Ask my AI), then **Y** again (Copy for me), and **Y** once more (Reload now). The game reloads and your report is on the clipboard.
2. Paste it into your AI and send. Copy its answer with the AI's own copy button.
3. Back in the game, press **Y** (Load answer). Your plan is in.
- To open the window or Ask my AI from a controller button, assign one in Options, Key Bindings, AddOns.
- Options, **Bigger window** makes everything easier to read on a small screen.

A window that opens by itself, or is still open after a fight, leaves your controller's buttons alone until you've let go of them for a moment.

With a controller, tooltips keep off the window: beside it where there is room. Where there isn't, the button hints say **X Details**; X shows the tooltip under or over the row you're on, and X again puts it away.

## Commands

| Command | What it does |
|---|---|
| `/so` | Open the window |
| `/so ask` | Your report, to give your AI |
| `/so plan` | A plan from SecondOpinion itself, no AI needed |
| `/so paste` | Paste your AI's answer back |
| `/so results` | Your AI's read and plan beside SecondOpinion's numbers |
| `/so change` | Mark a change, to see if it helps (`/so checkin` works too) |
| `/so button` | Show or hide the minimap button |
| `/so clear` | Forget this character's fights |
| `/so errors` | Errors SecondOpinion noted, for a bug report |
| `/so help` | The Help page, and this list in chat |

## Works well with

**[TalentMate](https://www.curseforge.com/wow/addons/talentmate)** (the talent builds it checks against), **[SessionRecap](https://www.curseforge.com/wow/addons/sessionrecap)** (leveling pace) and **[AltGlance](https://www.curseforge.com/wow/addons/altglance)** (your characters' professions, for crafted upgrades), **[AuctionMate](https://www.curseforge.com/wow/addons/auctionmate)** (gear for sale that your AI can pick from) and **[BagMate](https://www.curseforge.com/wow/addons/bagmate)** (that gear grouped in your bags). All optional.

## Troubleshooting

- **"There's no SO-PLAN block in what you pasted"**: the AI's answer didn't end with the block. Ask it to add the SO-PLAN block from the report, then paste again.
- **"This plan is for (another character)"**: the block's first line names a different character. Log in as that character, or ask your AI to write it for this one.
- **"The block has no END line"**: part of the answer didn't get copied. Copy the whole answer again.
- **"No talent called ..."**: the step won't tick itself until the name matches. If a name was only misspelled, SecondOpinion fixes it and says so.
- **"The report file wasn't saved"**: quit the game and start it again once, then press Save again.
- **My AI says it can't open files**: use Copy and paste instead.
- **Some numbers are missing**: WoW Forever hides some combat data from addons (buffs and health during a fight, the damage meter until just after it). The report lists what it couldn't read instead of guessing.
- **Found a bug?** Type `/so errors` and paste what it shows in a [GitHub issue](https://github.com/bizzal70/SecondOpinion/issues) or a CurseForge comment.

<details>
<summary>The plan formats (for AIs and tinkerers)</summary>

### The SO-PLAN block (pasted)

The report ends with these instructions for the AI. The block goes at the end of its answer:

```
SO-PLAN 1 First-Last
by: Claude
written: 2026-12-07
summary: Tighter rotation, fewer deaths
verdict: Good start: talents are right, gear and idle time hold you back.
top: Fill your shoulder slot | Empty at level 18
top: Fight more, wait less | 12% of fight time idle
since: You took Improved Judgement: damage up 6%.
good: One death in 60 fights.
next: Pull the next enemy while you finish this one.
item: Take Benediction 5/5 | Cheaper spells | talent=Benediction; rank=5
item: Put Consecration on a bar | For groups of enemies | spell=Consecration
item: Make the Opener macro | One button to start | macro=Opener; body=/cast Judgement\n/startattack
item: Wear shoulders of item level 15+ | Empty slot | slot=Shoulder; itemLevel=15
item: Reach level 20 | Next talent tier | level=20
item: Open with Judgement | Faster starts | experiment=Judgement opener
item: Read the Deadmines guide | Your next dungeon
END 16
```

One field per line. `top` is text and why; `item` is text, why and at most one check. `END` gives the number of lines in between (a wrong count is only a warning). The first line must name the character the plan is for.

### The plan file (written by an AI that can write files)

A small addon in `World of Warcraft\_forever_\Interface\AddOns\SecondOpinionPlan\`. Restart the game the first time; after that, a /reload picks up changes. Whichever arrived last, a pasted plan or the file, is the one shown.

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
        top = { { text = "Fill your shoulder slot", why = "Empty at level 18" } },
        since = "You took Improved Judgement: damage up 6%.",
        good = "One death in 60 fights.",
        next = "Pull the next enemy while you finish this one.",
    },
    items = {
        { text = "Take Benediction 5/5", why = "Cheaper spells", talent = "Benediction", rank = 5 },
        { text = "Make the Opener macro", why = "One button to start", macro = "Opener", body = "/cast Judgement\n/startattack" },
        { text = "Read the Deadmines guide", why = "Your next dungeon" },
    },
}
```

The checks: `talent` with `rank`, `spell` (on a bar or in a macro on a bar), `macro` with `body` (name up to 16 letters, body up to 255), `slot` with `itemLevel`, `level`, and `experiment` (compares the 15 fights after it with the 20 before). Items with none of these are watched for 15 fights, then ticked by SecondOpinion. `read` is optional. If the file has a mistake, the Results page says so and names the line.

</details>

## More from this author

Other small addons for World of Warcraft: Forever, all free:

- **[Bizzal's Forever Toolkit](https://www.curseforge.com/wow/addons/bizzals-forever-toolkit)** installs all of these at once with the CurseForge app, and shows in one window which you have, what each adds to the others, and when one needs updating.
- **[MailMate Forever](https://www.curseforge.com/wow/addons/mailmate-forever)** gives you a clean mail window: take everything in a press, and send to your own characters in a press.
- **[BagMate](https://www.curseforge.com/wow/addons/bagmate)** gives you a clean bank window and clean bags: move things in a press, put materials in all at once, and see what each of your characters keeps. Gear your SecondOpinion plan wants gets its own group.
- **[GatherLog](https://www.curseforge.com/wow/addons/gatherlog)** remembers ore, herbs, fishing pools, skinning spots, chests and rares across all your characters, and guides you back to the best spots.
- **[MouseTip](https://www.curseforge.com/wow/addons/mousetip)** shows tooltips at your mouse cursor, or in a corner of the screen when you use a controller.
- **[JunkMate](https://www.curseforge.com/wow/addons/junkmate)** sells junk and repairs at vendors, makes room for loot when your bags are full, and tidies your bank.
- **[AltGlance](https://www.curseforge.com/wow/addons/altglance)** shows all your characters at a glance: level, gold, rested and where you left them, with a profession planner that says what to send to whom.
- **[SwiftQuest](https://www.curseforge.com/wow/addons/swiftquest)** accepts quests and hands them in as soon as you talk to the quest giver, without ever choosing a reward for you, and points out which reward is an upgrade.
- **[SessionRecap](https://www.curseforge.com/wow/addons/sessionrecap)** keeps a running tally of your play session: gold, experience per hour, quests, gathering and loot.
- **[MacroKit](https://www.curseforge.com/wow/addons/macrokit)** adds ready-made macros for your class and spec, for all nine classes, and never overwrites your own.
- **[ZoomPad](https://www.curseforge.com/wow/addons/zoompad)** puts big + and - buttons on screen that zoom the camera, made for handheld touchscreens like the Legion Go and Steam Deck.
- **[GamepadMacros](https://www.curseforge.com/wow/addons/gamepadmacros)** adds ready-made macros for controller players, on a PC or a handheld like the Legion Go or Steam Deck: heal yourself, use a quest item, eat and drink, save and wear gear, leave a group, emotes.
- **[FDR - Flight Data Recorder](https://www.curseforge.com/wow/addons/fdr-flight-data-recorder)** times every flight-master flight and counts your next one down to landing.
- **[AuctionMate](https://www.curseforge.com/wow/addons/auctionmate)** gives you a clean auction house window: what to price things at, shopping lists, and which of your auctions are undercut. With SecondOpinion, its Upgrades tab shows the gear for sale that your AI picked.
- **[TalentMate](https://www.curseforge.com/wow/addons/talentmate)** picks a leveling talent build for your class and the tree you want, from Forever community guides, and says which talent to take with each new point, and why.
- **[RangeShade](https://www.curseforge.com/wow/addons/rangeshade)** shades action buttons red when your target is out of range, and flashes them when they're ready again.
- **[CooldownMate](https://www.curseforge.com/wow/addons/cooldownmate)** shows only your abilities on cooldown, in one bar you can drag anywhere, with a countdown, and your missing buffs above it. It works with macros and in fights.
