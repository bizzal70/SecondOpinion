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

-- Read once per moment: one report asks for it three times (advice,
-- talents, crafted upgrades), and it reads every talent.
local checked, checkedAt
local BuildCheckNow
function ns.BuildCheck()
    local now = GetTime and GetTime() or 0
    if checkedAt and now - checkedAt < 2 then return checked end
    checked, checkedAt = BuildCheckNow(), now
    return checked
end

function BuildCheckNow()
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

---------------------------------------------------------------------------
-- Crafted upgrades: gear your characters' professions can make that beats
-- what you wear, judged by the stat priority Wowhead's WoW Forever guide
-- gives for your spec. Recipes come from AltGlance, which records each
-- character's known recipes when their profession window is opened.
---------------------------------------------------------------------------

-- Wowhead, WoW Forever stat priority guides (read 2026-12-06), best first.
-- https://www.wowhead.com/forever/guide/classes/<class>/<spec>/stat-priority-pve-<dps|tank|healer>
ns.STAT_PRIORITY = {
    ["DRUID/balance"] = { "Spell Penetration", "Hit Chance until 17%", "Critical Strike Chance", "Haste", "Spell Damage", "Arcane Damage", "Nature Damage", "Intellect", "Spirit", "Stamina" },
    ["DRUID/feral"] = { "Critical Strike Chance", "Hit Chance (8% cap)", "Reduced Dodge/Parry Chance (6.5% cap)", "Haste", "Weapon DPS", "Agility = Strength", "Attack Power", "Intellect", "Spirit", "Stamina" },
    ["DRUID/restoration"] = { "Spell Healing", "Critical Strike Chance", "Spell Haste", "Spirit", "Intellect", "MP5", "Stamina" },
    ["HUNTER/beast-mastery"] = { "Hit Chance until 8%", "Critical Strike Chance", "Haste", "Agility", "Intellect", "(Ranged) Attack Power", "Spirit", "Stamina" },
    ["HUNTER/marksmanship"] = { "Hit Chance until 8%", "Critical Strike Chance", "Haste", "Agility", "Intellect", "(Ranged) Attack Power", "Spirit", "Stamina" },
    ["HUNTER/survival"] = { "Hit Chance", "Critical Strike Chance", "Haste", "Agility", "Intellect", "Strength", "Attack Power", "Spirit", "Stamina" },
    ["MAGE/arcane"] = { "Hit Chance until 17%", "Spell Damage", "Critical Strike Chance", "Haste", "Spell Piercing", "Intellect", "Spirit", "Stamina" },
    ["MAGE/fire"] = { "Hit Chance until 17%", "Spell Damage (+ Fire Damage)", "Critical Strike Chance", "Haste", "Spell Piercing", "Intellect", "Spirit", "Stamina" },
    ["MAGE/frost"] = { "Hit Chance until 11-12%", "Critical Strike Chance", "Spell Damage (+Frost and Arcane Damage)", "Intellect", "Spirit", "Stamina" },
    ["PALADIN/holy"] = { "Healing Power", "Intellect", "Critical Strike", "Spirit" },
    ["PALADIN/protection"] = { "Stamina", "Defense until 440", "Armor", "Agility", "Block Chance", "Spell Power", "Parry", "Dodge", "Strength", "Hit (8%)", "Expertise (6.5%)", "Crit", "Haste", "Intellect" },
    ["PALADIN/retribution"] = { "Hit Chance (1%)", "Expertise (1%)", "Critical Strike (1%)", "Haste (1%)", "Weapon Skill (+1)", "Weapon DPS (+1)", "Strength", "Spell Damage", "Agility", "Intellect", "Attack Power", "Spell Piercing", "Stamina" },
    ["PRIEST/discipline"] = { "Healing Power", "Intellect", "Spirit", "Critical Strike Chance", "Spell Damage", "Stamina" },
    ["PRIEST/shadow"] = { "Hit Chance until 17%", "Spell Critical Strike Chance", "Spell Damage (Shadow Damage)", "Intellect", "Spirit", "Stamina" },
    ["ROGUE/assassination"] = { "Hit Chance until 8%", "Expertise to 6.5%", "Weapon skill to 308", "Hit to 17% (Poison cap)", "Agility", "Critical Strike Chance", "Haste Rating", "Strength", "Attack Power", "Stamina" },
    ["ROGUE/combat"] = { "Hit Chance until 8%", "Expertise to 6.5%", "Weapon skill to 308", "Hit to 17% (Poison cap)", "Agility", "Critical Strike Chance", "Haste Rating", "Strength", "Attack Power", "Stamina" },
    ["ROGUE/subtlety"] = { "Hit Chance until 8%", "Expertise to 6.5%", "Weapon skill to 308", "Hit to 17% (Poison cap)", "Agility", "Critical Strike Chance", "Haste Rating", "Strength", "Attack Power", "Stamina" },
    ["SHAMAN/elemental"] = { "Haste / Cast Speed", "Hit Chance until 17%", "Critical Strike Chance", "Spell Piercing", "Spell Damage", "Nature Damage / Fire Damage", "Intellect", "Spirit", "Strength (only while leveling)", "Stamina" },
    ["SHAMAN/enhancement"] = { "Hit Chance to minimum 8%", "Expertise to 6.5%", "Critical Strike Chance", "Haste", "Intellect", "Strength", "Spell Damage", "Spell Piercing", "Agility", "Attack Power", "Spirit", "Stamina" },
    ["SHAMAN/restoration"] = { "Spell Healing", "Critical Strike Chance", "Haste / Cast Speed", "Intellect", "Spirit", "MP5", "Spell Damage (only while leveling)", "Hit Chance until 17% (only while leveling)", "Spell Piercing (only while leveling)", "Strength (only while leveling)", "Stamina" },
    ["WARLOCK/affliction"] = { "Spell Power / + Shadow Damage", "Crit Chance", "Hit Chance (up to 12% from gear)", "Haste", "Intellect", "Spell Pierce", "Spirit" },
    ["WARLOCK/demonology"] = { "Spell Power / + Fire or Shadow Damage", "Hit Chance (17% from gear)", "Crit Chance", "Haste", "Spell Pierce", "Intellect", "Spirit" },
    ["WARLOCK/destruction"] = { "Spell Power / + Fire Damage", "Hit Chance (up to 12% from gear)", "Crit Chance", "Haste", "Spell Pierce", "Intellect", "Spirit" },
    ["WARRIOR/arms"] = { "Hit Chance until 8%", "Expertise until 6.5%", "Critical Strike Chance", "Strength", "Agility", "Haste", "Hit Chance after 8%" },
    ["WARRIOR/fury"] = { "Weapon Skill until 305", "Hit Chance until 9%", "Expertise", "Critical Strike Chance", "Strength", "Agility", "Stamina" },
    ["WARRIOR/protection"] = { "Stamina", "Defense until 440", "Armor", "Agility", "Parry", "Dodge", "Block Value", "Expertise (6.5%)", "Block Chance", "Attack Power/Strength", "Hit (8%)", "Crit", "Haste" },
}
-- Wowhead has no Holy Priest stat page: Discipline's, the other healer.
ns.STAT_PRIORITY["PRIEST/holy"] = ns.STAT_PRIORITY["PRIEST/discipline"]
local STAT_NOTE = { ["PRIEST/holy"] = "Wowhead has no Holy Priest stat page, so this is its Discipline Priest list" }
local ROLE = { ["DRUID/restoration"] = "healer", ["PALADIN/holy"] = "healer", ["PALADIN/protection"] = "tank",
    ["PRIEST/discipline"] = "healer", ["SHAMAN/restoration"] = "healer", ["WARRIOR/protection"] = "tank" }

-- Talent tree names (lower case) to the guide's spec, per class.
local TREES = {
    DRUID = { balance = "balance", ["feral combat"] = "feral", feral = "feral", restoration = "restoration" },
    HUNTER = { ["beast mastery"] = "beast-mastery", marksmanship = "marksmanship", survival = "survival" },
    MAGE = { arcane = "arcane", fire = "fire", frost = "frost" },
    PALADIN = { holy = "holy", protection = "protection", retribution = "retribution" },
    PRIEST = { discipline = "discipline", holy = "holy", shadow = "shadow" },
    ROGUE = { assassination = "assassination", combat = "combat", subtlety = "subtlety" },
    SHAMAN = { elemental = "elemental", enhancement = "enhancement", restoration = "restoration" },
    WARLOCK = { affliction = "affliction", demonology = "demonology", destruction = "destruction" },
    WARRIOR = { arms = "arms", fury = "fury", protection = "protection" },
}
-- Before any talents: the usual leveling spec.
local DEFAULT_SPEC = { DRUID = "feral", HUNTER = "beast-mastery", MAGE = "frost", PALADIN = "retribution", PRIEST = "shadow",
    ROGUE = "combat", SHAMAN = "enhancement", WARLOCK = "affliction", WARRIOR = "arms" }

-- "PRIEST/shadow" for you: the tree with the most points, else the build
-- you're closest to, else the class's usual leveling spec. And how it was told.
function ns.SpecKey(class, trees, check)
    local names = TREES[class]
    if not names then return nil end
    local best, most = nil, 0
    for tree, points in pairs(type(trees) == "table" and trees or {}) do
        local spec = type(tree) == "string" and names[tree:lower()]
        if spec and (tonumber(points) or 0) > most then best, most = spec, tonumber(points) end
    end
    if best then return class .. "/" .. best, "your talents" end
    local spec = check and check.build and type(check.build.spec) == "string" and names[check.build.spec:lower()]
    if spec then return class .. "/" .. spec, "the build you're closest to" end
    return class .. "/" .. DEFAULT_SPEC[class], "the usual leveling spec (no talents yet)"
end

function ns.StatPageURL(key)
    local class, spec = key:match("^(%u+)/(.+)$")
    if not class then return nil end
    if spec == "holy" and class == "PRIEST" then spec = "discipline" end
    local role = ROLE[class .. "/" .. spec] or "dps"
    return ("https://www.wowhead.com/forever/guide/classes/%s/%s/stat-priority-pve-%s"):format(class:lower(), spec, role)
end

-- What one point of each kind of stat is roughly worth, before the spec's
-- order: a percent of crit is worth far more than a point of Intellect.
local PER_POINT = { hit = 10, crit = 10, haste = 10, expertise = 8, spellpen = 0.5, spell = 1, heal = 0.6, ap = 0.4,
    str = 1, agi = 1, sta = 1, int = 1, spi = 1, armor = 0.02, defense = 1, block = 5, blockvalue = 0.5, parry = 10, dodge = 10,
    mp5 = 2, dps = 3 }
local PHRASES = {   -- the guide's words to a kind, checked in this order
    { "reduced dodge", "expertise" }, { "expertise", "expertise" }, { "weapon skill", nil }, { "weapon dps", "dps" },
    { "crit", "crit" }, { "hit", "hit" }, { "haste", "haste" }, { "cast speed", "haste" },
    { "pierc", "spellpen" }, { "penetration", "spellpen" }, { "heal", "heal" },
    { "spell power", "spell" }, { "spell damage", "spell" }, { "shadow damage", "spell" }, { "fire damage", "spell" },
    { "arcane damage", "spell" }, { "nature damage", "spell" }, { "frost damage", "spell" },
    { "attack power", "ap" }, { "defense", "defense" }, { "armor", "armor" }, { "block value", "blockvalue" },
    { "block", "block" }, { "parry", "parry" }, { "dodge", "dodge" }, { "mp5", "mp5" },
    { "intellect", "int" }, { "spirit", "spi" }, { "stamina", "sta" }, { "strength", "str" }, { "agility", "agi" },
}
-- Specs whose damage comes from their weapon, whether or not the guide
-- names weapon damage.
local PHYSICAL = { HUNTER = true, ROGUE = true, WARRIOR = true, ["DRUID/feral"] = true, ["PALADIN/retribution"] = true,
    ["PALADIN/protection"] = true, ["SHAMAN/enhancement"] = true }

-- Damage of one school ("Frost Damage") only helps the spells of that
-- school: the ones the spec's guide names, else the ones its class casts.
local SCHOOLS = { "holy", "fire", "nature", "frost", "shadow", "arcane" }
local USES = {
    ["DRUID/balance"] = { "arcane", "nature" },
    ["MAGE/arcane"] = { "arcane" }, ["MAGE/fire"] = { "fire" }, ["MAGE/frost"] = { "frost", "arcane" },
    PALADIN = { "holy" }, ["PRIEST/shadow"] = { "shadow" }, PRIEST = { "holy", "shadow" },
    SHAMAN = { "nature", "fire" },
    ["WARLOCK/affliction"] = { "shadow" }, ["WARLOCK/demonology"] = { "fire", "shadow" }, ["WARLOCK/destruction"] = { "fire" },
}
local function School(key)
    -- By the stat's own name, else by the game's words for it.
    for _, text in ipairs({ tostring(key), type(_G[key]) == "string" and _G[key] or "" }) do
        for _, school in ipairs(SCHOOLS) do
            if text:upper():find(school:upper(), 1, true) then return school end
        end
    end
end

-- How much each kind of stat counts for a spec: { kind = weight }, best 1.
function ns.StatWeights(key)
    local list = ns.STAT_PRIORITY[key]
    if not list then return nil end
    local weights, n = {}, #list
    for rank, words in ipairs(list) do
        local lower = words:lower()
        local found = {}
        for _, phrase in ipairs(PHRASES) do
            local at = lower:find(phrase[1], 1, true)
            if at and phrase[2] and not found[phrase[2]] then
                -- "Agility = Strength": both at this rank. "Hit Chance after
                -- 8%" doesn't lower hit already ranked.
                found[phrase[2]] = true
                if not weights[phrase[2]] then weights[phrase[2]] = (n - rank + 1) / n end
                if phrase[2] == "dodge" and lower:find("reduced", 1, true) then weights.dodge = nil end
            end
        end
    end
    local class = key:match("^(%u+)/")
    if (PHYSICAL[class] or PHYSICAL[key]) and not weights.dps then weights.dps = 0.9 end
    -- Strength counts for the Attack Power it gives, so Attack Power does
    -- too (the warrior guides only name Strength).
    if (PHYSICAL[class] or PHYSICAL[key]) and not weights.ap then weights.ap = weights.str end
    weights.sta = weights.sta or 0.1   -- staying alive while leveling
    weights.armor = weights.armor or 0.1
    for _, school in ipairs(USES[key] or USES[class] or {}) do weights[school] = weights.spell end
    return weights
end

-- An item stat's key (ITEM_MOD_..._SHORT and such) to a kind, or nil.
local function Kind(key)
    key = tostring(key):upper()
    if key:find("DAMAGE_PER_SECOND", 1, true) then return "dps" end
    if key == "RESISTANCE0_NAME" then return "armor" end
    if key:find("RESISTANCE", 1, true) then return nil end
    if key:find("CRIT", 1, true) then return "crit" end
    if key:find("HIT", 1, true) then return "hit" end
    if key:find("HASTE", 1, true) then return "haste" end
    if key:find("EXPERTISE", 1, true) then return "expertise" end
    if key:find("PENETRATION", 1, true) then return "spellpen" end
    if key:find("HEALTH", 1, true) then return nil end
    if key:find("HEAL", 1, true) then return "heal" end
    if key:find("SPELL_POWER", 1, true) or key:find("SPELL_DAMAGE", 1, true) or key:find("_DAMAGE_DONE", 1, true) then return School(key) or "spell" end
    if key:find("ATTACK_POWER", 1, true) then return "ap" end
    if key:find("DEFENSE", 1, true) then return "defense" end
    if key:find("BLOCK_VALUE", 1, true) then return "blockvalue" end
    if key:find("BLOCK", 1, true) then return "block" end
    if key:find("PARRY", 1, true) then return "parry" end
    if key:find("DODGE", 1, true) then return "dodge" end
    if key:find("REGEN", 1, true) or key:find("MANA_REGENERATION", 1, true) then return "mp5" end
    if key:find("STRENGTH", 1, true) then return "str" end
    if key:find("AGILITY", 1, true) then return "agi" end
    if key:find("STAMINA", 1, true) then return "sta" end
    if key:find("INTELLECT", 1, true) then return "int" end
    if key:find("SPIRIT", 1, true) then return "spi" end
end

local function Stats(link)
    local get = (C_Item and C_Item.GetItemStats) or GetItemStats
    if type(get) ~= "function" or type(link) ~= "string" then return nil end
    local ok, stats = pcall(get, link)
    return ok and type(stats) == "table" and stats or nil
end

-- An item's worth to the spec: the sum of its stats, each by how much the
-- spec wants that kind.
function ns.GearScore(stats, weights)
    local score = 0
    for key, value in pairs(stats or {}) do
        local kind = Kind(key)
        if kind and weights[kind] then
            local v = tonumber(value) or 0
            if kind == "spell" and weights.heal and not weights.spell and tostring(key):upper():find("SPELL_POWER", 1, true) then
                kind = "heal"
            end
            score = score + v * (PER_POINT[kind] or 1) * (weights[kind] or 0)
        end
    end
    return score
end

local function StatWord(key)
    if key == "RESISTANCE0_NAME" then return "Armor" end
    local game = _G[key]
    if type(game) == "string" and game ~= "" and not game:find("%", 1, true) then return game end
    if key == "ITEM_MOD_DAMAGE_PER_SECOND_SHORT" then return "damage per second" end
    local words = tostring(key):gsub("^ITEM_MOD_", ""):gsub("_SHORT$", ""):gsub("_", " "):lower()
    return (words:gsub("^%l", string.upper))
end

-- What changes, the stats the spec wants most first: "+5 Stamina, +40 Armor".
local function ChangeText(new, worn, weights, most)
    local keys, seen, parts = {}, {}, {}
    for key in pairs(new or {}) do if not seen[key] then seen[key] = true; keys[#keys + 1] = key end end
    for key in pairs(worn or {}) do if not seen[key] then seen[key] = true; keys[#keys + 1] = key end end
    local list = {}
    for _, key in ipairs(keys) do
        local change = (tonumber((new or {})[key]) or 0) - (tonumber((worn or {})[key]) or 0)
        local kind = Kind(key)
        if kind and math.abs(change) >= 0.05 then
            list[#list + 1] = { key = key, change = change, weight = weights[kind] or 0 }
        end
    end
    table.sort(list, function(a, b)
        if a.weight ~= b.weight then return a.weight > b.weight end
        return a.key < b.key
    end)
    for i = 1, math.min(most or 4, #list) do
        local e = list[i]
        local number = e.key:find("DAMAGE_PER_SECOND", 1, true) and ("%.1f"):format(math.abs(e.change)) or tostring(math.floor(math.abs(e.change) + 0.5))
        parts[#parts + 1] = (e.change > 0 and "+" or "-") .. number .. " " .. StatWord(e.key)
    end
    return table.concat(parts, ", ")
end

-- Where a kind of gear is worn (rings and trinkets: the weaker one).
local WORN_SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
    INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
    INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_2HWEAPON = { 16, 17, both = true },
    INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
    INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}
local SLOT_WORDS = { [1] = "Head", [2] = "Neck", [3] = "Shoulder", [5] = "Chest", [6] = "Waist", [7] = "Legs", [8] = "Feet",
    [9] = "Wrist", [10] = "Hands", [11] = "Ring", [12] = "Ring", [13] = "Trinket", [14] = "Trinket", [15] = "Back",
    [16] = "Main hand", [17] = "Off hand", [18] = "Ranged" }

-- Specs built around a shield: a two-hander, or anything else in the off
-- hand, is never an upgrade for them, whatever its stats add up to (seen
-- 2026-12-20: a two-handed sword suggested to a Protection warrior, its
-- Stamina outweighing the shield's Armor).
local SHIELD_SPECS = { ["WARRIOR/protection"] = true, ["PALADIN/protection"] = true }
local NO_SHIELD = { INVTYPE_2HWEAPON = true, INVTYPE_WEAPONOFFHAND = true, INVTYPE_HOLDABLE = true }
function ns.CostsShield(specKey, equipLoc)
    return SHIELD_SPECS[specKey] == true and NO_SHIELD[equipLoc] == true
end

-- Who can wear what (the same rules as AuctionMate's and JunkMate's).
local function Set(list) local set = {} for _, v in ipairs(list) do set[v] = true end return set end
local ARMOR_TYPES = { WARRIOR = { 4, 3 }, PALADIN = { 4, 3 }, HUNTER = { 3, 2 }, SHAMAN = { 3, 2 },
    ROGUE = { 2, 2 }, DRUID = { 2, 2 }, MAGE = { 1, 1 }, PRIEST = { 1, 1 }, WARLOCK = { 1, 1 } }
local SHIELDS = Set({ "WARRIOR", "PALADIN", "SHAMAN" })
local RELICS = { [7] = "PALADIN", [8] = "DRUID", [9] = "SHAMAN" }
local WEAPONS = {
    WARRIOR = Set({ 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 }), PALADIN = Set({ 0, 1, 4, 5, 6, 7, 8 }),
    HUNTER = Set({ 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 }), ROGUE = Set({ 2, 3, 4, 7, 13, 15, 16, 18 }),
    PRIEST = Set({ 4, 10, 15, 19 }), SHAMAN = Set({ 0, 1, 4, 5, 10, 13, 15 }), MAGE = Set({ 7, 10, 15, 19 }),
    WARLOCK = Set({ 7, 10, 15, 19 }), DRUID = Set({ 4, 5, 10, 13, 15 }),
}
function ns.CanWearFrom(classID, sub, equipLoc, minLevel, class)
    local need = math.max(1, tonumber(minLevel) or 1)
    if classID == 4 then
        if equipLoc == "INVTYPE_CLOAK" or not sub or sub == 0 or sub == 5 then return need end
        if sub == 6 then return SHIELDS[class] and need or nil end
        if RELICS[sub] then return RELICS[sub] == class and need or nil end
        if sub >= 1 and sub <= 4 then
            local types = ARMOR_TYPES[class]
            if not types or sub <= types[2] then return need end
            if sub <= types[1] then return math.max(need, 40) end
            return nil
        end
        return need
    elseif classID == 2 then
        local allowed = WEAPONS[class]
        if not allowed or sub == 14 or sub == 20 then return need end
        return allowed[sub] and need or nil
    end
end


-- Gear recipes profession trainers teach, from Wowhead's WoW Forever
-- profession pages (read 2026-12-06): { profession, skill to learn, cost in
-- copper, item made, its name, level to wear, materials }. own: Engineering
-- gear only an engineer can use (goggles, rocket boots, gadgets).
ns.TRAINER_RECIPES = {
    { "Blacksmithing", 15, 50, 2852, "Copper Chain Pants", 4, "Copper Bar x4" },
    { "Blacksmithing", 15, 50, 2844, "Copper Mace", 4, "Copper Bar x6, Weak Flux x1, Linen Cloth x2" },
    { "Blacksmithing", 20, 50, 2845, "Copper Axe", 4, "Copper Bar x6, Weak Flux x1, Linen Cloth x2" },
    { "Blacksmithing", 20, 50, 3469, "Copper Chain Boots", 4, "Copper Bar x8" },
    { "Blacksmithing", 25, 100, 7955, "Copper Claymore", 6, "Copper Bar x10, Weak Flux x2, Rough Grinding Stone x1, Light Leather x1" },
    { "Blacksmithing", 25, 100, 7166, "Copper Dagger", 6, "Copper Bar x6, Weak Flux x1, Rough Grinding Stone x1, Light Leather x1" },
    { "Blacksmithing", 25, 50, 2847, "Copper Shortsword", 4, "Copper Bar x6, Weak Flux x1, Linen Cloth x2" },
    { "Blacksmithing", 30, 100, 2851, "Copper Chain Belt", 6, "Copper Bar x6" },
    { "Blacksmithing", 30, 250, 3488, "Copper Battle Axe", 8, "Copper Bar x12, Weak Flux x2, Malachite x2, Rough Grinding Stone x2, Light Leather x2" },
    { "Blacksmithing", 35, 105, 250620, "Gemmed Copper Boots", 10, "Copper Bar x2, Tigerseye x2, Malachite x2, Light Leather x4" },
    { "Blacksmithing", 35, 100, 3472, "Runed Copper Gauntlets", 7, "Copper Bar x8, Rough Grinding Stone x2" },
    { "Blacksmithing", 35, 105, 250621, "Strange Copper Boots", 10, "Copper Bar x2, Strange Dust x4, Light Leather x2" },
    { "Blacksmithing", 35, 200, 3473, "Runed Copper Pants", 8, "Copper Bar x8, Coarse Thread x3, Rough Grinding Stone x3" },
    { "Blacksmithing", 35, 105, 250482, "Glowing Copper Boots", 10, "Copper Bar x2, Lesser Magic Essence x4, Light Leather x2" },
    { "Blacksmithing", 40, 300, 6214, "Heavy Copper Maul", 11, "Copper Bar x12, Weak Flux x2, Light Leather x2" },
    { "Blacksmithing", 45, 200, 2857, "Runed Copper Belt", 13, "Copper Bar x10" },
    { "Blacksmithing", 45, 500, 3489, "Thick War Axe", 12, "Copper Bar x10, Weak Flux x2, Silver Bar x2, Rough Grinding Stone x2, Light Leather x2" },
    { "Blacksmithing", 65, 500, 2854, "Runed Copper Bracers", 14, "Copper Bar x10, Rough Grinding Stone x3" },
    { "Blacksmithing", 70, 200, 6350, "Rough Bronze Boots", 13, "Bronze Bar x6, Rough Grinding Stone x6" },
    { "Blacksmithing", 70, 500, 3487, "Heavy Copper Broadsword", 14, "Copper Bar x14, Weak Flux x2, Tigerseye x2, Medium Leather x2" },
    { "Blacksmithing", 80, 300, 2865, "Rough Bronze Leggings", 16, "Bronze Bar x6" },
    { "Blacksmithing", 80, 500, 2866, "Rough Bronze Cuirass", 18, "Bronze Bar x7" },
    { "Blacksmithing", 80, 600, 3848, "Big Bronze Knife", 15, "Bronze Bar x6, Weak Flux x4, Rough Grinding Stone x2, Tigerseye x1, Medium Leather x1" },
    { "Blacksmithing", 85, 800, 5540, "Pearl-handled Dagger", 18, "Bronze Bar x6, Strong Flux x1, Small Lustrous Pearl x2, Coarse Grinding Stone x2" },
    { "Blacksmithing", 85, 500, 3480, "Rough Bronze Shoulders", 17, "Bronze Bar x5, Shadowgem x1, Coarse Grinding Stone x1" },
    { "Blacksmithing", 85, 200, 2848, "Bronze Mace", 17, "Bronze Bar x6, Weak Flux x4, Medium Leather x1" },
    { "Blacksmithing", 90, 200, 2849, "Bronze Axe", 18, "Bronze Bar x7, Weak Flux x4, Medium Leather x1" },
    { "Blacksmithing", 95, 500, 2868, "Patterned Bronze Bracers", 20, "Bronze Bar x5, Coarse Grinding Stone x2" },
    { "Blacksmithing", 95, 200, 2850, "Bronze Shortsword", 19, "Bronze Bar x5, Weak Flux x4, Medium Leather x2" },
    { "Blacksmithing", 100, 250, 7956, "Bronze Warhammer", 20, "Bronze Bar x8, Strong Flux x1, Medium Leather x1" },
    { "Blacksmithing", 105, 500, 3482, "Silvered Bronze Boots", 21, "Bronze Bar x6, Silver Bar x1, Coarse Grinding Stone x2" },
    { "Blacksmithing", 105, 1000, 3491, "Heavy Bronze Mace", 20, "Bronze Bar x8, Strong Flux x1, Moss Agate x1, Shadowgem x1, Coarse Grinding Stone x2, Medium Leather x2" },
    { "Blacksmithing", 105, 500, 7957, "Bronze Greatsword", 21, "Bronze Bar x12, Strong Flux x2, Medium Leather x2" },
    { "Blacksmithing", 110, 1000, 3483, "Silvered Bronze Gauntlets", 22, "Bronze Bar x8, Silver Bar x1, Coarse Grinding Stone x2" },
    { "Blacksmithing", 110, 500, 7958, "Bronze Battle Axe", 22, "Bronze Bar x14, Strong Flux x1, Medium Leather x2" },
    { "Blacksmithing", 120, 1000, 2870, "Shining Silver Breastplate", 24, "Bronze Bar x20, Moss Agate x2, Lesser Moonstone x2, Iridescent Pearl x2, Silver Bar x4" },
    { "Blacksmithing", 130, 5000, 3842, "Green Iron Leggings", 26, "Iron Bar x8, Heavy Grinding Stone x1, Green Dye x1" },
    { "Blacksmithing", 140, 1000, 3835, "Green Iron Bracers", 28, "Iron Bar x6, Green Dye x1" },
    { "Blacksmithing", 145, 1250, 3836, "Green Iron Helm", 29, "Iron Bar x12, Citrine x1, Green Dye x1" },
    { "Blacksmithing", 150, 4250, 250560, "Justicar's Belt", 30, "Iron Bar x6, Heavy Grinding Stone x2, Globe of Water x2" },
    { "Blacksmithing", 150, 4250, 250556, "Officer's Belt", 30, "Iron Bar x6, Heavy Grinding Stone x2, Jade x2" },
    { "Blacksmithing", 150, 4250, 250558, "Warder's Belt", 30, "Iron Bar x6, Heavy Grinding Stone x2, Black Pearl x2" },
    { "Blacksmithing", 150, 4250, 250557, "Sentinel's Belt", 30, "Iron Bar x6, Heavy Grinding Stone x2, Purple Lotus x2" },
    { "Blacksmithing", 150, 4250, 250559, "Prefect's Belt", 30, "Iron Bar x6, Heavy Grinding Stone x2, Golden Pearl x2" },
    { "Blacksmithing", 155, 7500, 3844, "Green Iron Hauberk", 31, "Iron Bar x20, Heavy Grinding Stone x4, Jade x2, Moss Agate x2, Green Leather Armor x1" },
    { "Blacksmithing", 155, 7500, 12259, "Glinting Steel Dagger", 31, "Steel Bar x10, Strong Flux x2, Moss Agate x1, Elemental Earth x1, Heavy Leather x1" },
    { "Blacksmithing", 160, 1000, 6040, "Golden Scale Bracers", 32, "Steel Bar x5, Heavy Grinding Stone x2" },
    { "Blacksmithing", 175, 2500, 7963, "Steel Breastplate", 35, "Steel Bar x16, Heavy Grinding Stone x3" },
    { "Blacksmithing", 180, 5000, 7919, "Heavy Mithril Gauntlet", 40, "Mithril Bar x6, Mageweave Cloth x4" },
    { "Blacksmithing", 180, 5000, 7918, "Heavy Mithril Shoulder", 40, "Mithril Bar x8, Heavy Leather x6" },
    { "Blacksmithing", 185, 5000, 7920, "Mithril Plate Pants", 40, "Mithril Bar x12" },
    { "Blacksmithing", 185, 10000, 7941, "Heavy Mithril Axe", 37, "Mithril Bar x12, Citrine x2, Solid Grinding Stone x1, Heavy Leather x4" },
    { "Blacksmithing", 190, 5000, 7922, "Steel Plate Helm", 40, "Steel Bar x14, Solid Grinding Stone x1" },
    { "Blacksmithing", 200, 10000, 7938, "Truesilver Gauntlets", 40, "Mithril Bar x10, Truesilver Bar x8, Aquamarine x3, Citrine x3, Guardian Gloves x1, Solid Grinding Stone x2" },
    { "Blacksmithing", 205, 15000, 7930, "Heavy Mithril Breastplate", 41, "Mithril Bar x16" },
    { "Blacksmithing", 205, 15000, 7931, "Mithril Coif", 41, "Mithril Bar x10, Mageweave Cloth x6" },
    { "Blacksmithing", 205, 15000, 7945, "Big Black Mace", 41, "Mithril Bar x16, Black Pearl x1, Shadowgem x4, Solid Grinding Stone x1, Thick Leather x2" },
    { "Blacksmithing", 210, 20000, 7933, "Heavy Mithril Boots", 42, "Mithril Bar x14, Thick Leather x4" },
    { "Blacksmithing", 210, 15000, 7954, "The Shatterer", 42, "Mithril Bar x24, Core of Earth x4, Truesilver Bar x6, Citrine x5, Jade x5, Solid Grinding Stone x4, Thick Leather x4" },
    { "Blacksmithing", 220, 15000, 7961, "Phantom Blade", 44, "Mithril Bar x28, Breath of Wind x6, Truesilver Bar x8, Lesser Invisibility Potion x2, Aquamarine x6, Solid Grinding Stone x4, Thick Leather x2" },
    { "Blacksmithing", 220, 10000, 7939, "Truesilver Breastplate", 44, "Mithril Bar x12, Truesilver Bar x24, Star Ruby x4, Black Pearl x4, Solid Grinding Stone x2" },
    { "Blacksmithing", 225, 15000, 7959, "Blight", 45, "Mithril Bar x28, Ichor of Undeath x10, Truesilver Bar x10, Solid Grinding Stone x6, Thick Leather x6" },
    { "Blacksmithing", 235, 15000, 7960, "Truesilver Champion", 47, "Mithril Bar x30, Truesilver Bar x16, Star Ruby x6, Breath of Wind x4, Solid Grinding Stone x8, Thick Leather x6" },
    { "Leatherworking", 15, 50, 2303, "Handstitched Leather Pants", 5, "Light Leather x4, Coarse Thread x1" },
    { "Leatherworking", 25, 78, 4237, "Handstitched Leather Belt", 5, "Light Leather x6, Coarse Thread x1" },
    { "Leatherworking", 35, 500, 252424, "Black Whelp Slippers", 10, "Light Leather x12, Cured Light Hide x2, Black Whelp Scale x2" },
    { "Leatherworking", 35, 526, 252425, "Dark Leather Boots", 10, "Light Leather x24, Cured Light Hide x2, Gray Dye x1" },
    { "Leatherworking", 35, 526, 252426, "Murloc Scale Shoes", 10, "Light Leather x12, Cured Light Hide x2, Slimy Murloc Scale x4" },
    { "Leatherworking", 35, 500, 252427, "Moonglow Boots", 10, "Light Leather x12, Cured Light Hide x2, Small Lustrous Pearl x1" },
    { "Leatherworking", 35, 100, 2300, "Embossed Leather Vest", 7, "Light Leather x8, Coarse Thread x4" },
    { "Leatherworking", 40, 150, 4239, "Embossed Leather Gloves", 8, "Light Leather x3, Coarse Thread x2" },
    { "Leatherworking", 40, 100, 2310, "Embossed Leather Cloak", 8, "Light Leather x5, Coarse Thread x2" },
    { "Leatherworking", 45, 150, 7281, "Light Leather Bracers", 9, "Light Leather x6, Coarse Thread x4" },
    { "Leatherworking", 50, 200, 4242, "Embossed Leather Pants", 10, "Cured Light Hide x1, Light Leather x6, Coarse Thread x2" },
    { "Leatherworking", 50, 100, 2309, "Embossed Leather Boots", 10, "Light Leather x8, Coarse Thread x5" },
    { "Leatherworking", 50, 250, 2308, "Fine Leather Cloak", 10, "Light Leather x10, Fine Thread x2" },
    { "Leatherworking", 55, 300, 4246, "Fine Leather Belt", 11, "Light Leather x6, Coarse Thread x2" },
    { "Leatherworking", 60, 350, 4243, "Fine Leather Tunic", 12, "Cured Light Hide x3, Light Leather x6, Coarse Thread x4" },
    { "Leatherworking", 70, 400, 7282, "Light Leather Pants", 14, "Light Leather x10, Cured Light Hide x1, Fine Thread x1" },
    { "Leatherworking", 75, 350, 2315, "Gray Leather Boots", 15, "Medium Leather x4, Fine Thread x2, Gray Dye x1" },
    { "Leatherworking", 85, 350, 2316, "Dark Leather Cloak", 17, "Medium Leather x8, Fine Thread x1, Gray Dye x1" },
    { "Leatherworking", 90, 400, 5961, "Dark Leather Pants", 18, "Medium Leather x12, Gray Dye x1, Fine Thread x1" },
    { "Leatherworking", 95, 500, 7285, "Nimble Leather Gloves", 19, "Elixir of Minor Agility x1, Medium Leather x6, Fine Thread x1" },
    { "Leatherworking", 95, 450, 2314, "Toughened Leather Armor", 19, "Medium Leather x10, Cured Light Hide x2, Fine Thread x2" },
    { "Leatherworking", 100, 400, 4249, "Dark Leather Belt", 20, "Fine Leather Belt x1, Cured Medium Hide x1, Fine Thread x2, Gray Dye x1" },
    { "Leatherworking", 100, 500, 7348, "Fletcher's Gloves", 20, "Medium Leather x8, Long Tail Feather x4, Fine Thread x2" },
    { "Leatherworking", 105, 500, 4251, "Hillman's Shoulders", 21, "Cured Medium Hide x1, Medium Leather x4, Fine Thread x1" },
    { "Leatherworking", 110, 500, 4253, "Toughened Leather Gloves", 22, "Medium Leather x4, Cured Medium Hide x2, Elixir of Lesser Defense x2, Spider's Silk x2, Fine Thread x2" },
    { "Leatherworking", 120, 500, 4247, "Hillman's Leather Gloves", 24, "Medium Leather x14, Fine Thread x4" },
    { "Leatherworking", 125, 600, 3719, "Hillman's Cloak", 25, "Heavy Leather x5, Fine Thread x2" },
    { "Leatherworking", 135, 1000, 4257, "Green Leather Belt", 27, "Cured Heavy Hide x1, Heavy Leather x5, Fine Thread x1, Green Dye x1, Iron Buckle x1" },
    { "Leatherworking", 135, 1000, 5962, "Guardian Pants", 27, "Heavy Leather x12, Bolt of Silk Cloth x2, Fine Thread x2" },
    { "Leatherworking", 150, 1200, 5964, "Barbaric Shoulders", 30, "Heavy Leather x8, Cured Heavy Hide x1, Fine Thread x2" },
    { "Leatherworking", 150, 1500, 7374, "Dusky Leather Armor", 30, "Heavy Leather x10, Shadow Oil x1, Fine Thread x2" },
    { "Leatherworking", 150, 2000, 252521, "Stalker's Leather Belt", 30, "Heavy Leather x8, Cured Medium Hide x2, Elemental Air x1" },
    { "Leatherworking", 150, 2000, 252459, "Prowler's Leather Belt", 30, "Heavy Leather x8, Cured Medium Hide x2, Jade x1" },
    { "Leatherworking", 150, 2000, 252520, "Skulker's Leather Belt", 30, "Heavy Leather x8, Cured Medium Hide x2, Spider's Silk x1" },
    { "Leatherworking", 150, 2000, 252523, "Mender's Leather Belt", 30, "Heavy Leather x8, Cured Medium Hide x2, Iridescent Pearl x1" },
    { "Leatherworking", 150, 2000, 252460, "Warden's Leather Belt", 30, "Heavy Leather x8, Cured Medium Hide x2, Elemental Earth x1" },
    { "Leatherworking", 150, 2000, 252461, "Skirmisher's Leather Belt", 30, "Heavy Leather x8, Cured Medium Hide x2, Citrine x1" },
    { "Leatherworking", 150, 2000, 252522, "Skycaller's Leather Belt", 30, "Heavy Leather x8, Cured Medium Hide x2, Elemental Water x1" },
    { "Leatherworking", 155, 2000, 7377, "Frost Leather Cloak", 31, "Heavy Leather x6, Elemental Earth x2, Elemental Water x2, Fine Thread x2" },
    { "Leatherworking", 155, 1200, 4259, "Green Leather Bracers", 31, "Cured Heavy Hide x2, Heavy Leather x6, Green Dye x1, Fine Thread x1" },
    { "Leatherworking", 160, 2000, 7378, "Dusky Bracers", 32, "Heavy Leather x16, Black Dye x1, Silken Thread x2" },
    { "Leatherworking", 165, 2400, 5966, "Guardian Gloves", 33, "Heavy Leather x4, Cured Heavy Hide x1, Silken Thread x1" },
    { "Leatherworking", 165, 2000, 5739, "Barbaric Harness", 33, "Heavy Leather x14, Fine Thread x2, Iron Buckle x1" },
    { "Leatherworking", 170, 2500, 7387, "Dusky Belt", 34, "Heavy Leather x10, Bolt of Silk Cloth x2, Black Dye x2, Iron Buckle x1" },
    { "Leatherworking", 180, 3000, 8176, "Nightscape Headband", 36, "Thick Leather x5, Silken Thread x2" },
    { "Leatherworking", 180, 3000, 8175, "Nightscape Tunic", 36, "Thick Leather x7, Silken Thread x2" },
    { "Leatherworking", 185, 3000, 8189, "Turtle Scale Breastplate", 37, "Thick Leather x6, Turtle Scale x12, Heavy Silken Thread x1" },
    { "Leatherworking", 185, 3500, 8198, "Turtle Scale Bracers", 37, "Thick Leather x8, Turtle Scale x12, Heavy Silken Thread x1" },
    { "Leatherworking", 200, 10000, 8345, "Wolfshead Helm", 40, "Thick Leather x18, Thick Wolfhide x2, Wicked Claw x8, Heavy Silken Thread x4, Cured Thick Hide x2" },
    { "Leatherworking", 205, 4000, 8193, "Nightscape Pants", 41, "Thick Leather x14, Silken Thread x4" },
    { "Leatherworking", 205, 4000, 8191, "Turtle Scale Helm", 41, "Thick Leather x14, Turtle Scale x24, Heavy Silken Thread x1" },
    { "Leatherworking", 205, 10000, 8346, "Gauntlets of the Sea", 41, "Thick Leather x20, Globe of Water x8, Core of Earth x2, Cured Thick Hide x1, Heavy Silken Thread x4" },
    { "Leatherworking", 210, 4500, 8197, "Nightscape Boots", 42, "Thick Leather x16, Heavy Silken Thread x2" },
    { "Leatherworking", 210, 4500, 8185, "Turtle Scale Leggings", 42, "Thick Leather x14, Turtle Scale x28, Heavy Silken Thread x1" },
    { "Leatherworking", 225, 10000, 8347, "Dragonscale Gauntlets", 40, "Thick Leather x24, Worn Dragonscale x12, Heavy Silken Thread x4, Cured Thick Hide x2" },
    { "Leatherworking", 225, 10000, 8348, "Helm of Fire", 45, "Thick Leather x40, Heart of Fire x8, Core of Earth x4, Cured Thick Hide x2, Heavy Silken Thread x4" },
    { "Leatherworking", 225, 10000, 8349, "Feathered Breastplate", 45, "Thick Leather x40, Jet Black Feather x40, Black Pearl x2, Cured Thick Hide x4, Heavy Silken Thread x4" },
    { "Leatherworking", 230, 10000, 8367, "Dragonscale Breastplate", 46, "Thick Leather x40, Worn Dragonscale x30, Heavy Silken Thread x4, Cured Thick Hide x4" },
    { "Leatherworking", 255, 30000, 20296, "Green Dragonscale Gauntlets", 51, "Rugged Leather x20, Green Dragonscale x30, Cured Rugged Hide x1, Rune Thread x2" },
    { "Leatherworking", 290, 50000, 20295, "Blue Dragonscale Leggings", 55, "Rugged Leather x28, Blue Dragonscale x36, Cured Rugged Hide x2, Rune Thread x2" },
    { "Tailoring", 10, 50, 2568, "Brown Linen Vest", 3, "Bolt of Linen Cloth x1, Coarse Thread x1" },
    { "Tailoring", 15, 50, 7026, "Linen Belt", 4, "Bolt of Linen Cloth x1, Coarse Thread x1" },
    { "Tailoring", 20, 50, 10046, "Simple Linen Boots", 4, "Bolt of Linen Cloth x2, Light Leather x1, Coarse Thread x1" },
    { "Tailoring", 25, 100, 4307, "Heavy Linen Gloves", 5, "Bolt of Linen Cloth x2, Coarse Thread x1" },
    { "Tailoring", 25, 50, 4343, "Brown Linen Pants", 5, "Bolt of Linen Cloth x2, Coarse Thread x1" },
    { "Tailoring", 25, 50, 6238, "Brown Linen Robe", 5, "Bolt of Linen Cloth x3, Coarse Thread x1" },
    { "Tailoring", 25, 50, 6786, "Simple Dress", 0, "Bolt of Linen Cloth x2, Coarse Thread x1, Blue Dye x1, Bleach x1" },
    { "Tailoring", 25, 50, 6241, "White Linen Robe", 5, "Bolt of Linen Cloth x3, Coarse Thread x1, Bleach x1" },
    { "Tailoring", 35, 200, 2580, "Reinforced Linen Cape", 7, "Bolt of Linen Cloth x2, Coarse Thread x3" },
    { "Tailoring", 35, 526, 253885, "Novice Arcanist's Sash", 10, "Bolt of Linen Cloth x8, Fine Thread x2, Minor Mana Potion x2" },
    { "Tailoring", 35, 526, 253887, "Novice Ardent's Sash", 10, "Bolt of Linen Cloth x12, Fine Thread x2, Minor Healing Potion x2" },
    { "Tailoring", 35, 200, 4308, "Green Linen Bracers", 7, "Bolt of Linen Cloth x3, Coarse Thread x2, Green Dye x1" },
    { "Tailoring", 40, 300, 2578, "Barbaric Linen Vest", 9, "Bolt of Linen Cloth x4, Light Leather x1, Fine Thread x1" },
    { "Tailoring", 40, 200, 2569, "Linen Boots", 8, "Bolt of Linen Cloth x3, Coarse Thread x1, Light Leather x1" },
    { "Tailoring", 45, 300, 4309, "Handstitched Linen Britches", 9, "Bolt of Linen Cloth x4, Fine Thread x2" },
    { "Tailoring", 50, 300, 10047, "Simple Kilt", 10, "Bolt of Linen Cloth x4, Fine Thread x1" },
    { "Tailoring", 55, 250, 2584, "Woolen Cape", 11, "Bolt of Woolen Cloth x1, Fine Thread x1" },
    { "Tailoring", 55, 300, 4312, "Soft-soled Linen Boots", 11, "Bolt of Linen Cloth x5, Light Leather x2, Fine Thread x1" },
    { "Tailoring", 60, 300, 2582, "Green Woolen Vest", 12, "Bolt of Woolen Cloth x2, Fine Thread x2, Green Dye x1" },
    { "Tailoring", 60, 400, 4310, "Heavy Woolen Gloves", 12, "Bolt of Woolen Cloth x3, Fine Thread x1" },
    { "Tailoring", 70, 400, 5542, "Pearl-clasped Cloak", 14, "Bolt of Woolen Cloth x3, Fine Thread x2, Small Lustrous Pearl x1" },
    { "Tailoring", 70, 300, 2583, "Woolen Boots", 14, "Bolt of Woolen Cloth x4, Fine Thread x2, Light Leather x2" },
    { "Tailoring", 85, 500, 4314, "Double-Stitched Woolen Shoulders", 17, "Bolt of Woolen Cloth x3, Fine Thread x2" },
    { "Tailoring", 85, 250, 6787, "White Woolen Dress", 17, "Bolt of Woolen Cloth x3, Bleach x4, Fine Thread x1" },
    { "Tailoring", 85, 500, 4316, "Heavy Woolen Pants", 17, "Bolt of Woolen Cloth x5, Fine Thread x4" },
    { "Tailoring", 100, 750, 4320, "Spidersilk Boots", 20, "Bolt of Silk Cloth x2, Medium Leather x4, Spider's Silk x4, Iridescent Pearl x1" },
    { "Tailoring", 105, 750, 4318, "Gloves of Meditation", 21, "Bolt of Woolen Cloth x4, Fine Thread x3, Elixir of Wisdom x1" },
    { "Tailoring", 110, 1000, 5766, "Lesser Wizard's Robe", 22, "Bolt of Silk Cloth x2, Fine Thread x2, Spider's Silk x2" },
    { "Tailoring", 115, 600, 7046, "Azure Silk Pants", 23, "Bolt of Silk Cloth x4, Blue Dye x2, Fine Thread x3" },
    { "Tailoring", 120, 600, 7048, "Azure Silk Hood", 24, "Bolt of Silk Cloth x2, Blue Dye x2, Fine Thread x1" },
    { "Tailoring", 125, 750, 7050, "Silk Headband", 27, "Bolt of Silk Cloth x3, Fine Thread x2" },
    { "Tailoring", 125, 750, 4324, "Azure Silk Vest", 25, "Bolt of Silk Cloth x5, Blue Dye x4" },
    { "Tailoring", 135, 900, 7051, "Earthen Vest", 29, "Bolt of Silk Cloth x3, Elemental Earth x1, Fine Thread x2" },
    { "Tailoring", 140, 1000, 7052, "Azure Silk Belt", 30, "Bolt of Silk Cloth x4, Elemental Water x1, Blue Dye x2, Fine Thread x2, Iron Buckle x1" },
    { "Tailoring", 140, 1000, 7055, "Crimson Silk Belt", 30, "Bolt of Silk Cloth x4, Iron Buckle x1, Red Dye x2, Silken Thread x1" },
    { "Tailoring", 145, 1000, 7057, "Green Silken Shoulders", 31, "Bolt of Silk Cloth x5, Silken Thread x2" },
    { "Tailoring", 150, 2500, 7058, "Crimson Silk Vest", 32, "Bolt of Silk Cloth x4, Red Dye x2, Fine Thread x2" },
    { "Tailoring", 150, 1450, 254007, "Black Slippers", 30, "Bolt of Mageweave x8, Heavy Silken Thread x4, Magenta Dye x2, Cerulean Dye x2, Black Pearl x2" },
    { "Tailoring", 150, 1000, 4326, "Long Silken Cloak", 32, "Bolt of Silk Cloth x4, Mana Potion x1, Silken Thread x1" },
    { "Tailoring", 150, 1450, 254001, "Gilded Slippers", 30, "Bolt of Mageweave x8, Heavy Silken Thread x4, Magenta Dye x2, Cerulean Dye x2, Gold Bar x2" },
    { "Tailoring", 150, 1450, 254003, "Frothing Slippers", 30, "Bolt of Mageweave x8, Heavy Silken Thread x4, Magenta Dye x2, Cerulean Dye x2, Globe of Water x2" },
    { "Tailoring", 150, 1450, 254009, "Golden Slippers", 30, "Bolt of Mageweave x8, Heavy Silken Thread x4, Magenta Dye x2, Cerulean Dye x2, Golden Pearl x2" },
    { "Tailoring", 150, 1450, 254005, "Fiery Slippers", 30, "Bolt of Mageweave x8, Heavy Silken Thread x4, Magenta Dye x2, Cerulean Dye x2, Heart of Fire x2" },
    { "Tailoring", 150, 1450, 254011, "Radiant Slippers", 30, "Bolt of Mageweave x8, Heavy Silken Thread x4, Magenta Dye x2, Cerulean Dye x2, Large Radiant Shard x2" },
    { "Tailoring", 155, 1000, 7054, "Robe of Power", 33, "Bolt of Mageweave x2, Elemental Earth x2, Elemental Water x2, Elemental Fire x2, Elemental Air x2, Silken Thread x2" },
    { "Tailoring", 160, 3000, 7062, "Crimson Silk Pantaloons", 34, "Bolt of Silk Cloth x4, Red Dye x2, Silken Thread x2" },
    { "Tailoring", 170, 4000, 9998, "Black Mageweave Vest", 36, "Bolt of Mageweave x2, Silken Thread x3" },
    { "Tailoring", 170, 4000, 9999, "Black Mageweave Leggings", 36, "Bolt of Mageweave x2, Silken Thread x3" },
    { "Tailoring", 175, 4000, 10001, "Black Mageweave Robe", 37, "Bolt of Mageweave x3, Heavy Silken Thread x1" },
    { "Tailoring", 175, 5000, 7064, "Crimson Silk Gloves", 37, "Bolt of Silk Cloth x6, Elemental Fire x2, Fire Oil x2, Thick Leather x2, Red Dye x4, Silken Thread x2" },
    { "Tailoring", 180, 5000, 10003, "Black Mageweave Gloves", 38, "Bolt of Mageweave x2, Heavy Silken Thread x2" },
    { "Tailoring", 190, 5000, 10021, "Dreamweave Vest", 40, "Bolt of Mageweave x6, Wildvine x6, Heart of the Wild x2, Heavy Silken Thread x2" },
    { "Tailoring", 190, 5000, 10019, "Dreamweave Gloves", 40, "Bolt of Mageweave x4, Wildvine x4, Heart of the Wild x2, Heavy Silken Thread x2" },
    { "Tailoring", 190, 5000, 10042, "Cindercloth Robe", 40, "Bolt of Mageweave x5, Heart of Fire x2, Heavy Silken Thread x2" },
    { "Tailoring", 200, 6000, 10027, "Black Mageweave Shoulders", 41, "Bolt of Mageweave x3, Heavy Silken Thread x2" },
    { "Tailoring", 200, 6000, 10024, "Black Mageweave Headband", 41, "Bolt of Mageweave x3, Heavy Silken Thread x2" },
    { "Tailoring", 200, 5500, 10004, "Shadoweave Robe", 38, "Bolt of Mageweave x3, Shadow Silk x2, Heavy Silken Thread x1" },
    { "Tailoring", 200, 6000, 10026, "Black Mageweave Boots", 41, "Bolt of Mageweave x3, Heavy Silken Thread x2, Thick Leather x2" },
    { "Tailoring", 200, 5000, 10002, "Shadoweave Pants", 37, "Bolt of Mageweave x3, Shadow Silk x2, Heavy Silken Thread x1" },
    { "Tailoring", 200, 6000, 10023, "Shadoweave Gloves", 40, "Bolt of Mageweave x5, Shadow Silk x5, Heavy Silken Thread x2" },
    { "Tailoring", 200, 6500, 10028, "Shadoweave Shoulders", 42, "Bolt of Mageweave x5, Shadow Silk x4, Heavy Silken Thread x2" },
    { "Tailoring", 200, 5000, 10053, "Simple Black Dress", 0, "Bolt of Mageweave x3, Black Dye x1, Heavy Silken Thread x1, Bleach x1" },
    { "Tailoring", 200, 7000, 10031, "Shadoweave Boots", 43, "Bolt of Mageweave x6, Shadow Silk x6, Heavy Silken Thread x3, Thick Leather x2" },
    { "Tailoring", 200, 7500, 10044, "Cindercloth Boots", 44, "Bolt of Mageweave x5, Heart of Fire x1, Heavy Silken Thread x3, Thick Leather x2" },
    { "Tailoring", 205, 7500, 10041, "Dreamweave Circlet", 45, "Bolt of Mageweave x8, Wildvine x4, Heart of the Wild x2, Heavy Silken Thread x3, Truesilver Bar x1, Jade x1" },
    { "Tailoring", 210, 10000, 13856, "Runecloth Belt", 46, "Bolt of Runecloth x3, Rune Thread x1" },
    { "Engineering", 50, 150, 6219, "Arclight Spanner", 0, "Copper Bar x6" , own = true },
    { "Engineering", 50, 150, 4362, "Rough Boomstick", 5, "Copper Tube x1, Handful of Copper Bolts x1, Wooden Stock x1" },
    { "Engineering", 100, 400, 4368, "Flying Tiger Goggles", 0, "Light Leather x6, Tigerseye x2" , own = true },
    { "Engineering", 105, 420, 4369, "Deadly Blunderbuss", 16, "Copper Tube x2, Handful of Copper Bolts x4, Wooden Stock x1, Medium Leather x2" },
    { "Engineering", 130, 550, 4379, "Silver-plated Shotgun", 21, "Bronze Tube x2, Whirring Bronze Gizmo x2, Heavy Stock x1, Silver Bar x3" },
    { "Engineering", 150, 750, 4385, "Green Tinted Goggles", 0, "Medium Leather x4, Moss Agate x2, Flying Tiger Goggles x1" , own = true },
    { "Engineering", 205, 1500, 10577, "Goblin Mortar", 0, "Mithril Tube x2, Mithril Bar x4, Solid Blasting Powder x5, Gold Power Core x1, Elemental Fire x1" , own = true },
    { "Engineering", 205, 1600, 10500, "Fire Goggles", 0, "Green Tinted Goggles x1, Citrine x2, Elemental Fire x2, Heavy Leather x4" , own = true },
    { "Engineering", 205, 1500, 10542, "Goblin Mining Helmet", 0, "Mithril Bar x8, Citrine x1, Elemental Earth x4" , own = true },
    { "Engineering", 205, 1500, 10716, "Gnomish Shrink Ray", 0, "Mithril Tube x1, Unstable Trigger x1, Mithril Bar x4, Flask of Mojo x4, Jade x2" , own = true },
    { "Engineering", 205, 1500, 10543, "Goblin Construction Helmet", 0, "Mithril Bar x8, Citrine x1, Elemental Fire x4" , own = true },
    { "Engineering", 205, 1600, 10508, "Mithril Blunderbuss", 36, "Mithril Tube x1, Unstable Trigger x1, Heavy Stock x1, Mithril Bar x4, Elemental Fire x2" },
    { "Engineering", 210, 1500, 10545, "Gnomish Goggles", 0, "Fire Goggles x1, Mithril Tube x1, Gold Power Core x2, Flask of Mojo x2, Heavy Leather x2" , own = true },
    { "Engineering", 210, 1800, 10720, "Gnomish Net-o-Matic Projector", 0, "Mithril Tube x1, Shadow Silk x2, Thick Spider's Silk x4, Solid Blasting Powder x2, Mithril Bar x4" , own = true },
    { "Engineering", 215, 2000, 10721, "Gnomish Harm Prevention Belt", 0, "Dusky Belt x1, Mithril Bar x4, Truesilver Bar x2, Unstable Trigger x1, Aquamarine x2" , own = true },
    { "Engineering", 225, 2200, 7189, "Goblin Rocket Boots", 0, "Black Mageweave Boots x1, Mithril Tube x2, Heavy Leather x4, Goblin Rocket Fuel x2, Unstable Trigger x1" , own = true },
    { "Engineering", 225, 2200, 10724, "Gnomish Rocket Boots", 0, "Black Mageweave Boots x1, Mithril Tube x2, Heavy Leather x4, Solid Blasting Powder x8, Gyrochronatom x4" , own = true },
    { "Engineering", 230, 2400, 10725, "Gnomish Battle Chicken", 0, "Mithril Casing x1, Truesilver Bar x6, Mithril Bar x6, Inlaid Mithril Cylinder x2, Gold Power Core x1, Jade x2" , own = true },
    { "Engineering", 230, 2200, 10503, "Rose Colored Goggles", 0, "Thick Leather x6, Star Ruby x2" , own = true },
    { "Engineering", 230, 2400, 10587, "Goblin Bomb Dispenser", 0, "Mithril Casing x2, Solid Blasting Powder x4, Truesilver Bar x6, Unstable Trigger x1, Accurate Scope x2" , own = true },
    { "Engineering", 235, 2600, 10726, "Gnomish Mind Control Cap", 0, "Mithril Bar x10, Truesilver Bar x4, Gold Power Core x1, Star Ruby x2, Mageweave Cloth x4" , own = true },
    { "Engineering", 240, 2800, 10645, "Gnomish Death Ray", 0, "Mithril Tube x2, Unstable Trigger x1, Essence of Undeath x1, Ichor of Undeath x4, Inlaid Mithril Cylinder x1" , own = true },
    { "Engineering", 240, 2800, 10727, "Goblin Dragon Gun", 0, "Mithril Tube x2, Goblin Rocket Fuel x4, Mithril Bar x6, Truesilver Bar x6, Unstable Trigger x1" , own = true },
    { "Engineering", 245, 2800, 10504, "Green Lens", 0, "Thick Leather x8, Jade x3, Aquamarine x3, Heart of the Wild x2, Wildvine x2" , own = true },
    { "Engineering", 245, 3000, 10588, "Goblin Rocket Helmet", 0, "Goblin Construction Helmet x1, Goblin Rocket Fuel x4, Mithril Bar x4, Unstable Trigger x1" , own = true },
    { "Enchanting", 10, 50, 11287, "Lesser Magic Wand", 5, "Simple Wood x1, Lesser Magic Essence x1" },
    { "Enchanting", 70, 200, 11288, "Greater Magic Wand", 13, "Simple Wood x1, Lesser Magic Essence x2" },
    { "Enchanting", 155, 2600, 11289, "Lesser Mystic Wand", 26, "Star Wood x1, Lesser Mystic Essence x1" },
    { "Enchanting", 175, 3000, 217287, "Greater Mystic Wand", 30, "Star Wood x1, Lesser Mystic Essence x1, Vision Dust x1" },
}

-- How far ahead of a crafter's skill a trainer recipe is still worth naming.
local SKILL_REACH = 40

-- What your characters could make (AltGlance): their known recipes, and the
-- trainer recipes they don't know yet, up to a little past their skill.
-- { { who, me, profession, recipe, learn = { cost, at, skill } } }, for your
-- realm and faction.
local function Recipes()
    local db = type(AltGlanceDB) == "table" and AltGlanceDB
    if not (db and (type(db.recipes) == "table" or type(db.chars) == "table")) then return nil end
    local guid = UnitGUID and UnitGUID("player")
    local server = type(guid) == "string" and guid:match("^Player%-(%d+)%-") or nil
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    local out, known = {}, {}
    for key, books in pairs(type(db.recipes) == "table" and db.recipes or {}) do
        local char = type(db.chars) == "table" and db.chars[key]
        local sameServer = not server or (type(key) == "string" and key:match("^Player%-(%d+)%-") == server)
        local sameSide = not (char and char.faction and faction) or char.faction == faction
        if sameServer and sameSide and type(books) == "table" then
            local who = key == guid and "you" or (type(char) == "table" and char.name) or "one of your characters"
            known[key] = known[key] or {}
            for profession, book in pairs(books) do
                for _, recipe in ipairs(type(book) == "table" and type(book.list) == "table" and book.list or {}) do
                    if type(recipe) == "table" and tonumber(recipe.out) then
                        known[key][tonumber(recipe.out)] = true
                        out[#out + 1] = { who = who, me = key == guid, profession = profession, recipe = recipe }
                    end
                end
            end
        end
    end
    -- Trainer recipes, by each character's profession skill.
    for key, char in pairs(type(db.chars) == "table" and db.chars or {}) do
        local sameServer = not server or (type(key) == "string" and key:match("^Player%-(%d+)%-") == server)
        local sameSide = not (type(char) == "table" and char.faction and faction) or char.faction == faction
        if sameServer and sameSide and type(char) == "table" and type(char.professions) == "table" then
            local who = key == guid and "you" or char.name or "one of your characters"
            for _, profession in ipairs(char.professions) do
                local skill = type(profession) == "table" and tonumber(profession.level)
                if skill then
                    for _, row in ipairs(ns.TRAINER_RECIPES) do
                        if row[1] == profession.name and row[2] <= skill + SKILL_REACH
                                and not (known[key] and known[key][row[4]]) and (key == guid or not row.own) then
                            out[#out + 1] = { who = who, me = key == guid, profession = row[1],
                                recipe = { out = row[4], reagentsText = row[7] },
                                learn = { cost = row[3], at = row[2], skill = skill } }
                        end
                    end
                end
            end
        end
    end
    return out
end

-- The crafted upgrades: { list = { { name, slot, who, profession, need, gain,
-- change, reagents, soon } }, spec, how, waiting = items the game is still
-- loading, recipes = how many were looked at }, or nil without AltGlance.
local LOOK_AHEAD = 3   -- levels: "soon" upgrades
function ns.CraftedUpgrades(level, class, specKey)
    local recipes = Recipes()
    if not recipes then return nil end
    local weights = ns.StatWeights(specKey)
    if not weights then return nil end
    local result = { list = {}, waiting = 0, recipes = #recipes }
    local seen = {}
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local requestLoad = C_Item and C_Item.RequestLoadItemDataByID
    for _, entry in ipairs(recipes) do
        local id = tonumber(entry.recipe.out)
        if not seen[id .. entry.who] then
            seen[id .. entry.who] = true
            local learn = entry.learn
            local ok, name, link, _, _, minLevel, _, _, _, equipLoc, _, _, classID, sub = pcall(getInfo, id)
            if not (ok and name) then
                result.waiting = result.waiting + 1
                if requestLoad then pcall(requestLoad, id) end
            elseif (classID == 2 or classID == 4) and WORN_SLOTS[equipLoc] then
                local from = ns.CanWearFrom(classID, sub, equipLoc, minLevel, class)
                if from and from <= level + LOOK_AHEAD and not ns.CostsShield(specKey, equipLoc) then
                    local new = Stats(type(link) == "string" and link or ("item:" .. id))
                    local slots = WORN_SLOTS[equipLoc]
                    local worn, wornScore, wornName, slotWord = nil, nil, nil, SLOT_WORDS[slots[1]]
                    if slots.both then
                        worn, wornScore = {}, 0
                        for _, slot in ipairs(slots) do
                            local wl = GetInventoryItemLink("player", slot)
                            local ws = wl and Stats(wl)
                            if ws then
                                for k, v in pairs(ws) do worn[k] = (worn[k] or 0) + (tonumber(v) or 0) end
                                wornName = wornName and (wornName .. " and " .. (wl:match("%[(.-)%]") or "?")) or wl:match("%[(.-)%]")
                            end
                        end
                        wornScore = ns.GearScore(worn, weights)
                    else
                        for _, slot in ipairs(slots) do
                            local wl = GetInventoryItemLink("player", slot)
                            local ws = wl and Stats(wl) or {}
                            local score = wl and ns.GearScore(ws, weights) or 0
                            if not wornScore or score < wornScore then
                                worn, wornScore, wornName, slotWord = ws, score, wl and wl:match("%[(.-)%]") or nil, SLOT_WORDS[slot]
                            end
                        end
                    end
                    if new then
                        local score = ns.GearScore(new, weights)
                        local gain = score - (wornScore or 0)
                        -- Anything with stats beats an empty slot.
                        local better = wornName == nil and score > 0 or (gain > 0.5 and score > (wornScore or 0) * 1.05)
                        -- Never a step back: no less of your main stat, no lighter armour (PlanGear.lua).
                        if better and ns.PlanGearFits and not ns.PlanGearFits(new, worn or {}, weights,
                            { classID = classID, subclassID = sub, equipLoc = equipLoc }, GetInventoryItemLink("player", slots[1])) then
                            better = false
                        end
                        if better and wornName ~= name then
                            local reagents = {}
                            for _, r in ipairs(type(entry.recipe.reagents) == "table" and entry.recipe.reagents or {}) do
                                reagents[#reagents + 1] = tostring(r.n or 1) .. " " .. tostring(r.name or ("item " .. tostring(r.id)))
                            end
                            result.list[#result.list + 1] = { name = name, slot = slotWord, who = entry.who, me = entry.me,
                                profession = entry.profession, need = from, soon = from > level or nil, gain = gain,
                                instead = wornName, change = ChangeText(new, worn, weights), learn = learn,
                                reagents = entry.recipe.reagentsText or table.concat(reagents, ", ") }
                        end
                    else
                        result.waiting = result.waiting + 1
                    end
                end
            end
        end
    end
    -- Now before soon, then the biggest gain; one per slot is plenty.
    table.sort(result.list, function(a, b)
        if (a.soon and 1 or 0) ~= (b.soon and 1 or 0) then return not a.soon end
        return a.gain > b.gain
    end)
    local bySlot, kept = {}, {}
    for _, item in ipairs(result.list) do
        local key = item.slot .. (item.soon and "soon" or "") .. (item.learn and "learn" or "")
        if not bySlot[key] then bySlot[key] = true; kept[#kept + 1] = item end
    end
    result.list = kept
    return result
end

-- One line about an upgrade, for the window and the report.
local function Money(copper)
    copper = tonumber(copper) or 0
    local gold, silver, rest = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if gold > 0 then parts[#parts + 1] = gold .. "g" end
    if silver > 0 then parts[#parts + 1] = silver .. "s" end
    if rest > 0 or #parts == 0 then parts[#parts + 1] = rest .. "c" end
    return table.concat(parts, " ")
end

function ns.CraftedLine(item)
    local who = item.me and "You" or item.who
    local gain = (item.change ~= "" and item.change or "better stats") .. (item.instead and (" over " .. item.instead) or " (the slot is empty)")
    local when = item.soon and (" at level " .. item.need) or ""
    if item.learn then
        local l = item.learn
        local skill = l.at <= l.skill and ("%s %d is enough"):format(item.profession, l.skill)
            or ("once %s reaches %d (now %d)"):format(item.profession, l.at, l.skill)
        return ("%s could learn %s from a %s trainer (%s; %s), for your %s%s: %s."):format(who, item.name, item.profession,
            Money(l.cost), skill, item.slot, when, gain)
    end
    return ("%s (%s) can make %s for your %s%s: %s."):format(who, item.profession, item.name, item.slot, when, gain)
end

-- The report's part, Markdown lines; and the window's finding (Add).
function ns.CraftedPart(snap, check, Add)
    local lines = { "## Crafted upgrades from your characters' professions" }
    local _, class = UnitClass("player")
    local level = tonumber(snap and snap.level) or (UnitLevel and UnitLevel("player")) or 1
    local key, how = ns.SpecKey(class, snap and snap.trees, check)
    if not key or not ns.STAT_PRIORITY[key] then
        lines[#lines + 1] = "- No stat priority for this class."
        return lines
    end
    local spec = key:match("/(.+)$"):gsub("%-", " "):gsub("(%a)([%w]*)", function(a, b) return a:upper() .. b end)
    lines[#lines + 1] = ("- Judged for **%s** (from %s), by the stat priority in Wowhead's WoW Forever guide: %s."):format(
        spec, how, table.concat(ns.STAT_PRIORITY[key], " > "))
    if STAT_NOTE[key] then lines[#lines + 1] = "- " .. STAT_NOTE[key] .. "." end
    lines[#lines + 1] = "- Source: " .. tostring(ns.StatPageURL(key))
    local ok, found = pcall(ns.CraftedUpgrades, level, class, key)
    if not ok then
        lines[#lines + 1] = "- Couldn't be worked out: " .. tostring(found)
        return lines
    end
    if not found then
        lines[#lines + 1] = "- Needs the AltGlance addon: it records the recipes each of your characters knows."
        return lines
    end
    local known, learn = {}, {}
    for _, item in ipairs(found.list) do
        if item.learn then learn[#learn + 1] = item else known[#known + 1] = item end
    end
    local function List(items, most)
        for i, item in ipairs(items) do
            if i > most then lines[#lines + 1] = ("- ... and %d more"):format(#items - most); break end
            lines[#lines + 1] = "- " .. ns.CraftedLine(item) .. (item.reagents ~= "" and (" Needs: " .. item.reagents .. ".") or "")
        end
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "### Recipes your characters already know"
    if #known == 0 then
        lines[#lines + 1] = "- None of them makes an upgrade for you (only recipes AltGlance has seen: each profession window opened once)."
    end
    List(known, 8)
    lines[#lines + 1] = ""
    lines[#lines + 1] = "### Recipes they could learn from a trainer"
    lines[#lines + 1] = ("- From Wowhead's WoW Forever profession pages (trainer recipes, read 2026-12-06), up to %d skill points past each crafter's current skill."):format(SKILL_REACH)
    if #learn == 0 then lines[#lines + 1] = "- None that would be an upgrade." end
    List(learn, 8)
    if found.waiting > 0 then lines[#lines + 1] = ("- %d more items are still loading from the game; open the window again in a moment to include them."):format(found.waiting) end
    if Add then
        local function Finding(items, title, todo)
            local now = {}
            for _, item in ipairs(items) do if not item.soon then now[#now + 1] = item end end
            if #now == 0 then return end
            local shown = {}
            for i = 1, math.min(3, #now) do shown[#shown + 1] = ns.CraftedLine(now[i]) end
            Add("worth", "Gear", title:format(#now, #now == 1 and "" or "s"),
                table.concat(shown, " ") .. (#now > 3 and (" And " .. (#now - 3) .. " more.") or ""),
                todo .. (" Judged for %s by Wowhead's Forever stat priority: %s."):format(
                    spec, table.concat(ns.STAT_PRIORITY[key], ", ", 1, math.min(4, #ns.STAT_PRIORITY[key]))))
        end
        Finding(known, "%d crafted upgrade%s your characters can make", "Ask the crafter (mail them the materials).")
        Finding(learn, "%d upgrade%s your characters could learn to craft", "Visit that profession's trainer on the crafter; some need more skill first.")
        if #known == 0 and #learn == 0 and #found.list > 0 then
            Add("worth", "Gear", "Crafted upgrades coming up", ns.CraftedLine(found.list[1]),
                "Your characters' professions can make these once you reach the level.")
        end
    end
    return lines
end

-- Shared with PlanGear.lua (does an item meet the plan's gear goals).
ns.ChangeText, ns.WORN_SLOTS, ns.ItemStatsOf = ChangeText, WORN_SLOTS, Stats
