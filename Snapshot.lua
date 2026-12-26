local addonName, ns = ...

-- What the character is right now: who, talents, gear, stats, spells,
-- action bars and macros. Stored as ns.Char().snapshot.

local SLOTS = {
    [1] = "Head", [2] = "Neck", [3] = "Shoulder", [5] = "Chest", [6] = "Waist",
    [7] = "Legs", [8] = "Feet", [9] = "Wrist", [10] = "Hands", [11] = "Ring 1",
    [12] = "Ring 2", [13] = "Trinket 1", [14] = "Trinket 2", [15] = "Back",
    [16] = "Main hand", [17] = "Off hand", [18] = "Ranged",
}
ns.SLOT_NAMES = {}
for _, slot in pairs(SLOTS) do ns.SLOT_NAMES[#ns.SLOT_NAMES + 1] = slot end
table.sort(ns.SLOT_NAMES)
local STAT_NAMES = { "Strength", "Agility", "Stamina", "Intellect", "Spirit" }

local function ItemLevel(link)
    if C_Item and C_Item.GetDetailedItemLevelInfo then
        local level = ns.Read("item level", C_Item.GetDetailedItemLevelInfo, link)
        if level then return level end
    end
    local _, _, _, level = (C_Item and C_Item.GetItemInfo or GetItemInfo)(link)
    return level
end

local function ItemStats(link)
    local fn = (C_Item and C_Item.GetItemStats) or GetItemStats
    local stats = fn and ns.Read("item stats", fn, link)
    if type(stats) ~= "table" then return nil end
    local parts, seen = {}, {}
    for key, value in pairs(stats) do
        local label = ns.StatLabel(key)
        if label and not seen[label] then
            seen[label] = true
            parts[#parts + 1] = tostring(value) .. " " .. label
        end
    end
    table.sort(parts)
    return table.concat(parts, ", ")
end

-- A stat's name in words: the game's own text when it has one, otherwise
-- made from the key ("ITEM_MOD_SHADOW_RESISTANCE_SHORT" -> "Shadow
-- Resistance"), so no raw key reaches the report.
function ns.StatLabel(key)
    if type(key) ~= "string" then return nil end
    local label = _G[key]
    if type(label) == "string" and label ~= "" and label ~= key then return label end
    local words = key:gsub("^ITEM_MOD_", ""):gsub("_SHORT$", ""):gsub("_NAME$", "")
    words = words:lower():gsub("_", " "):gsub("(%a)(%w*)", function(first, rest) return first:upper() .. rest end)
    return words
end

-- Names once each, in order (the spellbook lists a spell once per rank).
function ns.Unique(list)
    local out, seen = {}, {}
    for _, name in ipairs(list or {}) do
        if not seen[name] then seen[name] = true; out[#out + 1] = name end
    end
    return out
end

-- Right after logging in, the game may not have an item's details yet:
-- its name, level and stats come back empty until it loads them (0.15.3).
-- Such an item keeps what the last snapshot knew of it, if it's the same
-- item, and the snapshot is taken again a few seconds later.
local gearLoading = false
local function Gear(previous)
    local gear, before = {}, {}
    gearLoading = false
    for _, old in ipairs(previous or {}) do
        if old.slot then before[old.slot] = old end
    end
    for slot = 1, 18 do
        if SLOTS[slot] then
            local link = GetInventoryItemLink("player", slot)
            if link then
                local info = { (C_Item and C_Item.GetItemInfo or GetItemInfo)(link) }
                local enchant = tonumber(link:match("item:%d+:(%d*)") or "") or 0
                local id = tonumber(link:match("item:(%d+)") or "")
                local linkName = link:match("%[(.-)%]")
                if linkName == "" then linkName = nil end
                local old = before[SLOTS[slot]]
                if not info[1] then
                    gearLoading = true
                    if old and not old.empty and not old.loading and old.name and old.name ~= ""
                        and ((id and old.id == id) or (not old.id and linkName and old.name == linkName)) then
                        local copy = {}
                        for k, v in pairs(old) do copy[k] = v end
                        copy.id = id
                        gear[#gear + 1] = copy
                    else
                        gear[#gear + 1] = { slot = SLOTS[slot], id = id, name = linkName, loading = true, enchanted = enchant > 0 }
                    end
                else
                    gear[#gear + 1] = {
                        slot = SLOTS[slot], id = id, name = info[1] or linkName,
                        quality = info[3], level = ItemLevel(link), required = info[5],
                        kind = info[9] and _G[info[9]] or info[9], subtype = info[7],
                        enchanted = enchant > 0, stats = ItemStats(link),
                    }
                end
            else
                gear[#gear + 1] = { slot = SLOTS[slot], empty = true }
            end
        end
    end
    return gear
end

local function Stats()
    local stats = {}
    for index, name in ipairs(STAT_NAMES) do
        local _, effective = UnitStat("player", index)
        stats[#stats + 1] = { name, ns.Plain(effective) }
    end
    local function Add(name, fn, ...)
        local value = fn and ns.Plain(ns.Read("stat " .. name, fn, ...))
        if type(value) == "number" then stats[#stats + 1] = { name, value } end
    end
    Add("Health", UnitHealthMax, "player")
    Add("Mana/power", UnitPowerMax, "player")
    Add("Armor", function() local _, armor = UnitArmor("player"); return armor end)
    Add("Attack power", function() local base, plus, minus = UnitAttackPower("player"); return base + plus + minus end)
    Add("Ranged attack power", function() local base, plus, minus = UnitRangedAttackPower("player"); return base + plus + minus end)
    Add("Melee crit %", GetCritChance)
    Add("Ranged crit %", GetRangedCritChance)
    Add("Spell crit %", function()
        local best = 0
        for school = 2, 7 do best = math.max(best, GetSpellCritChance(school) or 0) end
        return best
    end)
    Add("Spell power", function()
        local best = 0
        for school = 2, 7 do best = math.max(best, GetSpellBonusDamage(school) or 0) end
        return best
    end)
    Add("Healing power", GetSpellBonusHealing)
    Add("Hit % (melee)", GetHitModifier)
    Add("Hit % (spell)", GetSpellHitModifier)
    Add("Dodge %", GetDodgeChance)
    Add("Parry %", GetParryChance)
    Add("Block %", GetBlockChance)
    Add("Mana regen (out of casting)", function() local base = GetManaRegen(); return base and math.floor(base * 5 + 0.5) end)
    Add("Melee speed", function() return (UnitAttackSpeed("player")) end)
    return stats
end

local function Spellbook()
    local list = {}
    ns.Read("spellbook", function()
        local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
        local kinds = Enum and Enum.SpellBookItemType or {}
        local future = kinds.FutureSpell
        -- A folder of spells (a warrior's "Stances") is no spell itself.
        local folder = kinds.Flyout
        -- Line 1 is General (Auto Attack, professions' openers and such): left out.
        for line = 2, C_SpellBook.GetNumSpellBookSkillLines() do
            local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
            if info and not info.shouldHide and not info.offSpecID then
                for index = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                    local item = C_SpellBook.GetSpellBookItemInfo(index, bank)
                    local learned = not (type(item) == "table" and ((future and item.itemType == future) or item.isOffSpec))
                    if learned and type(item) == "table" and not item.isPassive and not (folder and item.itemType == folder) then
                        local name = C_SpellBook.GetSpellBookItemName(index, bank)
                        if type(name) == "string" then list[#list + 1] = name end
                    end
                end
            end
        end
    end)
    return list
end

local function Bars()
    local bars = {}
    -- Up to 500: Forever's controller layout keeps its buttons past the
    -- ten bars of 12 (on the Legion Go most of a character's buttons are
    -- there): three pages, then a set for each stance, well over 200.
    for slot = 1, 500 do
        local okInfo, kind, id = pcall(GetActionInfo, slot)
        if not okInfo then kind = nil end
        if kind then
            local name
            if kind == "spell" then name = ns.SpellNameOf(id)
            elseif kind == "macro" then
                -- In Forever a macro button's id is not its macro index:
                -- the button's own text is the macro's name.
                local okText, text = pcall(GetActionText, slot)
                if not (okText and type(text) == "string" and text ~= "") then text = GetMacroInfo(id) end
                name = "macro: " .. tostring(text)
            elseif kind == "item" then name = "item: " .. tostring(((C_Item and C_Item.GetItemNameByID or GetItemInfo)(id)))
            else name = kind end
            bars[#bars + 1] = { slot = slot, name = name }
        end
    end
    return bars
end

-- Keys and controller buttons that cast something without an action bar:
-- a macro, spell or item bound straight to a key, plus what each controller
-- button does (on the Legion Go most presses are these, not bar buttons).
local PAD_KEYS = { "PAD1", "PAD2", "PAD3", "PAD4", "PAD5", "PAD6", "PADDUP", "PADDDOWN", "PADDLEFT", "PADDRIGHT",
    "PADLSHOULDER", "PADRSHOULDER", "PADLTRIGGER", "PADRTRIGGER", "PADLSTICK", "PADRSTICK", "PADFORWARD", "PADBACK",
    "PADPADDLE1", "PADPADDLE2", "PADPADDLE3", "PADPADDLE4" }
local function Bindings()
    local list, seen = {}, {}
    local function Add(key, command)
        if type(key) ~= "string" or type(command) ~= "string" or command == "" or seen[key] then return end
        seen[key] = true
        list[#list + 1] = { key = key, command = command }
    end
    if GetNumBindings and GetBinding then
        for index = 1, GetNumBindings() or 0 do
            local command, _, key1, key2 = GetBinding(index)
            if type(command) == "string" and (command:find("^MACRO ") or command:find("^SPELL ") or command:find("^ITEM ")) then
                Add(key1, command); Add(key2, command)
            end
        end
    end
    -- Controller buttons, alone and with the usual modifiers, counting an
    -- addon's override binding (what the button does right now).
    if GetBindingAction then
        for _, mod in ipairs({ "", "SHIFT-", "CTRL-", "ALT-" }) do
            for _, pad in ipairs(PAD_KEYS) do
                local ok, command = pcall(GetBindingAction, mod .. pad, true)
                if ok then Add(mod .. pad, command) end
            end
        end
    end
    return list
end

local function Macros()
    local list = {}
    for index = 1, 138 do
        local name, _, body = GetMacroInfo(index)
        if name then list[#list + 1] = { name = name, body = body, perChar = index > 120 or nil } end
    end
    return list
end

local retryPending, retries = false, 0
local RETRY_AFTER, RETRY_MAX = 3, 5

function ns.TakeSnapshot()
    -- Not in a fight: Forever hides many values then, and the last
    -- snapshot from before it is the better one.
    if InCombatLockdown and InCombatLockdown() then return false end
    local snap = {}
    snap.time = date("%Y-%m-%d %H:%M")
    snap.name = UnitName("player")
    snap.region = GetCurrentRegionName and GetCurrentRegionName()
    snap.realm = GetRealmName and GetRealmName()
    snap.class = UnitClass("player")
    snap.race = UnitRace("player")
    snap.level = UnitLevel("player")
    snap.zone = GetRealZoneText and GetRealZoneText()
    snap.xp, snap.xpMax = UnitXP("player"), UnitXPMax("player")
    snap.money = GetMoney and GetMoney()
    local talents = ns.Read("talents", ns.ReadTalents)
    if talents then
        snap.talentSource = talents.source
        snap.unspent = talents.unspent
        snap.trees, snap.talents = {}, {}
        for _, tree in ipairs(talents.trees or {}) do snap.trees[tree] = 0 end
        for _, entry in ipairs(talents.list or {}) do
            if (entry.rank or 0) > 0 then
                snap.talents[#snap.talents + 1] = { name = entry.name, tree = entry.tree, rank = entry.rank, max = entry.max }
                if entry.tree then snap.trees[entry.tree] = (snap.trees[entry.tree] or 0) + entry.rank end
            end
        end
    end
    local previous = ns.Char().snapshot
    snap.gear = ns.Read("gear", Gear, previous and previous.gear)
    -- Items still loading: look again shortly, then rewrite the report.
    if gearLoading and retries < RETRY_MAX then
        if not retryPending and C_Timer and C_Timer.After then
            retryPending, retries = true, retries + 1
            C_Timer.After(RETRY_AFTER, function()
                retryPending = false
                local ok, again = pcall(ns.TakeSnapshot)
                if ok and again and ns.WriteReport then pcall(ns.WriteReport) end
            end)
        end
    elseif not gearLoading then
        retries = 0
    end
    snap.stats = ns.Read("stats", Stats)
    snap.spells = ns.Unique(Spellbook())
    snap.bars = ns.Read("action bars", Bars)
    snap.macros = ns.Read("macros", Macros)
    -- What MacroKit offers this character, for the macro check (Macros.lua).
    if type(MacroKit_Offers) == "function" then
        local ok, offers = pcall(MacroKit_Offers)
        if ok and type(offers) == "table" then snap.macroKit = offers end
    end
    snap.bindings = ns.Read("key bindings", Bindings)
    ns.Char().snapshot = snap
    return snap
end
