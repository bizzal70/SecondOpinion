local addonName, ns = ...

-- "How am I doing?": the fights since you last asked, compared with the
-- same number of fights before that, and a few plain tips drawn only from
-- what was recorded. Asking marks the spot, so the next ask covers what
-- you play from now on.

-- The game's red error messages, in plain words.
local ERROR_TIPS = {
    { "range", "out of range: step closer, or use a spell with more reach while you close in" },
    { "facing", "facing the wrong way: turn to face the enemy before you press" },
    { "front of you", "the enemy wasn't in front of you: turn to face it" },
    { "not ready", "a spell wasn't ready yet: you pressed it before its cooldown ended" },
    { "can't do that yet", "a spell wasn't ready yet: you pressed it before its cooldown ended" },
    { "not enough mana", "out of mana: drink between fights, or use cheaper spells" },
    { "not enough rage", "not enough rage: let rage build with auto-attacks first" },
    { "not enough energy", "not enough energy: wait a moment between abilities" },
    { "invalid target", "no valid target: the spell needed an enemy (or a friend) selected" },
    { "line of sight", "no line of sight: step out from behind the obstacle" },
}

local function Pct(part, whole)
    if not whole or whole <= 0 then return 0 end
    return math.floor(part / whole * 100 + 0.5)
end

-- Totals over a list of fights.
local function Totals(fights)
    local t = { fights = #fights, time = 0, idle = 0, deaths = 0, damage = 0, damageTime = 0, close = 0,
        firstCast = 0, firstCount = 0, errors = {}, spells = {}, damageBySpell = {} }
    for _, f in ipairs(fights) do
        t.time = t.time + (f.duration or 0)
        t.idle = t.idle + (f.idle or 0)
        if f.died then t.deaths = t.deaths + 1 end
        if f.lowest and f.lowest < 25 and not f.died then t.close = t.close + 1 end
        if f.firstCast then t.firstCast = t.firstCast + f.firstCast; t.firstCount = t.firstCount + 1 end
        for text, n in pairs(f.errors or {}) do t.errors[text] = (t.errors[text] or 0) + n end
        for _, cast in ipairs(f.casts or {}) do t.spells[cast.spell] = (t.spells[cast.spell] or 0) + 1 end
        local avoid = f.meter and f.meter.AvoidableDamageTaken
        if avoid and avoid.total and avoid.total > 0 then
            t.avoidable = (t.avoidable or 0) + avoid.total
            for _, spell in ipairs(avoid.spells or {}) do t.avoidFrom = t.avoidFrom or spell.spell end
        end
        local done = f.meter and f.meter.DamageDone
        if done and done.total and f.duration and f.duration > 0 then
            t.damage = t.damage + done.total
            t.damageTime = t.damageTime + f.duration
            for _, spell in ipairs(done.spells or {}) do
                if spell.spell and spell.total then
                    t.damageBySpell[spell.spell] = (t.damageBySpell[spell.spell] or 0) + spell.total
                end
            end
        end
    end
    t.dps = t.damageTime > 0 and t.damage / t.damageTime or nil
    t.idlePct = Pct(t.idle, t.time)
    return t
end

local function Fmt(value)
    if type(value) ~= "number" then return "?" end
    if value >= 10000 then return ("%.1fk"):format(value / 1000) end
    return ("%.0f"):format(value)
end

-- The fights since the last ask, and the ones just before them.
local function Split(char)
    local since, before = {}, {}
    local mark = char.lastAsk or 0
    for _, f in ipairs(char.fights or {}) do
        if (f.id or 0) > mark then since[#since + 1] = f end
    end
    local wanted = math.max(#since, 5)
    for index = #(char.fights or {}), 1, -1 do
        local f = char.fights[index]
        if (f.id or 0) <= mark and #before < wanted then table.insert(before, 1, f) end
    end
    return since, before
end

function ns.HowAmIDoing()
    local char = ns.Char()
    local snap = char.snapshot or {}
    local since, before = Split(char)
    local now, then_ = Totals(since), Totals(before)
    local lines = {}
    local function Add(text) lines[#lines + 1] = text end

    if char.lastAskTime then
        Add(("## How am I doing? (since you last asked, %s)"):format(char.lastAskTime))
    else
        Add("## How am I doing?")
    end
    if now.fights == 0 then
        Add("- No fights since you last asked. Go fight a few things, then ask again.")
    else
        Add(("- **%d fight%s**, %ss in combat, %d deaths%s."):format(now.fights, now.fights == 1 and "" or "s", Fmt(now.time), now.deaths,
            now.close > 0 and (", " .. now.close .. " close calls (under 25% health)") or ""))
        if now.dps then
            local trend = ""
            if then_.dps and then_.dps > 0 then
                local change = Pct(now.dps - then_.dps, then_.dps)
                trend = change >= 0 and (", **up " .. change .. "%** on the fights before") or (", **down " .. -change .. "%** on the fights before")
            end
            Add(("- **Damage per second: %s**%s."):format(Fmt(now.dps), trend))
        end
        local idleTrend = ""
        if then_.fights > 0 then idleTrend = (" (before: %d%%)"):format(then_.idlePct) end
        Add(("- **Idle: %d%%** of fight time with nothing cast%s."):format(now.idlePct, idleTrend))
        -- Where the damage came from.
        if now.damage > 0 then
            local list = {}
            for spell, amount in pairs(now.damageBySpell) do list[#list + 1] = { spell, amount } end
            table.sort(list, function(a, b) return a[2] > b[2] end)
            local parts = {}
            for i = 1, math.min(4, #list) do parts[#parts + 1] = list[i][1] .. " " .. Pct(list[i][2], now.damage) .. "%" end
            Add("- Your damage came from: " .. table.concat(parts, ", ") .. ".")
        end
    end

    -- Tips: only from what was recorded.
    local tips = {}
    local function Tip(text) if #tips < 5 then tips[#tips + 1] = text end end
    if now.fights > 0 then
        if now.idlePct >= 25 then
            Tip(("You stood idle %d%% of the time. Between big spells, keep pressing your main attack or filler so the time isn't wasted."):format(now.idlePct))
        end
        if now.firstCount > 0 and now.firstCast / now.firstCount > 2 then
            Tip(("Your first spell came %.1f seconds into a fight on average. Open with a spell as you pull (or just before) to start faster."):format(now.firstCast / now.firstCount))
        end
        local errors = {}
        for text, n in pairs(now.errors) do errors[#errors + 1] = { text, n } end
        table.sort(errors, function(a, b) return a[2] > b[2] end)
        for i = 1, math.min(2, #errors) do
            local text, n = errors[i][1], errors[i][2]
            local lower = text:lower()
            local plain = text
            for _, rule in ipairs(ERROR_TIPS) do
                if lower:find(rule[1], 1, true) then plain = rule[2]; break end
            end
            if n >= 2 then Tip(("%d presses failed: %s."):format(n, plain)) end
        end
        if now.avoidable then
            Tip(("You took %s damage you could have avoided%s. Step out of it when you see it."):format(Fmt(now.avoidable), now.avoidFrom and (", mostly from " .. now.avoidFrom) or ""))
        end
        if now.deaths > 0 or now.close > 0 then
            Tip("You died or nearly died. Check the report's damage taken for what hit hardest, and heal or eat earlier.")
        end
    end
    local okCheck, check = pcall(ns.BuildCheck)
    local buildTips = okCheck and ns.BuildCheckTips(check) or {}
    for _, tip in ipairs(buildTips) do Tip(tip) end
    if #buildTips == 0 and (snap.unspent or 0) > 0 then
        Tip(("You have %d talent point%s to spend."):format(snap.unspent, snap.unspent == 1 and "" or "s"))
    end
    local empty = {}
    for _, item in ipairs(snap.gear or {}) do
        if item.empty and item.slot ~= "Off hand" and item.slot ~= "Ranged" then empty[#empty + 1] = item.slot end
    end
    if #empty > 0 then Tip("Empty gear slots: " .. table.concat(empty, ", ") .. ". Even a basic item there adds stats.") end
    if #tips > 0 then
        Add("")
        Add("**Tips**")
        for _, tip in ipairs(tips) do Add("- " .. tip) end
    end
    Add("")
    Add("_For a full assessment, copy everything below into your AI._")
    return table.concat(lines, "\n"), since
end

-- Marks the spot: the next ask covers the fights after this.
function ns.MarkAsked()
    local char = ns.Char()
    local last = char.fights and char.fights[#char.fights]
    char.lastAsk = last and last.id or char.lastAsk or 0
    char.lastAskTime = date("%H:%M %d %b")
end
