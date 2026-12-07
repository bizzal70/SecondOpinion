local addonName, ns = ...

-- Coaching that carries on between sessions:
--   the plan    a checklist your own AI writes (SecondOpinionPlan, from the
--               companion addon SecondOpinionPlan), ticked off by itself
--               as you do the things in it
--   experiments "did that help?": every check-in, every talent change and
--               any "experiment" in the plan compares the 15 fights after
--               it with the 20 before, then gives a verdict
--   enemies     who killed you and with what; when you target one again,
--               a line in chat says how to handle it
--   the week    on the first login of a week, last week in a few lines
--   your alts   a small summary of each character in the shared file, so
--               any character's report can compare them
--   best fights your best fight against each kind of enemy, shown under
--               the latest one on the timeline ("ghost")

local function Pct(part, whole) return whole and whole > 0 and math.floor(part / whole * 100 + 0.5) or 0 end
local function Round(x) return math.floor((x or 0) + 0.5) end

---------------------------------------------------------------------------
-- The plan
---------------------------------------------------------------------------

-- SecondOpinionPlan["First-Last"] = { written, by, summary, items = { ... } }
-- Each item: { text, why, and one of: talent+rank, spell, macro (+body),
-- slot (+itemLevel), level, experiment }. Without any, it's ticked by hand.
function ns.Plan()
    local all = type(SecondOpinionPlan) == "table" and SecondOpinionPlan
    local plan = all and all[ns.FolderName()]
    if type(plan) ~= "table" or type(plan.items) ~= "table" then return nil end
    return plan
end

local function KnowsTalent(snap, name, rank)
    for _, t in ipairs(snap.talents or {}) do
        if t.name == name and (t.rank or 0) >= (rank or 1) then return true end
    end
    return false
end

local function HasMacro(snap, name)
    for _, m in ipairs(snap.macros or {}) do if m.name == name then return true end end
    return false
end

local function Wears(snap, slot, itemLevel)
    for _, piece in ipairs(snap.gear or {}) do
        if piece.slot == slot and not piece.empty then
            return not itemLevel or (tonumber(piece.level) or 0) >= itemLevel
        end
    end
    return false
end

-- Whether a plan item is done, and whether the game can tell by itself.
function ns.PlanItemDone(item, snap, places)
    local char = ns.Char()
    char.planDone = char.planDone or {}
    if item.talent then return KnowsTalent(snap, item.talent, item.rank), true end
    if item.spell then
        local onBar = places.pressed[item.spell] or places.viaMacro[item.spell]
        return onBar and true or false, true
    end
    if item.macro then return HasMacro(snap, item.macro), true end
    if item.slot then return Wears(snap, item.slot, item.itemLevel), true end
    if item.level then return (tonumber(snap.level) or 0) >= item.level, true end
    if item.experiment then
        for _, e in ipairs(char.experiments or {}) do if e.label == item.experiment then return e.verdict ~= nil, true end end
        return false, true
    end
    return char.planDone[item.text] and true or false, false
end

-- The plan's items with done/auto, and how many are done.
function ns.PlanState()
    local plan = ns.Plan()
    if not plan then return nil end
    local snap = ns.Char().snapshot or {}
    local places = ns.SpellPlaces({ spells = ns.Unique(snap.spells), bars = snap.bars, bindings = snap.bindings, macros = snap.macros })
    local items, done = {}, 0
    for index, item in ipairs(plan.items) do
        if type(item) == "table" and type(item.text) == "string" then
            local ok, isDone, auto = pcall(ns.PlanItemDone, item, snap, places)
            isDone = ok and isDone or false
            if isDone then done = done + 1 end
            items[#items + 1] = { item = item, done = isDone, auto = ok and auto, n = index }
        end
    end
    -- An experiment in the plan starts by itself the first time it's seen.
    for _, entry in ipairs(items) do
        if entry.item.experiment and not entry.done then ns.StartExperiment(entry.item.experiment, "plan", true) end
    end
    return { plan = plan, items = items, done = done }
end

-- Ticking a hand-ticked item (or unticking it).
function ns.TogglePlanItem(item)
    local char = ns.Char()
    char.planDone = char.planDone or {}
    char.planDone[item.text] = not char.planDone[item.text] or nil
end

-- A plan macro that doesn't exist yet: made as a character macro.
function ns.MakePlanMacro(item)
    if not (item.macro and item.body and CreateMacro) then return false, "nothing to make" end
    if InCombatLockdown and InCombatLockdown() then return false, "not in a fight" end
    if GetMacroIndexByName and GetMacroIndexByName(item.macro) and GetMacroIndexByName(item.macro) > 0 then return false, "it's already there" end
    local ok, err = pcall(CreateMacro, item.macro:sub(1, 16), "INV_Misc_QuestionMark", item.body:sub(1, 255), true)
    if not ok then return false, tostring(err) end
    return true
end

---------------------------------------------------------------------------
-- Experiments
---------------------------------------------------------------------------

ns.EXPERIMENT_FIGHTS = 15

local function LastFightId()
    local fights = ns.Char().fights
    local last = fights and fights[#fights]
    return last and last.id or 0
end

-- label: what changed. kind: "checkin" | "talents" | "plan". once: don't
-- start it again if one with this label exists.
function ns.StartExperiment(label, kind, once)
    local char = ns.Char()
    char.experiments = char.experiments or {}
    if once then
        for _, e in ipairs(char.experiments) do if e.label == label then return e end end
    end
    local e = { label = label, kind = kind, from = LastFightId(), started = date("%Y-%m-%d %H:%M") }
    table.insert(char.experiments, e)
    -- Keep the newest 10. A plan step's experiment goes last: its verdict
    -- is what ticks the step, so losing it would un-tick the step and
    -- start the 15 fights over.
    while #char.experiments > 10 do
        local drop = 1
        for i, x in ipairs(char.experiments) do
            if x.kind ~= "plan" then drop = i; break end
        end
        table.remove(char.experiments, drop)
    end
    return e
end

local function Usable(f) return not (ns.TinyFight and ns.TinyFight(f)) end

-- The fights after an experiment began (up to 15) and the 20 before it.
local function Split(e)
    local before, after = {}, {}
    for _, f in ipairs(ns.Char().fights or {}) do
        if Usable(f) then
            if (f.id or 0) > e.from then
                if #after < ns.EXPERIMENT_FIGHTS then after[#after + 1] = f end
            else
                before[#before + 1] = f
            end
        end
    end
    while #before > 20 do table.remove(before, 1) end
    return before, after
end

-- The verdict in words, once there are enough fights.
local function Judge(e)
    local before, after = Split(e)
    if #after < ns.EXPERIMENT_FIGHTS then return nil, #after end
    if #before < 5 then return { text = "Not enough fights from before to compare with.", mood = "same" }, #after end
    local b, a = ns.Totals(before), ns.Totals(after)
    local better, worse, parts = 0, 0, {}
    if b.dps and a.dps and b.dps > 0 then
        local change = Pct(a.dps - b.dps, b.dps)
        parts[#parts + 1] = ("damage per second %d to %d (%s%d%%)"):format(Round(b.dps), Round(a.dps), change >= 0 and "+" or "", change)
        if change >= 8 then better = better + 1 elseif change <= -8 then worse = worse + 1 end
    end
    parts[#parts + 1] = ("idle %d%% to %d%%"):format(b.idlePct, a.idlePct)
    if a.idlePct <= b.idlePct - 5 then better = better + 1 elseif a.idlePct >= b.idlePct + 5 then worse = worse + 1 end
    local bd, ad = b.deaths / #before * 10, a.deaths / #after * 10
    parts[#parts + 1] = ("deaths per 10 fights %.1f to %.1f"):format(bd, ad)
    if ad <= bd - 1 then better = better + 1 elseif ad >= bd + 1 then worse = worse + 1 end
    local mood = better > worse and "better" or worse > better and "worse" or "same"
    local head = mood == "better" and "It helped" or mood == "worse" and "It made things worse" or "No clear change"
    return { text = head .. ": " .. table.concat(parts, ", ") .. ".", mood = mood }, #after
end

-- Judge the judged experiments again (their fights' idle changed in
-- 0.8.3), where their fights are still kept.
function ns.Rejudge()
    for _, e in ipairs(ns.Char().experiments or {}) do
        if e.verdict then
            local verdict = Judge(e)
            if verdict and not verdict.text:find("^Not enough") then
                e.verdict, e.mood = verdict.text, verdict.mood
            end
        end
    end
end

-- Every experiment, judged where it can be: { e, verdict, count }.
function ns.Experiments()
    local list = {}
    for _, e in ipairs(ns.Char().experiments or {}) do
        if not e.verdict then
            local verdict = Judge(e)
            if verdict then e.verdict, e.mood, e.judged = verdict.text, verdict.mood, date("%Y-%m-%d") end
        end
        local _, after = Split(e)
        list[#list + 1] = { e = e, count = math.min(#after, ns.EXPERIMENT_FIGHTS) }
    end
    return list
end

-- Experiments that began within a few fights of each other are judged on
-- nearly the same fights, so they can't be told apart: one group each,
-- oldest first, { labels = {...}, e = the newest, count }.
ns.EXPERIMENT_TOGETHER = 3
function ns.ExperimentGroups()
    local groups = {}
    for _, x in ipairs(ns.Experiments()) do
        local last = groups[#groups]
        if last and math.abs((x.e.from or 0) - (last.e.from or 0)) <= ns.EXPERIMENT_TOGETHER
            and (x.e.verdict ~= nil) == (last.e.verdict ~= nil) then
            table.insert(last.labels, x.e.label)
            last.e, last.count = x.e, x.count
        else
            groups[#groups + 1] = { labels = { x.e.label }, e = x.e, count = x.count }
        end
    end
    return groups
end

-- "A; B and C", for a group's labels.
function ns.GroupLabel(g)
    local labels = g.labels
    if #labels == 1 then return labels[1] end
    if #labels > 3 then return labels[#labels] .. "; " .. labels[#labels - 1] .. " and " .. (#labels - 2) .. " more" end
    return table.concat(labels, "; ", 1, #labels - 1) .. " and " .. labels[#labels]
end

-- "Holy 1, Retribution 14" to { Holy = 1, Retribution = 14 }.
local function TreePoints(key)
    local points = {}
    for tree, n in tostring(key or ""):gmatch("([^,]-)%s*(%d+)") do
        tree = tree:gsub("^%s+", "")
        if tree ~= "" then points[tree] = tonumber(n) end
    end
    return points
end

-- Whether going from one talent key to the next moved or removed points
-- (a respec), not only added new ones.
function ns.TalentsMoved(from, to)
    local before, after = TreePoints(from), TreePoints(to)
    for tree, n in pairs(before) do
        if (after[tree] or 0) < n then return true end
    end
    return false
end

-- A talent change starts an experiment by itself.
function ns.NoteTalents(talents)
    if type(talents) ~= "string" or talents == "" then return end
    local char = ns.Char()
    -- Only a real change is tested: points moved or taken back. A new
    -- point from a level-up just follows the build.
    if char.talentKey and char.talentKey ~= talents and ns.TalentsMoved(char.talentKey, talents) then
        ns.StartExperiment(("New talents: %s (was %s)"):format(talents, char.talentKey), "talents")
    end
    char.talentKey = talents
end

---------------------------------------------------------------------------
-- Enemies that killed you
---------------------------------------------------------------------------

local MAX_FOES = 80

function ns.NoteFoe(f)
    if not f.died then return end
    local recap = f.recap
    local last = recap and recap[#recap]
    local name = last and type(last.from) == "string" and last.from ~= "" and last.from
    if not name then
        local enemy = f.enemies and f.enemies[1]
        name = type(enemy) == "string" and enemy:gsub("%s*%(.*$", "") or nil
    end
    if not name then return end
    local char = ns.Char()
    char.foes = char.foes or {}
    local foe = char.foes[name] or { deaths = 0, spells = {} }
    foe.deaths = foe.deaths + 1
    foe.last = date("%Y-%m-%d")
    local spell = last and last.spell
    if type(spell) == "string" and spell ~= "" then
        foe.spells[spell] = (foe.spells[spell] or 0) + 1
        foe.hit = last.amount
    end
    -- Damage the game marks avoidable, from this enemy.
    local avoid = f.meter and f.meter.AvoidableDamageTaken
    for _, s in ipairs(avoid and avoid.spells or {}) do
        if s.from == name and s.spell then foe.avoidable = s.spell end
    end
    char.foes[name] = foe
    -- Only the most recent ones are kept.
    local names = {}
    for key, v in pairs(char.foes) do names[#names + 1] = { key, v.last or "" } end
    if #names > MAX_FOES then
        table.sort(names, function(x, y) return x[2] < y[2] end)
        for i = 1, #names - MAX_FOES do char.foes[names[i][1]] = nil end
    end
end

-- What to do about it, in plain words.
function ns.FoeTip(name, foe)
    local spell, most = nil, 0
    for s, n in pairs(foe.spells or {}) do if n > most then spell, most = s, n end end
    local times = foe.deaths .. " time" .. (foe.deaths == 1 and "" or "s")
    local tip
    if foe.avoidable then
        tip = ("move out of %s: the game marks it as avoidable."):format(foe.avoidable)
    elseif spell and spell ~= "melee hit" then
        tip = ("%s did it. Interrupt it if you can, or fight it at full health and alone."):format(spell)
    else
        tip = "its hits add up fast: start at full health, pull it alone, and heal or use a potion at half health."
    end
    return ("%s killed you %s. Tip: %s"):format(name, times, tip)
end

local warned = {}
local function WarnTarget()
    if SecondOpinionDB.foeWarnings == false then return end
    if not UnitExists("target") or (UnitIsPlayer and UnitIsPlayer("target")) then return end
    if UnitCanAttack and not UnitCanAttack("player", "target") then return end
    local name = ns.Plain(UnitName("target"))
    local foes = ns.Char().foes
    local foe = type(name) == "string" and foes and foes[name]
    if not foe then return end
    local now = GetTime and GetTime() or 0
    if warned[name] and now - warned[name] < 600 then return end
    warned[name] = now
    ns.Print("|cffff7766careful:|r " .. ns.FoeTip(name, foe))
end

local foeFrame = CreateFrame("Frame")
foeFrame:SetScript("OnEvent", function() pcall(WarnTarget) end)
function ns.FoeWatchStart() pcall(foeFrame.RegisterEvent, foeFrame, "PLAYER_TARGET_CHANGED") end

---------------------------------------------------------------------------
-- Best fights ("ghosts")
---------------------------------------------------------------------------

local MAX_BEST = 40

function ns.EnemyKind(f)
    local enemy = f.enemies and f.enemies[1]
    return type(enemy) == "string" and enemy:gsub("%s*%(.*$", "") or nil
end

local function FightDPS(f)
    return ns.FightNumbers(f).dps
end

function ns.NoteBest(f)
    if not Usable(f) or f.died then return end
    local kind, dps = ns.EnemyKind(f), FightDPS(f)
    if not kind or not dps then return end
    local char = ns.Char()
    char.best = char.best or {}
    local best = char.best[kind]
    if best and best.dps >= dps then return end
    local casts = {}
    for _, c in ipairs(f.casts or {}) do
        casts[#casts + 1] = { t = c.t, from = c.from, to = c.to, auto = c.auto, spell = c.spell }
    end
    char.best[kind] = { dps = dps, date = f.date, id = f.id, duration = f.duration, idle = f.idle, casts = casts, level = f.level }
    local kinds = {}
    for key, v in pairs(char.best) do kinds[#kinds + 1] = { key, v.date or "" } end
    if #kinds > MAX_BEST then
        table.sort(kinds, function(x, y) return x[2] < y[2] end)
        for i = 1, #kinds - MAX_BEST do char.best[kinds[i][1]] = nil end
    end
end

-- The best fight against the same kind of enemy, if it isn't this one.
function ns.BestFor(f)
    local kind = ns.EnemyKind(f)
    local best = kind and ns.Char().best and ns.Char().best[kind]
    if not best or best.id == f.id then return nil end
    return best, kind
end

-- After every fight (with its meter read).
function ns.AfterFightCoach(f)
    pcall(ns.NoteFoe, f)
    pcall(ns.NoteBest, f)
end

---------------------------------------------------------------------------
-- The week
---------------------------------------------------------------------------

local function DaysBetween(fromDaysAgo, toDaysAgo)
    local now = time and time() or 0
    local from = date("%Y-%m-%d", math.max(86400, now - fromDaysAgo * 86400)) or ""
    local to = date("%Y-%m-%d", math.max(86400, now - toDaysAgo * 86400)) or ""
    local list = {}
    for _, d in ipairs(ns.Days()) do
        if d.date >= from and d.date < to then list[#list + 1] = d end
    end
    return list
end

local function Sum(days)
    local s = { fights = 0, seconds = 0, idle = 0, damage = 0, damageTime = 0, deaths = 0 }
    for _, d in ipairs(days) do for key in pairs(s) do s[key] = s[key] + (d[key] or 0) end end
    s.dps = s.damageTime > 0 and s.damage / s.damageTime or nil
    return s
end

-- Last 7 days against the 7 before, in a few lines. nil with too little.
function ns.WeekLines()
    local week, before = DaysBetween(7, 0), DaysBetween(14, 7)
    local w = Sum(week)
    if #week < 2 or w.fights < 10 then return nil end
    local b = Sum(before)
    local lines = {}
    lines[#lines + 1] = ("%d day%s played, %d fights, %d death%s."):format(#week, #week == 1 and "" or "s", w.fights, w.deaths, w.deaths == 1 and "" or "s")
    if w.dps and b.dps and b.dps > 0 then
        local change = Pct(w.dps - b.dps, b.dps)
        lines[#lines + 1] = ("Damage per second %d, %s%d%% on the week before; idle %d%% (was %d%%)."):format(
            Round(w.dps), change >= 0 and "+" or "", change, Pct(w.idle, w.seconds), Pct(b.idle, b.seconds))
    elseif w.dps then
        lines[#lines + 1] = ("Damage per second %d; idle %d%%."):format(Round(w.dps), Pct(w.idle, w.seconds))
    end
    local bestDay, bestDps
    for _, d in ipairs(week) do
        local dps = d.damageTime > 0 and d.damage / d.damageTime
        if dps and (not bestDps or dps > bestDps) then bestDay, bestDps = d, dps end
    end
    if bestDay then lines[#lines + 1] = ("Best day: %s, %d damage per second."):format(bestDay.date, Round(bestDps)) end
    local count, focus, most = {}, nil, 0
    for _, d in ipairs(week) do
        for _, title in ipairs(d.fixFirst or {}) do
            local key = title:gsub("%d+", "N")
            count[key] = (count[key] or 0) + 1
            if count[key] > most then focus, most = title, count[key] end
        end
    end
    if focus then lines[#lines + 1] = ("This week's focus: %s (fix-first on %d day%s)."):format(focus, most, most == 1 and "" or "s") end
    return lines
end

-- On the first login of a week: last week, in chat.
function ns.WeeklyNotice()
    local char = ns.Char()
    -- The week by its Monday's date ("%W" restarts at New Year mid-week).
    local wday = tonumber(date("%w")) or 1
    local week = date("%Y-%m-%d", (time and time() or 0) - ((wday + 6) % 7) * 86400)
    if char.lastWeek == week then return end
    local first = char.lastWeek ~= nil
    char.lastWeek = week
    if not first then return end
    local lines = ns.WeekLines()
    if not lines then return end
    ns.Print("|cff6fc3dflast week:|r " .. table.concat(lines, " ") .. " (/so for more)")
end

---------------------------------------------------------------------------
-- Your other characters
---------------------------------------------------------------------------

local MAX_ALTS = 30

function ns.NoteAlt(snap)
    if type(snap) ~= "table" or not snap.level then return end
    SecondOpinionDB.alts = type(SecondOpinionDB.alts) == "table" and SecondOpinionDB.alts or {}
    local recent = Sum(DaysBetween(7, -1))
    local focus
    local days = ns.Days()
    local today = days[#days]
    if today and today.fixFirst then focus = today.fixFirst[1] end
    SecondOpinionDB.alts[ns.FolderName()] = {
        class = snap.class, level = snap.level, talents = today and today.talents, updated = date("%Y-%m-%d"),
        fights = recent.fights, dps = recent.dps and Round(recent.dps), idle = Pct(recent.idle, recent.seconds),
        deaths = recent.fights > 0 and math.floor(recent.deaths / recent.fights * 100 + 0.5) / 10 or nil,
        focus = focus,
    }
    local list = {}
    for key, v in pairs(SecondOpinionDB.alts) do list[#list + 1] = { key, type(v) == "table" and v.updated or "" } end
    if #list > MAX_ALTS then
        table.sort(list, function(x, y) return x[2] < y[2] end)
        for i = 1, #list - MAX_ALTS do SecondOpinionDB.alts[list[i][1]] = nil end
    end
end

-- One line per other character (most recently played first).
function ns.AltLines()
    local me, list = ns.FolderName(), {}
    for name, a in pairs(type(SecondOpinionDB.alts) == "table" and SecondOpinionDB.alts or {}) do
        if name ~= me and type(a) == "table" then list[#list + 1] = { name, a } end
    end
    table.sort(list, function(x, y) return (x[2].updated or "") > (y[2].updated or "") end)
    local lines = {}
    for _, pair in ipairs(list) do
        local a = pair[2]
        local parts = { ("level %s %s"):format(tostring(a.level), tostring(a.class)) }
        if a.talents and a.talents ~= "" then parts[#parts + 1] = "talents " .. a.talents end
        if a.fights and a.fights > 0 then
            parts[#parts + 1] = ("last 7 days: %d fights%s, idle %d%%%s"):format(a.fights,
                a.dps and (", " .. a.dps .. " damage per second") or "", a.idle or 0,
                a.deaths and (", " .. a.deaths .. " deaths per 10 fights") or "")
        end
        if a.focus then parts[#parts + 1] = "addon's fix-first: " .. a.focus end
        lines[#lines + 1] = ("- %s (updated %s): %s"):format(pair[1], tostring(a.updated), table.concat(parts, "; "))
    end
    return lines
end

---------------------------------------------------------------------------
-- In the report
---------------------------------------------------------------------------

ns.PLAN_FORMAT = [[
## Writing a plan the game can show (for AIs that can write files)
If the player asks for a plan, you can write one they'll see in the game as a checklist that ticks itself off. Make the folder `World of Warcraft\_forever_\Interface\AddOns\SecondOpinionPlan\` with two files:
- `SecondOpinionPlan.toc`: the lines `## Interface: 16001`, `## Title: SecondOpinion Plan`, `## Dependencies: SecondOpinion` and `Plan.lua`
- `Plan.lua`: `SecondOpinionPlan = SecondOpinionPlan or {}` then `SecondOpinionPlan["%s"] = { written = "YYYY-MM-DD", by = "your name", summary = "one line", items = { ... } }`
Each item is a table with `text` (what to do, short) and `why`, plus one of these so the game can tick it: `talent = "Name", rank = n`; `spell = "Name"` (on a bar or in a macro on a bar); `macro = "Name", body = "/cast ..."` (the player can make it with one press; name up to 16 letters, body up to 255); `slot = "Main hand", itemLevel = n`; `level = n`; `experiment = "short label"` (compares the 15 fights after it with the 20 before). Items with none of these are ticked by hand. Keep it to 3-7 items.
Also add your read, shown on the Results page (it opens by itself when it changes): `read = { verdict = "one or two sentences: how they're doing", top = { { text = "short", why = "the evidence" }, ... up to 3 }, since = "what changed since your last read, and whether it helped", good = "what's going well", next = "one thing to try next session" }`. Plain words, numbers from the report.
The first time, the player restarts the game to load it; after changes, /reload.
]]

function ns.CoachPart()
    local lines = {}
    local function Add(text) lines[#lines + 1] = text end
    local okPlan, state = pcall(ns.PlanState)
    if okPlan and state then
        Add(("## The plan they're following (%d of %d done)"):format(state.done, #state.items))
        if state.plan.summary then Add("- " .. tostring(state.plan.summary)) end
        Add(("- Written %s by %s."):format(tostring(state.plan.written or "?"), tostring(state.plan.by or "their AI")))
        local read = type(state.plan.read) == "table" and state.plan.read
        if read and read.verdict then Add("- Last time's read: " .. tostring(read.verdict)) end
        if read and read.next then Add("- Last time's \"try next\": " .. tostring(read.next)) end
        for _, entry in ipairs(state.items) do
            Add(("- [%s] %s"):format(entry.done and "x" or " ", entry.item.text))
        end
        Add("")
    end
    local okExp, experiments = pcall(ns.Experiments)
    if okExp and #experiments > 0 then
        Add("## Experiments (the 15 fights after a change against the 20 before)")
        for i = #experiments, 1, -1 do
            local x = experiments[i]
            Add(("- %s (from %s): %s"):format(x.e.label, x.e.started, x.e.verdict or ("waiting: " .. x.count .. " of " .. ns.EXPERIMENT_FIGHTS .. " fights so far")))
        end
        Add("")
    end
    local foes = {}
    for name, foe in pairs(ns.Char().foes or {}) do foes[#foes + 1] = { name, foe } end
    table.sort(foes, function(x, y) return x[2].deaths > y[2].deaths end)
    if #foes > 0 then
        Add("## Enemies that killed them")
        for i = 1, math.min(8, #foes) do
            local name, foe = foes[i][1], foes[i][2]
            local spells = {}
            for s, n in pairs(foe.spells or {}) do spells[#spells + 1] = s .. (n > 1 and (" x" .. n) or "") end
            table.sort(spells)
            Add(("- %s: %d death%s (last %s)%s%s"):format(name, foe.deaths, foe.deaths == 1 and "" or "s", tostring(foe.last),
                #spells > 0 and ("; last hits: " .. table.concat(spells, ", ")) or "", foe.avoidable and ("; avoidable: " .. foe.avoidable) or ""))
        end
        Add("")
    end
    local week = ns.WeekLines()
    if week then
        Add("## Last 7 days")
        for _, line in ipairs(week) do Add("- " .. line) end
        Add("")
    end
    local alts = ns.AltLines()
    if #alts > 0 then
        Add("## Their other characters (look for habits that carry over)")
        for _, line in ipairs(alts) do Add(line) end
        Add("")
    end
    return lines
end
