local addonName, ns = ...

-- The talent build check: this character's talents against TalentMate's
-- researched World of Warcraft: Forever leveling builds (Builds.lua, the
-- same data TalentMate uses, kept in step by tools/sync_builds.py).
--
-- If TalentMate is running and you follow one of its builds, that build is
-- the one checked. Otherwise the build closest to what you have spent is
-- found, and how closely you follow it is measured.
--
-- ns.BuildCheck() -> {
--   level, spent, unspent,
--   build (the one checked), chosen (true when picked in TalentMate),
--   match (0-100: how many of your points the build also takes by then),
--   others = { { build, match } } the class's other builds,
--   off = { { name, ranks } } points the build doesn't take,
--   todo = { steps } the build's points you could take now or have skipped,
--   upcoming = { steps } the next ones after that,
--   talentMate = "running" | "installed, not running" | "not installed",
-- } or nil before level 10 or without talent data.

local function Distance(a, b)
    if math.abs(#a - #b) > 2 then return 99 end
    local previous = {}
    for j = 0, #b do previous[j] = j end
    for i = 1, #a do
        local current = { [0] = i }
        for j = 1, #b do
            local cost = a:sub(i, i) == b:sub(j, j) and 0 or 1
            current[j] = math.min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
        end
        previous = current
    end
    return previous[#b]
end

-- The game's talent for a name a build uses: the same name, else the only
-- one a letter or two off (as TalentMate does).
local function FindTalent(talents, name)
    local plain = ns.PlainName(name)
    local found = talents.byName[plain]
    if found then return found end
    if #plain < 6 then return nil end
    local best, count
    for key, entry in pairs(talents.byName) do
        if Distance(plain, key) <= 2 then best, count = entry, (count or 0) + 1 end
    end
    if count == 1 then return best end
end

-- How many of the character's points the build also takes in its first
-- `spent` points, as a share of `spent`.
local function Match(build, talents, spent)
    if spent <= 0 then return 100 end
    local planned = {}
    for index = 1, math.min(spent, #build.points) do
        local point = build.points[index]
        local game = FindTalent(talents, point.talent)
        local key = ns.PlainName(game and game.name or point.talent)
        planned[key] = (planned[key] or 0) + 1
    end
    local matched = 0
    for _, entry in ipairs(talents.list) do
        local key = ns.PlainName(entry.name)
        matched = matched + math.min(entry.rank or 0, planned[key] or 0)
    end
    return math.floor(matched / spent * 100 + 0.5)
end

-- Which of the build's points the character has (TalentMate's Advise):
-- the steps not done, in order, and points spent outside the build.
local function Advise(build, talents, level)
    local given, planned = {}, {}
    local todo, upcoming = {}, {}
    local reached = math.max(0, (level or 0) - 9)   -- points the level allows
    for index, point in ipairs(build.points) do
        local game = FindTalent(talents, point.talent)
        local key = game and ns.PlainName(game.name) or ns.PlainName(point.talent)
        given[key] = (given[key] or 0) + 1
        planned[key] = given[key]
        if (game and game.rank or 0) < given[key] then
            local step = { level = point.level or (index + 9), talent = game and game.name or point.talent,
                tree = point.tree, rank = given[key], max = point.max or (game and game.max), why = point.why }
            if index <= reached then
                todo[#todo + 1] = step
            elseif #upcoming < 3 then
                upcoming[#upcoming + 1] = step
            end
        end
    end
    local off = {}
    for _, entry in ipairs(talents.list) do
        local over = (entry.rank or 0) - (planned[ns.PlainName(entry.name)] or 0)
        if over > 0 then off[#off + 1] = { name = entry.name, ranks = over } end
    end
    return todo, upcoming, off
end

local function TalentMateState()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("TalentMate")
    if loaded then return "running" end
    local exists = C_AddOns and C_AddOns.DoesAddOnExist and C_AddOns.DoesAddOnExist("TalentMate")
    return exists and "installed, not running" or "not installed"
end

function ns.BuildCheck()
    local _, class = UnitClass("player")
    local builds = ns.BUILDS and ns.BUILDS[class]
    local level = UnitLevel("player") or 0
    if not builds or #builds == 0 or level < 10 then return nil end
    local talents = ns.ReadTalents()
    if not talents.source then return nil end
    local result = { level = level, spent = talents.spent or 0, unspent = talents.unspent, talentMate = TalentMateState() }

    -- The build picked in TalentMate (its saved data, per character).
    local chosenID = result.talentMate == "running" and type(TalentMateCharDB) == "table" and TalentMateCharDB.build
    local scored = {}
    for _, build in ipairs(builds) do
        local match = Match(build, talents, result.spent)
        scored[#scored + 1] = { build = build, match = match }
        if build.id == chosenID then result.build, result.match, result.chosen = build, match, true end
    end
    table.sort(scored, function(a, b) return a.match > b.match end)
    if not result.build then result.build, result.match = scored[1].build, scored[1].match end
    result.others = {}
    for _, entry in ipairs(scored) do
        if entry.build ~= result.build then result.others[#result.others + 1] = entry end
    end
    result.todo, result.upcoming, result.off = Advise(result.build, talents, level)
    return result
end

local function StepLine(step)
    return ("level %d: %s rank %d%s%s"):format(step.level, step.talent, step.rank,
        step.max and ("/" .. step.max) or "", step.why and (" (" .. step.why .. ")") or "")
end

-- The report's part, Markdown lines.
function ns.BuildCheckLines(check)
    local lines = {}
    local function Add(text) lines[#lines + 1] = text end
    Add("## Talent build check")
    if not check then
        Add("- No researched build to check against (below level 10, or the talents couldn't be read).")
        return lines
    end
    local b = check.build
    Add(("- %s **%s** (%s). %d%% of the %d points spent so far match it.%s"):format(
        check.chosen and "Following in TalentMate:" or "Closest researched build:",
        b.name, tostring(b.spec), check.match, check.spent,
        check.unspent and check.unspent > 0 and (" " .. check.unspent .. " points unspent.") or ""))
    if b.summary then Add("- About it: " .. b.summary) end
    if b.popularity then Add("- How common: " .. b.popularity) end
    if #check.off > 0 then
        local parts = {}
        for _, o in ipairs(check.off) do parts[#parts + 1] = o.name .. " (" .. o.ranks .. (o.ranks == 1 and " rank" or " ranks") .. ")" end
        Add("- Points this build doesn't take: " .. table.concat(parts, ", "))
    end
    if #check.todo > 0 then
        Add("- The build's points you could have by now but don't (in its order):")
        for i, step in ipairs(check.todo) do
            if i > 6 then Add("  - ... and " .. (#check.todo - 6) .. " more"); break end
            Add("  - " .. StepLine(step))
        end
    end
    if #check.upcoming > 0 then
        local parts = {}
        for _, step in ipairs(check.upcoming) do parts[#parts + 1] = StepLine(step) end
        Add("- Coming next in the build: " .. table.concat(parts, "; "))
    end
    if #check.others > 0 then
        local parts = {}
        for _, o in ipairs(check.others) do parts[#parts + 1] = o.build.name .. " " .. o.match .. "%" end
        Add("- The class's other researched builds and how well your points match them: " .. table.concat(parts, ", "))
    end
    local sources = {}
    for _, s in ipairs(b.sources or {}) do sources[#sources + 1] = s.name end
    if #sources > 0 then Add("- Build sources (Forever community guides, checked " .. tostring(b.checked) .. "): " .. table.concat(sources, "; ")) end
    Add("- TalentMate addon: " .. check.talentMate .. ".")
    return lines
end

-- Tips for "How am I doing?": at most two.
function ns.BuildCheckTips(check)
    local tips = {}
    if not check then return tips end
    local b = check.build
    local first = check.todo[1]
    if check.unspent and check.unspent > 0 and first then
        tips[#tips + 1] = ("Spend your %d talent point%s. Next in the %s build: %s%s."):format(check.unspent,
            check.unspent == 1 and "" or "s", b.name, first.talent, first.why and (" (" .. first.why .. ")") or "")
    elseif check.spent >= 5 and check.match < 60 then
        tips[#tips + 1] = ("Your talents don't follow a researched Forever build: the closest is %s, at %d%%. Points that fit a build make each level count more."):format(b.name, check.match)
    end
    if check.talentMate ~= "running" and (check.match < 80 or (check.unspent or 0) > 0) then
        tips[#tips + 1] = check.talentMate == "installed, not running"
            and "TalentMate is installed but turned off: turn it on in the AddOns list to see your build and the next talent in the game."
            or "TalentMate (free on CurseForge, same author) shows a researched build in the game and tells you which talent to take next, and why."
    end
    return tips
end
