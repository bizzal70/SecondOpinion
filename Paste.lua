local addonName, ns = ...

-- Your AI's answer, pasted back into the game (0.9.0).
--
-- The report ends by asking every AI to finish its answer with a short
-- plain-text block (see ns.AnswerFormat in Coach.lua):
--
--   SO-PLAN 1 First-Last
--   by: ChatGPT
--   written: 2026-12-07
--   summary: one line
--   verdict: how they're doing
--   top: the first thing to change | the evidence
--   since: what changed since the last read
--   good: what's going well
--   next: one thing to try next session
--   item: a step | why | talent=Improved Judgement; rank=2
--   END 10
--
-- The player copies the whole answer and pastes it on the "Paste your
-- AI's answer" page. This file finds the block and reads it as data:
-- nothing in it is ever run as code, so an answer can't do anything but
-- fill in the plan. The plan is kept in the character's own saved file
-- (SecondOpinionChar.pastedPlan): no plan addon, no restart.

ns.PLAN_BLOCK_FORMAT = 1

-- A line with chat formatting taken off: bullets, quotes, code fences,
-- bold and backticks around it, and spaces.
local function Clean(line)
    line = line:gsub("\r", "")
    line = line:gsub("^%s+", ""):gsub("%s+$", "")
    line = line:gsub("^#+%s*", "")             -- "## SO-PLAN", "# END"
    line = line:gsub("^[%-%*>]+%s+", "")      -- "- ", "* ", "> "
    line = line:gsub("^%d+[%.%)]%s+", "")     -- "1. item:", "2) item:"
    line = line:gsub("^`+", ""):gsub("`+$", "")
    line = line:gsub("^%*%*(.-)%*%*", "%1")   -- **by:** -> by:
    line = line:gsub("^%s+", ""):gsub("%s+$", "")
    return line
end

local function Trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

-- "a | b | c" in up to three parts.
local function Parts(value)
    local out = {}
    for part in (value .. "|"):gmatch("(.-)|") do out[#out + 1] = Trim(part) end
    while #out > 3 do out[3] = out[3] .. " " .. table.remove(out, 4) end
    return out
end

-- The check of an item: "talent=Improved Judgement; rank=2".
local CHECKS = { level = "number", talent = "string", rank = "number", spell = "string", macro = "string",
    body = "string", slot = "string", itemlevel = "number", experiment = "string", pick = "list" }
local CHECK_KEYS = { itemlevel = "itemLevel", pick = "picks" }
local function ReadCheck(item, text, problems)
    -- A macro's body goes last and can hold semicolons of its own
    -- ("/cast [nostance:2] Defensive Stance; Revenge"): it's the rest of the line.
    local before, body = (";" .. text):match("^(.-);%s*[Bb]ody%s*=%s*(.*)$")
    if body then
        item.body = Trim(body):gsub('^"(.*)"$', "%1"):gsub("\\n", "\n")
        text = before
    end
    for pair in (text .. ";"):gmatch("(.-);") do
        pair = Trim(pair)
        if pair ~= "" then
            local key, value = pair:match("^([%a]+)%s*=%s*(.*)$")
            local kind = key and CHECKS[key:lower()]
            if not kind then
                problems[#problems + 1] = ("A step's check \"%s\" isn't one SecondOpinion knows, so it watches that step for 15 fights instead."):format(pair)
            else
                local field = CHECK_KEYS[key:lower()] or key:lower()
                if kind == "number" then
                    item[field] = tonumber((value:match("%d+")))
                elseif kind == "list" then
                    -- "pick=12345, 67890": the AI's chosen items, best first.
                    item[field] = {}
                    for id in value:gmatch("%d+") do
                        if #item[field] < 5 then item[field][#item[field] + 1] = tonumber(id) end
                    end
                else
                    value = Trim(value):gsub('^"(.*)"$', "%1")
                    -- A macro body's line breaks are written \n.
                    if field == "body" then value = value:gsub("\\n", "\n") end
                    item[field] = value
                end
            end
        end
    end
end

-- Names compared without case, spaces or punctuation.
local function Plain(name) return (tostring(name or ""):lower():gsub("[^%w]", "")) end

-- How many letters apart two short names are (capped at 3).
local function Distance(a, b)
    if math.abs(#a - #b) > 3 then return 4 end
    local previous = {}
    for j = 0, #b do previous[j] = j end
    for i = 1, #a do
        local row = { [0] = i }
        local best = i
        for j = 1, #b do
            local cost = a:sub(i, i) == b:sub(j, j) and 0 or 1
            row[j] = math.min(previous[j] + 1, row[j - 1] + 1, previous[j - 1] + cost)
            if row[j] < best then best = row[j] end
        end
        if best > 3 then return 4 end
        previous = row
    end
    return previous[#b]
end

local function Words(name)
    local out = {}
    for word in tostring(name or ""):lower():gmatch("%w+") do out[#out + 1] = word end
    return out
end

-- A typo, not a different name: "Judgment" is Judgement, but "Seal of
-- Light" isn't "Seal of Might" (one letter apart, a whole other spell).
-- Each changed word keeps its first letter, and short names allow one slip.
local function Typo(name, candidate, d)
    if #Plain(name) < 8 and d > 1 then return false end
    local a, b = Words(name), Words(candidate)
    if #a ~= #b then return d <= 1 end
    for i = 1, #a do
        if a[i] ~= b[i] and a[i]:sub(1, 1) ~= b[i]:sub(1, 1) then return false end
    end
    return true
end

-- The closest of some names to a name: exact (ignoring case and
-- punctuation), else a typo of it (within 2 letters). Returns the name and
-- whether it's exact.
local function Closest(name, names)
    local want, best, bestD = Plain(name), nil, 3
    for _, candidate in ipairs(names) do
        local plain = Plain(candidate)
        if plain == want then return candidate, true end
        local d = Distance(want, plain)
        if d < bestD and Typo(name, candidate, d) then best, bestD = candidate, d end
    end
    return best, false
end

-- The names a plan's checks can use, from what SecondOpinion knows now.
local function KnownNames()
    local snap = ns.Char().snapshot or {}
    local talents = {}
    local okT, read = pcall(ns.ReadTalents)
    for _, t in ipairs(okT and read and read.list or snap.talents or {}) do talents[#talents + 1] = t.name end
    local spells = {}
    for _, s in ipairs(snap.spells or {}) do spells[#spells + 1] = s end
    return talents, spells, ns.SLOT_NAMES or {}
end

-- Names fixed to the game's own spelling, and notes on the ones that can't
-- be found (those steps can't tick themselves). Returns the notes.
function ns.CheckPlanNames(plan)
    local notes = {}
    local talents, spells, slots = KnownNames()
    for _, item in ipairs(plan.items or {}) do
        local function Fix(field, names, what)
            local name = item[field]
            if not name or #names == 0 then return end
            local found, exact = Closest(name, names)
            if found and found ~= name then
                item[field] = found
                if not exact then notes[#notes + 1] = ("Spelling fixed: %s %s is %s."):format(what, name, found) end
            elseif not found then
                notes[#notes + 1] = ("No %s called %s%s: that step won't tick itself until it's there."):format(what, name,
                    what == "spell" and " in your spellbook yet" or "")
            end
        end
        Fix("talent", talents, "talent")
        Fix("spell", spells, "spell")
        Fix("slot", slots, "gear slot")
    end
    return notes
end

-- Reads an answer. Returns the plan (or nil), the problems that stop it,
-- and notes worth knowing.
function ns.ParsePlanText(text)
    local problems, notes = {}, {}
    if type(text) ~= "string" or not text:find("SO%-PLAN") then
        return nil, { "There's no SO-PLAN block in what you pasted. Ask your AI to end its answer with the SO-PLAN block (the report asks for it), then copy the whole answer." }, notes
    end
    -- The game's text box keeps a pasted | as || (its escape for a plain
    -- bar), so "text | why | check" arrives as "text || why || check".
    text = text:gsub("||", "|")
    -- A whole chat can be copied, the report with its empty example block
    -- included: the last block is the answer.
    local from = 1
    for at in ("\n" .. text):gmatch("()\n[^%w\n]*SO%-PLAN%s+%d") do from = at end
    text = text:sub(from)
    if text:find("by: (your name", 1, true) then
        return nil, { "That's your report, not your AI's answer. Send it to your AI, then copy what it writes back." }, notes
    end
    local plan, counted, ended, last
    for raw in (text .. "\n"):gmatch("(.-)\n") do
        local line = Clean(raw)
        if not plan then
            local version, who = line:match("^SO%-PLAN%s+(%d+)%s*(.-)%s*$")
            if version then
                plan = { format = tonumber(version), character = who ~= "" and who or nil, items = {}, read = { top = {} } }
                counted = 0
            end
        elseif line:match("^END%f[%A]") then
            ended = tonumber(line:match("^END%s+(%d+)")) or -1
            break
        elseif line ~= "" and not line:match("^```") then
            counted = counted + 1
            local key, value = line:match("^(%a+)%s*:%s*(.-)$")
            key = key and key:lower()
            if key == "by" or key == "written" or key == "summary" then
                plan[key] = value
                last = function(more) plan[key] = plan[key] .. " " .. more end
            elseif key == "verdict" or key == "since" or key == "good" or key == "next" then
                plan.read[key] = value
                last = function(more) plan.read[key] = plan.read[key] .. " " .. more end
            elseif key == "top" then
                local p = Parts(value)
                local entry = { text = p[1], why = p[2] }
                if #plan.read.top < 3 and entry.text ~= "" then plan.read.top[#plan.read.top + 1] = entry end
                last = function(more) entry.why = Trim((entry.why or "") .. " " .. more) end
            elseif key == "item" then
                local p = Parts(value)
                local item = { text = p[1], why = p[2] }
                if p[3] and p[3] ~= "" then ReadCheck(item, p[3], notes) end
                if item.text ~= "" and #plan.items < 10 then plan.items[#plan.items + 1] = item end
                last = function(more) item.why = Trim((item.why or "") .. " " .. more) end
            elseif last then
                -- A long line the chat wrapped: it belongs to the line above.
                last(line)
            end
        end
    end
    if not plan then
        return nil, { "The SO-PLAN line is there, but not in the right shape. It should read like: SO-PLAN 1 " .. ns.FolderName() }, notes
    end
    if not ended then
        problems[#problems + 1] = "The block has no END line, so part of it may be missing. Copy your AI's whole answer, down to END, and paste it again."
    elseif ended >= 0 and ended ~= counted then
        notes[#notes + 1] = ("Your AI said %d lines, and %d arrived: check nothing's missing."):format(ended, counted)
    end
    if (plan.format or 1) > ns.PLAN_BLOCK_FORMAT then
        notes[#notes + 1] = "This plan was written for a newer SecondOpinion: update it to see everything."
    end
    local me = ns.FolderName()
    -- "Dorian" for Dorian-Stonefield is an AI's slip, not another character
    -- (but Dorian-Millbrook is another one).
    local bare = plan.character and not plan.character:find("[%-%s]")
    if bare and Plain(plan.character) ~= Plain(me) and Plain(plan.character) == Plain(me:match("^[^%-]+")) then
        notes[#notes + 1] = ("Your AI wrote %s: taken as %s."):format(plan.character, me)
    elseif plan.character and Plain(plan.character) ~= Plain(me) then
        problems[#problems + 1] = ("This plan is for %s, and you're playing %s. Paste it on that character, or ask your AI for one for %s."):format(plan.character, me, me)
    end
    plan.character = me
    if #plan.items == 0 and not plan.read.verdict then
        problems[#problems + 1] = "The block has no steps and no read in it. Ask your AI to fill in the SO-PLAN block."
    end
    if #plan.read.top == 0 then plan.read.top = nil end
    if not next(plan.read) then plan.read = nil end
    if #problems > 0 then return nil, problems, notes end
    for _, note in ipairs(ns.CheckPlanNames(plan)) do notes[#notes + 1] = note end
    plan.by = plan.by and plan.by ~= "" and plan.by or "your AI"
    plan.written = plan.written and plan.written ~= "" and plan.written or date("%Y-%m-%d")
    plan.pasted = date("%Y-%m-%d %H:%M")
    return plan, problems, notes
end

-- Uses a pasted answer: the plan shows at once (it's kept at the next
-- /reload or logout). Returns the plan or nil, and the words to show.
function ns.UsePastedAnswer(text)
    local plan, problems, notes = ns.ParsePlanText(text)
    if not plan then return nil, problems, notes end
    local char = ns.Char()
    pcall(ns.ArchivePlan, ns.Plan(), plan)
    char.pastedPlan = plan
    char.planFrom = "paste"
    pcall(ns.MarkPlanStart)
    -- A step's test starts from now.
    pcall(ns.PlanState)
    return plan, problems, notes
end
