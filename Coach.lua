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

-- A plan: { written, by, summary, read = {...}, items = { ... } }. Each
-- item: { text, why, and one of: talent+rank, spell, macro (+body), slot
-- (+itemLevel), level, experiment }. Without any, SecondOpinion watches
-- the step as an experiment named after it: the player never ticks a step.
-- It comes one of two ways:
--   pasted   the AI's SO-PLAN block, pasted in game (Paste.lua), kept in
--            SecondOpinionChar.pastedPlan
--   a file   SecondOpinionPlan["First-Last"], from the companion addon
--            SecondOpinionPlan an AI that writes files can make
-- The newer to arrive is the one shown.

-- The file plan for this character: its own name, else the same name
-- written another way (case, spaces). Returns the plan and the names
-- the file does have plans for.
local function FilePlan()
    local all = type(SecondOpinionPlan) == "table" and SecondOpinionPlan
    if not all then return nil, {} end
    local me = ns.FolderName()
    if type(all[me]) == "table" then return all[me], {} end
    local plain, names = me:lower():gsub("[^%w]", ""), {}
    for key, plan in pairs(all) do
        if type(key) == "string" and type(plan) == "table" then
            if key:lower():gsub("[^%w]", "") == plain then return plan, {} end
            names[#names + 1] = key
        end
    end
    table.sort(names)
    return nil, names
end

local function Fingerprint(plan)
    local read = type(plan.read) == "table" and plan.read or {}
    return table.concat({ tostring(plan.written), tostring(plan.by), tostring(plan.summary), tostring(type(plan.items) == "table" and #plan.items or 0), tostring(read.verdict) }, "|")
end

function ns.Plan()
    local char = ns.Char()
    local fromFile = FilePlan()
    local pasted = type(char.pastedPlan) == "table" and char.pastedPlan or nil
    if fromFile then
        -- A file plan that changed since it was last seen is the newest.
        local key = Fingerprint(fromFile)
        if char.filePlanSeen ~= key then
            if char.planFrom == "paste" and pasted then pcall(ns.ArchivePlan, pasted) end
            char.filePlanSeen, char.planFrom = key, "file"
            ns.MarkPlanStart()
        end
    end
    local plan = (pasted and (char.planFrom == "paste" or not fromFile)) and pasted or fromFile or pasted
    if type(plan) ~= "table" then return nil end
    -- A plan with only a read still counts.
    if type(plan.items) ~= "table" then plan.items = {} end
    return plan
end

-- When the plan in use arrived: the fight before it, the date, the
-- level. "Since your plan" counts from here.
function ns.MarkPlanStart()
    local char = ns.Char()
    local fights = char.fights or {}
    local last = fights[#fights]
    local snap = char.snapshot or {}
    char.planStart = { fight = last and last.id or 0, date = date("%Y-%m-%d %H:%M"), level = snap.level, talents = char.talentKey }
end

-- A plan being replaced, kept with how it went: the steps done and not,
-- and the fights since it arrived against the ones before. The newest 5
-- are kept; the report gives the AI the last 3, so its "since" is facts.
ns.PLAN_HISTORY = 5
function ns.ArchivePlan(plan, incoming)
    if type(plan) ~= "table" or type(plan.items) ~= "table" then return end
    -- The same answer loaded again replaces nothing.
    if type(incoming) == "table" and incoming.by == plan.by and incoming.written == plan.written and incoming.summary == plan.summary then return end
    if #plan.items == 0 and not (type(plan.read) == "table" and plan.read.verdict) then return end
    local char = ns.Char()
    char.planHistory = char.planHistory or {}
    local first = char.planHistory[1]
    if first and first.written == plan.written and first.by == plan.by and first.summary == plan.summary and first.pasted == plan.pasted then return end
    local snap = char.snapshot or {}
    local places = ns.SpellPlaces({ spells = ns.Unique(snap.spells), bars = snap.bars, bindings = snap.bindings, macros = snap.macros })
    local done, open = {}, {}
    for _, item in ipairs(plan.items) do
        if type(item) == "table" and type(item.text) == "string" then
            local ok, isDone = pcall(ns.PlanItemDone, item, snap, places)
            local list = ok and isDone and done or open
            if #list < 10 then list[#list + 1] = item.text end
        end
    end
    local okSince, since = pcall(ns.SincePlanLine)
    table.insert(char.planHistory, 1, {
        by = plan.by, written = plan.written, pasted = plan.pasted, summary = plan.summary,
        verdict = type(plan.read) == "table" and plan.read.verdict or nil,
        steps = #done + #open, done = done, open = open, ended = date("%Y-%m-%d %H:%M"),
        result = okSince and type(since) == "string" and (since:gsub("^%- ", "")) or nil,
    })
    while #char.planHistory > ns.PLAN_HISTORY do table.remove(char.planHistory) end
end

-- One past plan in a line or two.
function ns.PastPlanLines(entry)
    local head = ("Plan from %s by %s%s: %d of %d steps done."):format(tostring(entry.written or "?"), tostring(entry.by or "their AI"),
        entry.summary and (" (" .. tostring(entry.summary) .. ")") or "", #(entry.done or {}), entry.steps or 0)
    local lines = { head }
    if #(entry.done or {}) > 0 then lines[#lines + 1] = "Done: " .. table.concat(entry.done, "; ") .. "." end
    if #(entry.open or {}) > 0 then lines[#lines + 1] = "Not done: " .. table.concat(entry.open, "; ") .. "." end
    if entry.result then lines[#lines + 1] = "How it went: " .. entry.result end
    return lines
end

-- The fights since the plan arrived against the 20 before, in one line
-- for the report (nil before there are any).
function ns.SincePlanLine()
    local char = ns.Char()
    local start = type(char.planStart) == "table" and char.planStart
    if not start or not ns.Totals then return nil end
    local before, after = {}, {}
    for _, f in ipairs(char.fights or {}) do
        if (f.id or 0) > (start.fight or 0) then after[#after + 1] = f else before[#before + 1] = f end
    end
    while #before > 20 do table.remove(before, 1) end
    if #after == 0 then return ("- Since this plan arrived (%s): no fights yet."):format(tostring(start.date)) end
    local a, b = ns.Totals(after), ns.Totals(before)
    local parts = { ("%d fight%s"):format(#after, #after == 1 and "" or "s") }
    if a.dps then
        parts[#parts + 1] = ("damage per second %s%d"):format(b.dps and (Round(b.dps) .. " to ") or "", Round(a.dps))
    end
    if a.time > 0 then
        parts[#parts + 1] = ("idle %s%d%%"):format(b.time > 0 and (b.idlePct .. "% to ") or "", a.idlePct)
    end
    parts[#parts + 1] = ("%d death%s"):format(a.deaths, a.deaths == 1 and "" or "s")
    local snap = char.snapshot or {}
    if start.level and snap.level and snap.level ~= start.level then
        parts[#parts + 1] = ("level %s to %s"):format(tostring(start.level), tostring(snap.level))
    end
    if start.talents and char.talentKey and start.talents ~= char.talentKey then
        parts[#parts + 1] = ("talents %s to %s"):format(start.talents, char.talentKey)
    end
    local against = #before > 0 and (", against the %d fights before"):format(#before) or ""
    return ("- Since this plan arrived (%s)%s: %s."):format(tostring(start.date), against, table.concat(parts, ", "))
end

-- Where the plan stands, in words for the player: { ok, text }. Says
-- why there's none when a plan file is there but can't be used.
function ns.PlanStatus()
    local char = ns.Char()
    local plan = ns.Plan()
    if plan then
        local how = plan.pasted and ("pasted " .. tostring(plan.pasted)) or "from your plan file"
        return { ok = true, text = ("Your plan from %s (%s, %s)."):format(tostring(plan.by or "your AI"), tostring(plan.written or "?"), how) }
    end
    local _, others = FilePlan()
    if #others > 0 then
        return { text = ("Your plan file has plans for %s, but not for %s. Ask your AI to use the name %s."):format(table.concat(others, ", "), ns.FolderName(), ns.FolderName()) }
    end
    local A = C_AddOns
    local exists = A and A.DoesAddOnExist and A.DoesAddOnExist("SecondOpinionPlan")
    if exists then
        local loaded = A.IsAddOnLoaded and A.IsAddOnLoaded("SecondOpinionPlan")
        if not loaded then
            local reason
            if A.GetAddOnInfo then reason = select(5, A.GetAddOnInfo("SecondOpinionPlan")) end
            if reason == "DISABLED" then
                return { text = "Your plan file (the SecondOpinionPlan addon) is turned off: turn it on in the AddOns list at the character screen." }
            elseif reason == "INTERFACE_VERSION" then
                return { text = "Your plan file is marked out of date: tick \"Load out of date AddOns\" at the character screen, or paste your AI's answer instead." }
            end
            return { text = "Your plan file is new: restart the game once to load it (after that, a /reload is enough)." }
        end
        if type(SecondOpinionPlan) ~= "table" then
            return { text = "Your plan file has a mistake in it, so the game couldn't read it" .. (ns.planError and (": " .. ns.planError) or "") .. ". Ask your AI to check Plan.lua, or paste its answer instead." }
        end
    end
    return nil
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

-- The experiment a step is judged by: its own, or (a step with no check
-- the game can see, like a habit) one named after the step, so the 15
-- fights after it confirm it. Nil for a step with a check.
function ns.PlanWatch(item)
    if item.experiment then return item.experiment end
    if item.talent or item.spell or item.macro or item.slot or item.level then return nil end
    return item.text
end

-- Whether a plan item is done, and whether the game can tell by itself
-- (always: only SecondOpinion ticks a step).
function ns.PlanItemDone(item, snap, places)
    local char = ns.Char()
    if item.talent then return KnowsTalent(snap, item.talent, item.rank), true end
    if item.spell then
        local onBar = places.pressed[item.spell] or places.viaMacro[item.spell]
        return onBar and true or false, true
    end
    if item.macro then return HasMacro(snap, item.macro), true end
    if item.slot then return Wears(snap, item.slot, item.itemLevel), true end
    if item.level then return (tonumber(snap.level) or 0) >= item.level, true end
    local label = ns.PlanWatch(item)
    for _, e in ipairs(char.experiments or {}) do if e.label == label then return e.verdict ~= nil, true end end
    return false, true
end

-- The plan's items with done/auto, and how many are done.
function ns.PlanState()
    local plan = ns.Plan()
    if not plan then return nil end
    local snap = ns.Char().snapshot or {}
    local places = ns.SpellPlaces({ spells = ns.Unique(snap.spells), bars = snap.bars, bindings = snap.bindings, macros = snap.macros })
    local items, done = {}, 0
    for index, item in ipairs(plan.items or {}) do
        if type(item) == "table" and type(item.text) == "string" then
            local ok, isDone, auto = pcall(ns.PlanItemDone, item, snap, places)
            isDone = ok and isDone or false
            if isDone then done = done + 1 end
            items[#items + 1] = { item = item, done = isDone, auto = ok and auto, n = index }
        end
    end
    -- An experiment in the plan starts by itself the first time it's seen.
    -- A watched step (no check) does too. Its count shows on the row.
    local counts
    ns.planLabels = {}
    for _, entry in ipairs(items) do
        local label = ns.PlanWatch(entry.item)
        if label then ns.planLabels[label] = true end
    end
    for _, entry in ipairs(items) do
        local label = ns.PlanWatch(entry.item)
        if label then
            if not entry.done then ns.StartExperiment(label, "plan", true) end
            counts = counts or {}
            if not next(counts) then
                for _, x in ipairs(ns.Experiments()) do counts[x.e.label] = x end
            end
            local x = counts[label]
            entry.watch = x and x.count or 0
            entry.verdict = x and x.e.verdict
        end
    end
    return { plan = plan, items = items, done = done }
end

-- A plan macro that doesn't exist yet: made as a character macro.
function ns.MakePlanMacro(item)
    if not (item.macro and item.body and CreateMacro) then return false, "nothing to make" end
    if InCombatLockdown and InCombatLockdown() then return false, "not in a fight" end
    if GetMacroIndexByName and GetMacroIndexByName(item.macro) and GetMacroIndexByName(item.macro) > 0 then return false, "it's already there" end
    local name, body = item.macro:sub(1, 16), item.body:sub(1, 255)
    local ok, err = pcall(CreateMacro, name, "INV_Misc_QuestionMark", body, true)
    if not ok then return false, tostring(err) end
    -- Remembered, so it can go again once no plan asks for it.
    local char = ns.Char()
    char.planMacros = char.planMacros or {}
    char.planMacros[name] = body
    return true
end

-- 0.17.0: a macro a plan made, once no plan asks for it any more and it's
-- on none of your bars or keys, is removed (the plan's own macros only,
-- with the text the plan gave them). One you changed is yours: forgotten,
-- never removed. Returns the names removed.
local function Clean(text) return ((text or ""):gsub("\r", ""):gsub("%s+$", "")) end
function ns.TidyPlanMacros()
    if (InCombatLockdown and InCombatLockdown()) or type(DeleteMacro) ~= "function" then return {} end
    local char = ns.Char()
    if type(char.planMacros) ~= "table" or not next(char.planMacros) then return {} end
    local wanted = {}
    local plan = ns.Plan()
    for _, item in ipairs(plan and plan.items or {}) do
        if type(item) == "table" and type(item.macro) == "string" then wanted[item.macro:sub(1, 16)] = true end
    end
    local onBars = {}
    for slot = 1, 500 do
        local okInfo, kind = pcall(GetActionInfo, slot)
        if okInfo and kind == "macro" then
            local okText, text = pcall(GetActionText, slot)
            if okText and type(text) == "string" then onBars[text] = true end
        end
    end
    local removed = {}
    for name, body in pairs(char.planMacros) do
        if not wanted[name] then
            local okIndex, index = pcall(GetMacroIndexByName, name)
            index = okIndex and type(index) == "number" and index or 0
            local okInfo, _, _, current = pcall(GetMacroInfo, index)
            local okKey, key = pcall(GetBindingKey, "MACRO " .. name)
            if index == 0 or not okInfo or Clean(current) ~= Clean(body) then
                char.planMacros[name] = nil
            elseif not onBars[name] and not (okKey and key) and pcall(DeleteMacro, index) then
                char.planMacros[name] = nil
                removed[#removed + 1] = name
            end
        end
    end
    table.sort(removed)
    if #removed > 0 and ns.Print then
        ns.Print("Removed " .. table.concat(removed, ", ") .. ": your plan no longer uses " .. (#removed > 1 and "them" or "it") .. ", and " .. (#removed > 1 and "they were" or "it was") .. " on none of your bars.")
    end
    return removed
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
    -- Keep the newest 10. The current plan's steps go last: their verdict
    -- is what ticks a step, so losing one would un-tick it and start the 15
    -- fights over. Old plans' steps go first, and the new one never.
    local keep = ns.planLabels or {}
    while #char.experiments > 10 do
        local drop
        for i, x in ipairs(char.experiments) do
            if x ~= e and not (x.kind == "plan" and keep[x.label]) then drop = i; break end
        end
        if not drop then
            for i, x in ipairs(char.experiments) do if x ~= e then drop = i; break end end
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

-- The powers that drive each class's damage.
local POWERS = {
    WARRIOR = { "attack" }, ROGUE = { "attack" }, HUNTER = { "ranged" },
    MAGE = { "spell" }, WARLOCK = { "spell" }, PRIEST = { "spell" },
}
local POWER_NAMES = { attack = "attack power", ranged = "ranged attack power", spell = "spell power" }
local POWER_PCT, POWER_MIN = 20, 15  -- a big change: this much, and at least this many points

-- The average of one power over some fights, or nil when too few have it.
local function AveragePower(fights, kind)
    local sum, n = 0, 0
    for _, f in ipairs(fights) do
        local value = type(f.power) == "table" and f.power[kind]
        if type(value) == "number" then sum, n = sum + value, n + 1 end
    end
    if n == 0 or n < #fights / 2 then return nil end
    return sum / n
end

-- Whether gear or buffs changed how hard you hit between the two sides:
-- { name, from, to } for the biggest big change, false for none, nil when
-- it wasn't recorded.
local function PowerChange(before, after)
    local _, class = UnitClass("player")
    local found, known = nil, false
    for _, kind in ipairs(POWERS[class] or { "attack", "spell" }) do
        local b, a = AveragePower(before, kind), AveragePower(after, kind)
        if b and a then
            known = true
            local moved = math.abs(a - b)
            if moved >= POWER_MIN and moved >= b * POWER_PCT / 100 and (not found or moved > math.abs(found.to - found.from)) then
                found = { name = POWER_NAMES[kind], from = b, to = a }
            end
        end
    end
    if not known then return nil end
    return found or false
end

-- A verdict from fights without the power recorded only says "may have".
local UNRECORDED = " Your attack or spell power wasn't recorded for these fights, so buffs or new gear may be the reason."
local function Soften(text)
    return (text:gsub("^It helped", "It may have helped"):gsub("^It made things worse", "It may have made things worse")) .. UNRECORDED
end

-- The verdict in words, once there are enough fights.
local function Judge(e)
    local before, after = Split(e)
    if #after < ns.EXPERIMENT_FIGHTS then return nil, #after end
    if #before < 5 then return { text = "Not enough fights from before to compare with.", mood = "same" }, #after end
    local b, a = ns.Totals(before), ns.Totals(after)
    local better, worse, parts = 0, 0, {}
    local change = 0
    if b.dps and a.dps and b.dps > 0 then
        change = Pct(a.dps - b.dps, b.dps)
        parts[#parts + 1] = ("damage per second %d to %d (%s%d%%)"):format(Round(b.dps), Round(a.dps), change >= 0 and "+" or "", change)
        if change >= 8 then better = better + 1 elseif change <= -8 then worse = worse + 1 end
    end
    -- Only what moved is named ("deaths 0.0 to 0.0" says nothing).
    if a.idlePct ~= b.idlePct then parts[#parts + 1] = ("idle %d%% to %d%%"):format(b.idlePct, a.idlePct) end
    if a.idlePct <= b.idlePct - 5 then better = better + 1 elseif a.idlePct >= b.idlePct + 5 then worse = worse + 1 end
    local bd, ad = b.deaths / #before * 10, a.deaths / #after * 10
    if ("%.1f"):format(bd) ~= ("%.1f"):format(ad) then parts[#parts + 1] = ("deaths per 10 fights %.1f to %.1f"):format(bd, ad) end
    if ad <= bd - 1 then better = better + 1 elseif ad >= bd + 1 then worse = worse + 1 end
    local mood = better > worse and "better" or worse > better and "worse" or "same"
    -- Far stronger or weaker than before, from buffs or gear: that alone
    -- moves damage and deaths, so the change you made gets no credit or
    -- blame. Unless damage went clearly the other way.
    local power = PowerChange(before, after)
    if power then
        local up = power.to > power.from
        if not (up and change <= -8 or not up and change >= 8) then
            return { mood = "unclear", text = ("Can't tell: your %s went from %d to %d, from buffs, gear or levels, and that changes your damage by itself%s."):format(
                power.name, Round(power.from), Round(power.to), #parts > 0 and (" (" .. table.concat(parts, ", ") .. ")") or "") }, #after
        end
    end
    local head = mood == "better" and "It helped" or mood == "worse" and "It made things worse" or "No clear change"
    local text = head .. (#parts > 0 and (": " .. table.concat(parts, ", ")) or "") .. "."
    if power == nil and mood ~= "same" then return { text = Soften(text), mood = "unclear" }, #after end
    return { text = text, mood = mood }, #after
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
        -- Judged before 0.13.0, which didn't look at your power.
        if e.verdict and not e.powerSeen and (e.mood == "better" or e.mood == "worse") then
            e.verdict, e.mood = Soften(e.verdict), "unclear"
        end
        e.powerSeen = true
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
        casts[#casts + 1] = { t = c.t, from = c.from, to = c.to, auto = c.auto, wand = c.wand, spell = c.spell }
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

-- The end of every report: how to answer, so the answer can be pasted
-- back into the game (Paste.lua reads it). {CHAR} and {INTERFACE} are
-- filled in by ns.AnswerFormat.
ns.ANSWER_FORMAT = [[
## How to answer (the player pastes your answer back into the game)
Coach them in plain words first. Then END your answer with this block, in exactly this shape. The player copies your whole answer and pastes it into SecondOpinion ("Paste my AI's answer"), which shows your read on its Results page and your steps as a checklist that ticks itself off. One field per line, no line breaks inside a line, and no | inside the text.

```
SO-PLAN 1 {CHAR}
by: (your name, e.g. ChatGPT, Claude, Gemini)
written: (today's date, YYYY-MM-DD)
summary: (the plan in one line)
verdict: (one or two sentences: how they're doing, with a number)
top: (the first thing to change) | (the evidence from this report)
top: (second) | (evidence)
top: (third) | (evidence)
since: (what changed since "Last time's read" under "The plan they're following", and whether it helped, using "The plans before this one" if it's there; "First read" if there's none)
good: (what's going well)
next: (one thing to try next session)
item: (a step, short) | (why) | (one check from the list below, or nothing)
item: (3 to 7 item lines)
END (the number of lines between SO-PLAN and END)
```

Checks the game can tick by itself (use the exact names in this report):
- `level=16`
- `talent=Improved Judgement; rank=2`
- `spell=Holy Strike` (on a bar, or in a macro on a bar)
- `macro=Name; body=/cast A\n/cast B` (made with one press; name up to 16 letters, body up to 255; \n for a new line)
- `slot=Shoulder; itemLevel=15` (slots: Head, Neck, Shoulder, Back, Chest, Wrist, Hands, Waist, Legs, Feet, Ring 1, Ring 2, Trinket 1, Trinket 2, Main hand, Off hand, Ranged)
- `slot=Main hand; itemLevel=22; pick=12345, 67890` (a gear step with your picks: the item numbers from "Gear for sale that meets their plan", best first, up to 5. Choose for their path, their main stat and armour type, and their money. The game marks your picks first at the auction house and on item tooltips)
- `experiment=short label` (compares the 15 fights after it with the 20 before)
Leave the check out for a habit (how to play): SecondOpinion then watches the 15 fights after it and ticks the step itself with what changed. The player can't tick steps.

If you can write files on this computer, you may also write the plan as a small addon the game loads: the folder `World of Warcraft\_forever_\Interface\AddOns\SecondOpinionPlan\` with `SecondOpinionPlan.toc` (the lines `## Interface: {INTERFACE}`, `## Title: SecondOpinion Plan`, `## Dependencies: SecondOpinion`, `Plan.lua`) and `Plan.lua`: `SecondOpinionPlan = SecondOpinionPlan or {}` then `SecondOpinionPlan["{CHAR}"] = { written = "YYYY-MM-DD", by = "...", summary = "...", read = { verdict = "...", top = { { text = "...", why = "..." } }, since = "...", good = "...", next = "..." }, items = { { text = "...", why = "...", talent = "Name", rank = 2 }, ... } }` (the same fields as the block). Keep other characters' plans in the file. A new plan file needs one restart of the game; after that, a /reload.
]]

-- The answer format for this character and this game version.
-- short: without the plan-file paragraph (a chat AI can't write files).
function ns.AnswerFormat(short)
    local interface = select(4, GetBuildInfo and GetBuildInfo() or nil)
    local format = ns.ANSWER_FORMAT
    if short then
        local cut = format:find("\nIf you can write files", 1, true)
        if cut then format = format:sub(1, cut) end
    end
    local text = format:gsub("{CHAR}", ns.FolderName())
    text = text:gsub("{INTERFACE}", tostring(tonumber(interface) or 16001))
    return text
end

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
        local okSince, since = pcall(ns.SincePlanLine)
        if okSince and since then Add(since) end
        for _, entry in ipairs(state.items) do
            Add(("- [%s] %s"):format(entry.done and "x" or " ", entry.item.text))
        end
        Add("")
    end
    local history = ns.Char().planHistory
    if type(history) == "table" and #history > 0 then
        Add("## The plans before this one (newest first; how each went)")
        for i = 1, math.min(3, #history) do
            local lines = ns.PastPlanLines(history[i])
            Add("- " .. table.concat(lines, " "))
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

-- For AuctionMate (1.6.2+): the gear goals of the plan this character
-- follows now (the plan file, or a pasted plan if that came later), the
-- same plan SecondOpinion shows. Nil without a plan.
--   { by, written, summary, pasted, goals = { { slot = "Main hand", itemLevel = 22, text, why,
--     picks = { item numbers your AI chose, best first } or nil } } }
function SecondOpinion_ActivePlan()
    local ok, plan = pcall(ns.Plan)
    if not (ok and type(plan) == "table") then return nil end
    local out = { by = plan.by, written = plan.written, summary = plan.summary, pasted = plan.pasted and true or nil, goals = {} }
    for _, item in ipairs(type(plan.items) == "table" and plan.items or {}) do
        if type(item) == "table" and type(item.slot) == "string" and tonumber(item.itemLevel) then
            local picks = {}
            for _, id in ipairs(type(item.picks) == "table" and item.picks or {}) do
                if tonumber(id) then picks[#picks + 1] = tonumber(id) end
            end
            out.goals[#out.goals + 1] = { slot = item.slot, itemLevel = tonumber(item.itemLevel), text = item.text, why = item.why,
                picks = #picks > 0 and picks or nil }
        end
    end
    return out
end

-- For the Toolkit's "What should I do next?" page: the steps of this
-- character's plan still to do, in the plan's order, { text, why, kind }.
-- Left out: what finishes by itself (a level to reach, a step being
-- watched). Only reads: ns.PlanState would start watching a step.
function SecondOpinion_NextSteps()
    local ok, list = pcall(function()
        local out, plan = {}, ns.Plan()
        if type(plan) ~= "table" then return out end
        local snap = ns.Char().snapshot or {}
        local places = ns.SpellPlaces({ spells = ns.Unique(snap.spells), bars = snap.bars, bindings = snap.bindings, macros = snap.macros })
        for _, item in ipairs(type(plan.items) == "table" and plan.items or {}) do
            if type(item) == "table" and type(item.text) == "string" and not item.level and not ns.PlanWatch(item) then
                local okDone, done = pcall(ns.PlanItemDone, item, snap, places)
                if okDone and not done then
                    out[#out + 1] = { text = item.text, why = type(item.why) == "string" and item.why or nil,
                        kind = item.talent and "talent" or item.spell and "spell" or item.macro and "macro" or "gear" }
                end
            end
        end
        return out
    end)
    return ok and list or {}
end
