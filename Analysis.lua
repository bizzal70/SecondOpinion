local addonName, ns = ...

-- "How am I doing?": the fights of a period (since your last check-in, this
-- session, or your last 20), compared with the fights before them, turned
-- into findings, each with what was seen (numbers, how many fights) and
-- what to do. Only what was recorded is used: nothing is guessed.
--
-- ns.Analyze(period) -> {
--   period, label, fights (newest first), counted (fights long enough to judge),
--   now, before (totals), check (the talent build check),
--   findings = { { level = "fix" | "worth" | "good", area, title, saw, todo, fight } },
-- }

ns.PERIODS = {
    { key = "checkin", label = "Since my change" },
    { key = "session", label = "This session" },
    { key = "recent", label = "Last 20 fights" },
}

-- A fight too small to judge (a critter, one hit): left out of the averages.
local function Tiny(f)
    return (f.duration or 0) < 4 and #(f.casts or {}) <= 1
end
ns.TinyFight = Tiny

-- The game's red error messages, in plain words, and what to do.
local ERRORS = {
    { "range", "out of range", "Step closer before you press it, or open with a spell that reaches further while you close in." },
    { "facing", "facing the wrong way", "Turn to face the enemy before you press (with a controller, let the camera turn you first)." },
    { "front of you", "the enemy wasn't in front of you", "Turn to face the enemy before you press." },
    { "not ready", "pressed before it was ready", "Wait for the cooldown to finish: watch the button's sweep, or put the spell where you can see it." },
    { "can't do that yet", "pressed before it was ready", "Wait for the cooldown to finish, or have what it needs up first (for a paladin's Judgement, a seal)." },
    { "not enough mana", "out of mana", "Drink between fights, and use cheaper spells while mana is low." },
    { "not enough rage", "not enough rage", "Let rage build with auto-attacks before using abilities." },
    { "not enough energy", "not enough energy", "Leave a moment between abilities for energy to come back." },
    { "invalid target", "no valid target", "Select an enemy first (or a friend for helpful spells)." },
    { "line of sight", "no line of sight", "Step out from behind the obstacle." },
    { "another action", "another action was in progress", "Let one cast finish before pressing the next." },
}

local function Pct(part, whole)
    if not whole or whole <= 0 then return 0 end
    return math.floor(part / whole * 100 + 0.5)
end
ns.Pct = Pct

function ns.Fmt(value)
    if type(value) ~= "number" then return "?" end
    if value >= 10000 then return ("%.1fk"):format(value / 1000) end
    return ("%.0f"):format(value)
end
local Fmt = ns.Fmt

-- The fights of a period, newest first, and the ones before to compare with.
function ns.PeriodFights(period)
    local char = ns.Char()
    local all = char.fights or {}
    local now, before = {}, {}
    local function InPeriod(f)
        if period == "session" then return f.session == ns.session end
        if period == "checkin" then return (f.id or 0) > (char.lastAsk or 0) end
        return nil
    end
    if period == "recent" then
        for index = #all, 1, -1 do
            if #now < 20 then now[#now + 1] = all[index] elseif #before < 20 then before[#before + 1] = all[index] end
        end
        return now, before
    end
    for index = #all, 1, -1 do
        local f = all[index]
        if InPeriod(f) then now[#now + 1] = f end
    end
    local wanted = math.max(#now, 5)
    for index = #all, 1, -1 do
        local f = all[index]
        if not InPeriod(f) and #before < wanted then before[#before + 1] = f end
    end
    return now, before
end

local GCD = 1.5
-- A first spell this late means you weren't fighting back yet (looting,
-- eating, walking): that wait counts under slow starts, not idle time.
local LATE_START = 10

local function Median(list)
    if #list == 0 then return nil end
    local sorted = {}
    for i, v in ipairs(list) do sorted[i] = v end
    table.sort(sorted)
    local mid = math.floor((#sorted + 1) / 2)
    if #sorted % 2 == 0 then return (sorted[mid] + sorted[mid + 1]) / 2 end
    return sorted[mid]
end
ns.Median = Median

-- The longest stretch with nothing cast after the first spell of a fight.
local function LongestStall(f)
    local casts, presses = f.casts or {}, {}
    for _, c in ipairs(casts) do
        if ns.IsBusyCast(c) then presses[#presses + 1] = c end
    end
    if #presses == 0 then return nil end
    local longest, previous = 0, math.max(presses[1].t, 0)
    for i = 2, #presses do
        local at = math.max(presses[i].t, 0)
        if at - previous > longest then longest = at - previous end
        previous = at
    end
    if not f.died and f.duration and f.duration - previous > longest then longest = f.duration - previous end
    return longest
end

-- Enemy levels against yours, from "Mangy Wolf (level 5)": the average of
-- (enemy - you) in a fight, or nil when no level is known.
local function LevelGap(f)
    local mine, sum, count = tonumber(f.level), 0, 0
    if not mine then return nil end
    for _, enemy in ipairs(f.enemies or {}) do
        local level = tonumber(tostring(enemy):match("%(level (%d+)"))
        if level then sum, count = sum + level - mine, count + 1 end
    end
    return count > 0 and sum / count or nil
end
ns.LevelGap = LevelGap

-- One fight's numbers, worked out the same way everywhere: the advice,
-- the day's history, the report, the line after a fight and best fights.
-- time and idle leave out the wait before a late first spell (over
-- LATE_START seconds: you were hit while doing something else); damage
-- per second is over the meter's own seconds, else the fight's.
-- { tiny, noCast, late, time, idle, damage, damageTime, dps }
function ns.FightNumbers(f)
    local n = { tiny = Tiny(f), noCast = #(f.casts or {}) == 0, time = f.duration or 0, idle = f.idle or 0 }
    if n.noCast then
        n.time, n.idle = 0, 0
    elseif f.firstCast and f.firstCast > LATE_START then
        n.late = true
        n.time = math.max(n.time - f.firstCast + GCD, 0)
        n.idle = math.max(n.idle - (f.firstCast - GCD), 0)
    end
    local done = f.meter and f.meter.DamageDone
    local seconds = (done and tonumber(done.duration) and done.duration > 0) and done.duration or f.duration
    if done and tonumber(done.total) and seconds and seconds > 0 then
        n.damage, n.damageTime, n.dps = done.total, seconds, done.total / seconds
    end
    return n
end

local function Totals(fights)
    local t = { fights = 0, all = #fights, time = 0, idle = 0, waiting = 0, waitFor = {}, deaths = 0, damage = 0, damageTime = 0,
        firstCast = 0, firstCount = 0, firsts = {}, noCast = 0, lateStarts = 0, errors = {}, errorFights = {}, fails = {}, avoidable = 0, taken = 0,
        avoidFrom = {}, bySpell = {}, healing = 0, gap = 0, gapCount = 0 }
    for _, f in ipairs(fights) do
        if f.died then t.deaths = t.deaths + 1; t.lastDeath = t.lastDeath or f end
        local n = ns.FightNumbers(f)
        if not n.tiny then
            t.fights = t.fights + 1
            if n.noCast then
                -- Nothing cast at all (hit while doing something else): not
                -- a rotation to judge.
                t.noCast = t.noCast + 1
            else
                local time, idle = n.time, n.idle
                if n.late then t.lateStarts = t.lateStarts + 1 end
                t.time = t.time + time
                t.idle = t.idle + idle
                if f.waiting and f.waiting > 0 then
                    t.waiting = t.waiting + f.waiting
                    for _, s in ipairs(f.waitFor or {}) do t.waitFor[s] = true end
                end
                local stall = LongestStall(f) or 0
                if not t.idlest or idle > t.idlestIdle then t.idlest, t.idlestIdle, t.stall = f, idle, stall end
            end
            if f.firstCast then
                t.firstCast = t.firstCast + f.firstCast; t.firstCount = t.firstCount + 1
                t.firsts[#t.firsts + 1] = f.firstCast
            end
            local gap = LevelGap(f)
            if gap then t.gap, t.gapCount = t.gap + gap, t.gapCount + 1 end
        end
        for text, n in pairs(f.errors or {}) do
            t.errors[text] = (t.errors[text] or 0) + n
            t.errorFights[text] = (t.errorFights[text] or 0) + 1
        end
        for spell, n in pairs(f.fails or {}) do t.fails[spell] = (t.fails[spell] or 0) + n end
        local meter = f.meter or {}
        local done = meter.DamageDone
        if n.dps and not n.tiny then
            t.damage = t.damage + n.damage
            t.damageTime = t.damageTime + n.damageTime
            for _, s in ipairs(done.spells or {}) do
                if s.spell and s.total then t.bySpell[s.spell] = (t.bySpell[s.spell] or 0) + s.total end
            end
        end
        if meter.HealingDone and meter.HealingDone.total then t.healing = t.healing + meter.HealingDone.total end
        if meter.DamageTaken and meter.DamageTaken.total then t.taken = t.taken + meter.DamageTaken.total end
        local avoid = meter.AvoidableDamageTaken
        if avoid and avoid.total and avoid.total > 0 then
            t.avoidable = t.avoidable + avoid.total
            for _, s in ipairs(avoid.spells or {}) do
                if s.spell and s.total then t.avoidFrom[s.spell] = (t.avoidFrom[s.spell] or 0) + s.total end
            end
        end
    end
    t.dps = t.damageTime > 0 and t.damage / t.damageTime or nil
    t.idlePct = Pct(t.idle, t.time)
    t.medianFirst = Median(t.firsts)
    t.levelGap = t.gapCount > 0 and t.gap / t.gapCount or nil
    return t
end
ns.Totals = Totals

local function Biggest(counts)
    local best, most
    for key, n in pairs(counts or {}) do
        if not most or n > most then best, most = key, n end
    end
    return best, most
end

local function Sorted(counts)
    local list = {}
    for key, n in pairs(counts or {}) do list[#list + 1] = { key, n } end
    table.sort(list, function(a, b) return a[2] > b[2] end)
    return list
end
ns.Sorted = Sorted

-- The newest fight with this error message in it.
local function FightWith(fights, text)
    for _, f in ipairs(fights) do
        if f.errors and f.errors[text] then return f end
    end
end

-- Whether a macro's text names `spell` as a whole name ("Seal" is not
-- "Seal of Righteousness"; "Judgement" is not "Improved Judgement").
local function MacroCasts(body, spell)
    for line in (tostring(body or "") .. "\n"):gmatch("([^%c]*)%c") do
        -- "/cast", "/castsequence", "/use" and the like; not "#showtooltip".
        local rest = line:match("^%s*/%a+%s+(.*)$")
        if rest then
            for clause in (rest .. ";"):gmatch("([^;]*);") do
                clause = clause:gsub("%b[]", ""):gsub("reset=%S+", "")
                for name in (clause .. ","):gmatch("([^,]*),") do
                    name = name:gsub("^%s*!?", ""):gsub("%s*%b()%s*$", ""):gsub("%s+$", "")
                    if name == spell then return true end
                end
            end
        end
    end
    return false
end
ns.MacroCasts = MacroCasts

-- Where each known spell can be pressed from:
--   pressed[spell] = true          on a bar button or bound to a key
--   viaMacro[spell] = macro name   cast by a macro that's on a bar or a key
--   idleMacro[spell] = macro name  only in a macro that's on no bar or key
--   off = { spells in none of these }
function ns.SpellPlaces(snap)
    local pressed, usedMacros = {}, {}
    for _, button in ipairs(snap.bars or {}) do
        pressed[button.name] = true
        local macro = type(button.name) == "string" and button.name:match("^macro: (.+)$")
        if macro then usedMacros[macro] = true end
    end
    for _, binding in ipairs(snap.bindings or {}) do
        local command = tostring(binding.command)
        local macro, spell = command:match("^MACRO (.+)$"), command:match("^SPELL (.+)$")
        if macro then usedMacros[macro] = true end
        if spell then pressed[spell] = true end
    end
    local viaMacro, idleMacro, off = {}, {}, {}
    for _, spell in ipairs(snap.spells or {}) do
        if not pressed[spell] then
            for _, macro in ipairs(snap.macros or {}) do
                if MacroCasts(macro.body, spell) then
                    if usedMacros[macro.name] then viaMacro[spell] = macro.name; break end
                    idleMacro[spell] = idleMacro[spell] or macro.name
                end
            end
            if viaMacro[spell] then idleMacro[spell] = nil end
            if not viaMacro[spell] and not idleMacro[spell] then off[#off + 1] = spell end
        end
    end
    return { pressed = pressed, viaMacro = viaMacro, idleMacro = idleMacro, off = off, usedMacros = usedMacros }
end

-- Spells you know but have on no button and in no macro.
function ns.SpellsOffBars(snap)
    return ns.SpellPlaces(snap).off
end

-- The name of a macro that casts `spell` along with other spells (a
-- /castsequence, or several /cast lines): a rotation macro, which tries
-- every spell in it on each press. nil if there's none.
-- The different spells a macro casts, by whole name.
function ns.MacroSpellNames(body)
    local names, seen = {}, {}
    for line in (tostring(body or "") .. "\n"):gmatch("([^%c]*)%c") do
        local command, rest = line:match("^%s*(/%a+)%s+(.*)$")
        if command == "/cast" or command == "/castsequence" or command == "/castrandom" then
            for clause in (rest .. ";"):gmatch("([^;]*);") do
                clause = clause:gsub("%b[]", ""):gsub("reset=%S+", "")
                for name in (clause .. ","):gmatch("([^,]*),") do
                    name = name:gsub("^%s*!?", ""):gsub("%s*%b()%s*$", ""):gsub("%s+$", "")
                    if name ~= "" and not seen[name] then seen[name] = true; names[#names + 1] = name end
                end
            end
        end
    end
    return names
end

-- A macro that casts `spell` (its whole name) among other spells: it
-- tries each one on every press, so "not ready" is expected. Returns the
-- macro's name and the set of spells it casts.
--
-- 0.15.2: with `fails` ({ [spell] = count }), the macro that covers most
-- of them, and the set is every such macro's spells joined: a warrior's
-- Charge Rage and Tank Fill both try spells that refuse by design.
local function MacroSet(body)
    local names = ns.MacroSpellNames(body)
    if #names < 2 then return nil end
    local set = {}
    for _, name in ipairs(names) do set[name] = true end
    -- 0.15.5: a hunter macro that starts attacking and tries Raptor Strike
    -- (MacroKit's hunter Melee) fires Auto Shot at range too.
    if set["Raptor Strike"] and tostring(body or ""):find("/startattack", 1, true) then set["Auto Shot"] = true end
    return set
end
function ns.RotationMacroWith(snap, spell, fails)
    local best, bestSet, bestCover, joined = nil, nil, -1, nil
    for _, macro in ipairs(snap and snap.macros or {}) do
        local set = MacroSet(macro.body)
        if set then
            if not fails then
                if set[spell] then return tostring(macro.name), set end
            else
                local cover, touches = 0, false
                for name, count in pairs(fails) do
                    if set[(name:gsub(" %(interrupted%)$", ""))] then cover = cover + count; touches = true end
                end
                if touches then
                    joined = joined or {}
                    for name in pairs(set) do joined[name] = true end
                end
                if set[spell] and cover > bestCover then best, bestSet, bestCover = tostring(macro.name), set, cover end
            end
        end
    end
    if best then return best, joined or bestSet end
end

-- What a macro that tries several spells on every press is told by design
-- (0.15.2): "not ready" while a spell cools down, and, when it has Charge,
-- "You are in combat" from presses while you run in (the game marks you
-- in combat a moment after Charge, so the next press still tries Charge).
local function InCombatText(text)
    if type(text) ~= "string" then return false end
    return text == _G.SPELL_FAILED_AFFECTING_COMBAT or text:lower() == "you are in combat"
end
-- 0.15.5: a macro that shoots and tries Raptor Strike on every press is
-- told "Out of range." for Raptor Strike while the enemy is far, and
-- "Target too close" for Auto Shot once it reaches you: the other half of
-- the macro does the work then.
local function RangeText(text)
    if type(text) ~= "string" then return false end
    local lower = text:lower()
    return text == _G.SPELL_FAILED_OUT_OF_RANGE or text == _G.ERR_OUT_OF_RANGE or text == _G.SPELL_FAILED_TOO_CLOSE
        or lower == "out of range." or lower == "out of range" or lower == "target too close"
end
function ns.MacroExpectedText(text, spells)
    if ns.NotReadyText(text) then return true, "ready" end
    if spells and spells["Charge"] and InCombatText(text) then return true, "combat" end
    if spells and spells["Raptor Strike"] and spells["Auto Shot"] and RangeText(text) then return true, "range" end
    return false
end

-- "2 levels below", "about", "3 levels above" for an average level gap.
function ns.GapText(gap)
    local whole = math.floor(math.abs(gap) + 0.5)
    if whole == 0 then return "level with" end
    return ("%d level%s %s"):format(whole, whole == 1 and "" or "s", gap < 0 and "below" or "above")
end

local SKIP_EMPTY ={ ["Off hand"] = true, ["Ranged"] = true }
local LATER_SLOTS = { ["Neck"] = 20, ["Ring 1"] = 20, ["Ring 2"] = 20, ["Trinket 1"] = 30, ["Trinket 2"] = 30, ["Back"] = 15,
    -- Starting characters have none of these: only expected after a few levels.
    -- Head and shoulders: Wowhead's Forever item lists (read 2026-12-06)
    -- have no helms to speak of before level 20 (crafted ones need 20) and
    -- only a few shoulder drops from 15, crafted ones from 17.
    ["Head"] = 20, ["Shoulder"] = 18, ["Waist"] = 5, ["Wrist"] = 5, ["Hands"] = 5 }
ns.LATER_SLOTS, ns.SKIP_EMPTY = LATER_SLOTS, SKIP_EMPTY

function ns.Analyze(period)
    period = period or "checkin"
    local char = ns.Char()
    local snap = char.snapshot or {}
    local fights, earlier = ns.PeriodFights(period)
    local now, before = Totals(fights), Totals(earlier)
    local out = { period = period, fights = fights, now = now, before = before, findings = {} }
    for _, p in ipairs(ns.PERIODS) do if p.key == period then out.label = p.label end end
    local function Add(level, area, title, saw, todo, fight)
        out.findings[#out.findings + 1] = { level = level, area = area, title = title, saw = saw, todo = todo, fight = fight, n = #out.findings }
    end
    local n = now.fights

    -- Rotation: idle time, slow starts, failed presses.
    if n >= 2 then
        -- What was left out of idle time, said plainly.
        local leftOut = {}
        if now.noCast > 0 then
            leftOut[#leftOut + 1] = ("%d fight%s where you cast nothing at all"):format(now.noCast, now.noCast == 1 and "" or "s")
        end
        if now.lateStarts > 0 then
            leftOut[#leftOut + 1] = ("the wait before a first spell that came over %d seconds in (%d fight%s, under slow starts)"):format(
                LATE_START, now.lateStarts, now.lateStarts == 1 and "" or "s")
        end
        local note = #leftOut > 0 and (" Left out: " .. table.concat(leftOut, "; ") .. ".") or ""
        -- Cooldown waits (0.8.3) aren't idle: say so, so the number isn't a worry.
        local waitNames = {}
        for s in pairs(now.waitFor or {}) do waitNames[#waitNames + 1] = s end
        table.sort(waitNames)
        local waitWords = #waitNames > 1 and (table.concat(waitNames, ", ", 1, #waitNames - 1) .. " and " .. waitNames[#waitNames]) or waitNames[1]
        if waitWords and now.time > 0 and (now.waiting or 0) >= now.time * 0.15 then
            Add("good", "Rotation", "Your pauses are mostly cooldowns",
                ("For %s of %s seconds of fighting, %s %s cooling down and there was nothing else worth pressing: your auto-attack does the work then. Those seconds aren't counted as idle."):format(
                    Fmt(now.waiting), Fmt(now.time), waitWords, #waitNames > 1 and "were all" or "was"),
                "Nothing to fix. New spells and talents as you level will fill these gaps.")
        end
        if now.time > 0 and now.idlePct >= 15 then
            Add(now.idlePct >= 25 and "fix" or "worth", "Rotation",
                ("Idle %d%% of fight time"):format(now.idlePct),
                ("For %s of %s seconds of fighting you pressed nothing you could have. Longest gap: %s seconds. (A global cooldown after each press, and waiting for your cooldowns, don't count.)%s"):format(
                    Fmt(now.idle), Fmt(now.time), Fmt(now.stall), note),
                (function()
                    local offer = ns.RotationOffer and ns.RotationOffer(snap)
                    if offer then return "Between your big spells, keep pressing your main attack or a filler spell. MacroKit's " .. offer.name .. " does this on one button: press it again and again through the fight." end
                    return "Between your big spells, keep pressing your main attack or a filler spell. MacroKit has one-button rotation macros that do this for you."
                end)(),
                now.idlest)
        elseif before.fights >= 2 and before.time > 0 and before.idlePct - now.idlePct >= 5 then
            Add("good", "Rotation", ("Idle time down to %d%%"):format(now.idlePct),
                ("It was %d%% in the fights before."):format(before.idlePct), "Keep it up.")
        end
        -- The middle fight, not the average: one fight where you were
        -- looting when hit would otherwise make every start look slow.
        if now.firstCount >= 2 and now.medianFirst and (now.medianFirst > 2 or now.lateStarts * 3 >= now.firstCount) then
            local late = now.lateStarts > 0 and (" In %d of them it came over %d seconds in: when something attacks you, fight back straight away."):format(now.lateStarts, LATE_START) or ""
            Add("worth", "Rotation", ("Slow starts: first spell at %.1fs in a typical fight"):format(now.medianFirst),
                ("In the middle fight of %d, your first spell landed %.1f seconds in.%s"):format(now.firstCount, now.medianFirst, late),
                "Open with a spell as you pull, or just before: a ranged opener, a charge, or your seal.")
        end
    end
    -- "Not ready" presses: when the spell failing most is in a macro that
    -- casts several spells (a /castsequence or rotation macro), the macro
    -- tries it on every press by design and nothing is lost.
    local spell, spellCount = Biggest(now.fails)
    local rotation, inMacro = nil, nil
    if spell then rotation, inMacro = ns.RotationMacroWith(snap, spell, now.fails) end
    -- Only harmless when nearly all the failed casts are that macro's spells.
    if rotation then
        local all, mine = 0, 0
        for name, count in pairs(now.fails) do
            all = all + count
            if inMacro[(name:gsub(" %(interrupted%)$", ""))] then mine = mine + count end
        end
        if all == 0 or mine / all < 0.8 then rotation = nil end
    end
    local errorCount, notReady, namedSpell, inCombat, inRange = 0, 0, false, 0, 0
    for _, pair in ipairs(Sorted(now.errors)) do
        local text, count = pair[1], pair[2]
        errorCount = errorCount + count
        local lower, plain, todo = text:lower(), text, "Check what the message means and press it at a better moment."
        local expected, why = false, nil
        if rotation then expected, why = ns.MacroExpectedText(text, inMacro) end
        if expected then
            notReady = notReady + count
            if why == "combat" then inCombat = inCombat + count end
            if why == "range" then inRange = inRange + count end
        elseif count >= 3 and #out.findings < 12 then
            for _, rule in ipairs(ERRORS) do
                if lower:find(rule[1], 1, true) then plain, todo = rule[2], rule[3]; break end
            end
            local inFights = now.errorFights[text] or 0
            -- The failed-cast count comes from the game's "cast failed"
            -- events, not from this message, so it's named once, as its own number.
            local most = ""
            if spell and not namedSpell then
                namedSpell = true
                most = (" Across these fights %s failed most often: %d failed casts (with any message)."):format(spell, spellCount)
            end
            Add((count >= 6 or inFights * 2 >= #fights) and "fix" or "worth", "Rotation",
                ("%d presses failed: %s"):format(count, plain),
                ("The game said \"%s\" %d times, in %d of %d fights.%s"):format(text, count, inFights, #fights, most),
                todo, FightWith(fights, text))
        end
    end
    if notReady > 0 and inRange > 0 then
        Add("good", "Rotation", ("Your %s macro's failed presses are harmless"):format(rotation),
            ("The game refused %d presses, mostly %s (%d failed casts): %d times for distance (Raptor Strike is out of range while you shoot, and Auto Shot is too close once an enemy reaches you), and %d times a spell that wasn't ready. Your %s macro tries both on every press, so whichever fits the distance still lands: nothing is lost."):format(
                notReady, spell, spellCount, inRange, notReady - inRange, rotation),
            "Keep pressing the macro. If the red messages bother you, MacroKit can hide them.")
    elseif notReady > 0 and inCombat > 0 then
        Add("good", "Rotation", ("Your %s macro's failed presses are harmless"):format(rotation),
            ("The game refused %d presses, mostly %s (%d failed casts): %d times \"You are in combat\" from pressing again while you ran in (the game marks you in combat a moment after Charge, so the macro still tries Charge), and %d times a spell that wasn't ready. Your %s macro tries each spell on every press, so the rest of it still runs: nothing is lost."):format(
                notReady, spell, spellCount, inCombat, notReady - inCombat, rotation),
            "Keep pressing the macro. If the red messages bother you, MacroKit can hide them.")
    elseif notReady > 0 then
        Add("good", "Rotation", ("Your %s macro's \"not ready\" messages are harmless"):format(rotation),
            ("The game said a spell wasn't ready %d times, mostly %s (%d failed casts). Your %s macro tries %s on every press, so when it's cooling down the game says so, and the rest of the macro still runs: nothing is lost."):format(
                notReady, spell, spellCount, rotation, spell),
            "Keep pressing the macro. If the red messages bother you, MacroKit can hide them.")
    end
    if n >= 3 and errorCount == 0 then
        Add("good", "Rotation", "No failed presses", ("Not one failed cast in %d fights."):format(n), "Clean.")
    end

    -- Damage: up or down on before, and avoidable damage.
    if now.dps and before.dps and before.dps > 0 and n >= 2 then
        local change = Pct(now.dps - before.dps, before.dps)
        if change >= 5 then
            Add("good", "Damage", ("Damage per second up %d%%"):format(change),
                ("%s a second now, %s in the fights before."):format(Fmt(now.dps), Fmt(before.dps)), "Whatever changed, it worked.")
        elseif change <= -10 then
            -- Like with like: enemies much nearer your level (or above it)
            -- than before have more health and armor, so the same play does
            -- less damage a second.
            local tougher = now.levelGap and before.levelGap and now.levelGap - before.levelGap >= 3
            if tougher then
                out.dpsNote = ("your enemies are now about %s yours (%s before), so lower damage a second is expected"):format(
                    ns.GapText(now.levelGap), ns.GapText(before.levelGap))
            else
                Add("worth", "Damage", ("Damage per second down %d%%"):format(-change),
                    ("%s a second now, %s in the fights before, against enemies of about the same level. More enemies at once can explain it."):format(Fmt(now.dps), Fmt(before.dps)),
                    "Compare the damage by spell in a fight from each: a spell that used to do a big share and now doesn't is the place to look.")
            end
        end
    end
    if now.avoidable > 0 then
        local from = Biggest(now.avoidFrom)
        local share = Pct(now.avoidable, now.taken)
        Add(share >= 10 and "fix" or "worth", "Survival", ("%s damage you could have avoided"):format(Fmt(now.avoidable)),
            ("That's %d%% of the damage you took%s. The game marks it avoidable: you could have moved out of it."):format(share, from and (", mostly from " .. from) or ""),
            "Watch for ground effects and big casts, and step out as soon as you see them.")
    end

    -- Survival: deaths, with the recap of the latest.
    if now.deaths > 0 then
        local f = now.lastDeath
        local killer
        for _, hit in ipairs(f and f.recap or {}) do killer = hit end
        Add("fix", "Survival", ("Died %d time%s"):format(now.deaths, now.deaths == 1 and "" or "s"),
            ("Last time%s%s."):format(f and f.enemies and f.enemies[1] and (" against " .. f.enemies[1]) or "",
                killer and (", the last hit was " .. tostring(killer.spell) .. (killer.from and (" from " .. killer.from) or "") .. " for " .. Fmt(killer.amount)) or ""),
            "Heal or eat earlier, pull fewer at once, and save a defensive spell for when your health drops.", f)
    end

    -- Talents: TalentMate's researched builds.
    local okCheck, check = pcall(ns.BuildCheck)
    check = okCheck and check or nil
    out.check = check
    if check then
        local b, first = check.build, check.todo[1]
        if (check.unspent or 0) > 0 and first then
            Add("fix", "Talents", ("Spend %d talent point%s"):format(check.unspent, check.unspent == 1 and "" or "s"),
                ("Next in the %s build: %s%s."):format(b.name, first.talent, first.why and (", " .. first.why:sub(1, 1):lower() .. first.why:sub(2)) or ""),
                "Open your talents (N) and take it." .. (check.talentMate ~= "running" and " TalentMate shows every next pick, and why." or ""))
        elseif check.spent >= 5 and check.match < 60 then
            Add("worth", "Talents", ("Talents %d%% like a researched build"):format(check.match),
                ("The closest researched Forever build is %s. %d of your %d points don't follow any researched build."):format(b.name,
                    check.spent - math.floor(check.spent * check.match / 100 + 0.5), check.spent),
                "If you're not following a build on purpose, consider one: points that fit a plan make each level count more.")
        elseif check.spent >= 5 and check.match >= 80 then
            Add("good", "Talents", ("Talents follow %s"):format(b.name), ("%d%% of your points match it."):format(check.match), "On track.")
        end
        if check.talentMate ~= "running" then
            Add("worth", "Talents", check.talentMate == "installed, not running" and "TalentMate is turned off" or "Try TalentMate",
                "TalentMate shows a researched build in the game and names the next talent to take, and why. It's free on CurseForge, by the same author.",
                check.talentMate == "installed, not running" and "Turn it on in the AddOns list at the character screen." or "Search CurseForge for TalentMate.")
        end
    end

    -- Gear: empty slots and old items.
    local level = snap.level or 0
    local empty, old = {}, {}
    for _, item in ipairs(snap.gear or {}) do
        if item.empty then
            if not SKIP_EMPTY[item.slot] and level >= (LATER_SLOTS[item.slot] or 0) then empty[#empty + 1] = item.slot end
        elseif type(item.level) == "number" and level >= 15 and item.level < level - 12 then
            old[#old + 1] = item.slot .. " (item level " .. item.level .. ")"
        end
    end
    if #empty > 0 then
        Add(#empty >= 3 and "fix" or "worth", "Gear", ("%d empty gear slot%s"):format(#empty, #empty == 1 and "" or "s"),
            "Nothing worn in: " .. table.concat(empty, ", ") .. ".",
            "Even a basic or vendor item there adds armor and stats. Quest rewards and the auction house fill them fast.")
    end
    if #old > 0 then
        Add("worth", "Gear", ("%d item%s well below your level"):format(#old, #old == 1 and "" or "s"),
            ("At level %d: %s."):format(level, table.concat(old, ", ")), "Look for upgrades for these first: they're your weakest pieces.")
    end

    -- Gear your characters' professions can make that beats what you wear.
    if ns.CraftedPart then pcall(ns.CraftedPart, snap, check, Add) end

    -- Action bars: spells known but nowhere to press.
    local off = ns.SpellsOffBars(snap)
    if #off > 0 and level >= 6 then
        local shown = {}
        for i = 1, math.min(5, #off) do shown[#shown + 1] = off[i] end
        Add("worth", "Bars", ("%d spell%s not on your bars"):format(#off, #off == 1 and "" or "s"),
            "Not on a button or in a macro: " .. table.concat(shown, ", ") .. (#off > 5 and (" and " .. (#off - 5) .. " more") or "") .. ".",
            "Not every spell needs a button, but any you'd use in a fight should have one. Drag them from your spellbook (P).")
    end

    -- Macros: what to clean up, and MacroKit's fuller ones (Macros.lua).
    if ns.MacroFindings then
        local okMacros, found = pcall(ns.MacroFindings, snap, fights)
        for _, f in ipairs(okMacros and found or {}) do Add(f.level, "Macros", f.title, f.saw, f.todo) end
    end

    -- Leveling pace, when SessionRecap is running.
    if ns.PaceFindings then pcall(ns.PaceFindings, Add) end
    -- "Did it help?": experiments judged in the last week.
    local okExp, experiments = pcall(ns.ExperimentGroups or function() return {} end)
    local weekAgo = date("%Y-%m-%d", math.max(86400, (time and time() or 0) - 7 * 86400)) or ""
    for _, x in ipairs(okExp and experiments or {}) do
        local e = x.e
        if e.verdict and (e.judged or "") >= weekAgo then
            local many = #x.labels > 1
            Add(e.mood == "better" and "good" or e.mood == "worse" and "fix" or "worth", "Experiments", "Did it help? " .. ns.GroupLabel(x),
                (many and "These began within a few fights of each other, so they're judged together. " or "")
                    .. ("SecondOpinion compared the %d fights after %s with the 20 before. %s"):format(ns.EXPERIMENT_FIGHTS, many and "them" or "it", e.verdict),
                e.mood == "worse" and "Think about going back to what you had, or ask your AI why it didn't work."
                    or e.mood == "better" and "Keep it. Press I changed something after your next change."
                    or e.mood == "unclear" and "Try it again with the same gear and buffs: press I changed something, then play 15 fights."
                    or "Neither better nor worse: keep it if you like it, or try something else.")
        end
    end

    -- Fix first, then worth doing, then going well; within each, the most
    -- telling area first, then the order found.
    local order = { fix = 1, worth = 2, good = 3 }
    local areas = { Experiments = 0, Survival = 1, Talents = 2, Rotation = 3, Damage = 4, Gear = 5, Bars = 6, Pace = 7 }
    table.sort(out.findings, function(x, y)
        if order[x.level] ~= order[y.level] then return order[x.level] < order[y.level] end
        local ax, ay = areas[x.area] or 9, areas[y.area] or 9
        if ax ~= ay then return ax < ay end
        return x.n < y.n
    end)
    return out
end

-- The findings as text, for the top of the AI report.
function ns.FindingsText(a)
    local lines = { ("## How am I doing? (%s)"):format(a.label or "") }
    local now, before = a.now, a.before
    if now.all == 0 then
        lines[#lines + 1] = "- No fights in this period yet."
    else
        lines[#lines + 1] = ("- %d fights (%d long enough to judge), %ss fighting, %d deaths. Damage per second %s%s. Idle %d%%%s."):format(
            now.all, now.fights, Fmt(now.time), now.deaths, Fmt(now.dps),
            before.dps and (" (before: " .. Fmt(before.dps) .. (a.dpsNote and ("; " .. a.dpsNote) or "") .. ")") or "", now.idlePct,
            before.fights > 0 and before.time > 0 and (" (before: " .. before.idlePct .. "%)") or "")
    end
    local heads = { fix = "Fix first", worth = "Worth doing", good = "Going well" }
    local last
    for _, f in ipairs(a.findings) do
        if f.level ~= last then lines[#lines + 1] = ""; lines[#lines + 1] = "**" .. heads[f.level] .. "**"; last = f.level end
        lines[#lines + 1] = ("- %s (%s). %s %s"):format(f.title, f.area, f.saw or "", f.todo or "")
    end
    return table.concat(lines, "\n")
end

-- The optional line in chat after a fight: against the last 20 before it.
function ns.AfterFightLine(f)
    if Tiny(f) then return end
    local all, others = ns.Char().fights or {}, {}
    for index = #all, 1, -1 do
        if all[index] ~= f and #others < 20 then others[#others + 1] = all[index] end
    end
    local average = Totals(others).dps
    local n = ns.FightNumbers(f)
    local dps = n.dps
    local parts = {}
    if dps then
        local change = average and average > 0 and Pct(dps - average, average)
        parts[#parts + 1] = Fmt(dps) .. " damage a second" .. (change and (change >= 0 and (", " .. change .. "% above your average") or (", " .. -change .. "% below your average")) or "")
    end
    parts[#parts + 1] = "idle " .. Pct(n.idle, n.time) .. "%"
    -- Refusals your own several-spell macros get by design aren't counted (0.15.2).
    local failed, spellsTried = 0, nil
    local snap = ns.Char().snapshot
    local first = next(f.fails or {})
    if first then
        local _, joined = ns.RotationMacroWith(snap, (first:gsub(" %(interrupted%)$", "")), f.fails)
        spellsTried = joined
        if not spellsTried then
            for name in pairs(f.fails) do
                local _, set = ns.RotationMacroWith(snap, (name:gsub(" %(interrupted%)$", "")), f.fails)
                if set then spellsTried = set; break end
            end
        end
    end
    for text, count in pairs(f.errors or {}) do
        if not (spellsTried and ns.MacroExpectedText(text, spellsTried)) then failed = failed + count end
    end
    if failed > 0 then parts[#parts + 1] = failed .. " failed press" .. (failed == 1 and "" or "es") end
    ns.Print(table.concat(parts, ", ") .. ".")
end

-- Marks the spot: "Since check-in" counts from here.
function ns.CheckIn()
    local char = ns.Char()
    local last = char.fights and char.fights[#char.fights]
    char.undoAsk = { char.lastAsk, char.lastAskTime }
    char.lastAsk = last and last.id or char.lastAsk or 0
    char.lastAskTime = date("%H:%M %d %b")
    -- Did what you changed help? The fights from here answer it.
    if ns.StartExperiment then
        ns.StartExperiment("Your change at " .. char.lastAskTime, "checkin")
        char.undoAsk[3] = true
    end
    -- The number on the minimap button starts again from 0.
    if ns.UpdateMinimapButton then pcall(ns.UpdateMinimapButton) end
end

function ns.UndoCheckIn()
    local char = ns.Char()
    if type(char.undoAsk) ~= "table" then return false end
    char.lastAsk, char.lastAskTime = char.undoAsk[1], char.undoAsk[2]
    local list = char.experiments
    if char.undoAsk[3] and list and list[#list] and list[#list].kind == "checkin" then table.remove(list) end
    char.undoAsk = nil
    if ns.UpdateMinimapButton then pcall(ns.UpdateMinimapButton) end
    return true
end

function ns.FightsSinceAsk()
    local char = ns.Char()
    local mark, count = char.lastAsk or 0, 0
    for _, f in ipairs(char.fights or {}) do
        if (f.id or 0) > mark then count = count + 1 end
    end
    return count
end
