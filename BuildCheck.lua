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
    weights.sta = weights.sta or 0.1   -- staying alive while leveling
    weights.armor = weights.armor or 0.1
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
    if key:find("HEAL", 1, true) then return "heal" end
    if key:find("SPELL_POWER", 1, true) or key:find("SPELL_DAMAGE", 1, true) or key:find("_DAMAGE_DONE", 1, true) then return "spell" end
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

-- Your characters' known recipes (AltGlance): { { who, me, profession, recipe } }
-- for your realm and faction.
local function Recipes()
    local db = type(AltGlanceDB) == "table" and AltGlanceDB
    if not (db and type(db.recipes) == "table") then return nil end
    local guid = UnitGUID and UnitGUID("player")
    local server = type(guid) == "string" and guid:match("^Player%-(%d+)%-") or nil
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    local out = {}
    for key, books in pairs(db.recipes) do
        local char = type(db.chars) == "table" and db.chars[key]
        local sameServer = not server or (type(key) == "string" and key:match("^Player%-(%d+)%-") == server)
        local sameSide = not (char and char.faction and faction) or char.faction == faction
        if sameServer and sameSide and type(books) == "table" then
            local who = key == guid and "you" or (type(char) == "table" and char.name) or "one of your characters"
            for profession, book in pairs(books) do
                for _, recipe in ipairs(type(book) == "table" and type(book.list) == "table" and book.list or {}) do
                    if type(recipe) == "table" and tonumber(recipe.out) then
                        out[#out + 1] = { who = who, me = key == guid, profession = profession, recipe = recipe }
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
            local ok, name, link, _, _, minLevel, _, _, _, equipLoc, _, _, classID, sub = pcall(getInfo, id)
            if not (ok and name) then
                result.waiting = result.waiting + 1
                if requestLoad then pcall(requestLoad, id) end
            elseif (classID == 2 or classID == 4) and WORN_SLOTS[equipLoc] then
                local from = ns.CanWearFrom(classID, sub, equipLoc, minLevel, class)
                if from and from <= level + LOOK_AHEAD then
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
                        if gain > 0.5 and score > (wornScore or 0) * 1.05 and wornName ~= name then
                            local reagents = {}
                            for _, r in ipairs(type(entry.recipe.reagents) == "table" and entry.recipe.reagents or {}) do
                                reagents[#reagents + 1] = tostring(r.n or 1) .. " " .. tostring(r.name or ("item " .. tostring(r.id)))
                            end
                            result.list[#result.list + 1] = { name = name, slot = slotWord, who = entry.who, me = entry.me,
                                profession = entry.profession, need = from, soon = from > level or nil, gain = gain,
                                instead = wornName, change = ChangeText(new, worn, weights), reagents = table.concat(reagents, ", ") }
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
        local key = item.slot .. (item.soon and "soon" or "")
        if not bySlot[key] then bySlot[key] = true; kept[#kept + 1] = item end
    end
    result.list = kept
    return result
end

-- One line about an upgrade, for the window and the report.
function ns.CraftedLine(item)
    local who = item.me and "You" or item.who
    return ("%s (%s) can make %s for your %s%s: %s%s."):format(who, item.profession, item.name, item.slot,
        item.soon and (" at level " .. item.need) or "", item.change ~= "" and item.change or "better stats",
        item.instead and (" over " .. item.instead) or " (the slot is empty)")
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
    if #found.list == 0 then
        lines[#lines + 1] = ("- None of the %d recipes your characters know (that AltGlance has seen) makes an upgrade for you."):format(found.recipes)
    end
    for i, item in ipairs(found.list) do
        if i > 8 then lines[#lines + 1] = ("- ... and %d more"):format(#found.list - 8); break end
        lines[#lines + 1] = "- " .. ns.CraftedLine(item) .. (item.reagents ~= "" and (" Needs: " .. item.reagents .. ".") or "")
    end
    if found.waiting > 0 then lines[#lines + 1] = ("- %d crafted items weren't loaded by the game yet; open the window again in a moment to include them."):format(found.waiting) end
    lines[#lines + 1] = "- Only recipes your characters already know and that AltGlance has recorded (each profession window opened once). Recipes still to learn from a trainer aren't included."
    if Add and #found.list > 0 then
        local now, shown = {}, {}
        for _, item in ipairs(found.list) do if not item.soon then now[#now + 1] = item end end
        for i = 1, math.min(3, #now) do shown[#shown + 1] = ns.CraftedLine(now[i]) end
        local soon = #found.list - #now
        if #now > 0 then
            Add("worth", "Gear", ("%d crafted upgrade%s your characters can make"):format(#now, #now == 1 and "" or "s"),
                table.concat(shown, " ") .. (#now > 3 and (" And " .. (#now - 3) .. " more.") or "") ..
                    (soon > 0 and (" " .. soon .. " more from level " .. found.list[#now + 1].need .. ".") or ""),
                ("Ask the crafter (mail them the materials). Judged for %s by Wowhead's Forever stat priority: %s."):format(
                    spec, table.concat(ns.STAT_PRIORITY[key], ", ", 1, math.min(4, #ns.STAT_PRIORITY[key]))))
        elseif soon > 0 then
            Add("worth", "Gear", "Crafted upgrades coming up",
                ns.CraftedLine(found.list[1]), "Your characters' professions can make these once you reach the level.")
        end
    end
    return lines
end
