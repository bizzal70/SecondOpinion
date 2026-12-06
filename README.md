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

Pick a period at the top: since your last check-in, this session, or your last 20 fights. **Check in now** starts a new period. **Ask my AI** (right-click the spyglass, or Y on a controller) gives you the report to copy into any AI chat. It's also saved in `WTF\Account\(your account)\SavedVariables\SecondOpinion.lua` after `/reload` or logging out, so you can give the file to an AI from a phone or PC.

| Command | What it does |
|---|---|
| `/so` | Open the window |
| `/so ask` | Ask my AI: the report to copy |
| `/so checkin` | Start a new check-in period |
| `/so button` | Show or hide the minimap button |
| `/so clear` | Forget this character's fights |
| `/so errors` | Lua errors SecondOpinion noted, for a bug report |

## Good to know

- **Forever hides some combat data from addons.** Buffs and your health are hidden during a fight, and the damage meter's numbers are hidden until just after it. SecondOpinion only reports what it could read and never guesses. The report's "What SecondOpinion could read" part lists what the game allowed.
- **Nothing is sent anywhere.** It's all saved on your own computer, and you decide what to give an AI.
- **Works with a controller:** the D-pad moves through the window, B closes it and Y is Ask my AI.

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
