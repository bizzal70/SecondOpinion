local addonName, ns = ...

-- SecondOpinion's window (Look.lua, shared with MacroKit and GamepadMacros):
--   title bar: the period (Since check-in, This session, Last 20) and Options
--   counts:    fights, damage per second, idle, deaths, talent build match
--   left:      Fix first, Worth doing, Going well, Your fights, Your character
--   right:     the chosen row: what was seen, what to do, the fight's casts
--              on a timeline (idle stretches in red), damage by spell
--   bottom:    Ask my AI (the report to copy, or where its file is), Check in now
-- Mouse, touch and controller alike: the D-pad moves through it, A presses,
-- B closes, Y is Ask my AI.

local L = ns.Look
local ACCENT = { 0.44, 0.76, 0.87 }
local RED = { 1, 0.45, 0.4 }
local LEVEL_COLOUR = { fix = { 1, 0.55, 0.5 }, worth = L.GOLD, good = L.GREEN }
local DETAIL_WIDTH = 340
local AREA_ICON = {
    Rotation = "Interface\\Icons\\INV_Misc_PocketWatch_01",
    Damage = "Interface\\Icons\\INV_Sword_04",
    Survival = "Interface\\Icons\\Spell_Holy_PowerWordShield",
    Talents = "Interface\\Icons\\INV_Misc_Book_09",
    Gear = "Interface\\Icons\\INV_Chest_Plate01",
    Bars = "Interface\\Icons\\INV_Misc_Note_01",
    Pace = "Interface\\Icons\\INV_Misc_Map_01",
    Experiments = "Interface\\Icons\\INV_Misc_Gear_01",
}
local PLAN_DONE = "Interface\\RaidFrame\\ReadyCheck-Ready"
local PLAN_TODO = "Interface\\RaidFrame\\ReadyCheck-Waiting"
local FIGHT_ICON = "Interface\\Icons\\INV_Sword_04"
local DEATH_ICON = "Interface\\Icons\\Ability_Rogue_FeignDeath"

local window, list, details, askCover, options, ticks, askBox, pasteCover, pasteBox, help
local periodButtons, checkButton, askButton = {}, nil, nil
local analysis, chosen, hovered
local shown = {}

local function DB() return SecondOpinionDB end
-- Until a change is marked, "This session" is the natural view.
local function Period() return DB().period or (ns.Char().lastAsk and "checkin" or "session") end

---------------------------------------------------------------------------
-- The details panel
---------------------------------------------------------------------------

local function MakeDetails(parent)
    local outer = CreateFrame("Frame", nil, parent)
    if outer.SetClipsChildren then outer:SetClipsChildren(true) end
    L.Fill(outer, 0.085, 0.08, 0.08, 0.95)
    L.Outline(outer, 0.3)
    -- Long details (a death recap, a timeline and the damage bars) scroll.
    local scroll = CreateFrame("ScrollFrame", nil, outer)
    scroll:SetPoint("TOPLEFT", 0, -1)
    scroll:SetPoint("BOTTOMRIGHT", 0, 1)
    local panel = CreateFrame("Frame", nil, scroll)
    panel:SetSize(DETAIL_WIDTH, 10)
    scroll:SetScrollChild(panel)
    outer.content, outer.scroll = panel, scroll
    if outer.EnableMouseWheel then outer:EnableMouseWheel(true) end
    outer:SetScript("OnMouseWheel", function(_, delta)
        local most = math.max(0, panel:GetHeight() - scroll:GetHeight())
        scroll:SetVerticalScroll(math.max(0, math.min(most, scroll:GetVerticalScroll() - delta * 40)))
    end)
    panel.title = L.Text(panel, "GameFontNormalLarge", "LEFT", true)
    panel.sub = L.Text(panel, "GameFontHighlightSmall", "LEFT", true)
    panel.sub:SetTextColor(0.7, 0.7, 0.7)
    panel.sawHead = L.Text(panel, "GameFontNormalSmall")
    panel.saw = L.Text(panel, "GameFontHighlight", "LEFT", true)
    if panel.saw.SetSpacing then panel.saw:SetSpacing(3) end
    panel.todoHead = L.Text(panel, "GameFontNormalSmall")
    panel.todo = L.Text(panel, "GameFontHighlight", "LEFT", true)
    if panel.todo.SetSpacing then panel.todo:SetSpacing(3) end
    panel.lineHead = L.Text(panel, "GameFontNormalSmall")
    -- The timeline: a cast is a tick, a stretch with nothing cast is red.
    local line = CreateFrame("Frame", nil, panel)
    line:SetHeight(16)
    L.Fill(line, 1, 1, 1, 0.06)
    line.marks, line.gaps = {}, {}
    panel.line = line
    panel.lineEnds = L.Text(panel, "GameFontDisableSmall", "RIGHT")
    -- Your best fight against the same enemy, on its own timeline below.
    panel.ghostHead = L.Text(panel, "GameFontNormalSmall")
    local ghost = CreateFrame("Frame", nil, panel)
    ghost:SetHeight(16)
    L.Fill(ghost, 1, 1, 1, 0.06)
    ghost.marks, ghost.gaps = {}, {}
    panel.ghost = ghost
    panel.ghostEnds = L.Text(panel, "GameFontDisableSmall", "RIGHT")
    panel.barsHead = L.Text(panel, "GameFontNormalSmall")
    panel.bars = {}
    for index = 1, 5 do
        local bar = CreateFrame("Frame", nil, panel)
        bar:SetHeight(16)
        bar.name = L.Text(bar, "GameFontHighlightSmall")
        bar.name:SetPoint("LEFT")
        bar.name:SetWidth(110)
        bar.track = bar:CreateTexture(nil, "BACKGROUND")
        bar.track:SetPoint("LEFT", 116, 0)
        bar.track:SetPoint("RIGHT", -40, 0)
        bar.track:SetHeight(8)
        bar.track:SetColorTexture(1, 1, 1, 0.06)
        bar.fill = bar:CreateTexture(nil, "ARTWORK")
        bar.fill:SetPoint("LEFT", bar.track, "LEFT")
        bar.fill:SetHeight(8)
        bar.fill:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.9)
        bar.pct = L.Text(bar, "GameFontDisableSmall", "RIGHT")
        bar.pct:SetPoint("RIGHT")
        bar.pct:SetWidth(36)
        panel.bars[index] = bar
    end
    return outer
end

local function Timeline(panel, f, width, line, ends)
    line = line or panel.line
    ends = ends or panel.lineEnds
    for _, t in ipairs(line.marks) do t:Hide() end
    for _, t in ipairs(line.gaps) do t:Hide() end
    local duration = math.max(f.duration or 0, 1)
    local function X(t) return math.max(0, math.min(1, t / duration)) * (width - 2) end
    local function Gap(index, from, to)
        local gap = line.gaps[index]
        if not gap then
            gap = line:CreateTexture(nil, "ARTWORK")
            gap:SetColorTexture(RED[1], RED[2], RED[3], 0.45)
            line.gaps[index] = gap
        end
        gap:ClearAllPoints()
        gap:SetPoint("TOPLEFT", X(from), -3)
        gap:SetSize(math.max(1, X(to) - X(from)), 10)
        gap:Show()
    end
    -- The red gaps are the fight's idle stretches, worked out the one way
    -- (ns.IdleStretches: cast times and channels are busy, Auto Shot isn't,
    -- a caster's wand is).
    local stretches = ns.IdleStretches(f.casts, f.duration, f.died)
    for index, s in ipairs(stretches) do Gap(index, s[1], s[2]) end
    for index, cast in ipairs(f.casts or {}) do
        local at = math.max(cast.t or 0, 0)
        local mark = line.marks[index]
        if not mark then
            mark = line:CreateTexture(nil, "OVERLAY")
            mark:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
            line.marks[index] = mark
        end
        mark:ClearAllPoints()
        mark:SetPoint("TOPLEFT", X(at), 0)
        mark:SetSize(2, 16)
        mark:Show()
    end
    for index = #(f.casts or {}) + 1, #line.marks do line.marks[index]:Hide() end
    ends:SetText(("0s to %ss"):format(ns.Fmt(f.duration)))
end

-- bars: { { name, amount } }, total.
local function Bars(panel, bars, total)
    for index, bar in ipairs(panel.bars) do
        local entry = bars[index]
        if entry and total and total > 0 then
            bar.name:SetText(entry[1])
            local share = entry[2] / total
            bar.pct:SetText(math.floor(share * 100 + 0.5) .. "%")
            bar.fill:SetWidth(math.max(1, (DETAIL_WIDTH - 24 - 156) * share))
            bar:Show()
        else
            bar:Hide()
        end
    end
end

local function SpellBars(spells)
    local out, total = {}, 0
    for _, s in ipairs(spells or {}) do
        if s.spell and s.total then out[#out + 1] = { s.spell, s.total }; total = total + s.total end
    end
    table.sort(out, function(a, b) return a[2] > b[2] end)
    return out, total
end

-- A wall of sentences becomes one point a line, each with the part before
-- its colon (who, which slot, what) picked out. Text already in lines
-- (death recaps, macros, lists) is left as it is.
local POINT = "|cff70c2de·|r "
local function Readable(text)
    if type(text) ~= "string" or text:find("\n", 1, true) then return text end
    local split = text:gsub("([%.!?])%s+(%(?%u)", "%1\n%2")
    if not split:find("\n", 1, true) then return text end
    local out = {}
    for line in split:gmatch("[^\n]+") do
        local head, rest = line:match("^([^:]-):%s(.+)$")
        if head and #head <= 70 and not head:find("%(%s*$") then
            line = "|cffffe39a" .. head .. ":|r " .. rest
        end
        out[#out + 1] = POINT .. line
    end
    return table.concat(out, "\n")
end
ns.Readable = Readable

-- info: title, sub, saw, sawHead, todo, todoHead, colour, fight, bars, total, barsHead
local function ShowInfo(info)
    local panel = details.content or details
    local width = DETAIL_WIDTH - 24
    local chain = {}
    local function Put(region, text, gap)
        if text == nil or text == "" then region:Hide(); return end
        if region.SetText then region:SetText(text) end
        region:SetWidth(width)
        region:Show()
        chain[#chain + 1] = { region, gap or 4 }
    end
    Put(panel.title, info.title or "")
    local colour = info.colour or { 1, 0.92, 0.78 }
    panel.title:SetTextColor(colour[1], colour[2], colour[3])
    Put(panel.sub, info.sub, 2)
    Put(panel.sawHead, info.saw and (info.sawHead or "What we saw"), 12)
    Put(panel.saw, Readable(info.saw))
    Put(panel.todoHead, info.todo and (info.todoHead or "What to do"), 10)
    Put(panel.todo, Readable(info.todo))
    if info.fight and #(info.fight.casts or {}) > 0 then
        Put(panel.lineHead, info.lineHead or "Casts in that fight (red: nothing cast)", 12)
        Timeline(panel, info.fight, width)
        panel.line:SetWidth(width)
        panel.line:Show()
        chain[#chain + 1] = { panel.line, 4 }
        panel.lineEnds:ClearAllPoints()
        panel.lineEnds:SetPoint("TOPRIGHT", panel.line, "BOTTOMRIGHT", 0, -2)
        panel.lineEnds:Show()
    else
        panel.lineHead:Hide(); panel.line:Hide(); panel.lineEnds:Hide()
    end
    local ghost = info.ghost
    if ghost and #(ghost.casts or {}) > 0 and panel.line:IsShown() then
        Put(panel.ghostHead, info.ghostHead or "Your best fight like it", 18)
        Timeline(panel, ghost, width, panel.ghost, panel.ghostEnds)
        panel.ghost:SetWidth(width)
        panel.ghost:Show()
        chain[#chain + 1] = { panel.ghost, 4 }
        panel.ghostEnds:ClearAllPoints()
        panel.ghostEnds:SetPoint("TOPRIGHT", panel.ghost, "BOTTOMRIGHT", 0, -2)
        panel.ghostEnds:Show()
    else
        panel.ghostHead:Hide(); panel.ghost:Hide(); panel.ghostEnds:Hide()
    end
    local bars, total = info.bars, info.total
    if not bars and info.fight and info.fight.meter and info.fight.meter.DamageDone then
        bars, total = SpellBars(info.fight.meter.DamageDone.spells)
    end
    if bars and #bars > 0 then
        Put(panel.barsHead, info.barsHead or "Where the damage came from", (panel.line:IsShown() or panel.ghost:IsShown()) and 18 or 12)
        Bars(panel, bars, total)
        for _, bar in ipairs(panel.bars) do
            if bar:IsShown() then bar:SetWidth(width); chain[#chain + 1] = { bar, 3 } end
        end
    else
        panel.barsHead:Hide()
        for _, bar in ipairs(panel.bars) do bar:Hide() end
    end
    local previous
    local height = 12
    for _, link in ipairs(chain) do
        local region, gap = link[1], link[2]
        region:ClearAllPoints()
        if previous then region:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -gap); height = height + gap
        else region:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -12) end
        height = height + ((region.GetStringHeight and tonumber((region:GetStringHeight()))) or region:GetHeight() or 0)
        previous = region
    end
    if panel.lineEnds:IsShown() then height = height + 14 end
    if panel.ghostEnds:IsShown() then height = height + 14 end
    panel:SetHeight(height + 16)
    if details.scroll then details.scroll:SetVerticalScroll(0) end
end

---------------------------------------------------------------------------
-- What each row shows, and its details
---------------------------------------------------------------------------

local function FightTitle(f)
    local first = f.enemies and f.enemies[1] and f.enemies[1]:gsub(" %(level.-%)$", "") or "Unknown enemy"
    local more = f.enemies and #f.enemies > 1 and (" and " .. (#f.enemies - 1) .. " more") or ""
    return first .. more
end

local function FightStatus(f)
    if f.died then return "|cffff7766died at " .. ns.Fmt(f.diedAt) .. "s|r" end
    local done = f.meter and f.meter.DamageDone
    return ns.Fmt(f.duration) .. "s" .. (done and done.perSecond and (" · " .. ns.Fmt(done.perSecond) .. "/s") or "")
end

local function FightInfo(f)
    local H = "|cffffe39a"
    local parts = { ("%sCasts:|r %d in %ss, the first at %ss"):format(H, #(f.casts or {}), ns.Fmt(f.duration), ns.Fmt(f.firstCast)),
        ("%sIdle:|r %ss (longest stall %ss)"):format(H, ns.Fmt(f.idle), ns.Fmt(f.longestGap))
            .. ((f.waiting or 0) > 0 and ("; %ss more waiting for %s, not counted"):format(ns.Fmt(f.waiting), table.concat(f.waitFor or {}, " and ")) or "") }
    local fails = {}
    for _, pair in ipairs(ns.Sorted(f.errors)) do fails[#fails + 1] = "\"" .. pair[1] .. "\" x" .. pair[2] end
    if #fails > 0 then parts[#parts + 1] = H .. "Failed:|r " .. table.concat(fails, ", ") end
    local taken = f.meter and f.meter.DamageTaken
    if taken and taken.total then parts[#parts + 1] = H .. "Damage taken:|r " .. ns.Fmt(taken.total) end
    local recap
    if f.recap and #f.recap > 0 then
        local hits = {}
        for _, hit in ipairs(f.recap) do
            hits[#hits + 1] = ("%ss before: %s%s, %s"):format(ns.Fmt(hit.before), tostring(hit.spell or "a hit"),
                (type(hit.from) == "string" and hit.from ~= "") and (" from " .. hit.from) or "", ns.Fmt(hit.amount))
        end
        recap = table.concat(hits, "\n")
    end
    local best, kind = nil, nil
    if ns.BestFor then best, kind = ns.BestFor(f) end
    return {
        ghost = best,
        ghostHead = best and ("Your best against %s: %s damage a second, %s (idle %ss)"):format(kind, ns.Fmt(best.dps), tostring(best.date):sub(1, 10), ns.Fmt(best.idle)) or nil,
        title = FightTitle(f),
        sub = tostring(f.date) .. " · " .. tostring(f.zone) .. " · level " .. tostring(f.level),
        saw = table.concat(parts, "\n"), sawHead = "The fight",
        todo = recap, todoHead = "The last hits before you died",
        fight = f, colour = f.died and RED or nil,
    }
end

-- The first row under Your fights: all of them at once, with a typical
-- fight's timeline, the best one under it, and the damage by spell.
local function FightsSummary(a, fights)
    local list = {}
    for _, row in ipairs(fights) do list[#list + 1] = row.fight end
    local t = ns.Totals(list)
    local H = "|cffffe39a"
    local lengths, stalls, casts, withCasts = {}, {}, {}, {}
    for _, f in ipairs(list) do
        lengths[#lengths + 1] = f.duration or 0
        if f.longestGap then stalls[#stalls + 1] = f.longestGap end
        for _, c in ipairs(f.casts or {}) do if c.spell then casts[c.spell] = (casts[c.spell] or 0) + 1 end end
        if #(f.casts or {}) > 0 then withCasts[#withCasts + 1] = f end
    end
    local function Top(map, n, quote)
        local out = {}
        for _, pair in ipairs(ns.Sorted(map)) do
            if #out < n then out[#out + 1] = (quote and ("\"" .. pair[1] .. "\"") or pair[1]) .. " x" .. pair[2] end
        end
        return table.concat(out, ", ")
    end
    local lines = {
        ("%sFights:|r %d, %d death%s"):format(H, #list, t.deaths, t.deaths == 1 and "" or "s"),
        ("%sTypical length:|r %ss; first cast at %ss"):format(H, ns.Fmt(ns.Median(lengths) or 0), ns.Fmt(t.medianFirst or 0)),
        ("%sIdle:|r %d%% of fight time; a typical longest stall %ss"):format(H, t.idlePct or 0, ns.Fmt(ns.Median(stalls) or 0)),
    }
    if t.dps then lines[#lines + 1] = ("%sDamage per second:|r %s"):format(H, ns.Fmt(t.dps)) end
    if next(casts) then lines[#lines + 1] = H .. "Casts:|r " .. Top(casts, 5) end
    if next(t.errors) then lines[#lines + 1] = H .. "Failed:|r " .. Top(t.errors, 3, true) end
    if t.taken > 0 then lines[#lines + 1] = ("%sDamage taken:|r %s%s"):format(H, ns.Fmt(t.taken), t.avoidable > 0 and (" (" .. ns.Fmt(t.avoidable) .. " avoidable)") or "") end
    -- A typical fight: the one of middle length.
    table.sort(withCasts, function(x, y) return (x.duration or 0) < (y.duration or 0) end)
    local typical = withCasts[math.max(1, math.ceil(#withCasts / 2))]
    local best
    for _, f in ipairs(withCasts) do
        local done = f.meter and f.meter.DamageDone
        local dps = done and done.perSecond
        if dps and (not best or dps > best.dps) then best = { dps = dps, f = f } end
    end
    local bars, total = {}, 0
    for spell, amount in pairs(t.bySpell) do bars[#bars + 1] = { spell, amount }; total = total + amount end
    table.sort(bars, function(x, y) return x[2] > y[2] end)
    return {
        title = "All " .. #list .. " fights", sub = (a.label or "") .. " · at a glance",
        saw = table.concat(lines, "\n"), sawHead = "In short",
        fight = typical, lineHead = typical and ("A typical fight: " .. FightTitle(typical) .. " (red: nothing cast)") or nil,
        ghost = best and best.f ~= typical and best.f or nil,
        ghostHead = best and ("Your best of these: %s, %s damage a second"):format(FightTitle(best.f), ns.Fmt(best.dps)) or nil,
        bars = #bars > 0 and bars or nil, total = total, barsHead = "Where the damage came from, all fights",
    }
end

local function CharacterRows(a)
    local snap = ns.Char().snapshot or {}
    local rows = {}
    -- Talents.
    local check = a.check
    local talents = { kind = "char", icon = AREA_ICON.Talents, title = "Talents" }
    if check then
        talents.title = "Talents: " .. check.build.name
        talents.status = check.match .. "% match"
        talents.desc = check.chosen and "the build you follow in TalentMate" or "the closest researched build"
        local steps = {}
        for _, step in ipairs(check.todo) do if #steps < 4 then steps[#steps + 1] = ("Level %d: %s %d/%s"):format(step.level, step.talent, step.rank, tostring(step.max)) end end
        for _, step in ipairs(check.upcoming) do if #steps < 5 then steps[#steps + 1] = ("Level %d: %s %d/%s"):format(step.level, step.talent, step.rank, tostring(step.max)) end end
        local trees = {}
        for tree, points in pairs(snap.trees or {}) do trees[#trees + 1] = tree .. " " .. points end
        table.sort(trees)
        talents.info = {
            title = check.build.name, sub = tostring(check.build.spec) .. " · " .. check.match .. "% of your " .. check.spent .. " points match",
            saw = (check.build.summary or "") .. (#trees > 0 and ("\nYour points: " .. table.concat(trees, ", ") .. ".") or ""),
            sawHead = "The build", todo = #steps > 0 and table.concat(steps, "\n") or "You have every point this build takes at your level.",
            todoHead = "Next in the build",
        }
    else
        talents.desc = "from level 10"
        talents.info = { title = "Talents", saw = "Talent points start at level 10. SecondOpinion then checks them against researched Forever builds." }
    end
    rows[#rows + 1] = talents
    -- Gear.
    local levels, count, empty = 0, 0, {}
    local lines = {}
    local level = tonumber(snap.level) or 1
    for _, item in ipairs(snap.gear or {}) do
        if item.empty then
            if not (ns.SKIP_EMPTY or {})[item.slot] and level >= ((ns.LATER_SLOTS or {})[item.slot] or 0) then empty[#empty + 1] = item.slot end
        else
            if type(item.level) == "number" then levels = levels + item.level; count = count + 1 end
            lines[#lines + 1] = item.slot .. ": " .. tostring(item.name) .. " (" .. tostring(item.level or "?") .. ")"
        end
    end
    local average = count > 0 and math.floor(levels / count + 0.5) or nil
    rows[#rows + 1] = { kind = "char", icon = AREA_ICON.Gear, title = "Gear",
        desc = count .. " items worn" .. (#empty > 0 and (", " .. #empty .. " slots empty") or ""),
        status = average and ("item level " .. average) or "",
        info = { title = "Gear", sub = average and ("Average item level " .. average .. " at level " .. tostring(snap.level)) or nil,
            saw = #lines > 0 and table.concat(lines, "\n") or "Nothing worn.", sawHead = "What you wear",
            todo = #empty > 0 and ("Empty: " .. table.concat(empty, ", ") .. ".") or nil, todoHead = "Empty slots" } }
    -- Bars.
    local off = ns.SpellsOffBars(snap)
    rows[#rows + 1] = { kind = "char", icon = AREA_ICON.Bars, title = "Action bars and macros",
        desc = #(snap.bars or {}) .. " buttons, " .. #(snap.macros or {}) .. " macros",
        status = #off > 0 and (#off .. " spells off bars") or "",
        info = { title = "Action bars and macros", sub = #(snap.bars or {}) .. " buttons in use, " .. #(snap.macros or {}) .. " macros",
            saw = #off > 0 and ("Spells you know that are on no button and in no macro: " .. table.concat(off, ", ") .. ".") or "Every spell you know is on a button or in a macro.",
            sawHead = "Spells off your bars" } }
    -- Leveling pace, from SessionRecap.
    local okPace, pace, state = pcall(ns.Pace)
    if okPace and pace then
        rows[#rows + 1] = { kind = "char", icon = AREA_ICON.Pace, title = "Leveling pace",
            desc = ns.Duration(pace.seconds) .. " this session, " .. pace.fightShare .. "% in fights",
            status = pace.xpHour and (ns.Fmt(pace.xpHour) .. " XP/hour") or "",
            info = { title = "Leveling pace", sub = "This play session, from SessionRecap",
                saw = table.concat(ns.PaceLines(pace), "\n"), sawHead = "Your session" } }
    elseif okPace then
        local how = state == "installed, not running" and "SessionRecap is installed but turned off: turn it on in the AddOns list at the character screen."
            or state == "no session yet" and "SessionRecap is running: the pace shows once this session has a minute or two in it."
            or "SessionRecap (free on CurseForge, same author) tallies your play session: time, experience and money an hour, quests, deaths and flying. With it running, SecondOpinion adds your leveling pace here and in the report, and spots when your experience an hour drops."
        rows[#rows + 1] = { kind = "char", icon = AREA_ICON.Pace, title = "Leveling pace",
            desc = state == "no session yet" and "starting" or "needs SessionRecap", status = "",
            info = { title = "Leveling pace", saw = how, sawHead = "How to see it" } }
    end
    -- Experiments: did a change help?
    local okExp, experiments = pcall(ns.Experiments or function() return {} end)
    if okExp and #experiments > 0 then
        local waiting, saw = 0, {}
        for i = #experiments, 1, -1 do
            local x = experiments[i]
            if not x.e.verdict then waiting = waiting + 1 end
            saw[#saw + 1] = x.e.label .. "\n|cffaaaaaa" .. (x.e.verdict or ("Waiting: " .. x.count .. " of " .. ns.EXPERIMENT_FIGHTS .. " fights so far.")) .. "|r"
        end
        rows[#rows + 1] = { kind = "char", icon = AREA_ICON.Experiments, title = "Experiments",
            desc = waiting > 0 and (waiting .. " waiting for fights") or "all judged", status = #experiments .. "",
            info = { title = "Did it help?", sub = "Each change you marked, talent respec or plan test: the " .. ns.EXPERIMENT_FIGHTS .. " fights after it against the 20 before.",
                saw = table.concat(saw, "\n\n"), sawHead = "Newest first" } }
    end
    -- Plans before this one, and how each went.
    local history = ns.Char().planHistory
    if type(history) == "table" and #history > 0 then
        local saw = {}
        for _, entry in ipairs(history) do saw[#saw + 1] = table.concat(ns.PastPlanLines(entry), "\n") end
        local last = history[1]
        rows[#rows + 1] = { kind = "char", icon = PLAN_DONE, title = "Past plans",
            desc = ("last one: %d of %d steps done"):format(#(last.done or {}), last.steps or 0), status = #history .. "",
            info = { title = "Past plans", sub = "Newest first. Your AI sees the last 3, with how each went.",
                saw = table.concat(saw, "\n\n"), sawHead = "How each went" } }
    end
    -- The last 7 days.
    local week = ns.WeekLines and ns.WeekLines()
    if week then
        rows[#rows + 1] = { kind = "char", icon = "Interface\\Icons\\INV_Misc_PocketWatch_02", title = "Last 7 days",
            desc = week[1], status = "",
            info = { title = "Last 7 days", sub = "Against the 7 days before", saw = table.concat(week, "\n"), sawHead = "Your week" } }
    end
    -- The last 30 days.
    local days = ns.HistoryLines and ns.HistoryLines(10) or {}
    if #days > 0 then
        local trend, t = ns.TrendLines()
        local saw = {}
        for _, line in ipairs(days) do saw[#saw + 1] = (line:gsub("^%- ", "")) end
        rows[#rows + 1] = { kind = "char", icon = "Interface\\Icons\\INV_Misc_Book_11", title = "Last 30 days",
            desc = #ns.Days() .. " day" .. (#ns.Days() == 1 and "" or "s") .. " played",
            status = t and t.dpsBefore and t.dpsAfter and (t.dpsAfter >= t.dpsBefore and "|cff66dd66damage up|r" or "|cffff7766damage down|r") or "",
            info = { title = "Last 30 days", sub = "One line per day you played (newest first). Your AI gets all of it.",
                saw = #trend > 0 and table.concat(trend, "\n") or "Trends show after 3 days with a few fights each.", sawHead = "The trend",
                todo = table.concat(saw, "\n\n"), todoHead = "Day by day" } }
    end
    -- Damage mix for the period.
    local bars, total = {}, 0
    for spell, amount in pairs(a.now.bySpell or {}) do bars[#bars + 1] = { spell, amount }; total = total + amount end
    table.sort(bars, function(x, y) return x[2] > y[2] end)
    if #bars > 0 then
        rows[#rows + 1] = { kind = "char", icon = AREA_ICON.Damage, title = "Where your damage comes from",
            desc = bars[1][1] .. " does " .. ns.Pct(bars[1][2], total) .. "%", status = ns.Fmt(a.now.dps) .. "/s",
            info = { title = "Where your damage comes from", sub = (a.label or "") .. " · " .. ns.Fmt(total) .. " damage in all",
                bars = bars, total = total, barsHead = "By spell" } }
    end
    return rows
end

local function InfoFor(item)
    if not item then return { title = "SecondOpinion", saw = "Pick a row to see it here." } end
    if item.kind == "finding" then
        local f = item.finding
        return { title = f.title, sub = f.area .. " · " .. ({ fix = "fix first", worth = "worth doing", good = "going well" })[f.level],
            saw = f.saw, todo = f.todo, fight = f.fight, colour = LEVEL_COLOUR[f.level] }
    elseif item.kind == "fight" then
        return FightInfo(item.fight)
    elseif item.kind == "plan" then
        local it = item.entry.item
        local how
        if item.entry.done and item.entry.verdict then how = "Done: SecondOpinion watched 15 fights. " .. item.entry.verdict
        elseif item.entry.done then how = "Done: SecondOpinion saw it in the game."
        elseif it.macro and it.body then how = "The macro:\n" .. it.body .. ns.PadHints.Fill("\n\nPress again ({A} on a controller) to make it", 18) .. " as a character macro, then put it on a bar. SecondOpinion ticks it when the macro is there."
        elseif item.entry.watch then how = ("Play the next fights this way. SecondOpinion watches 15 fights (%d so far), compares them with the ones before, and ticks this itself."):format(item.entry.watch)
        else how = "SecondOpinion ticks this by itself when it sees it done in the game." end
        return { title = it.text, sub = "Your plan" .. (item.plan.by and (" · from " .. tostring(item.plan.by)) or ""),
            saw = it.why, sawHead = "Why", todo = how, todoHead = "How", colour = item.entry.done and L.GREEN or nil }
    elseif item.kind == "ownplan" then
        return { title = item.next and "Plan finished: get the next one" or "Get a plan from SecondOpinion",
            sub = "No AI needed",
            saw = "SecondOpinion turns what it sees in your last 20 fights into up to 5 steps that tick themselves: talents to take, gear to wear, spells to put on a bar, and habits it watches for 15 fights.",
            sawHead = "What you get",
            todo = ns.PadHints.Fill("Press again ({A} on a controller) to make it.", 18) .. " Want a deeper read? Ask my AI any time: its answer replaces this plan, and it sees how this one went.",
            todoHead = "How", colour = L.GREEN }
    elseif item.kind == "start" then
        return { title = "Getting started", saw = "SecondOpinion records every fight by itself: what you cast and when, what failed and why, the game's damage meter, and any death. Its own advice shows in this list as you play.",
            todo = "1. Play 3 fights, then come back here.\n2. Get a plan. After 3 fights, Get a plan from SecondOpinion is in this list (no AI needed). Or press Ask my AI, then Copy, and paste the report into a chat with any AI (ChatGPT, Claude, Gemini).\n3. Copy its answer and press Paste my AI's answer: its plan shows in this list and ticks itself off, and its read is under Results.\n4. Changed something? Press I changed something. After 15 fights, SecondOpinion says if it helped." }
    end
    return item.info
end

-- A finding's second line: its evidence in a few words (the first
-- sentence of what was seen), not just its area (the icon shows that).
function ns.FindingKeyLine(f)
    local saw = type(f.saw) == "string" and f.saw:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") or ""
    local first = saw:match("^(.-[%.!?])%s") or saw:match("^(.-[%.!?])$") or saw
    first = first:gsub("[%.]$", "")
    if first == "" then return tostring(f.area or "") end
    if #first > 58 then first = first:sub(1, 55):gsub("[%s,;:]+[^%s]*$", "") .. "..." end
    return first
end

local function Fill(row, item)
    row.add:Hide()
    row.tag:SetText("")
    row.icon:SetDesaturated(false)
    if item.kind == "plan" then
        local entry = item.entry
        row.icon:SetTexture(entry.done and PLAN_DONE or PLAN_TODO)
        row.name:SetText(entry.item.text)
        if entry.done then row.name:SetTextColor(L.GREEN[1], L.GREEN[2], L.GREEN[3]) else row.name:SetTextColor(1, 1, 1) end
        row.desc:SetText(entry.done and "done" or (entry.item.macro and entry.item.body) and "press again to make the macro"
            or entry.watch and ("watching: %d of %d fights"):format(entry.watch, ns.EXPERIMENT_FIGHTS) or "ticks itself")
        row.status:SetText("")
    elseif item.kind == "ownplan" then
        row.icon:SetTexture(PLAN_TODO)
        row.name:SetText(item.next and "Get the next plan" or "Get a plan from SecondOpinion")
        row.name:SetTextColor(L.GREEN[1], L.GREEN[2], L.GREEN[3])
        row.desc:SetText("press again to make it: no AI needed")
        row.status:SetText("")
    elseif item.kind == "finding" then
        local f = item.finding
        row.icon:SetTexture(AREA_ICON[f.area] or ns.ICON)
        row.name:SetText(f.title)
        local colour = LEVEL_COLOUR[f.level]
        row.name:SetTextColor(colour[1], colour[2], colour[3])
        row.desc:SetText(ns.FindingKeyLine(f))
        row.status:SetText("")
    elseif item.kind == "fight" then
        local f = item.fight
        row.icon:SetTexture(f.died and DEATH_ICON or FIGHT_ICON)
        row.name:SetText(FightTitle(f))
        row.name:SetTextColor(1, 1, 1)
        row.desc:SetText(tostring(f.date):sub(12, 16) .. " · " .. tostring(f.zone))
        row.status:SetText(FightStatus(f))
    elseif item.kind == "start" then
        row.icon:SetTexture(ns.ICON)
        row.name:SetText("How SecondOpinion works")
        row.name:SetTextColor(1, 1, 1)
        row.desc:SetText("new here? read this first")
        row.status:SetText("")
    else
        row.icon:SetTexture(item.icon or ns.ICON)
        row.name:SetText(item.title)
        row.name:SetTextColor(1, 1, 1)
        row.desc:SetText(item.desc or "")
        row.status:SetText(item.status or "")
    end
end

---------------------------------------------------------------------------
-- Refresh
---------------------------------------------------------------------------

local function ShowDetails()
    local item = hovered or chosen
    ShowInfo(InfoFor(item))
end

local Refresh
local function Choose(item)
    -- A plan item pressed a second time: tick it, or make its macro.
    -- Only SecondOpinion ticks a step; the player never does.
    if item and item.kind == "plan" and chosen and chosen.key == item.key and not item.entry.done then
        local it = item.entry.item
        if it.macro and it.body then
            local ok, why = ns.MakePlanMacro(it)
            L.SetNotice(window, ok and ("Made the macro " .. it.macro .. ": open your macros (/macro) to put it on a bar.") or ("Couldn't make it: " .. tostring(why)), nil, nil, false)
        elseif item.entry.watch then
            L.SetNotice(window, ("SecondOpinion ticks this itself after 15 fights played this way (%d so far)."):format(item.entry.watch), nil, nil, false)
        else
            L.SetNotice(window, "SecondOpinion ticks this itself when it sees it done in the game.", nil, nil, false)
        end
        if C_Timer then C_Timer.After(12, function() if window:IsShown() then L.SetNotice(window, nil) end end) end
        Refresh()
        return
    end
    if item and item.kind == "ownplan" and chosen and chosen.key == item.key then
        local plan, why = ns.UseOwnPlan()
        L.SetNotice(window, plan and ("Your plan: %d steps. They tick themselves as you play; Results has the read."):format(#plan.items) or why, nil, nil, not plan)
        if C_Timer then C_Timer.After(15, function() if window:IsShown() then L.SetNotice(window, nil) end end) end
        chosen = nil
        Refresh()
        return
    end
    chosen = item
    list:Mark(item)
    ShowDetails()
end

-- noSnap: the snapshot was just taken (the second pass when the window
-- opens, which only settles the layout).
function Refresh(noSnap)
    if not window then return end
    if not noSnap then pcall(ns.TakeSnapshot) end
    analysis = ns.Analyze(Period())
    local a = analysis
    local snap = ns.Char().snapshot or {}
    if window.resultsButton then
        local key = ns.ResultsKey and ns.ResultsKey()
        window.resultsButton:SetLabel((key and ns.Char().resultsSeen ~= key) and "Results (new)" or "Results")
    end
    -- The name line sits between the title and the period buttons; with
    -- bigger fonts "Bizzal, level 8 Warlock" was cut to "Bizzal, level 8...".
    -- The first form that fits is shown, so the level and class stay.
    local name, level, class = tostring(snap.name), tostring(snap.level), tostring(snap.class)
    local forms = {
        ("%s, level %s %s"):format(name, level, class),
        ("%s · %s %s"):format(name, level, class),
        ("Level %s %s"):format(level, class),
        ("Lv %s %s"):format(level, class),
    }
    local okRoom, room = pcall(window.subtitle.GetWidth, window.subtitle)
    room = okRoom and tonumber(room) or 0
    for index, words in ipairs(forms) do
        window.subtitle:SetText(words)
        if room <= 0 or L.TextWidth(window.subtitle) <= room or index == #forms then break end
    end
    for _, button in ipairs(periodButtons) do
        local on = button.key == Period()
        button.fill:SetColorTexture(on and ACCENT[1] * 0.45 or 1, on and ACCENT[2] * 0.45 or 1, on and ACCENT[3] * 0.45 or 1, on and 1 or 0.07)
    end

    -- The list.
    local entries = {}
    local keep = {}
    local function Section(title, items)
        if #items == 0 then return end
        entries[#entries + 1] = { head = title }
        for _, item in ipairs(items) do entries[#entries + 1] = { item = item }; keep[#keep + 1] = item end
    end
    local groups = { fix = {}, worth = {}, good = {} }
    for _, f in ipairs(a.findings) do table.insert(groups[f.level], { kind = "finding", finding = f, key = "f:" .. f.title }) end
    local okPlan, plan = pcall(ns.PlanState or function() end)
    if okPlan and plan and #plan.items > 0 then
        local items = {}
        for _, entry in ipairs(plan.items) do items[#items + 1] = { kind = "plan", entry = entry, plan = plan.plan, key = "plan:" .. entry.item.text } end
        -- Where the plan in use came from, so a new paste is plain to see.
        local from = ""
        local pasted = type(plan.plan) == "table" and type(plan.plan.pasted) == "string" and plan.plan.pasted
        if plan.plan.own and ns.Char().planFrom ~= "file" then
            from = ", made by SecondOpinion"
        elseif pasted and ns.Char().planFrom ~= "file" then
            local day, time = pasted:match("^(%d+%-%d+%-%d+) (%d+:%d+)")
            from = ", pasted " .. (day == date("%Y-%m-%d") and time or pasted)
        elseif type(plan.plan) == "table" and plan.plan ~= ns.Char().pastedPlan then
            from = ", from the plan file"
        end
        if plan.done == #plan.items then items[#items + 1] = { kind = "ownplan", key = "ownplan", next = true } end
        Section(("Your plan (%d of %d done%s)"):format(plan.done, #plan.items, from), items)
    end
    -- New here: how it works comes first, until the first plan arrives,
    -- with SecondOpinion's own plan one press away.
    local hasPlan = okPlan and plan and (#plan.items > 0 or plan.plan.read)
    if #(ns.Char().fights or {}) < 3 or not hasPlan then
        local start = { { kind = "start", key = "start" } }
        if #(ns.Char().fights or {}) >= 3 then start[2] = { kind = "ownplan", key = "ownplan" } end
        Section("Getting started", start)
    end
    Section("Fix first", groups.fix)
    Section("Worth doing", groups.worth)
    Section("Going well", groups.good)
    local fights = {}
    for _, f in ipairs(a.fights) do
        if #fights < 25 and not ns.TinyFight(f) then fights[#fights + 1] = { kind = "fight", fight = f, key = "fight:" .. tostring(f.id) } end
    end
    if #fights > 1 then
        local okSum, info = pcall(FightsSummary, a, fights)
        if okSum and info then
            table.insert(fights, 1, { kind = "char", key = "fights:summary", icon = "Interface\\Icons\\INV_Misc_Spyglass_03",
                title = info.title, desc = "at a glance", status = a.now.dps and (ns.Fmt(a.now.dps) .. "/s") or "", info = info })
        end
    end
    if #fights == 0 then
        -- Say why the list is empty instead of leaving the section out.
        local since = Period() == "checkin" and ns.Char().lastAskTime
        local why = since and ("No fights since your change at " .. since .. ". Fight a few enemies, or pick This session or Last 20 fights at the top.")
            or "No fights in this period yet. Fight a few enemies: each one shows here with its timeline."
        fights[1] = { kind = "char", key = "fights:none", icon = "Interface\\Icons\\INV_Misc_Spyglass_03", title = "No fights yet",
            desc = since and "since your change" or "in this period", status = "",
            info = { title = "No fights yet", saw = why, todo = "SecondOpinion records each fight by itself: you don't press anything." } }
    end
    Section("Your fights (" .. (#fights > 1 and #fights - 1 or (fights[1].kind == "fight" and 1 or 0)) .. ")", fights)
    local chars = CharacterRows(a)
    for _, row in ipairs(chars) do row.key = "char:" .. row.title:match("^[^:]+") end
    Section("Your character", chars)
    list:Set(entries, Fill)

    -- The counts.
    local now, before = a.now, a.before
    local change = ""
    if now.dps and before.dps and before.dps > 0 then
        local pct = ns.Pct(now.dps - before.dps, before.dps)
        change = pct >= 0 and (" (up " .. pct .. "%)") or (" (down " .. -pct .. "%)")
    end
    local chips = {
        { "fights", now.all, L.BLUE },
        { "damage/sec" .. change, now.dps and ns.Fmt(now.dps) or "-", L.GOLD },
        { "idle", now.fights > 0 and (now.idlePct .. "%") or "-", now.idlePct >= 25 and RED or now.idlePct >= 15 and L.GOLD or L.GREEN },
        { "deaths", now.deaths, now.deaths > 0 and RED or L.GREY },
    }
    if a.check then chips[#chips + 1] = { "talent build", a.check.match .. "%", a.check.match >= 80 and L.GREEN or L.GOLD } end
    L.SetStats(window, chips)

    L.Layout(window, 420)
    list.frame:ClearAllPoints()
    list.frame:SetPoint("TOPLEFT", window.body, "TOPLEFT")
    list.frame:SetPoint("BOTTOMRIGHT", window.body, "BOTTOMRIGHT", -(DETAIL_WIDTH + L.GAP), 0)
    details:ClearAllPoints()
    details:SetPoint("TOPRIGHT", window.body, "TOPRIGHT")
    details:SetPoint("BOTTOMRIGHT", window.body, "BOTTOMRIGHT")
    details:SetWidth(DETAIL_WIDTH)

    -- The chosen row stays chosen if it's still there; else the first.
    local found
    for _, item in ipairs(keep) do
        if chosen and item.key == chosen.key then found = item end
    end
    chosen = found or keep[1]
    hovered = nil
    list:Mark(chosen)
    ShowDetails()

    local char = ns.Char()
    local label = Period()
    for _, p in ipairs(ns.PERIODS) do if p.key == label then label = p.label end end
    window.foot.hint:SetText(char.lastAskTime and ("Last change marked: " .. char.lastAskTime .. ". Showing: " .. label .. ".")
        or ("Showing: " .. label .. ". No change marked yet."))
end
-- afterFight: a fight just ended. Its fight doesn't change the snapshot
-- (that follows every 2 minutes), and the list waits a frame so the kill
-- itself stays smooth.
ns.RefreshWindow = function(afterFight)
    if window and window:IsShown() then
        if afterFight and C_Timer then
            C_Timer.After(0, function()
                if window and window:IsShown() then pcall(Refresh, true) end
            end)
        else
            pcall(Refresh, afterFight)
        end
    end
    if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
end

---------------------------------------------------------------------------
-- Ask my AI, and Options
---------------------------------------------------------------------------

local function BuildAsk()
    askCover = L.Cover(window, "Ask your AI")
    local intro = L.Text(askCover, "GameFontHighlight", "LEFT", true)
    intro:SetPoint("TOPLEFT", 16, -44)
    intro:SetPoint("TOPRIGHT", -16, -44)
    askCover.intro = intro
    local box = CreateFrame("Frame", nil, askCover)
    box:SetPoint("TOPLEFT", intro, "BOTTOMLEFT", 0, -10)
    box:SetPoint("BOTTOMRIGHT", -16, 56)
    L.Fill(box, 0, 0, 0, 0.5)
    L.Outline(box, 0.3)
    local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -26, 6)
    askBox = CreateFrame("EditBox", nil, scroll)
    askBox:SetMultiLine(true)
    askBox:SetAutoFocus(false)
    askBox:SetFontObject(ChatFontNormal)
    askBox:SetWidth(L.WIDTH - 90)
    askBox:SetScript("OnEscapePressed", function() askCover:Hide() end)
    askBox:SetScript("OnTextChanged", function(self, user)
        if user then self:SetText(askCover.text or ""); self:HighlightText() end
    end)
    scroll:SetScrollChild(askBox)
    -- The text box is for the mouse: the controller's cursor passes it by
    -- (it would pop up the on-screen keyboard).
    askBox.padSkip = true
    -- Copy: the text is selected for Ctrl+C (on a controller this brings
    -- up the keyboard, so it waits for the press).
    local copy = L.Button(askCover, "Copy", function()
        askBox:SetFocus()
        askBox:HighlightText()
        L.SetNotice(window, "Selected: press Ctrl+C (on the keyboard), then paste it into a chat with your AI.", nil, nil, false)
        C_Timer.After(15, function() L.SetNotice(window, nil) end)
    end, "go", 90, 30)
    copy:SetPoint("BOTTOMLEFT", 16, 14)
    local paste = L.Button(askCover, "Paste my AI's answer", function() ns.OpenPaste() end, nil, 170, 30)
    paste:SetPoint("LEFT", copy, "RIGHT", 10, 0)
    -- Addons can only write files when the UI reloads or the player logs
    -- out. After the reload SecondOpinion says whether it worked. Never in
    -- a fight: the reload would cut it off.
    local save = L.Button(askCover, "Save (reloads)", function()
        if InCombatLockdown and InCombatLockdown() then
            L.SetNotice(window, "Not in a fight: press Save again when it's over.", nil, nil, true)
            return
        end
        SecondOpinionDB.savePending = time and time() or 0
        pcall(ns.TakeSnapshot)
        pcall(ns.WriteReport)
        ns.AskReload("Your report is ready. The game writes it to its file when the screen reloads.", function()
            SecondOpinionDB.savePending = nil
            ns.ShowAsk()
        end)
    end, nil, 140, 30)
    save:SetPoint("LEFT", paste, "RIGHT", 10, 0)
    askCover.save = save
    -- Y presses Copy while this page shows (ahead of Ask my AI underneath).
    if ns.DPad then ns.DPad.Go(copy, 0) end
    -- With SO Bridge on this computer (Bridge.lua): no keyboard needed.
    -- These two take Copy's and Save's place, and Y presses the first.
    local function Bridged(button, ok, why)
        if not ok then L.SetNotice(window, why, nil, nil, true) end
    end
    local bridgeCopy = L.Button(askCover, "Copy for me (reloads)", function()
        -- What to ask goes along: nothing to type in the AI's chat.
        Bridged(nil, ns.BridgeCopy(askCover.text))
    end, "go", 190, 30)
    bridgeCopy:SetPoint("BOTTOMLEFT", 16, 14)
    local bridgeLoad = L.Button(askCover, "Load answer (reloads)", function()
        Bridged(nil, ns.BridgeLoad())
    end, "go", 190, 30)
    bridgeLoad:SetPoint("LEFT", bridgeCopy, "RIGHT", 10, 0)
    -- The keyboard way is always there: one press shows Copy, Save and
    -- Paste instead (until the page opens again).
    local byHand = L.Button(askCover, "By hand", function()
        askCover.byHand = true
        ns.OpenAsk(true)
    end, nil, 80, 30)
    byHand:SetPoint("LEFT", bridgeLoad, "RIGHT", 10, 0)
    if ns.DPad then ns.DPad.Go(bridgeCopy, 0); ns.DPad.Go(bridgeLoad, 1) end
    askCover.bridgeCopy, askCover.bridgeLoad = bridgeCopy, bridgeLoad
    askCover.keyboard = { copy, paste }
    askCover.bridge = { bridgeCopy, bridgeLoad, byHand }
    -- Short or full: phones and free chat tiers can cut a long paste. The
    -- saved file is always the full report (an AI app reads it whole).
    local size = L.Button(askCover, "Short version", function()
        SecondOpinionDB.shortReport = not SecondOpinionDB.shortReport
        ns.OpenAsk(true)
    end, nil, 130, 30)
    size:SetPoint("RIGHT", askCover.done, "LEFT", -10, 0)
    askCover.size = size
    -- The rarer ways (a file for an AI app, SO Bridge) wait behind one
    -- button, so the page leads with Copy and Paste.
    local other = L.Button(askCover, "Other ways", function()
        askCover.other = not askCover.other
        ns.OpenAsk(true)
    end, nil, 110, 30)
    other:SetPoint("RIGHT", size, "LEFT", -10, 0)
    askCover.otherButton = other
end

---------------------------------------------------------------------------
-- Paste your AI's answer (Paste.lua reads it)
---------------------------------------------------------------------------

local function HidePages()
    if askCover then askCover:Hide() end
    if pasteCover then pasteCover:Hide() end
    if help then help:Hide() end
    if options then options:Hide() end
    local results = ns.ResultsCover and ns.ResultsCover()
    if results then results:Hide() end
end

local function BuildPaste()
    pasteCover = L.Cover(window, "Paste your AI's answer")
    local intro = L.Text(pasteCover, "GameFontHighlight", "LEFT", true)
    intro:SetPoint("TOPLEFT", 16, -44)
    intro:SetPoint("TOPRIGHT", -16, -44)
    intro:SetText("Copy your AI's whole answer (it ends with a block that starts SO-PLAN and ends with END), click in the box and paste it with Ctrl+V. Then press |cffffd100Use this plan|r (a whole answer is used by itself). Only that block is read, and nothing in it can run as code.")
    local box = CreateFrame("Frame", nil, pasteCover)
    box:SetPoint("TOPLEFT", intro, "BOTTOMLEFT", 0, -10)
    box:SetPoint("BOTTOMRIGHT", -16, 84)
    L.Fill(box, 0, 0, 0, 0.5)
    L.Outline(box, 0.3)
    local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -26, 6)
    pasteBox = CreateFrame("EditBox", nil, scroll)
    pasteBox:SetMultiLine(true)
    pasteBox:SetAutoFocus(false)
    if pasteBox.SetMaxLetters then pasteBox:SetMaxLetters(0) end
    pasteBox:SetFontObject(ChatFontNormal)
    pasteBox:SetWidth(L.WIDTH - 90)
    pasteBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    scroll:SetScrollChild(pasteBox)
    -- A click anywhere in the box puts the cursor in it.
    box:EnableMouse(true)
    box:SetScript("OnMouseDown", function() pasteBox:SetFocus() end)
    pasteCover.result = L.Text(pasteCover, "GameFontHighlight", "LEFT", true)
    pasteCover.result:SetPoint("BOTTOMLEFT", 16, 50)
    pasteCover.result:SetPoint("RIGHT", -16, 0)
    local function Use()
        local plan, problems, notes = ns.UsePastedAnswer(pasteBox:GetText() or "")
        if not plan then
            pasteCover.result:SetText("|cffff7060" .. table.concat(problems or {}, " ") .. "|r")
            return
        end
        for _, note in ipairs(notes or {}) do ns.Print(note) end
        pasteBox:SetText("")
        pasteCover.result:SetText("")
        pasteCover:Hide()
        chosen = nil
        Refresh()
        ns.OpenResults(window)
        local steps = #(plan.items or {})
        L.SetNotice(window, ("Got it: %d step%s from %s%s. Kept at your next /reload or logout."):format(steps, steps == 1 and "" or "s", tostring(plan.by),
            #(notes or {}) > 0 and (" (" .. #notes .. " note" .. (#notes == 1 and "" or "s") .. " in chat)") or ""), nil, nil, false)
        C_Timer.After(15, function() if window:IsShown() then L.SetNotice(window, nil) end end)
        ns.Print(("plan from %s pasted: %d steps. /so results shows it."):format(tostring(plan.by), steps))
    end
    local use = L.Button(pasteCover, "Use this plan", Use, "go", 140, 30)
    -- A whole answer pasted in is used by itself: one press less. Anything
    -- wrong with it waits for the button, which says what.
    local typed = 0
    pasteBox:SetScript("OnTextChanged", function(self, user)
        if not user then return end
        typed = typed + 1
        local mine = typed
        C_Timer.After(0.4, function()
            if mine ~= typed or not pasteCover:IsShown() then return end
            local text = self:GetText() or ""
            if text:find("SO%-PLAN%s+%d") and text:find("\n[^%w\n]*END%f[%A]") and ns.ParsePlanText(text) then
                self:ClearFocus()
                ns.Try("use the pasted answer", Use)
            end
        end)
    end)
    use:SetPoint("BOTTOMLEFT", 16, 14)
    if ns.DPad then ns.DPad.Go(use, 0) end
    local clear = L.Button(pasteCover, "Clear", function() pasteBox:SetText(""); pasteCover.result:SetText(""); pasteBox:SetFocus() end, nil, 90, 30)
    clear:SetPoint("LEFT", use, "RIGHT", 10, 0)
    -- With SO Bridge: the answer you copied comes in on a reload, no Ctrl+V.
    local load = L.Button(pasteCover, "Load my AI's answer (reloads)", function()
        local ok, why = ns.BridgeLoad(ns.OpenPaste)
        if not ok then pasteCover.result:SetText("|cffff7060" .. tostring(why) .. "|r") end
    end, "go", 210, 30)
    load:SetPoint("LEFT", clear, "RIGHT", 10, 0)
    if ns.DPad then ns.DPad.Go(load, 1) end
    pasteCover.load = load
    -- On a controller without SO Bridge: puts the cursor in the box, which
    -- brings up the on-screen keyboard and its paste key.
    local keys = L.Button(pasteCover, "Open the keyboard", function() pasteBox:SetFocus() end, nil, 150, 30)
    keys:SetPoint("LEFT", clear, "RIGHT", 10, 0)
    pasteCover.keys = keys
end

function ns.OpenPaste()
    if not window then ns.ToggleWindow(true) end
    if not pasteCover then BuildPaste() end
    HidePages()
    pasteCover.result:SetText("")
    local bridged = ns.HasBridge and ns.HasBridge() or false
    local pad = ns.DPad and ns.DPad.PadUI and ns.DPad.PadUI() or false
    pasteCover.load:SetShown(bridged)
    -- With SO Bridge, Y loads the answer; else it's Use this plan.
    pasteCover.load.yRank = -1
    pasteCover.keys:SetShown(pad and not bridged)
    pasteCover:Show()
    if not pad then pasteBox:SetFocus() end
end

local function OpenAsk(reuse)
    if not askCover then BuildAsk() end
    if reuse ~= true then askCover.byHand, askCover.other = nil, nil end
    local a = analysis or ns.Analyze(Period())
    pcall(ns.NoteDay, ns.Char().snapshot, a)
    -- Both versions are built when the page opens; switching between
    -- them reuses what was built.
    if not (reuse == true and askCover.full) then
        local top = ns.FindingsText(a)
        askCover.full = ns.BuildReport(a.fights, top)
        askCover.short = ns.BuildShortReport(a.fights, top)
    end
    local short = SecondOpinionDB.shortReport and true or false
    local text = short and askCover.short or askCover.full
    -- The saved file holds what was asked for, always in full.
    SecondOpinionDB.reportPeriod = Period()
    ns.SaveReportFile(askCover.full, #a.fights)
    -- What to ask goes at the top: nothing to type in the AI's chat.
    text = ns.ASK_PROMPT .. "\n\n" .. text
    askCover.text = text
    askBox:SetText(text)
    askCover.size:SetLabel(short and "Full version" or "Short version")
    local kb = math.max(1, math.floor(#text / 1024 + 0.5))
    local detail = short and (", short: about " .. kb .. " KB, for phones and free chats") or
        ((#a.fights > 15 and ", the newest 15 in detail" or "") .. ", about " .. kb .. " KB")
    local what = ("Your report: %s (%d fight%s%s), your last 30 days, talents, gear and bars. What to ask is at its top."):format(
        (a.label or ""):lower(), #a.fights, #a.fights == 1 and "" or "s", detail)
    if askCover.other then
        askCover.intro:SetText(what .. "\n|cffffd100An AI app that reads files on this computer?|r Press |cffffd100Save (reloads)|r: the screen blinks while the game saves. Then tell it: |cffffffff\"Read "
            .. ns.ReportFilePath() .. "\"|r\n|cffffd100No keyboard (handheld)?|r The free SO Bridge helper copies and pastes for you: see SecondOpinion's GitHub page.")
    else
        askCover.intro:SetText(what .. "\n|cffffd1001.|r Press |cffffd100Copy|r and paste it into any AI chat (ChatGPT, Claude, Gemini...).\n|cffffd1002.|r Copy its whole answer, then press |cffffd100Paste my AI's answer|r.")
    end
    local bridged = ns.HasBridge and ns.HasBridge() and not askCover.byHand
    for _, b in ipairs(askCover.keyboard) do b:SetShown(not bridged) end
    askCover.save:SetShown(not bridged and askCover.other and true or false)
    askCover.otherButton:SetShown(not bridged)
    askCover.otherButton:SetLabel(askCover.other and "Back" or "Other ways")
    for _, b in ipairs(askCover.bridge) do b:SetShown(bridged and true or false) end
    if bridged then
        askCover.intro:SetText(what .. "\n|cffffd1001.|r Press |cffffd100Copy for me|r: the screen blinks and your report is on the clipboard. Paste it into your AI and send.\n|cffffd1002.|r Copy its whole answer with the AI's own copy button.\n|cffffd1003.|r Back here, press |cffffd100Load answer|r.")
        -- Y presses the next thing to do: Load once the report is copied.
        local waiting = ns.BridgeWaiting()
        askCover.bridgeCopy:SetLabel(waiting and "Copy again (reloads)" or "Copy for me (reloads)")
        askCover.bridgeLoad.yRank = waiting and -1 or 1
    end
    HidePages()
    askCover:Show()
    -- On a controller the box isn't focused: it would bring up the keyboard.
    if not (ns.DPad and ns.DPad.PadUI and ns.DPad.PadUI()) then
        askBox:SetFocus()
        askBox:HighlightText()
    end
end
ns.OpenAsk = OpenAsk

-- What to do next, over the Ask page (Bridge.lua, after a reload).
function ns.AskSays(words)
    if not (window and window:IsShown()) then return end
    L.SetNotice(window, words, nil, nil, false)
    L.Layout(window, 420)
    C_Timer.After(30, function() if window:IsShown() then L.SetNotice(window, nil); Refresh() end end)
end

---------------------------------------------------------------------------
-- Help: how SecondOpinion and your AI work together
---------------------------------------------------------------------------

local Y = "|cffffd100"
ns.HELP_TEXT = table.concat({
    Y .. "How SecondOpinion and your AI work together|r",
    "",
    Y .. "1. Play.|r Every fight is recorded by itself: what you pressed and when, what failed, the damage meter and any death. Its own advice shows in the list (Fix first, Worth doing, Going well).",
    "",
    Y .. "No AI?|r Pick Get a plan from SecondOpinion in the list (or type /so plan): up to 5 steps from your own fights, ticked as you play.",
    "",
    Y .. "2. Ask my AI.|r Press Copy, then Ctrl+C, and paste it into any AI chat (ChatGPT, Claude, Gemini...) and send: what to ask is at the top. On a phone or a free chat, press Short version first. An AI app that reads files on your computer? Other ways has Save, to give it the file instead.",
    "",
    Y .. "3. Paste my AI's answer.|r Copy the AI's whole answer, press Paste my AI's answer, click in the box, Ctrl+V, then Use this plan. Its read shows under Results and its steps become your plan, which ticks itself off as you play. Only the block that starts SO-PLAN and ends END is read, as plain text: nothing in it can run as code.",
    "",
    Y .. "4. I changed something.|r Changed a talent, a macro, your opener or your gear? Press it. After 15 fights, Results says whether it helped. Pressed it by mistake? It's Undo for a minute.",
    "",
    "Then start again at 2: your AI sees your last 30 days each time, so it can tell what's working.",
    "",
    Y .. "On a controller|r",
    "{DPAD} moves, {A} presses, {B} goes back. {Y} is Ask my AI, and on each page {Y} presses the green button with the {Y} on it. With the free SO Bridge helper running on your computer or handheld, Copy for me and Load answer do the copying and pasting, no keyboard needed (it's on SecondOpinion's GitHub page). Without it, use the on-screen keyboard, or Save and give an AI app the file.",
    "",
    Y .. "At the top|r",
    "Since my change, This session and Last 20 fights pick which fights the numbers and advice use.",
    "",
    Y .. "Stuck?|r",
    "/so help lists the commands. /so errors shows anything that went wrong, for a bug report. The full manual is on the addon's CurseForge page.",
}, "\n")

local function BuildHelp()
    help = L.Cover(window, "Help")
    local scroll = CreateFrame("ScrollFrame", nil, help, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -46)
    scroll:SetPoint("BOTTOMRIGHT", -36, 56)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(L.WIDTH - 90, 10)
    scroll:SetScrollChild(child)
    local text = L.Text(child, "GameFontHighlight", "LEFT", true)
    text:SetPoint("TOPLEFT")
    text:SetWidth(L.WIDTH - 90)
    text:SetText(ns.PadHints.Fill(ns.HELP_TEXT, 18))
    help:SetScript("OnShow", function()
        text:SetText(ns.PadHints.Fill(ns.HELP_TEXT, 18))   -- the controller in use now
        child:SetHeight((text:GetStringHeight() or 400) + 10)
        scroll:SetVerticalScroll(0)
    end)
    local ask = L.Button(help, "Ask my AI", function() if ns.OpenAsk then ns.OpenAsk() end end, nil, 120, 30)
    ask:SetPoint("BOTTOMLEFT", 16, 14)
end

function ns.OpenHelp()
    if not (window and window:IsShown()) then ns.ToggleWindow(true) end
    if not help then BuildHelp() end
    HidePages()
    help:Show()
end

local function BuildOptions()
    options = L.Cover(window, "Options")
    ticks = {}
    local y = -50
    local function Add(key, tick)
        tick:SetPoint("TOPLEFT", 16, y)
        tick:SetPoint("RIGHT", options, "RIGHT", -16, 0)
        ticks[key] = tick
        y = y - 48
    end
    Add("button", L.Tick(options, "Show the minimap button", "Click: this window. Right-click: Ask my AI. Drag to move it.", function()
        SecondOpinionDB.minimapButton = SecondOpinionDB.minimapButton == false
        ns.UpdateMinimapButton()
        ticks.button:SetTicked(SecondOpinionDB.minimapButton ~= false)
    end))
    Add("after", L.Tick(options, "A line in chat after each fight", "Damage per second against your recent average, idle time and failed presses.", function()
        SecondOpinionDB.afterFight = not SecondOpinionDB.afterFight
        ticks.after:SetTicked(SecondOpinionDB.afterFight)
    end))
    Add("foes", L.Tick(options, "Warn me about enemies that killed me", "When you target one, a line in chat says what killed you and how to handle it.", function()
        SecondOpinionDB.foeWarnings = SecondOpinionDB.foeWarnings == false
        ticks.foes:SetTicked(SecondOpinionDB.foeWarnings ~= false)
    end))
    Add("big", L.Tick(options, "Bigger window", "Everything a size up: easier to read on a handheld.", function()
        SecondOpinionDB.big = not SecondOpinionDB.big
        ticks.big:SetTicked(SecondOpinionDB.big)
        -- Through the layout, so the next refresh keeps it (0.12.1).
        window.wantScale = SecondOpinionDB.big and 1.2 or 1
        L.Layout(window, 420)
    end))
    options:SetScript("OnShow", function()
        ticks.button:SetTicked(SecondOpinionDB.minimapButton ~= false)
        ticks.after:SetTicked(SecondOpinionDB.afterFight)
        ticks.big:SetTicked(SecondOpinionDB.big)
        ticks.foes:SetTicked(SecondOpinionDB.foeWarnings ~= false)
    end)
end

---------------------------------------------------------------------------
-- Building the window
---------------------------------------------------------------------------

local function Create()
    window = L.Window({ name = addonName .. "Window", title = "SecondOpinion", icon = ns.ICON, accent = ACCENT, db = SecondOpinionDB })
    window:SetScript("OnHide", HidePages)
    if ns.CloseWithPadB then ns.CloseWithPadB(window, addonName .. "Window") end
    window.wantScale = SecondOpinionDB.big and 1.2 or 1
    -- B (and Escape's close handler) leaves a page over the window first.
    -- The bar under the window: B says Back while a page is over it.
    window.padHints = function()
        local results = ns.ResultsCover and ns.ResultsCover()
        for _, page in ipairs({ pasteCover or false, askCover or false, help or false, options or false, results or false }) do
            if page and page:IsShown() then return { close = "Back" } end
        end
    end
    window.padBack = function()
        if pasteCover and pasteCover:IsShown() then pasteCover:Hide(); return true end
        if askCover and askCover:IsShown() then askCover:Hide(); return true end
        if help and help:IsShown() then help:Hide(); return true end
        if options and options:IsShown() then options:Hide(); return true end
        local results = ns.ResultsCover and ns.ResultsCover()
        if results and results:IsShown() then results:Hide(); return true end
        return false
    end

    local optionsButton = L.Button(window.head, "Options", function()
        local open = options:IsShown()
        HidePages()
        if not open then options:Show() end
    end, nil, 84, 30)
    optionsButton:SetPoint("RIGHT", window.close, "LEFT", -8, 0)
    local helpButton = L.Button(window.head, "Help", function()
        local open = help and help:IsShown()
        HidePages()
        if not open then ns.OpenHelp() end
    end, nil, 60, 30)
    helpButton:SetPoint("RIGHT", optionsButton, "LEFT", -4, 0)
    local anchor = helpButton
    for index = #ns.PERIODS, 1, -1 do
        local p = ns.PERIODS[index]
        local button = L.Button(window.head, p.label, function()
            SecondOpinionDB.period = p.key
            chosen = nil
            Refresh()
        end, nil, 70, 30)
        button.key = p.key
        button:SetPoint("RIGHT", anchor, "LEFT", index == #ns.PERIODS and -16 or -4, 0)
        anchor = button
        periodButtons[#periodButtons + 1] = button
    end
    -- The name line stops short of the period buttons (cut with "..." if long).
    window.subtitle:SetPoint("RIGHT", anchor, "LEFT", -8, 0)
    window.subtitle:SetJustifyH("LEFT")
    if window.subtitle.SetWordWrap then window.subtitle:SetWordWrap(false) end

    list = L.List(window.body, {
        rowHeight = function() return 40 end,
        onSelect = function(row) Choose(row.item) end,
        onHover = function(row) hovered = row and row.item or nil; ShowDetails() end,
    })
    details = MakeDetails(window.body)
    -- The controller's cursor arriving on a row chooses it.
    local follow = window.SmartNavigationOnSelect
    window.SmartNavigationOnSelect = function(self, button)
        if follow then follow(self, button) end
        local row = button and button.lookRow
        -- Never a second press: that makes a plan or a macro, and the first
        -- row is chosen from the start.
        if row and row.item and not (chosen and chosen.key == row.item.key) then pcall(Choose, row.item) end
    end
    -- It starts on the chosen row (the first), unless a page covers the list.
    window.padFirst = function()
        for _, page in ipairs({ askCover or false, pasteCover or false, help or false, options or false, ns.ResultsCover and ns.ResultsCover() or false }) do
            if page and page:IsShown() then return nil end
        end
        for _, row in ipairs(list.rows) do
            if row:IsShown() and row.item and chosen and row.item.key == chosen.key then return row end
        end
        return list.rows[1]
    end

    askButton = L.Button(window.foot, "Ask my AI", OpenAsk, "go", 130, 34)
    askButton:SetPoint("LEFT", L.PAD, 0)
    if ns.DPad then ns.DPad.Go(askButton) end
    -- Check in: start counting fresh from now. Pressed again within a
    -- minute (it says "Undo check-in" then), it puts the old mark back.
    local undoUntil = 0
    checkButton = L.Button(window.foot, "I changed something", function()
        local now = GetTime and GetTime() or 0
        if now < undoUntil and ns.UndoCheckIn() then
            undoUntil = 0
            checkButton:SetLabel("I changed something")
            L.SetNotice(window, "Undone: Since my change counts from your earlier mark again.", nil, nil, false)
            ns.Print("change mark undone.")
        else
            ns.CheckIn()
            undoUntil = now + 60
            checkButton:SetLabel("Undo")
            L.SetNotice(window, "Marked. Play 15 fights and SecondOpinion will tell you if it helped (a 'Did it help?' row shows in the list).", nil, nil, false)
            ns.Print("change marked: play 15 fights and SecondOpinion will tell you if it helped. Press Undo within a minute to take it back.")
            C_Timer.After(60, function()
                if (GetTime and GetTime() or 0) >= undoUntil then checkButton:SetLabel("I changed something") end
            end)
        end
        SecondOpinionDB.period = "checkin"
        chosen = nil
        Refresh()
        C_Timer.After(12, function() if window:IsShown() then L.SetNotice(window, nil); Refresh() end end)
    end, nil, 130, 34)
    checkButton:SetPoint("LEFT", askButton, "RIGHT", L.GAP, 0)
    if checkButton.HookScript then
        checkButton.padTip = function(self)
            if not GameTooltip then return end
            if not ns.PadHints.Own(self, "ANCHOR_TOP") then return end
            GameTooltip:SetText("I changed something")
            GameTooltip:AddLine("Press it after you change something (talents, gear, how you play). SecondOpinion compares the next 15 fights with the 20 before and tells you if it helped. Since my change then shows only the fights from now on.", 1, 1, 1, true)
            GameTooltip:Show()
        end
        checkButton:HookScript("OnEnter", checkButton.padTip)
        checkButton:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    end
    -- Results: your AI's read beside SecondOpinion's own numbers.
    local resultsButton = L.Button(window.foot, "Results", function()
        HidePages()
        ns.OpenResults(window)
    end, nil, 100, 34)
    resultsButton:SetPoint("LEFT", checkButton, "RIGHT", L.GAP, 0)
    window.resultsButton = resultsButton
    window.foot.hint:SetWidth(260)
    BuildOptions()
end

-- byItself: nobody pressed anything for it, so it takes the controller only
-- once you've let go of the buttons.
function ns.ToggleWindow(show, byItself)
    if not window then Create() end
    if window:IsShown() and show == nil then window:Hide(); return end
    if byItself and not window:IsShown() and ns.DPad and ns.DPad.Wait then ns.DPad.Wait(window, 1) end
    window:Show()
    Refresh()
    C_Timer.After(0, function() if window:IsShown() then pcall(Refresh, true) end end)
end

function ns.ShowAsk(byItself)
    ns.ToggleWindow(true, byItself)
    OpenAsk()
end

function ns.ShowResults(byItself)
    ns.ToggleWindow(true, byItself)
    HidePages()
    ns.OpenResults(window)
end

function ns.WindowShown() return window ~= nil and window:IsShown() end
