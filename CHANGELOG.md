# SecondOpinion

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
