local addonName, ns = ...

-- SecondOpinion's own plan (0.14.0): the same ticking plan an AI's answer
-- gives, made from what SecondOpinion already sees. No AI, no copying, so
-- the loop (play, plan, play, measure) works for everyone. An AI's answer
-- pasted later replaces it, and the report tells the AI how it went.
--
-- And the plan while you play: a line in chat when a step ticks, and when
-- a watched habit is a third and two thirds of the way.

local MAX_STEPS = 5

-- The weakest worn item well below the character's level: { slot, level }.
local function WeakestItem(snap)
    local level, weakest = tonumber(snap.level) or 0, nil
    if level < 15 then return nil end
    for _, item in ipairs(snap.gear or {}) do
        if not item.empty and type(item.level) == "number" and item.level < level - 12
            and not (ns.SKIP_EMPTY or {})[item.slot] and level >= ((ns.LATER_SLOTS or {})[item.slot] or 0) and (not weakest or item.level < weakest.level) then
            weakest = item
        end
    end
    return weakest
end

local function EmptySlots(snap)
    local level, out = tonumber(snap.level) or 0, {}
    for _, item in ipairs(snap.gear or {}) do
        if item.empty and not (ns.SKIP_EMPTY or {})[item.slot] and level >= ((ns.LATER_SLOTS or {})[item.slot] or 0) then
            out[#out + 1] = item.slot
        end
    end
    return out
end

-- The plan, or nil and why there's none.
function ns.OwnPlan()
    local char = ns.Char()
    local snap = char.snapshot or {}
    local a = ns.Analyze("recent")
    local now = a.now
    if (now.fights or 0) < 3 then
        return nil, "Play a few more fights first: SecondOpinion needs 3 to see how you play."
    end
    local items = {}
    local function Step(item) if #items < MAX_STEPS then items[#items + 1] = item end end

    -- Talent points waiting, from the researched build.
    local check = a.check
    if check and (check.unspent or 0) > 0 then
        for i = 1, math.min(check.unspent, 2) do
            local step = check.todo and check.todo[i]
            if step then
                Step({ text = ("Take %s (rank %d)"):format(step.talent, step.rank or 1),
                    why = ("Next in the %s build%s."):format(check.build.name, step.why and (": " .. step.why:sub(1, 1):lower() .. step.why:sub(2)):gsub("%.$", "") or ""),
                    talent = step.talent, rank = step.rank })
            end
        end
    end
    -- Dying: a habit SecondOpinion watches.
    if now.deaths >= 2 then
        local f = now.lastDeath
        Step({ text = "Heal, eat or use a potion before half health",
            why = ("You died %d times in your last %d fights%s."):format(now.deaths, now.fights,
                f and f.enemies and f.enemies[1] and (", last to " .. f.enemies[1]) or "") })
    end
    -- Gear: an empty slot first, else the weakest piece.
    local empty = EmptySlots(snap)
    if #empty > 0 then
        Step({ text = "Wear something in your " .. empty[1] .. " slot", why = "It's empty: even a vendor or quest item adds armor and stats.", slot = empty[1] })
    end
    local weak = WeakestItem(snap)
    if weak then
        local goal = (tonumber(snap.level) or 0) - 6
        Step({ text = ("Upgrade your %s to item level %d"):format(weak.slot, goal),
            why = ("Item level %d at level %d: your weakest piece."):format(weak.level, snap.level or 0),
            slot = weak.slot, itemLevel = goal })
    end
    -- Idle time and slow starts: habits.
    if now.time > 0 and now.idlePct >= 20 then
        Step({ text = "Keep pressing: start the next spell as one ends",
            why = ("You were idle %d%% of fight time (cooldown waits left out)."):format(now.idlePct) })
    elseif now.medianFirst and now.medianFirst > 2 then
        Step({ text = "Open with a spell as you pull",
            why = ("Your first spell landed %.1f seconds into a typical fight."):format(now.medianFirst) })
    end
    -- Spells known but on no button.
    local off = ns.SpellsOffBars(snap)
    if #off > 0 and (tonumber(snap.level) or 0) >= 6 then
        Step({ text = "Put " .. off[1] .. " on a bar", why = "You know it, but it's on no button or macro.", spell = off[1] })
    end
    if #items == 0 then
        return nil, "Nothing SecondOpinion can see needs fixing. For a deeper read, ask your AI."
    end

    -- The read for the Results page, from the same numbers.
    local read = { top = {} }
    read.verdict = ("%d fights: %s damage a second, idle %d%%, %d death%s."):format(now.fights,
        now.dps and ns.Fmt(now.dps) or "-", now.idlePct, now.deaths, now.deaths == 1 and "" or "s")
    for _, f in ipairs(a.findings) do
        if f.level ~= "good" and #read.top < 3 then read.top[#read.top + 1] = { text = f.title, why = f.saw } end
        if f.level == "good" and not read.good then read.good = f.title .. "." end
    end
    if #read.top == 0 then read.top = nil end
    local old = ns.PlanState and select(2, pcall(ns.PlanState))
    if type(old) == "table" and #old.items > 0 then
        read.since = ("Your last plan: %d of %d steps done."):format(old.done, #old.items)
    end
    read.next = items[1].text .. "."
    return {
        format = 1, by = "SecondOpinion", written = date("%Y-%m-%d"), pasted = date("%Y-%m-%d %H:%M"),
        character = ns.FolderName(), own = true,
        summary = ("%d steps from your last %d fights"):format(#items, now.fights),
        items = items, read = read,
    }
end

-- Makes it the plan in use. Returns the plan, or nil and why.
function ns.UseOwnPlan()
    local plan, why = ns.OwnPlan()
    if not plan then return nil, why end
    local char = ns.Char()
    pcall(ns.ArchivePlan, ns.Plan(), plan)
    char.pastedPlan = plan
    char.planFrom = "paste"
    char.planDoneSeen, char.planSeenKey = nil, nil
    pcall(ns.MarkPlanStart)
    pcall(ns.PlanState)
    return plan
end

-- After each fight: says when a step ticks, and how a watched habit is
-- going at 5 and 10 of 15 fights. Steps done when the plan arrived aren't
-- news.
function ns.PlanProgress()
    local ok, state = pcall(ns.PlanState)
    if not ok or type(state) ~= "table" or #state.items == 0 then return end
    local char = ns.Char()
    local key = tostring(state.plan.pasted or state.plan.written) .. "|" .. tostring(state.plan.by)
    if char.planSeenKey ~= key then
        char.planSeenKey, char.planDoneSeen, char.planWatchSaid = key, {}, {}
        for _, entry in ipairs(state.items) do
            if entry.done then char.planDoneSeen[entry.item.text] = true end
        end
        return
    end
    char.planDoneSeen = char.planDoneSeen or {}
    char.planWatchSaid = char.planWatchSaid or {}
    for _, entry in ipairs(state.items) do
        local text = entry.item.text
        if entry.done and not char.planDoneSeen[text] then
            char.planDoneSeen[text] = true
            ns.Print(("|cff66dd66plan step done:|r %s (%d of %d)."):format(text, state.done, #state.items)
                .. (state.done == #state.items and " Plan finished: open /so for the next one." or ""))
        elseif not entry.done and entry.watch then
            local mark = entry.watch >= 10 and 10 or entry.watch >= 5 and 5 or 0
            if mark > (char.planWatchSaid[text] or 0) then
                char.planWatchSaid[text] = mark
                ns.Print(("plan: \"%s\", %d of %d fights played this way."):format(text, entry.watch, ns.EXPERIMENT_FIGHTS))
            end
        end
    end
end
