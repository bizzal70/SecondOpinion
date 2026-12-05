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
    { key = "checkin", label = "Since check-in" },
    { key = "session", label = "This session" },
    { key = "recent", label = "Last 20" },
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

local function Totals(fights)
    local t = { fights = 0, all = #fights, time = 0, idle = 0, deaths = 0, damage = 0, damageTime = 0,
        firstCast = 0, firstCount = 0, errors = {}, errorFights = {}, fails = {}, avoidable = 0, taken = 0,
        avoidFrom = {}, bySpell = {}, healing = 0 }
    for _, f in ipairs(fights) do
        if f.died then t.deaths = t.deaths + 1; t.lastDeath = t.lastDeath or f end
        if not Tiny(f) then
            t.fights = t.fights + 1
            t.time = t.time + (f.duration or 0)
            t.idle = t.idle + (f.idle or 0)
            if f.firstCast then t.firstCast = t.firstCast + f.firstCast; t.firstCount = t.firstCount + 1 end
            if not t.idlest or (f.idle or 0) > (t.idlest.idle or 0) then t.idlest = f end
        end
        for text, n in pairs(f.errors or {}) do
            t.errors[text] = (t.errors[text] or 0) + n
            t.errorFights[text] = (t.errorFights[text] or 0) + 1
        end
        for spell, n in pairs(f.fails or {}) do t.fails[spell] = (t.fails[spell] or 0) + n end
        local meter = f.meter or {}
        local done = meter.DamageDone
        if done and done.total and f.duration and f.duration > 0 and not Tiny(f) then
            t.damage = t.damage + done.total
            t.damageTime = t.damageTime + f.duration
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

-- Spells you know but have on no button and in no macro.
function ns.SpellsOffBars(snap)
    local seen = {}
    for _, button in ipairs(snap.bars or {}) do seen[button.name] = true end
    local bodies = {}
    for _, macro in ipairs(snap.macros or {}) do bodies[#bodies + 1] = tostring(macro.body) end
    local text = table.concat(bodies, "\n")
    local off = {}
    for _, spell in ipairs(snap.spells or {}) do
        if not seen[spell] and not text:find(spell, 1, true) then off[#off + 1] = spell end
    end
    return off
end

local SKIP_EMPTY = { ["Off hand"] = true, ["Ranged"] = true }
local LATER_SLOTS = { ["Neck"] = 20, ["Ring 1"] = 20, ["Ring 2"] = 20, ["Trinket 1"] = 30, ["Trinket 2"] = 30, ["Back"] = 15 }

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
        if now.idlePct >= 15 then
            Add(now.idlePct >= 25 and "fix" or "worth", "Rotation",
                ("Idle %d%% of fight time"):format(now.idlePct),
                ("In %d fights, %s of %s seconds passed with nothing cast (counting a global cooldown after each cast as busy). The longest stall was %ss."):format(
                    n, Fmt(now.idle), Fmt(now.time), Fmt(now.idlest and now.idlest.longestGap)),
                "Between your big spells, keep pressing your main attack or filler. If you're waiting on cooldowns, a one-button rotation macro (MacroKit) keeps something going.",
                now.idlest)
        elseif before.fights >= 2 and before.idlePct - now.idlePct >= 5 then
            Add("good", "Rotation", ("Idle time down to %d%%"):format(now.idlePct),
                ("It was %d%% in the fights before."):format(before.idlePct), "Keep it up.")
        end
        if now.firstCount >= 2 and now.firstCast / now.firstCount > 2 then
            Add("worth", "Rotation", ("Slow starts: first spell at %.1fs"):format(now.firstCast / now.firstCount),
                ("On average your first spell landed %.1f seconds into a fight, over %d fights."):format(now.firstCast / now.firstCount, now.firstCount),
                "Open with a spell as you pull, or just before: a ranged opener, a charge, or your seal.")
        end
    end
    local errorCount = 0
    for _, pair in ipairs(Sorted(now.errors)) do
        local text, count = pair[1], pair[2]
        errorCount = errorCount + count
        if count >= 3 and #out.findings < 12 then
            local lower, plain, todo = text:lower(), text, "Check what the message means and press it at a better moment."
            for _, rule in ipairs(ERRORS) do
                if lower:find(rule[1], 1, true) then plain, todo = rule[2], rule[3]; break end
            end
            local spell, spellCount = Biggest(now.fails)
            local inFights = now.errorFights[text] or 0
            Add((count >= 6 or inFights * 2 >= #fights) and "fix" or "worth", "Rotation",
                ("%d presses failed: %s"):format(count, plain),
                ("The game said \"%s\" %d times, in %d of %d fights.%s"):format(text, count, inFights, #fights,
                    spell and ((" The spell that failed most was %s (%d)."):format(spell, spellCount)) or ""),
                todo, FightWith(fights, text))
        end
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
            Add("worth", "Damage", ("Damage per second down %d%%"):format(-change),
                ("%s a second now, %s in the fights before. Tougher or more enemies at once can explain it."):format(Fmt(now.dps), Fmt(before.dps)),
                "Compare the damage by spell in a fight from each: a spell that used to do a big share and now doesn't is the place to look.")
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

    -- Action bars: spells known but nowhere to press.
    local off = ns.SpellsOffBars(snap)
    if #off > 0 and level >= 6 then
        local shown = {}
        for i = 1, math.min(5, #off) do shown[#shown + 1] = off[i] end
        Add("worth", "Bars", ("%d spell%s not on your bars"):format(#off, #off == 1 and "" or "s"),
            "Not on a button or in a macro: " .. table.concat(shown, ", ") .. (#off > 5 and (" and " .. (#off - 5) .. " more") or "") .. ".",
            "Not every spell needs a button, but any you'd use in a fight should have one. Drag them from your spellbook (P).")
    end

    -- Leveling pace, when SessionRecap is running.
    if ns.PaceFindings then pcall(ns.PaceFindings, Add) end

    -- Fix first, then worth doing, then going well; within each, the most
    -- telling area first, then the order found.
    local order = { fix = 1, worth = 2, good = 3 }
    local areas = { Survival = 1, Talents = 2, Rotation = 3, Damage = 4, Gear = 5, Bars = 6, Pace = 7 }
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
        lines[#lines + 1] = ("- %d fights (%d long enough to judge), %ss in combat, %d deaths. Damage per second %s%s. Idle %d%%%s."):format(
            now.all, now.fights, Fmt(now.time), now.deaths, Fmt(now.dps),
            before.dps and (" (before: " .. Fmt(before.dps) .. ")") or "", now.idlePct,
            before.fights > 0 and (" (before: " .. before.idlePct .. "%)") or "")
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
    local done = f.meter and f.meter.DamageDone
    local dps = done and done.total and f.duration and f.duration > 0 and done.total / f.duration
    local parts = {}
    if dps then
        local change = average and average > 0 and Pct(dps - average, average)
        parts[#parts + 1] = Fmt(dps) .. " a second" .. (change and (change >= 0 and (", up " .. change .. "% on your average") or (", down " .. -change .. "% on your average")) or "")
    end
    parts[#parts + 1] = "idle " .. Pct(f.idle or 0, f.duration or 0) .. "%"
    local failed = 0
    for _, count in pairs(f.errors or {}) do failed = failed + count end
    if failed > 0 then parts[#parts + 1] = failed .. " failed press" .. (failed == 1 and "" or "es") end
    ns.Print(table.concat(parts, ", ") .. ".")
end

-- Marks the spot: "Since check-in" counts from here.
function ns.CheckIn()
    local char = ns.Char()
    local last = char.fights and char.fights[#char.fights]
    char.lastAsk = last and last.id or char.lastAsk or 0
    char.lastAskTime = date("%H:%M %d %b")
end

function ns.FightsSinceAsk()
    local char = ns.Char()
    local mark, count = char.lastAsk or 0, 0
    for _, f in ipairs(char.fights or {}) do
        if (f.id or 0) > mark then count = count + 1 end
    end
    return count
end
