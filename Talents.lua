local addonName, ns = ...

-- Reading this character's talents straight from Forever's own talent
-- tree: every talent in its three trees, with the rank it has and its most
-- ranks. Nothing comes from any other game's data. Forever's talent frame
-- reads them through the trait system (C_Traits), where the class tree's
-- groups are the three trees (as MacroKit reads points per tree); the older
-- talent functions (GetTalentInfo), if this client answers them, are the
-- fallback.
--
-- ns.ReadTalents() -> {
--   source = "traits" | "talentinfo" | nil,
--   trees = { "Arms", "Fury", "Protection" },
--   list = { { name, tree, rank, max }, ... },
--   byName = { [plain name] = entry },
--   spent = total ranks, unspent = points to spend (nil when unknown),
-- }

local function Usable(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end

-- Lower case, without punctuation or spaces: "Improved Heroic Strike" and
-- "Improved Heroic-Strike" are the same talent.
function ns.PlainName(name)
    return (tostring(name or ""):lower():gsub("%(%s*rank%s*%d+%s*%)", ""):gsub("[^%w]", ""))
end

function ns.SpellName(spellID)
    if not spellID then return nil end
    if C_Spell and C_Spell.GetSpellName then
        local ok, name = pcall(C_Spell.GetSpellName, spellID)
        if ok and type(name) == "string" and name ~= "" then return name end
    end
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
        if ok and type(info) == "table" and type(info.name) == "string" then return info.name end
    end
end

function ns.SpellIcon(spellID)
    if not (spellID and C_Spell and C_Spell.GetSpellTexture) then return nil end
    local ok, icon = pcall(C_Spell.GetSpellTexture, spellID)
    if ok and icon then return icon end
end

function ns.ActiveConfig()
    if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID) then return nil end
    local ok, configID = pcall(C_ClassTalents.GetActiveConfigID)
    if ok and configID then return configID end
    if C_SpecializationInfo and C_SpecializationInfo.GetCombatConfigIDForSpecGroup and C_SpecializationInfo.GetActiveSpecGroup then
        local ok2, id = pcall(function()
            return C_SpecializationInfo.GetCombatConfigIDForSpecGroup(C_SpecializationInfo.GetActiveSpecGroup())
        end)
        if ok2 then return id end
    end
end

local function FromTraits(configID)
    if not (C_Traits and C_Traits.GetConfigInfo and C_Traits.GetTreeNodes and C_Traits.GetNodeInfo
        and C_Traits.GetEntryInfo and C_Traits.GetDefinitionInfo) then return nil end
    configID = configID or ns.ActiveConfig()
    if not configID then return nil end
    local ok, result = pcall(function()
        local config = C_Traits.GetConfigInfo(configID)
        local treeID = config and config.treeIDs and config.treeIDs[1]
        if not treeID then return nil end
        -- The three trees: groups with a display name.
        local trees, groupTree = {}, {}
        if C_Traits.GetGroupDisplayInfoByTreeID then
            for _, display in ipairs(C_Traits.GetGroupDisplayInfoByTreeID(treeID) or {}) do
                trees[#trees + 1] = display.displayName or ("Tree " .. (#trees + 1))
                groupTree[display.groupID] = trees[#trees]
            end
        end
        local list = {}
        for _, nodeID in ipairs(C_Traits.GetTreeNodes(treeID) or {}) do
            local node = C_Traits.GetNodeInfo(configID, nodeID)
            if type(node) == "table" and node.ID and node.ID ~= 0 and node.isVisible ~= false then
                local entryID = node.activeEntry and node.activeEntry.entryID or (node.entryIDs and node.entryIDs[1])
                local entry = entryID and C_Traits.GetEntryInfo(configID, entryID)
                local definition = entry and entry.definitionID and C_Traits.GetDefinitionInfo(entry.definitionID)
                local name = definition and ((Usable(definition.overrideName) and definition.overrideName ~= "" and definition.overrideName)
                    or ns.SpellName(definition.spellID))
                if name then
                    local tree
                    for _, groupID in ipairs(node.groupIDs or {}) do tree = tree or groupTree[groupID] end
                    list[#list + 1] = {
                        name = name, tree = tree,
                        rank = tonumber(node.currentRank or node.activeRank) or 0,
                        max = tonumber(node.maxRanks) or 1,
                        nodeID = nodeID,
                        icon = (Usable(definition.overrideIcon) and definition.overrideIcon) or ns.SpellIcon(definition.spellID),
                    }
                end
            end
        end
        if #list == 0 then return nil end
        local unspent
        if C_Traits.GetTreeCurrencyInfo then
            local okCurrency, currencies = pcall(C_Traits.GetTreeCurrencyInfo, configID, treeID, false)
            if okCurrency and type(currencies) == "table" and currencies[1] and Usable(currencies[1].quantity) then
                unspent = tonumber(currencies[1].quantity)
            end
        end
        return { source = "traits", trees = trees, list = list, unspent = unspent }
    end)
    if ok then return result end
end

local function FromTalentInfo()
    if not (GetNumTalentTabs and GetNumTalents and GetTalentInfo) then return nil end
    local ok, result = pcall(function()
        local trees, list = {}, {}
        for tab = 1, GetNumTalentTabs() or 0 do
            local _, tabName = GetTalentTabInfo(tab)
            trees[tab] = tabName or ("Tree " .. tab)
            for index = 1, GetNumTalents(tab) or 0 do
                local name, icon, _, _, rank, max = GetTalentInfo(tab, index)
                if type(name) == "string" then
                    list[#list + 1] = { name = name, tree = trees[tab], rank = tonumber(rank) or 0, max = tonumber(max) or 1, icon = icon }
                end
            end
        end
        if #list == 0 then return nil end
        local unspent
        if UnitCharacterPoints then
            local okPoints, points = pcall(UnitCharacterPoints, "player")
            if okPoints then unspent = tonumber(points) end
        end
        return { source = "talentinfo", trees = trees, list = list, unspent = unspent }
    end)
    if ok then return result end
end

-- configID: a set of talents not in use (dual spec), else the one in use.
function ns.ReadTalents(configID)
    local talents = FromTraits(configID) or FromTalentInfo() or { trees = {}, list = {} }
    talents.byName, talents.spent = {}, 0
    for _, entry in ipairs(talents.list) do
        talents.byName[ns.PlainName(entry.name)] = entry
        talents.spent = talents.spent + (entry.rank or 0)
    end
    if talents.unspent == nil and talents.source then
        -- One point a level from 10: what's left after what's spent.
        local level = tonumber(UnitLevel and UnitLevel("player")) or 0
        talents.unspent = math.max(0, level - 9 - talents.spent)
    end
    return talents
end
