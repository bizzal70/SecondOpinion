local addonName, ns = ...

-- The report: plain text (Markdown) written for the player's own AI. It is
-- kept in this character's own saved file (SecondOpinionReport, one line
-- per entry), so an AI program can read the file, and shown in the /so
-- window to copy.

local REPORT_FIGHTS = 15   -- the most recent fights put in the report
local CAST_LIST = 40       -- casts listed per fight

local PROMPT = [[
# SecondOpinion report

**To the AI reading this:** you are coaching a player of **World of Warcraft: Forever**, a 2026 version of WoW with its own classes, spells and talents. It is NOT WoW Classic and NOT the current retail game. Base your advice on the data below and on WoW Forever sources (the talent builds and stat priorities below come from Wowhead's Forever pages). When you fall back on general WoW knowledge, say so, and say when a spell or talent may work differently in Forever.

They may play with a controller on a handheld (see "Controller buttons" under Action bars): keep advice workable with few buttons, and suggest macros where one button can do more.

Please write your assessment in plain words for a player who may be new:
1. **Top 3 things to change first**, each with why and how.
2. **Rotation:** the order and timing of their casts, idle time, and failed casts.
3. **Talents:** the build for their class, level and play style. The "Talent build check" compares them with researched Forever leveling builds (from the TalentMate addon's sources); start from it, and say so if you'd change it.
4. **Gear:** item levels, stats that suit (or don't suit) them, and empty slots. Only bring up enchants from level 40 or so: before that, gear is replaced too fast for them to pay off. Say which of the "Crafted upgrades" their own characters can make are worth asking for first. If there's a "Gear for sale that meets their plan" list, choose from it and put your picks on the gear steps with `pick=`.
5. **Survival:** their deaths and low-health moments.
6. **Action bars and macros:** spells they know but don't have on a bar, and macros that would help.
7. **DPS:** where their damage comes from and what would raise it.
8. **Trends:** from "Last 30 days", what is getting better or worse, and whether earlier changes (talents, gear, bars) helped. Explain the "Experiments" verdicts in plain words.
9. **Their plan, enemies and alts:** if they follow a plan, what's done and what's next; how to beat the enemies that keep killing them; habits their other characters share.
10. **A plan:** 3-7 concrete steps, then END your answer with the SO-PLAN block (see "How to answer" at the end) so they can paste it back into the game.

"How am I doing?" is the addon's own automatic read of the same data: agree or disagree with it. Stat priorities with caps (hit, defense, weapon skill) are level-60 targets: for a lower-level character, read them as which stats to prefer, not numbers to reach.

The data below was recorded by the SecondOpinion addon. Forever hides some combat data from addons (for example buffs during a fight), so anything missing is listed under "What SecondOpinion could read" and should not be guessed at. Fight times are in seconds from the start of the fight; a negative time is a cast just before it (an opener).
]]

local function Number(value)
    if type(value) ~= "number" then return "?" end
    if value >= 10000 then return ("%.1fk"):format(value / 1000) end
    if value == math.floor(value) then return tostring(value) end
    return ("%.1f"):format(value)
end

local function Money(copper)
    if type(copper) ~= "number" then return "?" end
    return ("%dg %ds %dc"):format(math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

local function Sorted(counts)
    local list = {}
    for key, count in pairs(counts or {}) do list[#list + 1] = { key, count } end
    table.sort(list, function(a, b) return a[2] > b[2] end)
    return list
end

local function CharacterPart(lines, snap)
    lines[#lines + 1] = "## Character"
    -- Forever's realm name can be empty: "(US)", not "(US )".
    local where = {}
    for _, part in ipairs({ snap.region, snap.realm }) do
        if type(part) == "string" and part ~= "" then where[#where + 1] = part end
    end
    lines[#lines + 1] = ("- %s, level %s %s %s%s. Recorded %s in %s."):format(
        tostring(snap.name), tostring(snap.level), tostring(snap.race), tostring(snap.class),
        #where > 0 and (" (" .. table.concat(where, " ") .. ")") or "", tostring(snap.time), tostring(snap.zone))
    if snap.xpMax and snap.xpMax > 0 then
        lines[#lines + 1] = ("- Experience: %d%% of this level. Money: %s."):format(math.floor(snap.xp / snap.xpMax * 100), Money(snap.money))
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "## Talents"
    if snap.talents then
        local trees = {}
        for tree, points in pairs(snap.trees or {}) do trees[#trees + 1] = tree .. " " .. points end
        table.sort(trees)
        lines[#lines + 1] = "- Points per tree: " .. (#trees > 0 and table.concat(trees, ", ") or "?") ..
            (snap.unspent and ("; unspent: " .. snap.unspent) or "")
        for _, t in ipairs(snap.talents) do
            lines[#lines + 1] = ("- %s %d/%d (%s)"):format(t.name, t.rank, t.max, tostring(t.tree or "?"))
        end
        if #snap.talents == 0 then lines[#lines + 1] = "- No talent points spent." end
    else
        lines[#lines + 1] = "- Could not read the talents."
    end
    lines[#lines + 1] = ""
    local okCheck, check = pcall(ns.BuildCheck)
    for _, line in ipairs(ns.BuildCheckLines(okCheck and check or nil)) do lines[#lines + 1] = line end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "## Gear"
    for _, item in ipairs(snap.gear or {}) do
        if item.empty then
            lines[#lines + 1] = "- " .. item.slot .. ": (empty)"
        elseif item.loading then
            lines[#lines + 1] = "- " .. item.slot .. ": " .. (item.name or "an item") .. " (the game hadn't loaded its details yet)"
        else
            lines[#lines + 1] = ("- %s: %s (item level %s%s%s)%s%s"):format(item.slot, tostring(item.name), Number(item.level),
                item.subtype and (", " .. item.subtype) or "", item.enchanted and ", enchanted" or ", no enchant",
                item.stats and (": " .. item.stats) or "", "")
        end
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "## Stats"
    local stats = {}
    for _, stat in ipairs(snap.stats or {}) do stats[#stats + 1] = stat[1] .. " " .. Number(stat[2]) end
    lines[#lines + 1] = "- " .. table.concat(stats, "; ")
    lines[#lines + 1] = ""
    lines[#lines + 1] = "## Spells known (not passive)"
    lines[#lines + 1] = "- " .. table.concat(ns.Unique(snap.spells), ", ")
    lines[#lines + 1] = ""
    lines[#lines + 1] = "## Action bars"
    local bars = {}
    for _, button in ipairs(snap.bars or {}) do
        local bar = math.floor((button.slot - 1) / 12) + 1
        bars[bar] = bars[bar] or {}
        table.insert(bars[bar], ((button.slot - 1) % 12 + 1) .. "=" .. button.name)
    end
    for bar = 1, 17 do
        if bars[bar] then
            lines[#lines + 1] = ("- Bar %d%s: %s"):format(bar, bar > 10 and " (a controller or extra bar)" or bar >= 7 and " (a stance or form bar: it replaces bar 1 in that stance or form)" or "",
                table.concat(bars[bar], ", "))
        end
    end
    -- Controller buttons and keys bound straight to a macro, spell or item.
    local pads, keys = {}, {}
    for _, binding in ipairs(snap.bindings or {}) do
        local text = tostring(binding.key) .. "=" .. tostring(binding.command)
        if tostring(binding.key):find("PAD", 1, true) then pads[#pads + 1] = text
        else keys[#keys + 1] = text end
    end
    if #pads > 0 then lines[#lines + 1] = "- Controller buttons (ACTIONBUTTONn = bar 1's button n): " .. table.concat(pads, ", ") end
    if #keys > 0 then lines[#lines + 1] = "- Keys bound to a macro, spell or item: " .. table.concat(keys, ", ") end
    local places = ns.SpellPlaces({ spells = ns.Unique(snap.spells), bars = snap.bars, bindings = snap.bindings, macros = snap.macros })
    local via, idle = {}, {}
    for _, spell in ipairs(ns.Unique(snap.spells)) do
        if places.viaMacro[spell] then via[#via + 1] = ("%s (%s)"):format(spell, places.viaMacro[spell]) end
        if places.idleMacro[spell] then idle[#idle + 1] = ("%s (%s)"):format(spell, places.idleMacro[spell]) end
    end
    if #via > 0 then
        lines[#lines + 1] = "- Known spells cast by a macro that is on a bar or a key/controller button (these ARE pressable): " .. table.concat(via, ", ")
    end
    if #idle > 0 then
        lines[#lines + 1] = "- Known spells only in a macro that is on no bar or key: " .. table.concat(idle, ", ")
    end
    if not snap.spells or #snap.spells == 0 then
        lines[#lines + 1] = "- Could not read the spellbook, so which known spells are missing from the bars is unknown."
    else
        lines[#lines + 1] = "- Known spells not on any bar, key or macro: " .. (#places.off > 0 and table.concat(places.off, ", ") or "none")
    end
    local rotation = ns.RotationLine and ns.RotationLine(snap)
    if rotation then lines[#lines + 1] = rotation end
    lines[#lines + 1] = ""
    -- This character's macros, and the account's that it uses (on a bar or
    -- key, or casting a spell it knows); other classes' macros are left out.
    lines[#lines + 1] = "## Macros"
    local used, known = {}, {}
    for _, button in ipairs(snap.bars or {}) do
        local name = tostring(button.name):match("^macro: (.+)$")
        if name then used[name] = true end
    end
    for _, binding in ipairs(snap.bindings or {}) do
        local name = tostring(binding.command):match("^MACRO (.+)$")
        if name then used[name] = true end
    end
    for _, spell in ipairs(snap.spells or {}) do known[spell] = true end
    local shown, hidden = 0, 0
    for _, macro in ipairs(snap.macros or {}) do
        local mine = macro.perChar or used[macro.name]
        if not mine and ns.MacroSpellNames then
            for _, spell in ipairs(ns.MacroSpellNames(macro.body)) do if known[spell] then mine = true; break end end
        end
        if mine then
            shown = shown + 1
            lines[#lines + 1] = "- **" .. macro.name .. "**" .. (used[macro.name] and " (on a bar or key)" or "") .. ": `" .. tostring(macro.body):gsub("\n", " / ") .. "`"
        else
            hidden = hidden + 1
        end
    end
    if shown == 0 then lines[#lines + 1] = "- none" end
    if hidden > 0 then lines[#lines + 1] = ("- (%d other account-wide macro%s left out: not used by this character.)"):format(hidden, hidden == 1 and "" or "s") end
    lines[#lines + 1] = ""
end

-- A name worth printing: not nil and not empty.
local function Named(text)
    return type(text) == "string" and text ~= "" and text or nil
end

-- Lines that are always worth a line even at nothing; the rest are left
-- out at zero ("Healing done 0" says nothing).
local SHOW_ZERO = { DamageDone = true, DamageTaken = true }

local function MeterLine(meter, kind, label)
    local m = meter and meter[kind]
    if not m or not m.total then return nil end
    if m.total == 0 and not SHOW_ZERO[kind] then return nil end
    local text = label .. " " .. Number(m.total) ..
        ((type(m.perSecond) == "number" and m.perSecond > 0) and (" (" .. Number(m.perSecond) .. " per second)") or "")
    if m.spells and #m.spells > 0 then
        local parts = {}
        for index, spell in ipairs(m.spells) do
            if index > 8 then break end
            local share = m.total and m.total > 0 and spell.total and math.floor(spell.total / m.total * 100 + 0.5)
            parts[#parts + 1] = tostring(spell.spell) .. (Named(spell.from) and (" from " .. spell.from) or "") ..
                " " .. Number(spell.total) .. (share and (" (" .. share .. "%)") or "") ..
                (spell.avoidable and ", avoidable" or "") .. (spell.deadly and ", deadly" or "")
        end
        text = text .. ": " .. table.concat(parts, "; ")
    end
    return text
end

-- Newest first, whatever order they came in; only the newest 15.
local function NewestFights(fights)
    local list = {}
    for _, f in ipairs(fights) do list[#list + 1] = f end
    if #list > 1 and (list[1].id or 0) < (list[#list].id or 0) then
        for i = 1, math.floor(#list / 2) do list[i], list[#list - i + 1] = list[#list - i + 1], list[i] end
    end
    while #list > REPORT_FIGHTS do table.remove(list) end
    return list
end

-- The summary lines over these fights (shared by the full and short report).
local function FightTotals(lines, fights)
    -- Totals across the fights in the report.
    local spellCounts, failCounts, errorCounts = {}, {}, {}
    local time, idle, damage, damageTime, deaths = 0, 0, 0, 0, 0
    for _, f in ipairs(fights) do
        -- The same numbers as the advice (ns.FightNumbers).
        local n = ns.FightNumbers(f)
        if not n.tiny then
            time = time + n.time
            idle = idle + n.idle
            if n.dps then damage = damage + n.damage; damageTime = damageTime + n.damageTime end
        end
        if f.died then deaths = deaths + 1 end
        for _, cast in ipairs(f.casts or {}) do spellCounts[cast.spell] = (spellCounts[cast.spell] or 0) + 1 end
        for key, n in pairs(f.fails or {}) do failCounts[key] = (failCounts[key] or 0) + n end
        for key, n in pairs(f.errors or {}) do errorCounts[key] = (errorCounts[key] or 0) + n end
    end
    lines[#lines + 1] = ("- Summary of the last %d fights: %s seconds in combat, %s seconds idle (%d%%), %d deaths%s."):format(
        #fights, Number(time), Number(idle), time > 0 and math.floor(idle / time * 100 + 0.5) or 0, deaths,
        damageTime > 0 and (", about " .. Number(damage / damageTime) .. " damage per second overall") or "")
    local function List(label, counts)
        local parts = {}
        for _, pair in ipairs(Sorted(counts)) do parts[#parts + 1] = pair[1] .. " x" .. pair[2] end
        lines[#lines + 1] = "- " .. label .. ": " .. (#parts > 0 and table.concat(parts, ", ") or "none")
    end
    List("Casts", spellCounts)
    List("Failed casts", failCounts)
    List("Game error messages", errorCounts)
    lines[#lines + 1] = ""
end

local function FightsPart(lines, fights)
    lines[#lines + 1] = "## Fights"
    if #fights == 0 then
        lines[#lines + 1] = "- No fights recorded yet."
        lines[#lines + 1] = ""
        return
    end
    fights = NewestFights(fights)
    FightTotals(lines, fights)
    for index = 1, #fights do
        local f = fights[index]
        lines[#lines + 1] = ("### Fight %s, %s (level %s)"):format(tostring(f.date), tostring(f.zone), tostring(f.level))
        lines[#lines + 1] = ("- Enemies: %s"):format(#f.enemies > 0 and table.concat(f.enemies, ", ") or "unknown")
        lines[#lines + 1] = ("- Length %ss; first cast at %ss; idle %ss; longest gap %ss%s%s"):format(
            Number(f.duration), Number(f.firstCast), Number(f.idle), Number(f.longestGap),
            f.lowest and ("; lowest health " .. f.lowest .. "%") or "",
            f.died and ("; **died at " .. Number(f.diedAt) .. "s**") or "")
        local casts = {}
        for i, cast in ipairs(f.casts or {}) do
            if i > CAST_LIST then casts[#casts + 1] = "... (" .. (#f.casts - CAST_LIST) .. " more)"; break end
            casts[#casts + 1] = Number(cast.t) .. " " .. cast.spell
        end
        lines[#lines + 1] = "- Casts: " .. (#casts > 0 and table.concat(casts, ", ") or "none")
        local fails = {}
        for _, pair in ipairs(Sorted(f.fails)) do fails[#fails + 1] = pair[1] .. " x" .. pair[2] end
        for _, pair in ipairs(Sorted(f.errors)) do fails[#fails + 1] = "\"" .. pair[1] .. "\" x" .. pair[2] end
        if #fails > 0 then lines[#lines + 1] = "- Failed: " .. table.concat(fails, ", ") end
        for _, pair in ipairs({ { "DamageDone", "Damage done" }, { "HealingDone", "Healing done" }, { "DamageTaken", "Damage taken" },
                { "AvoidableDamageTaken", "Avoidable damage taken (you could have moved out of it)" }, { "Interrupts", "Interrupts" } }) do
            local line = MeterLine(f.meter, pair[1], pair[2])
            if line then lines[#lines + 1] = "- " .. line end
        end
        if f.recap and #f.recap > 0 then
            local hits = {}
            for _, hit in ipairs(f.recap) do
                hits[#hits + 1] = ("%ss before: %s%s %s%s"):format(Number(hit.before), tostring(hit.spell or "hit"),
                    Named(hit.from) and (" from " .. hit.from) or "", Number(hit.amount),
                    hit.health and (" (health then " .. Number(hit.health) .. ")") or "")
            end
            lines[#lines + 1] = "- Death recap (last hits, oldest first): " .. table.concat(hits, "; ")
        end
        if not f.meter then lines[#lines + 1] = "- (damage meter not read for this fight)" end
        lines[#lines + 1] = ""
    end
end

local function ProbePart(lines)
    lines[#lines + 1] = "## What SecondOpinion could read"
    local names = {}
    for name in pairs(ns.probe) do names[#names + 1] = name end
    table.sort(names)
    local shown = 0
    for _, name in ipairs(names) do
        if ns.probe[name] ~= "ok" then
            shown = shown + 1
            lines[#lines + 1] = "- " .. name .. ": " .. tostring(ns.probe[name])
        end
    end
    if shown == 0 then lines[#lines + 1] = "- Everything it looked for could be read." end
    lines[#lines + 1] = ""
end

-- One part of the report; if it fails, the rest is still written and
-- the AI is told what's missing.
local function Part(lines, name, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        lines[#lines + 1] = "- (SecondOpinion could not write its " .. name .. " part: " .. tostring(err):sub(1, 120) .. ")"
        lines[#lines + 1] = ""
        if ns.LogError then pcall(ns.LogError, "report: " .. name, err, "") end
    end
end

function ns.BuildReport(fights, top)
    local char = ns.Char()
    local lines = {}
    lines[#lines + 1] = PROMPT
    local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version")
    lines[#lines + 1] = "_SecondOpinion " .. tostring(version) .. ", written " .. date("%Y-%m-%d %H:%M") .. "_"
    lines[#lines + 1] = ""
    if top then lines[#lines + 1] = top; lines[#lines + 1] = "" end
    if ns.HistoryLines then
        Part(lines, "last 30 days", function()
            local days = ns.HistoryLines()
            if #days > 0 then
                local trend = ns.TrendLines()
                lines[#lines + 1] = "## Last 30 days (one line per day played, newest first)"
                for _, line in ipairs(trend) do lines[#lines + 1] = "- Trend: " .. line end
                for _, line in ipairs(days) do lines[#lines + 1] = line end
                lines[#lines + 1] = ""
            end
        end)
    end
    if ns.CoachPart then
        local ok, part = pcall(ns.CoachPart)
        for _, line in ipairs(ok and part or {}) do lines[#lines + 1] = line end
    end
    if char.snapshot then Part(lines, "character", CharacterPart, lines, char.snapshot) end
    if ns.CraftedPart then
        local okCheck, check = pcall(ns.BuildCheck)
        local okCraft, part = pcall(ns.CraftedPart, char.snapshot or {}, okCheck and check or nil)
        if okCraft and type(part) == "table" then
            for _, line in ipairs(part) do lines[#lines + 1] = line end
            lines[#lines + 1] = ""
        end
    end
    if ns.ShopPart then
        local okShop, shop = pcall(ns.ShopPart)
        for _, line in ipairs(okShop and type(shop) == "table" and shop or {}) do lines[#lines + 1] = line end
    end
    local okPace, pace, state = pcall(ns.Pace)
    lines[#lines + 1] = "## Leveling pace (from the SessionRecap addon)"
    if okPace and pace then
        for _, line in ipairs(ns.PaceLines(pace)) do lines[#lines + 1] = "- " .. line end
    else
        lines[#lines + 1] = "- Not available: SessionRecap is " .. tostring(okPace and state or "unreadable") .. "."
    end
    lines[#lines + 1] = ""
    Part(lines, "fights", FightsPart, lines, fights or char.fights or {})
    Part(lines, "what it could read", ProbePart, lines)
    if ns.AnswerFormat then lines[#lines + 1] = ns.AnswerFormat() end
    return table.concat(lines, "\n")
end

---------------------------------------------------------------------------
-- The short report: about 4-6 KB, for phones and free chat tiers that cut
-- long pastes. The same facts in summary: no per-fight detail, no stat
-- list, talents and gear on one line each.
---------------------------------------------------------------------------

local SHORT_PROMPT = [[
# SecondOpinion report (short)

**To the AI reading this:** coach a player of **World of Warcraft: Forever**, a 2026 version of WoW with its own classes, spells and talents (NOT Classic, NOT retail). Use the data below and Forever sources; say when you fall back on general WoW knowledge. They may play with a controller on a handheld, so keep it to few buttons and suggest macros. This is the short version: ask for the full report if you need per-fight detail.

In plain words for a player who may be new: the **top 3 things to change first** (why and how), then rotation, talents, gear, survival and bars only where there's something to say, then a plan of 3-7 steps (pick gear from "Gear for sale that meets their plan" with `pick=` when it's there), and END your answer with the SO-PLAN block ("How to answer" at the end).
]]

-- One part of the coaching lines (from CoachPart), by its heading.
local function CoachSections(wanted)
    local ok, part = pcall(ns.CoachPart)
    local out, keep = {}, false
    for _, line in ipairs(ok and part or {}) do
        if line:sub(1, 3) == "## " then
            keep = false
            for _, prefix in ipairs(wanted) do
                if line:find(prefix, 4, true) == 4 then keep = true end
            end
        end
        if keep then out[#out + 1] = line end
    end
    return out
end

local function ShortCharacter(lines, snap)
    lines[#lines + 1] = "## Character"
    lines[#lines + 1] = ("- %s, level %s %s %s, in %s."):format(tostring(snap.name), tostring(snap.level),
        tostring(snap.race), tostring(snap.class), tostring(snap.zone))
    if snap.talents then
        local trees, talents = {}, {}
        for tree, points in pairs(snap.trees or {}) do trees[#trees + 1] = tree .. " " .. points end
        table.sort(trees)
        for _, t in ipairs(snap.talents) do talents[#talents + 1] = ("%s %d/%d"):format(t.name, t.rank, t.max) end
        lines[#lines + 1] = "- Talents (" .. (#trees > 0 and table.concat(trees, ", ") or "none") ..
            (snap.unspent and snap.unspent > 0 and ("; unspent " .. snap.unspent) or "") .. "): " ..
            (#talents > 0 and table.concat(talents, ", ") or "none")
    end
    local okCheck, check = pcall(ns.BuildCheck)
    local checkLines = ns.BuildCheckLines and ns.BuildCheckLines(okCheck and check or nil) or {}
    -- From the build check: the closest build, what's off it, what's next.
    for i, line in ipairs(checkLines) do
        if i == 2 or line:find("^%- Points this build") or line:find("^%- Coming next") then lines[#lines + 1] = line end
    end
    local gear = {}
    for _, item in ipairs(snap.gear or {}) do
        gear[#gear + 1] = item.empty and (item.slot .. " empty")
            or (item.loading and (item.slot .. " not loaded yet"))
            or (item.slot .. " " .. Number(item.level))
    end
    if #gear > 0 then lines[#lines + 1] = "- Gear (item levels): " .. table.concat(gear, ", ") end
    if snap.spells and #snap.spells > 0 then
        local places = ns.SpellPlaces({ spells = ns.Unique(snap.spells), bars = snap.bars, bindings = snap.bindings, macros = snap.macros })
        lines[#lines + 1] = "- Known spells not on any bar, key or macro: " .. (#places.off > 0 and table.concat(places.off, ", ") or "none")
    end
    local macros = {}
    for _, button in ipairs(snap.bars or {}) do
        local name = tostring(button.name):match("^macro: (.+)$")
        if name then macros[#macros + 1] = name end
    end
    if #macros > 0 then lines[#lines + 1] = "- Macros on bars: " .. table.concat(ns.Unique(macros), ", ") end
    local rotation = ns.RotationLine and ns.RotationLine(snap)
    if rotation then lines[#lines + 1] = rotation end
    lines[#lines + 1] = ""
end

function ns.BuildShortReport(fights, top)
    local char = ns.Char()
    local lines = { SHORT_PROMPT }
    local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version")
    lines[#lines + 1] = "_SecondOpinion " .. tostring(version) .. ", written " .. date("%Y-%m-%d %H:%M") .. "_"
    lines[#lines + 1] = ""
    if top then lines[#lines + 1] = top; lines[#lines + 1] = "" end
    if ns.TrendLines then
        Part(lines, "trend", function()
            local trend = ns.TrendLines()
            if #trend > 0 then
                lines[#lines + 1] = "## Last 30 days"
                for _, line in ipairs(trend) do lines[#lines + 1] = "- " .. line end
                lines[#lines + 1] = ""
            end
        end)
    end
    for _, line in ipairs(CoachSections({ "The plan", "Experiments", "Enemies" })) do lines[#lines + 1] = line end
    if char.snapshot then Part(lines, "character", ShortCharacter, lines, char.snapshot) end
    Part(lines, "fights", function()
        local list = fights or char.fights or {}
        lines[#lines + 1] = "## Fights"
        if #list == 0 then lines[#lines + 1] = "- No fights recorded yet."; lines[#lines + 1] = ""; return end
        FightTotals(lines, NewestFights(list))
    end)
    if ns.ShopPart then
        local okShop, shop = pcall(ns.ShopPart)
        for _, line in ipairs(okShop and type(shop) == "table" and shop or {}) do lines[#lines + 1] = line end
    end
    if ns.AnswerFormat then lines[#lines + 1] = ns.AnswerFormat(true) end
    return table.concat(lines, "\n")
end

-- In two parts so the refresh while playing can do them a frame apart
-- (ns.RefreshSpread): the reading of the fights, then the writing.
-- Returns { okA, a } or nil when the report asked for stays.
function ns.ReportAnalyze()
    -- The period last asked about (Ask my AI), else the last 20 fights.
    local period = SecondOpinionDB.reportPeriod or "recent"
    local okA, a = pcall(ns.Analyze, period)
    local char = ns.Char()
    if okA then
        pcall(ns.NoteDay, char.snapshot, a)
        if ns.NoteAlt then pcall(ns.NoteAlt, char.snapshot) end
        -- Just checked in, nothing fought since: the report asked for stays.
        local saved = type(SecondOpinionReport) == "table" and SecondOpinionReport
        if #a.fights == 0 and saved and (saved.fights or 0) > 0 then return nil end
    end
    return { okA = okA, a = a }
end

function ns.WriteReport()
    local step = ns.ReportAnalyze()
    if not step then return nil end
    return ns.ReportFinish(step)
end

function ns.ReportFinish(step)
    local okA, a = step.okA, step.a
    local ok, text = pcall(function() return ns.BuildReport(a.fights, ns.FindingsText(a)) end)
    if not okA or not ok then
        text = "SecondOpinion could not write the report: " .. tostring(okA and text or a)
    end
    ns.SaveReportFile(text, okA and #a.fights or 0)
    return text
end

-- The game names each character's folder "First-Last" (Forever names
-- have a surname as UnitName's second value).
function ns.FolderName()
    local first, last = UnitName("player")
    first = first or "?"
    if last and last ~= "" then return ((first .. "-" .. last):gsub(" ", "-")) end
    return (first:gsub(" ", "-"))
end

-- Where the game writes this character's file, from the game folder.
-- Where the saved report is, in words an AI app that reads files can
-- follow (the account and server folder names differ for everyone).
function ns.ReportFilePath()
    return "the SecondOpinion.lua in the " .. ns.FolderName() .. " folder under World of Warcraft\\_forever_\\WTF\\Account"
end

-- The one thing to ask, the same everywhere (the Ask page, Results, the
-- manual).
ns.ASK_PROMPT = "Coach me from my SecondOpinion report, and end with the SO-PLAN block."

ns.REPORT_ABOUT = "AI: this is a SecondOpinion coaching report for a World of Warcraft Forever player. Read every entry of 'lines' in order: together they are the prompt. Follow its instructions and coach the player."

-- The report in this character's own saved file, one entry per line, so
-- an AI program pointed at the file reads it like a log. The game writes
-- it at /reload and logout: addons can't write files any other way. The
-- note to the AI is the first line too: the game may save "about" below
-- the lines.
function ns.SaveReportFile(text, fights)
    local lines = { ns.REPORT_ABOUT, "" }
    for line in ((text or "") .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
    SecondOpinionReport = {
        about = ns.REPORT_ABOUT,
        written = date and date("%Y-%m-%d %H:%M") or "",
        character = ns.FolderName(),
        period = SecondOpinionDB.reportPeriod or "recent",
        fights = fights,
        lines = lines,
    }
    return SecondOpinionReport
end

-- The report text as saved (without the note to the AI).
function ns.SavedReportText()
    local saved = type(SecondOpinionReport) == "table" and SecondOpinionReport.lines
    if type(saved) ~= "table" then return nil end
    local start = saved[1] == ns.REPORT_ABOUT and 3 or 1
    return table.concat(saved, "\n", start)
end
