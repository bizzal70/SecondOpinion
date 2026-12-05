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

- **TalentMate** shows a researched build in the game and the next talent to take, and why.
- **SessionRecap** tallies your play session; with it running, SecondOpinion adds your leveling pace.
- **MacroKit** has ready-made macros for every class, including one-button rotations.
