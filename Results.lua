local addonName, ns = ...

-- Results: your AI's read next to SecondOpinion's own numbers.
--   left:  the AI's verdict, top 3, since last time, what to try next
--          (from the plan file's `read`, see ns.PLAN_FORMAT)
--   right: your plan's progress, experiment verdicts, the last 30 days as
--          two small charts (damage per second, idle), and the period's counts
-- It opens by itself after a reload or a login when the AI has written
-- something new, and from the Results button any time.

local L = ns.Look
local ACCENT = { 0.44, 0.76, 0.87 }
local RED = { 1, 0.45, 0.4 }
local MOOD = { better = L.GREEN, worse = RED, same = L.GREY }
local DONE = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t "
local TODO = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:14|t "

local cover

local function Hex(c) return ("|cff%02x%02x%02x"):format(c[1] * 255, c[2] * 255, c[3] * 255) end

-- The AI's read, if its plan file has one.
function ns.AIRead()
    local plan = ns.Plan and ns.Plan()
    local read = plan and plan.read
    if type(read) ~= "table" then return nil, plan end
    return read, plan
end

-- What makes the results "new": the plan file's date, author and words.
function ns.ResultsKey()
    local plan = ns.Plan and ns.Plan()
    if not plan then return nil end
    local read = type(plan.read) == "table" and plan.read or {}
    return table.concat({ tostring(plan.written), tostring(plan.by), tostring(plan.summary), tostring(read.verdict), tostring(read.since) }, "|")
end

---------------------------------------------------------------------------
-- A column: text and charts stacked top to bottom, scrolling.
---------------------------------------------------------------------------

local function Column(parent)
    local outer = CreateFrame("Frame", nil, parent)
    if outer.SetClipsChildren then outer:SetClipsChildren(true) end
    L.Fill(outer, 0.085, 0.08, 0.08, 0.95)
    L.Outline(outer, 0.3)
    local scroll = CreateFrame("ScrollFrame", nil, outer)
    scroll:SetPoint("TOPLEFT", 0, -1)
    scroll:SetPoint("BOTTOMRIGHT", 0, 1)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(10, 10)
    scroll:SetScrollChild(content)
    outer.scroll, outer.content = scroll, content
    if outer.EnableMouseWheel then outer:EnableMouseWheel(true) end
    -- The wheel steps a block at a time (set up in Build: it needs ShowFrom).
    outer:SetScript("OnMouseWheel", function(self, delta)
        if self.Step then self.Step(delta) end
    end)
    outer.texts, outer.charts, outer.used = {}, {}, {}
    return outer
end

local function Begin(col, width)
    for _, t in ipairs(col.texts) do t:Hide() end
    for _, c in ipairs(col.charts) do c:Hide() end
    col.nText, col.nChart, col.chain, col.width = 0, 0, {}, width
    col.content:SetWidth(width + 24)
end

local function Put(col, region, gap)
    col.chain[#col.chain + 1] = { region, gap or 4 }
end

local function Text(col, words, font, colour, gap)
    if words == nil or words == "" then return end
    col.nText = col.nText + 1
    local t = col.texts[col.nText]
    if not t then
        t = L.Text(col.content, font, "LEFT", true)
        col.texts[col.nText] = t
    end
    t:SetFontObject(font or "GameFontHighlight")
    t:SetText(words)
    t:SetWidth(col.width)
    local c = colour or { 1, 1, 1 }
    t:SetTextColor(c[1], c[2], c[3])
    t:Show()
    Put(col, t, gap)
    return t
end

local function Head(col, words) return Text(col, words, "GameFontNormal", L.GOLD, 14) end

-- A small bar chart: one bar a day, oldest on the left.
local function Chart(col, values, colour, label, format)
    local n = 0
    for _ in ipairs(values) do n = n + 1 end
    if n == 0 then return end
    col.nChart = col.nChart + 1
    local chart = col.charts[col.nChart]
    if not chart then
        chart = CreateFrame("Frame", nil, col.content)
        chart:SetHeight(54)
        L.Fill(chart, 1, 1, 1, 0.04)
        chart.bars = {}
        chart.high = L.Text(chart, "GameFontDisableSmall", "RIGHT")
        chart.high:SetPoint("TOPRIGHT", -4, -2)
        chart.left = L.Text(chart, "GameFontDisableSmall", "LEFT")
        chart.right = L.Text(chart, "GameFontDisableSmall", "RIGHT")
        col.charts[col.nChart] = chart
    end
    chart:SetWidth(col.width)
    local high = 0
    for _, v in ipairs(values) do if (v.value or 0) > high then high = v.value end end
    local slot = col.width / math.max(n, 1)
    local barWidth = math.max(2, math.min(18, slot - 2))
    for i, v in ipairs(values) do
        local bar = chart.bars[i]
        if not bar then
            bar = chart:CreateTexture(nil, "ARTWORK")
            chart.bars[i] = bar
        end
        bar:SetColorTexture(colour[1], colour[2], colour[3], i == n and 1 or 0.7)
        bar:ClearAllPoints()
        bar:SetPoint("BOTTOMLEFT", (i - 1) * slot + (slot - barWidth) / 2, 0)
        bar:SetSize(barWidth, math.max(1, high > 0 and (v.value or 0) / high * 40 or 1))
        bar:Show()
    end
    for i = n + 1, #chart.bars do chart.bars[i]:Hide() end
    chart.high:SetText(label .. ": up to " .. format(high))
    chart:Show()
    Put(col, chart, 6)
    -- The first and last day under it.
    local first, last = values[1], values[n]
    local ends = Text(col, (first.date or ""):sub(6) .. "   " .. format(first.value or 0)
        .. (n > 1 and ("   ...   " .. (last.date or ""):sub(6) .. "   " .. format(last.value or 0)) or ""), "GameFontDisableSmall", L.GREY, 2)
    return chart, ends
end

local function Finish(col)
    local previous, height = nil, 12
    col.blocks = {}
    for _, link in ipairs(col.chain) do
        local region, gap = link[1], link[2]
        region:ClearAllPoints()
        if previous then region:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -gap); height = height + gap
        else region:SetPoint("TOPLEFT", col.content, "TOPLEFT", 12, -12) end
        local top = height
        height = height + ((region.GetStringHeight and tonumber((region:GetStringHeight()))) or region:GetHeight() or 0)
        col.blocks[#col.blocks + 1] = { region = region, top = top, bottom = height }
        previous = region
    end
    col.content:SetHeight(height + 16)
end

-- Pages of whole blocks: the column starts at a block's top, and a block
-- that doesn't fully fit is hidden (it starts the next page), so no line
-- is ever cut in half at the bottom edge.
local function ShowFrom(col, start)
    local view = tonumber((col.scroll:GetHeight())) or 0
    col.start = start or 0
    col.scroll:SetVerticalScroll(math.max(0, col.start - 8))
    col.more = false
    -- Not laid out yet: show everything rather than nothing.
    if view < 40 then
        for _, b in ipairs(col.blocks or {}) do b.region:SetAlpha(1) end
        return
    end
    local limit = col.start - 8 + view - 6
    local first = true
    for _, b in ipairs(col.blocks or {}) do
        local fits = b.top >= col.start and (b.bottom <= limit or (first and b.top == col.start))
        if b.top >= col.start then first = false end
        b.region:SetAlpha(fits and 1 or 0)
        if b.top >= col.start and not fits then col.more = true end
    end
end

-- The top of the first block after this page, or of the block before it.
local function NextStart(col)
    local view = tonumber((col.scroll:GetHeight())) or 0
    local limit = (col.start or 0) - 8 + view - 6
    for _, b in ipairs(col.blocks or {}) do
        if b.top > (col.start or 0) and b.bottom > limit then return b.top end
    end
end
local function PreviousStart(col)
    local best = 0
    for index, b in ipairs(col.blocks or {}) do
        if b.top < (col.start or 0) and index > 1 then best = b.top end
    end
    return best
end

---------------------------------------------------------------------------
-- What each side shows
---------------------------------------------------------------------------

local function AISide(col)
    local read, plan = ns.AIRead()
    if not plan then
        Text(col, "No read from your AI yet", "GameFontNormalLarge", { 1, 0.92, 0.78 })
        local okS, status = pcall(ns.PlanStatus)
        if okS and status and status.text then Text(col, status.text, "GameFontHighlight", { 1, 0.6, 0.45 }, 8) end
        Text(col, ("1. Press Ask my AI, then Copy, and paste the report into a chat with your AI.\n2. Ask: \"%s\"\n3. Copy its whole answer and press Paste my AI's answer (below). Your AI's read shows here, and its plan in your list."):format(ns.ASK_PROMPT), "GameFontHighlight", nil, 10)
        return
    end
    local by = tostring(plan.by or "your AI")
    Head(col, "Your AI says")
    Text(col, "From " .. by .. ", " .. tostring(plan.written or "?") .. (plan.pasted and " (pasted)" or ""), "GameFontHighlightSmall", L.GREY)
    if not read then
        Text(col, tostring(plan.summary or "Your plan"), "GameFontNormalLarge", { 1, 0.92, 0.78 }, 6)
        Text(col, by .. " wrote you a plan (right) but no read. Ask it to add one next time: the report says how.", "GameFontHighlight", nil, 10)
        return
    end
    Text(col, tostring(read.verdict or plan.summary or ""), "GameFontNormalLarge", { 1, 0.92, 0.78 }, 6)
    if type(read.top) == "table" and #read.top > 0 then
        Head(col, "Fix first")
        for i, entry in ipairs(read.top) do
            if i > 3 then break end
            if type(entry) == "table" then
                Text(col, i .. ". " .. tostring(entry.text or ""), "GameFontNormal", { 1, 1, 1 }, 8)
                Text(col, entry.why and tostring(entry.why) or nil, "GameFontHighlightSmall", { 0.8, 0.8, 0.8 }, 2)
            else
                Text(col, i .. ". " .. tostring(entry), "GameFontNormal", { 1, 1, 1 }, 8)
            end
        end
    end
    if read.since then
        Head(col, "Since last time")
        Text(col, tostring(read.since))
    end
    if read.good then
        Head(col, "Going well, says your AI")
        Text(col, tostring(read.good), nil, L.GREEN)
    end
    if read.next then
        Head(col, "Try next session")
        Text(col, tostring(read.next), "GameFontNormal", ACCENT)
    end
end

local function NumbersSide(col)
    Head(col, "SecondOpinion measured")
    -- The period's counts.
    local okA, a = pcall(ns.Analyze, SecondOpinionDB.period or "checkin")
    if okA and a and a.now then
        local now = a.now
        Text(col, ("%s: %d fights, %s damage/sec, idle %s, %d deaths"):format(a.label or "", now.all or 0,
            now.dps and ns.Fmt(now.dps) or "-", now.fights > 0 and (now.idlePct .. "%") or "-", now.deaths or 0),
            "GameFontHighlightSmall", L.GREY)
    end
    -- The plan.
    local okPlan, state = pcall(ns.PlanState)
    if okPlan and state and #state.items > 0 then
        Head(col, ("Your plan: %d of %d done"):format(state.done, #state.items))
        for _, entry in ipairs(state.items) do
            Text(col, (entry.done and DONE or TODO) .. entry.item.text, nil, entry.done and L.GREEN or { 1, 1, 1 }, 3)
        end
    end
    -- Experiments.
    local okExp, experiments = pcall(ns.ExperimentGroups)
    if okExp and experiments and #experiments > 0 then
        Head(col, "Did it help?")
        for i = #experiments, math.max(1, #experiments - 3), -1 do
            local x = experiments[i]
            Text(col, ns.GroupLabel(x), "GameFontHighlightSmall", { 1, 1, 1 }, 6)
            if x.e.verdict then
                Text(col, x.e.verdict, "GameFontHighlightSmall", MOOD[x.e.mood] or L.GREY, 1)
            else
                Text(col, ("Waiting: %d of %d fights so far."):format(x.count, ns.EXPERIMENT_FIGHTS), "GameFontHighlightSmall", L.GREY, 1)
            end
        end
    end
    -- The last 30 days.
    local dps, idle = {}, {}
    for _, d in ipairs(ns.Days and ns.Days() or {}) do
        if (d.fights or 0) > 0 then
            dps[#dps + 1] = { date = d.date, value = (d.damageTime or 0) > 0 and d.damage / d.damageTime or 0 }
            idle[#idle + 1] = { date = d.date, value = (d.seconds or 0) > 0 and math.floor(d.idle / d.seconds * 100 + 0.5) or 0 }
        end
    end
    if #dps > 0 then
        Head(col, "Last 30 days (one bar a day you played)")
        Chart(col, dps, L.BLUE, "Damage per second", function(v) return ns.Fmt(v) end)
        Chart(col, idle, RED, "Idle", function(v) return math.floor(v + 0.5) .. "%" end)
        local okT, lines = pcall(ns.TrendLines)
        if okT and type(lines) == "table" and #lines > 0 then
            Text(col, (tostring(lines[1]):gsub("^%- ", "")), "GameFontHighlightSmall", { 0.85, 0.85, 0.85 }, 6)
        end
    end
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------

local function Build(window)
    cover = L.Cover(window, "Results")
    cover.left = Column(cover)
    cover.right = Column(cover)
    -- On a controller the columns don't scroll by themselves: More pages
    -- both down, and back to the top at the end.
    local function Label()
        local more, moved = cover.left.more or cover.right.more, (cover.left.start or 0) > 0 or (cover.right.start or 0) > 0
        cover.more:SetLabel((more or not moved) and "More" or "Back to top")
        cover.more:SetActive(more or moved)
    end
    cover.more = L.Button(cover, "More", function()
        local any = cover.left.more or cover.right.more
        for _, col in ipairs({ cover.left, cover.right }) do
            if not any then ShowFrom(col, 0)
            elseif col.more then ShowFrom(col, NextStart(col) or 0) end
        end
        Label()
    end, nil, 110, 30)
    for _, col in ipairs({ cover.left, cover.right }) do
        col.Step = function(delta)
            if delta < 0 then
                if col.more then ShowFrom(col, NextStart(col) or col.start) end
            else
                ShowFrom(col, PreviousStart(col))
            end
            Label()
        end
    end
    cover.Label = Label
    cover.more:SetPoint("BOTTOMLEFT", 16, 14)
    cover.ask = L.Button(cover, "Ask my AI", function() cover:Hide(); if ns.OpenAsk then ns.OpenAsk() end end, nil, 110, 30)
    cover.ask:SetPoint("LEFT", cover.more, "RIGHT", 10, 0)
    cover.paste = L.Button(cover, "Paste my AI's answer", function() if ns.OpenPaste then ns.OpenPaste() end end, nil, 170, 30)
    cover.paste:SetPoint("LEFT", cover.ask, "RIGHT", 10, 0)
end

function ns.OpenResults(window)
    if not window then return end
    if not cover then Build(window) end
    local width = math.max(200, ((cover:GetWidth() or 0) > 0 and cover:GetWidth() or L.WIDTH) - 16 * 2 - L.GAP)
    local half = math.floor(width / 2)
    for i, col in ipairs({ cover.left, cover.right }) do
        col:ClearAllPoints()
        col:SetPoint("TOPLEFT", 16 + (i - 1) * (half + L.GAP), -44)
        col:SetPoint("BOTTOM", 0, 56)
        col:SetWidth(half)
    end
    Begin(cover.left, half - 24)
    pcall(AISide, cover.left)
    Finish(cover.left)
    Begin(cover.right, half - 24)
    pcall(NumbersSide, cover.right)
    Finish(cover.right)
    cover:Show()
    -- Pages need the columns' real height: once now, and again next frame
    -- in case the layout wasn't settled yet.
    local function Pages()
        ShowFrom(cover.left, 0)
        ShowFrom(cover.right, 0)
        cover.Label()
    end
    Pages()
    if C_Timer then C_Timer.After(0, function() if cover:IsShown() then pcall(Pages) end end) end
    ns.Char().resultsSeen = ns.ResultsKey()
    -- Seen now: the main window's button drops its "(new)".
    if window.resultsButton then window.resultsButton:SetLabel("Results") end
end

function ns.ResultsCover() return cover end

-- After a reload or a login: new results from the AI open by themselves.
function ns.ResultsOnLogin(tries)
    local key = ns.ResultsKey()
    if not key or ns.Char().resultsSeen == key then return end
    tries = tries or 0
    if (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player")) then
        if tries < 20 and C_Timer then C_Timer.After(15, function() pcall(ns.ResultsOnLogin, tries + 1) end) end
        return
    end
    local plan = ns.Plan()
    ns.Print(("new results from %s (%s): /so results shows them again."):format(tostring(plan.by or "your AI"), tostring(plan.written or "?")))
    if ns.ShowResults then ns.ShowResults(true) end
end
