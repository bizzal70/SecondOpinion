# SecondOpinion

## 0.21.7

- **Fixed: the controller's yellow arrow could float outside the window** when a list was scrolled with the mouse wheel or the scroll bar. The cursor now moves along to the nearest line you can see.

## 0.21.6

- **Fixed: with a controller, the cursor could hang in empty space** after you closed a page such as Options or Help. It now goes back to the button that opened it.
- **Easier to find in the game's addon list:** it now sits under one heading with the other addons, Bizzal's Forever Toolkit.

## 0.21.5

- **Your controller's own button names everywhere.** Two steps in the advice list still said A. A PlayStation controller now shows Cross, Circle, Square and Triangle there, and a Nintendo one its own letters.
- Also with the game's controller menus turned off: the names then follow the controller you hold.

## 0.21.4

- **Save, Copy for me and Load answer can no longer be stopped by the game.** With a controller the game can refuse a reload an addon asks for ("Interface action failed because of an AddOn"). They now end with a small card, One reload to finish, whose button is the game's own /reload: press A or Y.
- **Not now?** Later (or B) goes back to the page you were on, and nothing is left half done.
- New file: needs a full restart of the game (not just /reload).

## 0.21.3

- **Works with Bizzal's Forever Toolkit 0.10.0:** SecondOpinion tells the Toolkit's new "What should I do next?" list the next step of your plan.

## 0.21.2

- **With a controller, the cursor starts on the first line of the list,** so you can go straight down through your advice. It started on Options.
- **Moving onto a line never does anything by itself.** The first line is selected when the window opens, so moving onto it counted as a second press: that could make a plan, or a plan's macro, without pressing A.

## 0.21.1

- **Attack Power counts for Arms and Fury warriors.** Their guides only name Strength, so gear with Attack Power was worth nothing in the crafted upgrades and gear picks. It now counts as much as the Strength that gives it, the same as in AuctionMate. Protection paladins get the same, at the lower place their guide gives Strength.
- **The first line in the list is no longer blank for new players.** It says "How SecondOpinion works", and its steps say when "Get a plan" appears: after 3 fights.
- **Macros shared by all your characters aren't called useless** when this character doesn't know the spell. A shared Fishing macro on a character without Fishing was suggested for deletion.

## 0.21.0

- **SecondOpinion no longer grabs your controller when it opens by itself.** New results after a login, and the Ask page after a reload, now leave your buttons alone until you've let go of them for a moment. The line under the window says so while it waits. Open the window yourself and it works at once, as before.
- **After a fight too:** if the window is still open, it waits until your thumbs have stopped.
- **A window you can't see holds no buttons,** for example while the whole screen is hidden.

## 0.20.1

- **Crafted upgrades count only the damage your spells do.** "Frost Damage" counted like Spell Power for a warlock; now each spec counts the schools it casts.

## 0.20.0

- **With a controller, tooltips no longer cover the window.** With room beside the window, the tooltip sits there. With no room, as on a handheld, the list stays clear and the line of button hints says **X Details**: X shows the tooltip under or over the row you're on, and keeps showing it as you move. X again puts it away. X keeps its usual job when there is nothing to show.
- **The game's "Equipped" tooltip no longer lies on top of the window** unless you hold Shift or asked for details with X.

## 0.19.0

- **With a controller, a line under the window says what each button does right now,** and changes as you move. The pictures match your controller: Cross and Circle on PlayStation, A and B on Xbox, Nintendo's own letters. They only show while the game's controller cursor is on the window.
- Help shows the pictures of your controller's buttons, and B says Back while a page is open over the window.
- New file: needs a full restart of the game (not just /reload).

## 0.18.0

- Names your class's one-button rotation from MacroKit: says when it is ready to add or made but on no button, and the report shows the AI its current text so the coaching builds on it.

## 0.17.1

- Wand fights saved before 0.15.1 are counted again once: their wand shots were counted as standing still, so a caster who finished mobs with the wand could show 44% idle when it was really about 4%. Their days and experiment verdicts are updated too.

## 0.17.0

- A macro your plan made is removed by itself once no plan asks for it and it is on none of your bars or keys. One you changed, or still have on a bar, stays.

## 0.16.1

- 0.16.0 left out the macro check's own file, so it couldn't run. It's in now.

## 0.16.0

- **New macro check.** The report and its Results page now say which macros to clean up:
  - macros on no bar or key, with how many of your 18 slots you use
  - copies of the same macro
  - empty macros, and macros that cast no spell you know
  - a macro that a bigger one on your bars already covers
  - MacroKit macros on your bars that you didn't press in the fights looked at
  - MacroKit macros ready to add, and MacroKit macros that do more than a plain one of yours (needs MacroKit 0.30.0)
- The hunter Melee macro's "Out of range" and "Target too close" messages are reported as harmless, like Shot or Stab's were.

## 0.15.5

- MacroKit's Shot or Stab: "Out of range" from Raptor Strike while you shoot, and "Target too close" from Auto Shot once an enemy reaches you, are reported as harmless, not as presses to fix.

## 0.15.4

- **Your level and class stay in view under the title.** With bigger fonts (seen on a handheld) the line used to be cut to "Dorian, level 8...". When the full "Dorian, level 8 Warlock" doesn't fit, it now shows a shorter form, like "Dorian · 8 Warlock".

## 0.15.3

- No more blank gear after logging in. When the game hasn't loaded your items' details yet, SecondOpinion used to save them with no name or item level ("Chest ?" in the report). Now an item that hasn't loaded keeps what the last snapshot knew of it, the report says "not loaded yet" when there's nothing to keep, and SecondOpinion looks again a few seconds later and rewrites the report.

## 0.15.2

- Charge Rage's failed presses count as harmless. Pressing a Charge macro again while you run in gets "You are in combat" (the game marks you in combat a moment after Charge, so the macro still tries Charge), and its Bloodrage line gets "not ready": both are by design and nothing is lost. These no longer show as a problem in the report or in the line after each fight; other refusals (not enough rage, wrong way, out of range) still do.
- Several macros that try spells by design (for a warrior, Charge Rage and Tank Fill) are judged together, so one doesn't hide the other's spells.

## 0.15.1

- A caster's wand now counts as doing something. Shooting your wand between spells (warlock, mage, priest) was counted as idle time, the same as a hunter's Auto Shot; now wand shots are busy time in idle %, the longest gap and the red gaps on the fight timeline. Fights saved before this update count their wand shots too. A hunter's Auto Shot on its own is still idle.

## 0.15.0

- **Past plans.** A plan that's replaced (by your AI's next answer, or SecondOpinion's own) is kept with which steps got done and how your fights went since it arrived. The newest 5 are under Your character ("Past plans"), and the report gives your AI the last 3, so its "since last time" is based on what happened.
- **A simpler Ask page.** It leads with two buttons: Copy and Paste my AI's answer (Y presses Copy). What to ask your AI is now at the top of what you copy, so there's nothing to type. Save and the file path, and where to get SO Bridge, are behind **Other ways**.

## 0.14.0

- **A plan with no AI needed.** Pick "Get a plan from SecondOpinion" in the list (or type /so plan): up to 5 steps from your last 20 fights (talents to take, gear to wear, a spell to put on a bar, and habits it watches for 15 fights), each with why, ticked as you play, with a read on the Results page. When it's all done, "Get the next plan" is there. An AI's answer pasted later replaces it, and the AI sees how it went.
- **Your plan while you play.** A chat line when a step ticks ("plan step done: ... (2 of 4)"), and how a watched habit is going at 5 and 10 of 15 fights.
- Getting started stays at the top until your first plan arrives.
- Notices stay up longer (12 to 15 seconds), easier to read on a handheld.

## 0.13.1

- Smoother kills with the window open: after a fight the list waits a frame and no longer retakes your character's snapshot (that still follows every 2 minutes).
- "I changed something" always counts now. With many plan steps under test, a new change could be dropped the moment it was marked. Old plans' steps make room first; the current plan's steps stay.
- Answers in more shapes are read: "## SO-PLAN", "# END", and numbered steps ("1. item:"). A block with no name, or only your first name, is taken as yours (with a note); the same name on another realm is still refused.
- Spelling fixes are careful: "Judgment" still becomes Judgement, but "Seal of Light" is no longer changed to Seal of Might.
- The footer says which fights you're looking at.
- SO Bridge helpers (PC and Steam Deck): a report is never lost when the game is still writing its file or another program holds the clipboard (it tries again); files are written whole, so Load answer never reads half of one; the PC helper no longer searches the WoW folder every 2 seconds before SecondOpinion's first save; the Deck helper remembers what it did when started again, so it won't put an old report over an answer you've copied.

## 0.13.0

- **Ask your AI without a keyboard.** With the small SO Bridge helper running beside the game, **Copy for me** puts your report on the clipboard and **Load answer** brings your AI's answer back. The window reopens with the next step on Y. The helper is free on SecondOpinion's GitHub page (README, "SO Bridge"): Windows, and a first version for Steam Deck and Linux that hasn't been tried on a Deck yet. Restart the game once for this update.
- A whole answer pasted by hand is used by itself, with no need to press Use this plan.
- Copied a whole chat? Only your AI's answer in it is read, not the example block in the report.
- **Protection keeps its shield.** Two-handed weapons, and anything else that takes the shield's place, are no longer suggested to a Protection warrior or paladin.
- **"Did it help?" checks your power first.** If buffs, new gear or levels made you much stronger or weaker, it says it can't tell, instead of crediting your change. Older verdicts now say "may have helped".
- The report lists every button of the controller layout: its later pages and each stance's own buttons were left out.
- A warrior's "Stances" folder in the spellbook is no longer listed as a spell missing from your bars.
- Closing the window by touch no longer leaves it holding the controller's buttons.
- Ask my AI: the buttons along the bottom no longer run into each other.
- Just after login, gear goals you already meet are no longer called open while the game loads what you wear.
- A macro in a pasted plan keeps everything after a semicolon.

## 0.12.1

- **Bigger window stays bigger.** Ticking it made the window grow, but the next refresh (after a fight, or opening it again) shrank it back while the box stayed ticked. It now keeps its size, and still shrinks only when your screen is too small for it.

## 0.12.0

- **Only SecondOpinion ticks your plan.** You can no longer tick a step yourself: each one turns green only when the game shows it done.
- **Habit steps are watched.** A step the game can't see directly (like "drink before a pull") is watched for the next 15 fights, compared with the fights before, and ticked with what changed. Its row says "watching: 3 of 15 fights".

## 0.11.1

- **Crafted upgrades follow the same rules:** no recipe that lowers your main stat (Strength boots with Spell Power instead, for a Retribution paladin) or is lighter armor than you wear (a cloth sash over mail).
- The "Gear for sale" part of the report says when items were still loading, so you know to make it again for a fuller list.

## 0.11.0

- **Your AI picks your gear.** With AuctionMate 1.7.0, the report you give your AI (Ask my AI) has a new part, "Gear for sale that meets their plan": for each open gear goal, the items for sale that fit (wearable now, right item level, better for your talent path, no step back in main stat or armor), with what each changes, its usual price, and your money. Your AI chooses the best for you and writes its picks on the gear step (`pick=12345, 67890`).
- **Paste the answer back and the picks lead.** Item tooltips say "Your AI's pick first for your plan's Main hand goal", and AuctionMate shows the picks first on its Upgrades tab, marked "AI pick".
- AuctionMate starts looking through its prices soon after login, so the list is ready when you ask. If it isn't yet, the report says so: make it again a few seconds later.

## 0.10.2

- **Only gear you can wear now.** Items for a few levels ahead are no longer pointed out.
- **Never a step back for your path.** An item that lowers your main stat (Strength for a Retribution paladin), or is a lighter armor than you wear in that slot (leather for a paladin in mail), no longer counts as meeting your plan, however its other stats add up.

## 0.10.1

- **You can see which plan is in use.** The plan heading now says where it came from: "Your plan (1 of 7 done, pasted 22:31)" or "from the plan file". A new paste is easy to spot even when the AI's plan is almost the same as the last one.
- **"Results (new)" clears once you've seen them.** After a paste the button kept saying "(new)" until the next refresh.

## 0.10.0

- **Gear that meets your plan is pointed out wherever you meet it.** Any item tooltip (bags, loot, quest rewards, vendors, links in chat) gets blue lines when the item meets one of your plan's gear goals: which goal, what you wear now, what it adds for your talent path, and from which level you can wear it.
- **Quest rewards:** when a quest offers or hands in a reward that meets your plan, chat says which one to choose.
- **Loot:** a new item in your bags that meets your plan gets one chat line telling you to equip it (once per item).
- Only for the character you're on, and only its active plan. AuctionMate and CraftingMate use the same check.

## 0.9.4

- **Your plan's gear goals reach the auction house.** AuctionMate 1.6.2's Upgrades tab and its Plan marks follow the gear steps ("Main hand, item level 22") of the plan SecondOpinion shows for the character you're on, pasted or from the plan file.

## 0.9.3

- **Results never cuts a line in half.** Each column shows whole pieces of text; one that doesn't fully fit starts the next page. More moves both columns to their next page and says "Back to top" on the last one. The mouse wheel steps a piece at a time.

## 0.9.2

Fixes from the first real paste:

- **A pasted plan keeps its reasons and its checks.** The game's text box hands back each | as two, so every step lost its "why" and its first check (talent, macro, level, slot), and had to be ticked by hand. Paste your AI's answer again to get the steps that tick themselves.
- **The name line in the title bar no longer runs under the buttons.** It shows name, level and class (the buttons already show the period).
- **Pages cover the list fully**: the faint text from underneath no longer shows through Help, Options, Ask and Paste.
- **"Did it help?" names only what changed**: no more "deaths per 10 fights 0.0 to 0.0".

## 0.9.1

- **Short version** on the Ask page: about 5 KB instead of 12 or more, for phones and free AI chats that cut long messages. The same facts in summary (no fight-by-fight detail), and it still asks your AI for the SO-PLAN block. The saved file is always the full report.
- **A Help page** (Help at the top of the window, or `/so help`): how SecondOpinion and your AI work together, step by step, with the controller buttons.
- **Each piece of advice shows its evidence** under its title ("Nothing worn in: Neck, Shoulder..."), not just its area.
- **"No fights yet" says why** (no fights since your change, or in this period) instead of the section vanishing.
- Switching between the short and full report doesn't build it again.

## 0.9.0

**Your AI's answer comes back into the game.** Restart the game once for this update (it adds a file).

- **Paste my AI's answer.** Copy your report into any AI chat, copy its whole answer, and paste it on the new Paste page (Ask page, Results page or `/so paste`). Its read shows on the Results page and its steps become your plan, ticking themselves off as you play. Only the block at the end that starts SO-PLAN is read, as plain text: nothing in it can run as code.
- **Clear answers when a paste goes wrong**: no block, a block for another character, a missing END line, or a talent or spell name that doesn't match (misspelled names are fixed and you're told).
- **The report asks your AI for that block**, and says how to write a plan file if your AI can write files. Whichever arrives last, pasted plan or file, is shown.
- **The Ask page is 3 steps**: Copy, Save (reloads), Paste my AI's answer. Save never reloads in a fight.
- **"I changed something"** replaces "Check in now". The window's numbers start from your last change ("Since my change"), and the footer says when that was.
- **New players get a "Getting started" guide** until their third fight, and `/so help` explains the loop.
- **Plainer words everywhere**: "damage a second, X% above your average" after a fight, "Your AI says" and "SecondOpinion measured" on Results, "Results (new)" when there's something new to read.
- **The Results page says what's wrong with a plan file** (another character's, a mistake in it, or a restart needed) instead of showing nothing.
- **Head and shoulders** aren't called empty before the levels where Forever gives them out (20 and 18).
- `/so change` marks a change (`/so checkin` still works). `/so logtest` is gone.
- The manual is rewritten in the order a new player needs it.

## 0.8.4

Under the hood, from a full engineering review:

- **No freeze after long fights.** Waiting on cooldowns is now worked out from time ranges. A 20-minute, 400-cast fight takes about a millisecond instead of a quarter of a second, and the first login on 0.8.3 no longer recounts every saved fight slowly.
- **Cooldowns are learned only from "not ready".** A press refused for range or mana no longer teaches SecondOpinion a cooldown. Each "not ready" message is now matched to the spell that was refused.
- **Chain pulls keep their numbers.** If you pull again before the damage meter shows the last fight, SecondOpinion waits for the new fight to end instead of saving that fight without damage.
- **Nothing stops after a fight if the meter can't be read.** The day's history, coaching and the window still update.
- **One idle %, one damage per second.** The advice, the day's history, the report and the line after a fight all work them out the same way, so they no longer disagree. The line after a fight compared like with unlike before.
- **Plan steps stay ticked.** A plan step's test is never trimmed to make room for newer ones.
- **Only real talent changes are tested.** A new point from a level-up no longer starts a "Did it help?" test; moving or taking back points does. It's named "New talents: Retribution 15 (was ...)".
- Smaller fixes:
  - No snapshot in a fight.
  - Opening the window reads your character once, not twice.
  - The talent check runs once per report, not three times.
  - A broken day entry can't stop the report, and each part of the report is protected on its own.
  - The longest stall ignores auto shots.
  - The week's notice can't show twice at New Year.
  - `/so clear` also clears the tests and best fights measured from the cleared fights.

## 0.8.3

- **Waiting on cooldowns isn't idle.** SecondOpinion learns each spell's cooldown from your own fights. When every cooldown spell you use is cooling down and you have no filler to press (a Retribution paladin at 15 with Judgement and Holy Strike, say), those seconds no longer count as idle. A fight's details show them separately, and a "Your pauses are mostly cooldowns" note explains them. Fights already saved are counted again when you log in, and "Did it help?" verdicts are judged again.
- **Head and shoulders when Forever has them.** Wowhead's Forever item lists have almost no helmets before level 20 and shoulders from about 17. Empty head and shoulder slots are now flagged from 20 and 18, not from 10. The daily line counts empty slots the same way.

## 0.8.2

- **One "Did it help?" for changes made together.** A talent point, a plan step and a check-in that start within a few fights of each other are judged on the same fights, so they now show as one item on the advice list and the Results page, instead of three with the same numbers.

## 0.8.1

- **Easier to read details.** Long explanations on the right are now one point a line, with the part before each colon (who can craft it, which slot, what failed) picked out. A fight's own details are in lines too: casts, idle, failed presses, damage taken.
- **All fights at a glance.** The first row under Your fights sums them up: typical length and first cast, idle, damage per second, your most-used spells, failed presses and damage taken, with a typical fight's timeline, your best fight under it, and the damage by spell across all of them.

## 0.8.0

- **Results.** A new page with your AI's read next to SecondOpinion's own numbers. On the left: its verdict, the top 3 to change (with why), what changed since last time, what's going well and what to try next. On the right: your plan's progress, "did it help?" verdicts, and your last 30 days as two small charts (damage per second and idle). It opens by itself after a reload or login when your AI has written something new. Also the **Results** button at the bottom, and `/so results`. On a controller, **More** pages down, and B goes back.
- The report asks file-writing AIs for their read along with the plan, and shows last time's read so the next one can say what changed.
- The first time after updating, quit the game and start it again (a new file was added).

## 0.7.2

- **Controller buttons count as being on your bars.** Forever keeps the controller layout's buttons past the first ten bars, and names macros on them differently, so macros like Stun or Bubble were reported as "on no bar". SecondOpinion now reads all of them.

## 0.7.1

- **Check in now works again.** The button now changes to Undo check-in, and chat confirms each check-in and undo. Before, the button never changed, so a second press quietly undid the check-in and "Since check-in" (and the minimap number) never reset.

## 0.7.0

SecondOpinion now coaches across sessions:

- **Your AI's plan, in the game.** An AI that can write files can leave you a plan (3-7 steps). It shows at the top of the window as **Your plan**, and ticks itself off as you do things: a talent taken, a spell put on a bar, a macro made, gear worn, a level reached. A macro in the plan can be made with one press. Other steps you tick yourself. The report tells your AI how to write one (see README).
- **Experiments: did it help?** Every check-in, every talent change, and any experiment in your plan compares the 15 fights after it with the 20 before. Then it gives a verdict (damage, idle, deaths), shown as a finding and under Your character > Experiments.
- **Enemies that killed you.** SecondOpinion remembers who killed you and with what. When you target one again, a line in chat says how it went and what to do (move out of it, interrupt it, start at full health). Turn it off in Options.
- **Your week.** On the first login of a week, last week in a line: fights, damage against the week before, your best day and the thing to focus on. Also under Your character > Last 7 days.
- **Your other characters.** Each character leaves a short summary, so a report can list your others and your AI can spot habits they share.
- **Your best fight, as a ghost.** A fight's timeline shows your best fight against the same enemy underneath, so you can see where the gaps differ.

## 0.6.0

**Restart the game once after updating** (quit and start it again; a /reload isn't enough): each character now has its own saved file.

- **The last 30 days, per character.** One short dated line per day you play: level, fights, damage per second, idle, deaths and who killed you, talents and gear. The report gives your AI the whole month plus the trend (damage then and lately, idle, deaths per 10 fights, the enemy that keeps killing you), and asks it what's getting better. In the window: Your character > Last 30 days.
- **Each character has its own file.** Fights, the snapshot, history and report live in `(First-Last)\SavedVariables\SecondOpinion.lua`. Two characters with the same first name no longer share a record, and the shared file only holds settings. Old records move over by themselves.
- **Fixed: logging out wiped your gear and talents** from the saved snapshot and report (the game empties the character at logout). The report and snapshot now stay up to date while you play, and logging out leaves them alone.
- **Fixed: the report left out your newest fights** and listed the rest oldest first. It now has the newest 15, newest first.
- **Fixed: cast times and channels counted as idle.** A mage casting Frostbolt back to back no longer looks 50% idle; Arcane Missiles, Drain Life and the like are busy until they end; Auto Shot and wand shots don't count as presses. The timeline in the window shows the same.
- **Fixed: a /reload started a new "This session".** Save the file reloads, so the session went empty right after saving.
- **Fixed:** a death could be missed when combat ended first; the damage meter could read the next fight after a quick re-pull; time in fights was undercounted in long sessions (more than 60 fights); "not ready" messages were excused when only some came from a rotation macro, and "Seal" matched "Seal of Righteousness"; health regeneration counted as healing power; the death recap in the window could say "from " with no name; the idle count showed green while idle was already a finding.
- **Save the file says whether it worked**, after the reload. If the game didn't write the file yet (no restart since the update), it says so.
- **Ask my AI:** clearer steps; which AI apps can read files; the newest 15 fights are in detail. The note to the AI is the file's first line. The report puts the instructions first, then the findings; it tells the AI the player may be on a controller, that stat caps are level-60 targets, and not to push enchants before level 40; bars 7-10 are named as stance and form bars; other classes' account macros are left out; "What SecondOpinion could read" lists only what it couldn't.
- **Controller:** B leaves the Ask or Options page before closing the window; Y presses Save the file on the Ask page; the text box no longer brings up the on-screen keyboard. New **Bigger window** option. Key bindings to open the window or Ask my AI (Options > Key Bindings > AddOns).
- **Check in now** explains itself and can be undone for a minute. The minimap number only shows once you've checked in.
- New characters aren't told to fill head, shoulder, waist, wrist and hand slots at level 1.
- The details panel scrolls (mouse wheel) when there's more than fits.
- `/so logtest` checks whether the game lets addons write to its own log files.

## 0.5.0

- **Ask my AI now saves your report as a file your AI program can read.** Press "Save the file" (it reloads your UI; logging out saves it too), then tell Claude, ChatGPT or any AI program on your computer to read the file the window names: WTF\Account\(your account)\(server)\First-Last\SavedVariables\SecondOpinion.lua. No more copy and paste; the copy box is still there if you want it.
- The file is per character and holds the report one line per entry, with a note at the top telling the AI how to read it.
- The report file is refreshed every time you log out, too.
- Needs a full game restart once (not just /reload) so the game picks up the new file.

## 0.4.0

- **Crafted upgrades now include recipes your characters could learn from a trainer.** For each of your characters' professions (Blacksmithing, Leatherworking, Tailoring, Engineering, Enchanting wands), SecondOpinion checks the trainer's gear recipes they don't know yet: the cost, and whether their skill is enough now or how much more they need (up to 40 points ahead). The recipe list is from Wowhead's WoW Forever profession pages.
- Known recipes and trainer recipes are listed apart, in the window and in the AI report.
- Gear for an empty slot always counts as an upgrade.
- Engineering goggles, rocket boots and gadgets only an engineer can use are only suggested to the engineer.

## 0.3.0

- **Crafted upgrades from your own characters.** SecondOpinion looks through the recipes your characters know (recorded by the AltGlance addon) for gear that beats what you wear, and says who can make it, what it changes over your current piece, and what materials it needs. It also lists upgrades a few levels away.
- **Judged by Wowhead's WoW Forever stat priority for your spec,** taken from your talents (or the build you're closest to, or your class's usual leveling spec before level 10). The report names the spec, the stat order and the Wowhead page, and asks your AI which upgrades to get first.
- Only recipes your characters already know are included, and only once their profession window has been opened with AltGlance running.

## 0.2.3

- **The number on the minimap button starts again at 0 when you check in** (it only changed at your next login), and goes up after each fight.
- **The action-bar part of the report no longer breaks on a macro or item the game can't name.**

## 0.2.2

- **Spells in your macros count as on your bars.** If a macro on a bar or a controller button casts Judgement, the report says Judgement can be pressed (and through which macro), instead of listing it as missing. Spells only in a macro you never put anywhere are named separately.
- **Controller buttons and key bindings are in the report.** What each controller button does (including other addons' bindings), and any key bound straight to a macro, spell or item, so your AI sees the whole picture on a handheld.

## 0.2.1

- **The controller cursor does less in the background:** it only looks the window over while a controller is in use, and once a second (not four times) while it stays on one button.

## 0.2.0

- **Rotation macros aren't blamed:** when the spell failing most is in a macro that casts several spells (a /castsequence or rotation macro such as MacroKit's), the "not ready" messages are explained as harmless. The macro tries that spell on every press, so nothing is lost. Before, they were listed as a "Fix first".
- **Failed casts are counted plainly:** the spell that failed most is named once, with its own count ("Judgement failed most often: 43 failed casts"). Before, a number appeared next to the error count that didn't match it.
- **One odd fight no longer skews idle time and slow starts:**
  - Fights where you cast nothing at all (hit while looting or walking) are left out of idle time.
  - So is the wait before a first spell that came over 10 seconds in; that counts under slow starts instead.
  - "Slow starts" uses the middle fight, not the average.
  - Each finding says what it left out.
- **Damage down against tougher enemies isn't a finding:** if your enemies are now 3 or more levels closer to yours than before, the summary says so ("your enemies are now about 1 level below yours, 8 levels below before"). Before, this was listed as a drop to fix.
- **Cleaner report:**
  - Stats read "Shadow Resistance", not the game's raw ITEM_MOD key, and a stat isn't listed twice.
  - No "(US )" when the realm name is empty.
  - A spell known at two ranks is listed once.
  - No "from" with an empty name.
  - Healing and interrupts at zero and "? per second" are left out.
- **Lighter in fights:** only your own casts and health are listened to, not every unit around you. The saved report is written at /reload, logout and Ask my AI, not after every fight.
- **Saved data stays small:** fights are kept for the 20 characters you played most recently.
- **Errors from other addons cost less:** when another addon errors over and over, SecondOpinion no longer reads the full error trace each time.

## 0.1.0

The first version: a second opinion on how you play World of Warcraft: Forever.

- **It records every fight by itself:**
  - what you cast and when (and the opener just before)
  - idle stretches
  - failed presses and the game's reason
  - the enemies
  - after the fight, the game's own damage meter: damage, healing, damage taken, avoidable damage and interrupts, spell by spell
  - a death's last hits, from the game's death recap
- **How am I doing?** Click the spyglass by the minimap for the window. It has three parts: Fix first, Worth doing and Going well. Each finding shows what was seen (with numbers and how many fights) and what to do. Every fight gets a cast timeline (idle stretches in red) and damage-by-spell bars.
- **Periods:** since your last check-in, this session, or your last 20 fights, each compared with the fights before. **Check in now** starts a new period.
- **Talents** are checked against researched Forever leveling builds (TalentMate's): how closely you follow the nearest one, points it doesn't take, and the next picks with reasons.
- **Leveling pace** from SessionRecap, when it's running:
  - experience an hour against your usual
  - the time in fights, flying and everything else
  - the time to your next level
- **Gear, action bars and macros:** empty slots, items far below your level, and spells you know but can't press.
- **Ask my AI:** a report written for Claude, ChatGPT or any AI chat. It tells the AI this is Forever, not Classic, and asks for the top three fixes first. It covers your character, talents, gear, bars, macros, pace and fights. It's selected to copy, and saved in SecondOpinion.lua, for a handheld or phone.
- **Works with a controller:** the D-pad moves through the window, B closes it and Y is Ask my AI. There's also an optional one-line summary in chat after each fight.
