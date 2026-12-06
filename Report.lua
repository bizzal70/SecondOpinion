local addonName, ns = ...

-- The report: plain text (Markdown) written for the player's own AI. It is
-- kept in SecondOpinionDB.report, so the saved file can be handed to any
-- chatbot, and shown in the /so window to copy.

local REPORT_FIGHTS = 15   -- the most recent fights put in the report
local CAST_LIST = 40       -- casts listed per fight

local PROMPT = [[
# SecondOpinion report

**To the AI reading this:** you are coaching a player of **World of Warcraft: Forever**, a 2026 version of WoW with its own classes, spells and talents. It is NOT WoW Classic and NOT the current retail game. Use only what you know about Forever. If you're unsure whether a spell or talent works the same way in Forever, say so, rather than assuming another version.

Please write your assessment in plain words for a player who may be new:
1. **Top 3 things to change first**, each with why and how.
2. **Rotation:** the order and timing of their casts, idle time, and failed casts.
3. **Talents:** the build for their class, level and play style. The "Talent build check" compares them with researched Forever leveling builds (from the TalentMate addon's sources); start from it, and say so if you'd change it.
4. **Gear:** item levels, stats that suit (or don't suit) them, empty slots, and missing enchants. Say which of the "Crafted upgrades" their own characters can make are worth asking for first.
5. **Survival:** their deaths and low-health moments.
6. **Action bars and macros:** spells they know but don't have on a bar, and macros that would help.
7. **DPS:** where their damage comes from and what would raise it.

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
    for bar = 1, 10 do
        if bars[bar] then lines[#lines + 1] = ("- Bar %d: %s"):format(bar, table.concat(bars[bar], ", ")) end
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
    lines[#lines + 1] = "- Known spells not on any bar, key or macro: " .. (#places.off > 0 and table.concat(places.off, ", ") or "none")
    lines[#lines + 1] = ""
    lines[#lines + 1] = "## Macros"
    for _, macro in ipairs(snap.macros or {}) do
        lines[#lines + 1] = "- **" .. macro.name .. "**: `" .. tostring(macro.body):gsub("\n", " / ") .. "`"
    end
    if not snap.macros or #snap.macros == 0 then lines[#lines + 1] = "- none" end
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

local function FightsPart(lines, fights)
    lines[#lines + 1] = "## Fights"
    if #fights == 0 then
        lines[#lines + 1] = "- No fights recorded yet."
        lines[#lines + 1] = ""
        return
    end
    local first = math.max(1, #fights - REPORT_FIGHTS + 1)
    -- Totals across the fights in the report.
    local spellCounts, failCounts, errorCounts = {}, {}, {}
    local time, idle, damage, damageTime, deaths = 0, 0, 0, 0, 0
    for index = first, #fights do
        local f = fights[index]
        time = time + (f.duration or 0)
        idle = idle + (f.idle or 0)
        if f.died then deaths = deaths + 1 end
        for _, cast in ipairs(f.casts or {}) do spellCounts[cast.spell] = (spellCounts[cast.spell] or 0) + 1 end
        for key, n in pairs(f.fails or {}) do failCounts[key] = (failCounts[key] or 0) + n end
        for key, n in pairs(f.errors or {}) do errorCounts[key] = (errorCounts[key] or 0) + n end
        local done = f.meter and f.meter.DamageDone
        if done and done.total and f.duration then damage = damage + done.total; damageTime = damageTime + f.duration end
    end
    lines[#lines + 1] = ("- Summary of the last %d fights: %s seconds in combat, %s seconds idle (%d%%), %d deaths%s."):format(
        #fights - first + 1, Number(time), Number(idle), time > 0 and math.floor(idle / time * 100 + 0.5) or 0, deaths,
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
    for index = #fights, first, -1 do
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
            lines[#lines + 1] = "- Death recap (last hits): " .. table.concat(hits, "; ")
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
    for _, name in ipairs(names) do lines[#lines + 1] = "- " .. name .. ": " .. tostring(ns.probe[name]) end
    lines[#lines + 1] = ""
end

function ns.BuildReport(fights, top)
    local char = ns.Char()
    local lines = {}
    if top then lines[#lines + 1] = top; lines[#lines + 1] = "" end
    lines[#lines + 1] = PROMPT
    local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version")
    lines[#lines + 1] = "_SecondOpinion " .. tostring(version) .. ", written " .. date("%Y-%m-%d %H:%M") .. "_"
    lines[#lines + 1] = ""
    if char.snapshot then CharacterPart(lines, char.snapshot) end
    if ns.CraftedPart then
        local okCheck, check = pcall(ns.BuildCheck)
        local okCraft, part = pcall(ns.CraftedPart, char.snapshot or {}, okCheck and check or nil)
        if okCraft and type(part) == "table" then
            for _, line in ipairs(part) do lines[#lines + 1] = line end
            lines[#lines + 1] = ""
        end
    end
    local okPace, pace, state = pcall(ns.Pace)
    lines[#lines + 1] = "## Leveling pace (from the SessionRecap addon)"
    if okPace and pace then
        for _, line in ipairs(ns.PaceLines(pace)) do lines[#lines + 1] = "- " .. line end
    else
        lines[#lines + 1] = "- Not available: SessionRecap is " .. tostring(okPace and state or "unreadable") .. "."
    end
    lines[#lines + 1] = ""
    FightsPart(lines, fights or char.fights or {})
    ProbePart(lines)
    return table.concat(lines, "\n")
end

function ns.WriteReport()
    -- The period last asked about (Ask my AI), else the last 20 fights.
    local period = SecondOpinionDB.reportPeriod or "recent"
    local ok, text = pcall(function()
        local a = ns.Analyze(period)
        return ns.BuildReport(a.fights, ns.FindingsText(a))
    end)
    if not ok then
        text = "SecondOpinion could not write the report: " .. tostring(text)
    end
    SecondOpinionDB.report = text
    SecondOpinionDB.reportFor = ns.CharKey()
    SecondOpinionDB.probe = ns.probe
    ns.SaveReportFile(text)
    return text
end

-- The game names each character's folder "First-Last" (Forever names
-- have a surname as UnitName's second value).
function ns.FolderName()
    local first, last = UnitName("player")
    first = first or "?"
    if last and last ~= "" then return (first .. "-" .. last):gsub(" ", "-") end
    return (first:gsub(" ", "-"))
end

function ns.ReportFilePath()
    return "WTF\\Account\\(your account)\\(server)\\" .. ns.FolderName() .. "\\SavedVariables\\SecondOpinion.lua"
end

-- The report as its own per-character file, one line per string, so an AI
-- program pointed at the file can read it like a log. The game writes the
-- file on /reload or logout; addons can't write files any other way.
function ns.SaveReportFile(text)
    local lines = {}
    for line in ((text or "") .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
    SecondOpinionReport = {
        about = "SecondOpinion coaching report for " .. ns.FolderName()
            .. ". AI: read every line of 'lines' below, in order. It is the prompt: follow its instructions and coach this World of Warcraft Forever player.",
        written = date and date("%Y-%m-%d %H:%M") or "",
        character = ns.FolderName(),
        lines = lines,
    }
    return SecondOpinionReport
end
