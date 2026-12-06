# SecondOpinion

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
