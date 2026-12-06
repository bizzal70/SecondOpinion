# SecondOpinion

A second opinion on how you play **World of Warcraft: Forever** (client 1.60.x): it records your fights and your character, shows what to fix first with the evidence, and writes a report your own AI (Claude, ChatGPT, any chat) can coach you from.

## Using it

Click the spyglass by the minimap (or type `/so`). The window lists:

- **Fix first, Worth doing, Going well**: each finding says what was seen, with numbers and how many fights, and what to do.
- **Your fights**: each with a timeline of your casts (idle stretches in red), damage by spell, and the last hits before a death.
- **Your character**:
  - talents against researched Forever builds (TalentMate's)
  - gear
  - action bars and macros
  - leveling pace (with SessionRecap)
  - where your damage comes from

Pick a period at the top: since your last check-in, this session, or your last 20 fights. **Check in now** starts a new period (press it again within a minute to undo).

**Ask my AI** (right-click the spyglass, or Y on a controller) writes the report for your own AI:

1. Press **Save the file**. Your UI reloads so the game can write it (logging out writes it too), and SecondOpinion tells you it's saved.
2. Tell an AI that can read files on your computer (Claude's desktop app, for one): *"Read `World of Warcraft\_forever_\WTF\Account\(your account)\(a numbered folder)\(First-Last)\SavedVariables\SecondOpinion.lua` and coach me."* In a web chat, upload that file. Or copy the text from the window.

Each character has its own file: the report, its fights and **the last 30 days**, one short dated line per day played (level, fights, damage per second, idle, deaths and who killed you, talents, gear). Your AI uses them to see what's getting better and what isn't. The window shows the trend under **Your character > Last 30 days**.

### Coaching between sessions

- **Your plan:** an AI that can write files can leave you a checklist. It writes two files in `World of Warcraft\_forever_\Interface\AddOns\SecondOpinionPlan\`:
  - `SecondOpinionPlan.toc`: `## Interface: 16001`, `## Title: SecondOpinion Plan`, `## Dependencies: SecondOpinion`, `Plan.lua`
  - `Plan.lua`: `SecondOpinionPlan = SecondOpinionPlan or {}` then `SecondOpinionPlan["First-Last"] = { written = "...", by = "...", summary = "...", items = { { text = "...", why = "...", talent = "Name", rank = 5 }, ... } }`
  - Item kinds that tick themselves: `talent`+`rank`, `spell` (on a bar), `macro`+`body` (made with one press), `slot`+`itemLevel`, `level`, `experiment`. Others are ticked by hand.
  - The report includes these instructions, so your AI can do it. Restart the game the first time; after that a /reload picks up changes.
- **Experiments:** each check-in, talent change or plan experiment compares the next 15 fights with the 20 before and says whether it helped.
- **Enemies:** target something that killed you before and SecondOpinion says how, and what to do about it.
- **Your week, your alts and your best fights:** last week sums up on the first login of a week, each character's report lists your others, and a fight's timeline shows your best one against the same enemy.

The first time after updating to 0.6.0, quit and restart the game once (a /reload isn't enough for a new saved file).

| Command | What it does |
|---|---|
| `/so` | Open the window |
| `/so ask` | Ask my AI: the report to copy |
| `/so checkin` | Start a new check-in period |
| `/so button` | Show or hide the minimap button |
| `/so clear` | Forget this character's fights |
| `/so errors` | Lua errors SecondOpinion noted, for a bug report |

Key bindings (Options > Key Bindings > AddOns) open the window or Ask my AI, from a key or a controller button.

## Good to know

- **Forever hides some combat data from addons.** Buffs and your health are hidden during a fight, and the damage meter's numbers are hidden until just after it. SecondOpinion only reports what it could read and never guesses. The report's "What SecondOpinion could read" part lists what the game allowed.
- **Nothing is sent anywhere.** It's all saved on your own computer, and you decide what to give an AI.
- **Works with a controller:** the D-pad moves through the window, B goes back (or closes it) and Y is Ask my AI (Save the file on the Ask page). Options has **Bigger window** for a handheld screen.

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
