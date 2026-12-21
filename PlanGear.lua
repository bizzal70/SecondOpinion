local addonName, ns = ...

-- Plan gear: does an item meet one of the gear goals in your plan ("Main
-- hand, item level 22 or better")? SecondOpinion owns the plan, so it
-- judges every item the same way wherever you meet it:
--   * any item tooltip (quest rewards, loot, bags, vendors, crafted
--     items) gets a short blue reason;
--   * a quest that offers one says so in chat;
--   * gear that lands in your bags and meets a goal is named in chat;
--   * other addons ask SecondOpinion_PlanMatch(link) (CraftingMate's
--     recipes; AuctionMate's Upgrades use SecondOpinion_ActivePlan).
-- An item meets a goal when it goes in that slot, reaches the item level,
-- you can wear it now, it's better for your spec (the stat priority in
-- Wowhead's Forever guide) than what you wear, and it's never a step back:
-- no less of your main stat, no lighter armour than you wear there.

local PLAN_SLOTS = { head = 1, neck = 2, shoulder = 3, back = 15, cloak = 15, chest = 5, wrist = 9, hands = 10,
    waist = 6, legs = 7, feet = 8, ring = 11, ring1 = 11, ring2 = 12, finger = 11, trinket = 13, trinket1 = 13,
    trinket2 = 14, mainhand = 16, weapon = 16, offhand = 17, shield = 17, ranged = 18 }
local WORDS = { [1] = "Head", [2] = "Neck", [3] = "Shoulder", [5] = "Chest", [6] = "Waist", [7] = "Legs", [8] = "Feet",
    [9] = "Wrist", [10] = "Hands", [11] = "Ring 1", [12] = "Ring 2", [13] = "Trinket 1", [14] = "Trinket 2", [15] = "Back",
    [16] = "Main hand", [17] = "Off hand", [18] = "Ranged" }
local GROUP = { [12] = 11, [14] = 13 }
local function Group(slot) return GROUP[slot] or slot end

local function Usable(value) return value ~= nil and not (issecretvalue and issecretvalue(value)) end

local function ItemInfo(link)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not get then return nil end
    local ok, name, _, _, itemLevel, minLevel, _, _, _, equipLoc, _, _, classID, subclassID = pcall(get, link)
    if not (ok and name) then return nil end
    return { name = name, itemLevel = tonumber(itemLevel) or 0, minLevel = minLevel, equipLoc = equipLoc,
        classID = classID, subclassID = subclassID }
end

local function ItemLevelOf(link)
    if C_Item and C_Item.GetDetailedItemLevelInfo then
        local ok, level = pcall(C_Item.GetDetailedItemLevelInfo, link)
        if ok and (tonumber(level) or 0) > 0 then return tonumber(level) end
    end
    -- Nil just after login, while the game is still loading what you wear.
    local info = ItemInfo(link)
    return info and info.itemLevel > 0 and info.itemLevel or nil
end

local function WornLink(slot)
    local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
    return type(link) == "string" and Usable(link) and link or nil
end

-- The plan's gear goals now: { { slot, word, itemLevel, why, text, worn,
-- met } } and how many aren't met; nil without a plan or gear goals.
-- Kept a moment: tooltips ask often.
local goalsCache, goalsWhen
function ns.PlanGoals()
    local now = GetTime and GetTime() or 0
    if goalsCache ~= nil and goalsWhen and now - goalsWhen < 2 then return goalsCache or nil end
    goalsWhen, goalsCache = now, false
    local ok, plan = pcall(ns.Plan)
    if not (ok and type(plan) == "table") then return nil end
    local out, seen, open = { goals = {} }, {}, 0
    for _, item in ipairs(type(plan.items) == "table" and plan.items or {}) do
        local slot = type(item) == "table" and type(item.slot) == "string" and PLAN_SLOTS[item.slot:lower():gsub("[^%w]", "")]
        local level = type(item) == "table" and tonumber(item.itemLevel)
        if slot and level and not seen[slot] then
            seen[slot] = true
            local link = WornLink(slot)
            local worn = link and ItemLevelOf(link) or nil
            -- Not loaded yet: not called open (asked again in a moment).
            local loading = link ~= nil and worn == nil
            local met = loading or (worn ~= nil and worn >= level)
            -- Your AI's picks for this goal (item numbers, best first).
            local picks, rank = {}, {}
            for _, id in ipairs(type(item.picks) == "table" and item.picks or {}) do
                id = tonumber(id)
                if id and not rank[id] then picks[#picks + 1] = id; rank[id] = #picks end
            end
            out.goals[#out.goals + 1] = { slot = slot, word = WORDS[slot], itemLevel = level, why = item.why,
                text = item.text, worn = worn, met = met, picks = picks, pickRank = rank }
            if not met then open = open + 1 end
        end
    end
    if #out.goals == 0 then return nil end
    out.open = open
    goalsCache = out
    return out
end

-- The open goal an item of this kind could meet (the lowest item level).
local function OpenGoal(goals, equipLoc)
    local places = ns.WORN_SLOTS[equipLoc]
    if not places then return nil end
    local best
    for _, goal in ipairs(goals.goals) do
        if not goal.met and Group(goal.slot) == Group(places[1]) and (not best or goal.itemLevel < best.itemLevel) then best = goal end
    end
    return best
end

-- The spec gear is judged for, and its weights.
local function Weights()
    local _, class = UnitClass("player")
    local snap = ns.Char and ns.Char().snapshot or nil
    local key = ns.SpecKey(class, snap and snap.trees)
    return key, key and ns.STAT_PRIORITY[key] and ns.StatWeights(key)
end

-- What's worn where an item goes: stats (both hands for a two-hander, the
-- weaker ring or trinket), or {} for an empty place.
local function WornStats(equipLoc, weights)
    local places = ns.WORN_SLOTS[equipLoc]
    if places.both then
        local sum = {}
        for _, slot in ipairs(places) do
            local link = WornLink(slot)
            for key, value in pairs(link and ns.ItemStatsOf(link) or {}) do sum[key] = (sum[key] or 0) + (tonumber(value) or 0) end
        end
        return sum
    end
    local worst, worstScore
    for _, slot in ipairs(places) do
        local link = WornLink(slot)
        local stats = link and ns.ItemStatsOf(link) or {}
        local score = link and ns.GearScore(stats, weights) or -1
        if not worstScore or score < worstScore then worst, worstScore = stats, score end
    end
    return worst or {}
end

-- Never a step back for your path, whatever the score says: no less of
-- your main stat (Strength for Retribution) than you wear, and no lighter
-- armour than you wear there (no leather for a paladin in mail).
local MAIN_WORD = { str = "STRENGTH", agi = "AGILITY", int = "INTELLECT" }
local NO_ARMOUR_TYPE = { INVTYPE_CLOAK = true, INVTYPE_NECK = true, INVTYPE_FINGER = true, INVTYPE_TRINKET = true,
    INVTYPE_HOLDABLE = true, INVTYPE_SHIELD = true, INVTYPE_RELIC = true }
local function Amount(stats, word)
    local sum = 0
    for key, value in pairs(stats or {}) do
        if tostring(key):upper():find(word, 1, true) then sum = sum + (tonumber(value) or 0) end
    end
    return sum
end
local function ArmourType(classID, subclassID, equipLoc)
    if classID ~= 4 or NO_ARMOUR_TYPE[equipLoc] then return nil end
    local sub = tonumber(subclassID)
    return sub and sub >= 1 and sub <= 4 and sub or nil   -- cloth 1, leather 2, mail 3, plate 4
end
local function Fits(stats, worn, weights, info, wornLink)
    local main, top
    for kind in pairs(MAIN_WORD) do
        local weight = tonumber(weights[kind]) or 0
        if weight > 0 and (not top or weight > top) then main, top = kind, weight end
    end
    if main and Amount(stats, MAIN_WORD[main]) < Amount(worn, MAIN_WORD[main]) then return false end
    local mine = ArmourType(info.classID, info.subclassID, info.equipLoc)
    local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    if mine and type(wornLink) == "string" and instant then
        local ok, _, _, _, wornLoc, _, wornClass, wornSub = pcall(instant, wornLink)
        local theirs = ok and ArmourType(wornClass, wornSub, wornLoc)
        if theirs and mine < theirs then return false end
    end
    return true
end
ns.PlanGearFits = Fits

-- Whether `link` meets a gear goal of your plan: { goal, itemLevel, from,
-- soon, gain, lines = a short reason } or nil. Kept until your gear,
-- level or plan changes.
local matchCache, matchStamp = {}, nil
local function Stamp(goals)
    local parts = { tostring(UnitLevel and UnitLevel("player")) }
    for _, goal in ipairs(goals.goals) do
        parts[#parts + 1] = goal.slot .. ":" .. goal.itemLevel .. ":" .. tostring(goal.worn) .. ":" .. table.concat(goal.picks or {}, ",")
    end
    return table.concat(parts, "|")
end
function ns.ForgetPlanMatches() matchCache, matchStamp, goalsCache = {}, nil, nil end

function ns.PlanMatch(link)
    if type(link) ~= "string" or not UnitClass then return nil end
    local goals = ns.PlanGoals()
    if not goals or goals.open == 0 then return nil end
    local stamp = Stamp(goals)
    if stamp ~= matchStamp then matchCache, matchStamp = {}, stamp end
    local known = matchCache[link]
    if known ~= nil then return known or nil end
    local info = ItemInfo(link)
    if not info then return nil end   -- not loaded yet: ask again later
    local result = false
    local goal = (info.classID == 2 or info.classID == 4) and OpenGoal(goals, info.equipLoc)
    -- Your AI picked it for this goal: it counts, whatever the score says.
    local pick = goal and goal.pickRank and goal.pickRank[tonumber(link:match("item:(%d+)"))]
    if goal and (pick or info.itemLevel >= goal.itemLevel) then
        local _, class = UnitClass("player")
        local from = ns.CanWearFrom(info.classID, info.subclassID, info.equipLoc, info.minLevel, class)
        local level = tonumber(UnitLevel("player")) or 1
        local stats = ns.ItemStatsOf(link)
        local key, weights = Weights()
        if from and from <= level and stats and (pick or next(stats)) and weights then
            local worn = WornStats(info.equipLoc, weights)
            local gain = ns.GearScore(stats, weights) - ns.GearScore(worn, weights)
            local places = ns.WORN_SLOTS[info.equipLoc]
            if pick or (gain > 0 and not ns.CostsShield(key, info.equipLoc) and Fits(stats, worn, weights, info, places and WornLink(places[1]))) then
                local spec = key:match("/(.+)$"):gsub("%-", " "):gsub("(%a)([%w]*)", function(a, b) return a:upper() .. b end)
                local lines = { pick and ("Your AI's pick %s for your plan's %s goal (item level %d+, you wear %s); this is %d."):format(
                    pick == 1 and "first" or ("#" .. pick), goal.word, goal.itemLevel, goal.worn and tostring(goal.worn) or "nothing", info.itemLevel)
                    or ("Meets your SecondOpinion plan: %s item level %d+ (you wear %s); this is %d."):format(
                    goal.word, goal.itemLevel, goal.worn and tostring(goal.worn) or "nothing", info.itemLevel) }
                local change = ns.ChangeText(stats, worn, weights, 3)
                if change ~= "" then lines[#lines + 1] = ("For %s: %s."):format(spec, change) end
                if from > level then lines[#lines + 1] = ("Wear it at level %d."):format(from) end
                if type(goal.why) == "string" and goal.why ~= "" then lines[#lines + 1] = "Plan: " .. goal.why end
                result = { goal = goal, itemLevel = info.itemLevel, from = from, soon = from > level or nil, pick = pick,
                    gain = gain, lines = lines, name = info.name }
            end
        end
    end
    matchCache[link] = result
    return result or nil
end

-- For other addons: the reason lines when `link` meets your plan, or nil.
function SecondOpinion_PlanMatch(link)
    local ok, match = pcall(ns.PlanMatch, link)
    if not (ok and match) then return nil end
    local copy = {}
    for i, line in ipairs(match.lines) do copy[i] = line end
    return copy
end

----------------------------------------------------------------------------
-- Where you meet items
----------------------------------------------------------------------------

local function AddToTooltip(tooltip, data)
    if not (tooltip and tooltip.AddLine) then return end
    local link
    if tooltip.GetItem then
        local ok, _, itemLink = pcall(tooltip.GetItem, tooltip)
        if ok and type(itemLink) == "string" and Usable(itemLink) then link = itemLink end
    end
    if not link and type(data) == "table" and Usable(data.id) and tonumber(data.id) then link = "item:" .. data.id end
    local match = link and ns.PlanMatch(link)
    if not match then return end
    for index, line in ipairs(match.lines) do
        if index == 1 then tooltip:AddLine(line, 0.4, 0.8, 1, true) else tooltip:AddLine(line, 0.8, 0.8, 0.8, true) end
    end
end

-- A quest's rewards: which one meets your plan (the best, if several).
local function QuestRewards(event)
    if not (GetNumQuestChoices and GetQuestItemLink) then return end
    local best
    for _, kind in ipairs({ "choice", "reward" }) do
        local count = kind == "choice" and (GetNumQuestChoices() or 0) or (GetNumQuestRewards and GetNumQuestRewards() or 0)
        for index = 1, count do
            local link = GetQuestItemLink(kind, index)
            local match = link and ns.PlanMatch(link)
            if match and (not best or match.gain > best.match.gain) then best = { link = link, match = match, kind = kind } end
        end
    end
    if not best then return end
    local how = best.kind == "choice" and (event == "QUEST_COMPLETE" and "choose it" or "a reward you can choose")
        or "you get it"
    ns.Print(("Quest reward %s meets your plan's %s goal (%s)."):format(best.link, best.match.goal.word, how))
end

-- Gear new in your bags that meets your plan, named once.
local told = {}
local function BagCheck()
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemLink) then return end
    local goals = ns.PlanGoals()
    if not goals or goals.open == 0 then return end
    local said = 0
    for bag = 0, 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local link = C_Container.GetContainerItemLink(bag, slot)
            if type(link) == "string" and not told[link] then
                local match = ns.PlanMatch(link)
                if match then
                    told[link] = true
                    if said < 3 then
                        said = said + 1
                        ns.Print(("%s in your bags meets your plan's %s goal: %s."):format(link, match.goal.word,
                            match.soon and ("wear it at level " .. match.from) or "equip it"))
                    end
                elseif ItemInfo(link) then
                    told[link] = true   -- looked at: not again
                end
            end
        end
    end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP", "BAG_UPDATE_DELAYED",
        "QUEST_DETAIL", "QUEST_COMPLETE" }) do
    pcall(events.RegisterEvent, events, event)
end
local bagSoon = false
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
                ns.Try("PlanTooltip", AddToTooltip, tooltip, data)
            end)
        end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" or event == "PLAYER_LEVEL_UP" then
        ns.ForgetPlanMatches()
        told = {}
    elseif event == "QUEST_DETAIL" or event == "QUEST_COMPLETE" then
        ns.Try("QuestRewards", QuestRewards, event)
    elseif event == "BAG_UPDATE_DELAYED" and not bagSoon then
        -- Once things settle (looting several at once).
        bagSoon = true
        local function Run() bagSoon = false; ns.Try("PlanBags", BagCheck) end
        if C_Timer and C_Timer.After then C_Timer.After(1, Run) else Run() end
    end
end)

-- For the report: gear for sale (from AuctionMate) that meets each open
-- gear goal, so the AI can choose and answer with pick= (its picks are
-- then marked first in the game). Nil without open gear goals.
local function Money(copper)
    copper = math.floor(tonumber(copper) or 0)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "g" end
    if s > 0 then parts[#parts + 1] = s .. "s" end
    if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "c" end
    return table.concat(parts, " ")
end

function ns.ShopPart()
    local goals = ns.PlanGoals()
    if not goals or (goals.open or 0) == 0 then return nil end
    local lines = { "## Gear for sale that meets their plan (from the AuctionMate addon)" }
    local function Add(text) lines[#lines + 1] = text end
    if type(AuctionMate_GearChoices) ~= "function" then
        Add("- Not available: AuctionMate isn't on. Suggest gear by name, and leave pick= out.")
        Add("")
        return lines
    end
    local ok, choices = pcall(AuctionMate_GearChoices)
    if not (ok and type(choices) == "table") then
        Add("- AuctionMate was still looking through its prices when this report was made: make the report again in a few seconds for the list. Until then, suggest gear by name and leave pick= out.")
        Add("")
        return lines
    end
    if GetMoney then Add("- They have " .. Money(GetMoney()) .. " to spend.") end
    Add("- Only items they can wear now, that reach the goal's item level, score better for their talent path than what they wear, and don't lower their main stat or armour type. Prices are what each usually sells for on their realm" ..
        (choices.when and (" (AuctionMate's look at " .. choices.when .. ")") or "") .. ".")
    if (tonumber(choices.waiting) or 0) > 0 then
        Add(("- %d items were still loading from the game when this was made, so this list may be short: making the report again in a minute may list more."):format(choices.waiting))
    end
    Add("- Choose the best 1-3 per goal for their path and money (look items up on Wowhead's WoW Forever pages if unsure), and put their item numbers on that gear step: `pick=12345, 67890`. The game shows your picks first.")
    for _, goal in ipairs(choices.goals or {}) do
        local last = type(goal.picks) == "table" and #goal.picks > 0 and ("; last picks: " .. table.concat(goal.picks, ", ")) or ""
        Add(("### %s: item level %d+ (they wear %s%s)"):format(tostring(goal.word), tonumber(goal.itemLevel) or 0,
            goal.worn and ("item level " .. goal.worn) or "nothing", last))
        if #(goal.items or {}) == 0 then
            Add("- Nothing for sale that meets it now.")
        else
            for _, item in ipairs(goal.items) do
                Add(("- %s (item %d), item level %d: %s; about %s%s"):format(tostring(item.name), tonumber(item.id) or 0,
                    tonumber(item.itemLevel) or 0, item.change ~= "" and item.change or "fills an empty slot",
                    Money(item.price), item.pick and " (picked last time)" or ""))
            end
        end
    end
    Add("")
    return lines
end

-- AuctionMate looks through its prices in the background: start it soon
-- after login, so the list is ready when you ask your AI.
if CreateFrame and C_Timer then
    local warm = CreateFrame("Frame")
    warm:RegisterEvent("PLAYER_ENTERING_WORLD")
    warm:SetScript("OnEvent", function(self)
        self:UnregisterAllEvents()
        C_Timer.After(20, function()
            if type(AuctionMate_GearChoices) == "function" and ns.PlanGoals() then pcall(AuctionMate_GearChoices) end
        end)
    end)
end
