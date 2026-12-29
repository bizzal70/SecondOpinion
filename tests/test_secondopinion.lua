-- SecondOpinion end to end, for a level 24 Forever paladin: fights are
-- recorded (casts, failed presses, the damage meter after the fight, a
-- death and its recap), the window lists what to fix with its evidence,
-- the periods and check-in work, and Ask my AI holds the report.
local function check(cond, what) if not cond then error("CHECK FAILED: " .. what, 2) end; io.write("pass  ", what, "\n") end

-- The game, as far as SecondOpinion looks at it.
CLASS = "PALADIN"
local now = 1000
GetTime = function() return now end
local function Wait(seconds) now = now + seconds end
date = os.date
CLOCK = 100000
time = function() return CLOCK end
UnitName = function(unit) if unit == "target" then return TARGET end return "Bizzal" end
GetCurrentRegionName = function() return "US" end
GetRealmName = function() return "" end
UnitRace = function() return "Human" end
UnitLevel = function(unit) if unit == "target" then return 23 end return 24 end
GetRealZoneText = function() return "Westfall" end
UnitXP = function() return 500 end
UnitXPMax = function() return 2000 end
GetMoney = function() return 123456 end
TARGET = "Defias Pillager"
UnitExists = function() return TARGET ~= nil end
UnitCanAttack = function() return true end
UnitIsDead = function() return false end
UnitClassification = function() return "normal" end
UnitHealth = function() return 300 end
UnitHealthMax = function() return 400 end
UnitPowerMax = function() return 300 end
UnitStat = function(_, i) return 10, 20 + i end
UnitArmor = function() return 100, 500 end
UnitAttackPower = function() return 200, 20, 0 end
GetCritChance = function() return 5 end
UnitGUID = function() return "Player-1" end
issecretvalue = function(v) return type(v) == "table" and v.secret == true end
local ITEMS = {
    [1] = { "Old Cap", 8 }, [5] = { "Chain Vest", 22 }, [7] = { "Chain Leggings", 21 }, [8] = { "Boots", 20 },
    [16] = { "Two-Handed Sword", 23 },
}
GetInventoryItemLink = function(_, slot)
    local item = ITEMS[slot]
    if item then return "|Hitem:" .. slot .. ":0:0|h[" .. item[1] .. "]|h" end
end
GetItemInfo = function(link)
    for slot, item in pairs(ITEMS) do
        if link:find(item[1], 1, true) then return item[1], link, 2, item[2], 10, "Armor", "Mail", 1, "INVTYPE_CHEST" end
    end
end
-- Spellbook: line 1 is General, line 2 the class.
local BOOK = { { "Auto Attack" }, { "Holy Strike", "Judgement", "Seal of Righteousness", "Consecration", "Holy Light" } }
C_SpellBook = {
    GetNumSpellBookSkillLines = function() return #BOOK end,
    GetSpellBookSkillLineInfo = function(line)
        local offset = 0
        for i = 1, line - 1 do offset = offset + #BOOK[i] end
        return { itemIndexOffset = offset, numSpellBookItems = #BOOK[line] }
    end,
    GetSpellBookItemInfo = function() return { isPassive = false } end,
    GetSpellBookItemName = function(index)
        for _, line in ipairs(BOOK) do
            if index <= #line then return line[index] end
            index = index - #line
        end
    end,
}
local SPELLS = { [1] = "Holy Strike", [2] = "Judgement", [3] = "Seal of Righteousness", [4] = "Consecration", [9] = "Fire Bolt" }
C_Spell.GetSpellName = function(id) return SPELLS[id] end
ACTIONS[1] = { kind = "spell", id = 1 }
ACTIONS[2] = { kind = "spell", id = 2 }
ACTIONS[3] = { kind = "macro", id = 1 }
MACROS[1] = { name = "Seal", icon = 1, body = "#showtooltip\n/cast Seal of Righteousness" }
-- Talents: 15 points, mostly Retribution as the build has them.
GetNumTalentTabs = function() return 3 end
local TABS = { "Holy", "Protection", "Retribution" }
local TALENTS = { Holy = {}, Protection = { { "Toughness", 3, 5 } },
    Retribution = { { "Benediction", 5, 5 }, { "Improved Judgement", 2, 2 }, { "Improved Seal of the Crusader", 0, 3 }, { "Deflection", 5, 5 } } }
GetTalentTabInfo = function(tab) return nil, TABS[tab] end
GetNumTalents = function(tab) return #TALENTS[TABS[tab]] end
GetTalentInfo = function(tab, i) local t = TALENTS[TABS[tab]][i]; return t[1], nil, nil, nil, t[2], t[3] end
UnitCharacterPoints = function() return 0 end
C_AddOns = { IsAddOnLoaded = function() return false end, DoesAddOnExist = function() return false end,
    GetAddOnMetadata = function() return "test" end }
-- The damage meter, hidden for the first read after a fight (as Forever does).
local SECRET = { secret = true }
MeterHidden = 0
local function Session(kind)
    local hidden = MeterHidden > 0
    local amounts = { DamageDone = 900, HealingDone = 100, DamageTaken = 400, AvoidableDamageTaken = 80, Interrupts = 0 }
    return {
        durationSeconds = 12, totalAmount = amounts[kind],
        combatSources = { { isLocalPlayer = true, totalAmount = hidden and SECRET or amounts[kind], amountPerSecond = 75, deathRecapID = DEATH_RECAP or 0 } },
    }
end
Enum = Enum or {}
Enum.DamageMeterType = { DamageDone = 0, HealingDone = 2, DamageTaken = 7, AvoidableDamageTaken = 8, Interrupts = 5 }
Enum.DamageMeterSessionType = { Overall = 0, Current = 1 }
C_DamageMeter = {
    IsDamageMeterAvailable = function() return true, "" end,
    GetAvailableCombatSessions = function() return { { sessionID = 3, name = "fight" } } end,
    GetCombatSessionFromID = function(_, kind)
        for name, value in pairs(Enum.DamageMeterType) do if value == kind then return Session(name) end end
    end,
    GetCombatSessionSourceFromID = function(_, kind)
        if kind == Enum.DamageMeterType.DamageDone then
            if MeterHidden > 0 then MeterHidden = MeterHidden - 1 end
            return { totalAmount = 900, combatSpells = { { spellID = 1, totalAmount = 500 }, { spellID = 2, totalAmount = 400 } } }
        end
        if kind == Enum.DamageMeterType.AvoidableDamageTaken then
            return { totalAmount = 80, combatSpells = { { spellID = 9, totalAmount = 80, creatureName = "Riverpaw Mystic", isAvoidable = true } } }
        end
        return { totalAmount = 0, combatSpells = {} }
    end,
}
C_DeathRecap = { GetRecapEvents = function()
    return { { timestamp = 10, spellName = "Fire Bolt", sourceName = "Riverpaw Mystic", amount = 120, currentHP = 40 },
        { timestamp = 8, event = "SWING_DAMAGE", sourceName = "Riverpaw Brute", amount = 60, currentHP = 160 } }
end }

local ns = LoadAddon(ADDON_DIR, "SecondOpinion")
Fire("ADDON_LOADED", "SecondOpinion")
Fire("PLAYER_LOGIN")
RunAfters()
check(SecondOpinionMinimapButton and SecondOpinionMinimapButton.__shown, "the minimap button shows")
check(ns.session == 1, "the first login is session 1")
check(type(SecondOpinionChar) == "table" and ns.Char() == SecondOpinionChar, "the character's data is in its own saved file")
-- A /reload (Save the file reloads) keeps the session.
Fire("PLAYER_LOGOUT")
Fire("PLAYER_LOGIN")
RunAfters()
check(ns.session == 1, "a /reload is still the same session")

-- A fight: an opener just before, casts, an idle stretch, failed presses.
local function Fight(opts)
    opts = opts or {}
    Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a", 3)
    Wait(1)
    IN_COMBAT = true
    Fire("PLAYER_REGEN_DISABLED")
    Wait(0.5); Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a", 1)
    for _ = 1, opts.errors or 0 do Fire("UI_ERROR_MESSAGE", 50, "Out of range."); Fire("UNIT_SPELLCAST_FAILED", "player", "a", 2) end
    Wait(opts.idle or 1.5); Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a", 2)
    Wait(1.5); Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a", 1)
    Wait(1.5)
    if opts.die then DEATH_RECAP = 7; Fire("PLAYER_DEAD") end
    IN_COMBAT = false
    Fire("PLAYER_REGEN_ENABLED")
    -- The meter reads (and retries while it's hidden).
    for _ = 1, 6 do RunAfters() end
    DEATH_RECAP = nil
end

MeterHidden = 1
Fight({ errors = 3, idle = 6 })
local char = ns.Char()
check(#char.fights == 1, "a fight is recorded")
local f = char.fights[1]
check(f.casts[1].spell == "Seal of Righteousness" and f.casts[1].t < 0, "the opener cast just before the fight counts, at a negative time")
check(f.errors["Out of range."] == 3 and f.fails["Judgement"] == 3, "failed presses and the game's reason are counted")
check(f.idle and f.idle > 4, "the stretch with nothing cast counts as idle (" .. tostring(f.idle) .. ")")
check(f.meter and f.meter.DamageDone and f.meter.DamageDone.total == 900, "the damage meter is read once it stops hiding the numbers")
check(f.meter.DamageDone.spells[1].spell == "Holy Strike", "damage by spell, biggest first")
check(f.meter.AvoidableDamageTaken and f.meter.AvoidableDamageTaken.total == 80, "avoidable damage is read")
check(f.session == 1, "the fight belongs to this session")

Fight({ errors = 3, idle = 6 })
Fight({ die = true })
check(char.fights[3].died and char.fights[3].recap and #char.fights[3].recap == 2, "a death keeps the game's death recap")
check(char.fights[3].recap[1].spell == "melee hit" and char.fights[3].recap[2].spell == "Fire Bolt", "the recap runs oldest hit first, melee named")

-- The analysis.
local a = ns.Analyze("checkin")
local titles = {}
for _, finding in ipairs(a.findings) do titles[#titles + 1] = finding.level .. ": " .. finding.title end
local all = table.concat(titles, " | ")
check(all:find("fix: 6 presses failed: out of range", 1, true), "six out-of-range presses are a fix-first finding: " .. all)
check(all:find("fix: Died 1 time", 1, true), "a death is a fix-first finding")
check(all:find("Idle", 1, true), "idle time is a finding")
check(all:find("damage you could have avoided", 1, true), "avoidable damage is a finding")
check(all:find("2 spells not on your bars", 1, true), "Consecration and Holy Light are on no bar; the Seal is in a macro, Auto Attack is General: " .. all)
check(all:find("empty gear slot", 1, true), "empty gear slots are a finding")
check(all:find("item well below your level", 1, true), "an item 16 levels below is a finding")
check(all:find("Try TalentMate", 1, true), "TalentMate is suggested when it isn't installed")
check(a.findings[1].level == "fix", "fix-first findings come first")
local deathFinding
for _, finding in ipairs(a.findings) do if finding.title:find("Died") then deathFinding = finding end end
check(deathFinding.saw:find("Fire Bolt from Riverpaw Mystic", 1, true), "the death finding names the last hit")
check(a.check and a.check.build.id == "paladin-ret-leveling", "the talents are checked against the Retribution build")

-- The window.
local function AllTexts()
    local found = {}
    for _, r in ipairs(regions) do
        if r.__text and r.__shown ~= false and r.__parent.__shown ~= false then found[#found + 1] = r.__text end
    end
    return table.concat(found, " | ")
end
local function Button(pattern)
    for _, frame in ipairs(Frames()) do
        if rawget(frame, "label") and frame.label.__text and frame.label.__text:find(pattern) then return frame end
    end
end
SlashCmdList.SECONDOPINION("")
check(SecondOpinionWindow and SecondOpinionWindow.__shown, "/so opens the window")
local texts = AllTexts()
check(texts:find("Fix first", 1, true) and texts:find("Worth doing", 1, true), "the list has Fix first and Worth doing")
check(texts:find("Your fights (3)", 1, true), "the fights are listed")
check(texts:find("All 3 fights", 1, true) and texts:find("at a glance", 1, true), "the first fights row sums them all up")
do
    local r = ns.Readable("Shannbizz (Tailoring) can make a Sash for your Waist: +4 Spell Power. Bizzaal can make Boots for your Feet: +5 Armor. And 4 more.")
    local n = select(2, r:gsub("\n", ""))
    check(n == 2 and r:find("|cffffe39aShannbizz (Tailoring) can make a Sash for your Waist:|r +4 Spell Power.", 1, true),
        "a wall of sentences becomes one point a line, with the part before the colon picked out: " .. r)
    check(ns.Readable("One sentence only.") == "One sentence only." and ns.Readable("a\nb. C") == "a\nb. C", "short text and text in lines stay as they are")
end
check(texts:find("Your character", 1, true) and texts:find("Talents: Retribution", 1, true), "the character rows include the talent build")
check(texts:find("What we saw", 1, true) and texts:find("What to do", 1, true), "the details show what was seen and what to do")
check(texts:find("Since my change", 1, true) and texts:find("This session", 1, true) and texts:find("Last 20", 1, true), "the three periods are in the title bar")

-- Check in: the period starts over.
-- The first line for a new player has words, and points only at what's there.
do
    local kept = ns.Char().fights
    ns.Char().fights = {}
    ns.RefreshWindow()
    local text = AllTexts()
    check(text:find("How SecondOpinion works", 1, true), "getting started: the line has a name")
    check(text:find("Play 3 fights", 1, true) and text:find("After 3 fights, Get a plan from SecondOpinion is in this list", 1, true), "getting started: says when the plan line comes")
    ns.Char().fights = kept
    ns.RefreshWindow()
end
-- The controller's cursor arriving on a line is never a press.
do
    local window, kept, own, made = SecondOpinionWindow, ns.Char().fights, ns.UseOwnPlan, 0
    ns.UseOwnPlan = function() made = made + 1 return nil, "test" end
    local first = window.padFirst()
    check(first and first.item and first:IsShown() and first.name.__text ~= "", "the cursor starts on a line of the list")
    window.SmartNavigationOnSelect(window, { lookRow = { item = { kind = "ownplan", key = "ownplan" } } })
    check(made == 0, "arriving on Get a plan chooses it")
    window.SmartNavigationOnSelect(window, { lookRow = { item = { kind = "ownplan", key = "ownplan" } } })
    check(made == 0, "arriving again, or on the line chosen from the start, makes nothing")
    ns.UseOwnPlan = own
    ns.RefreshWindow()
    -- A page over the list keeps the cursor.
    ns.ShowAsk()
    check(window.padFirst() == nil, "a page over the list: the cursor isn't put behind it")
    for _, frame in ipairs(Frames()) do if rawget(frame, "padCover") and frame.__shown then frame:Hide() end end
    check(window.padFirst() ~= nil, "and with the page gone it has a line again")
end
Button("^I changed something$").__scripts.OnClick(Button("^I changed something$"))
check(Button("^Undo$") ~= nil, "after marking a change, the button visibly says Undo")
local function ButtonCount()
    for _, region in ipairs(regions) do
        if region.__parent == SecondOpinionMinimapButton and region.__text ~= nil then return region.__text end
    end
end
check(ns.FightsSinceAsk() == 0, "checking in starts the count over")
check(ButtonCount() == "", "and the minimap button's number goes away at once: " .. tostring(ButtonCount()))
check(AllTexts():find("Getting started", 1, true) == nil or #ns.Analyze("checkin").fights == 0, "since check-in has no fights")
Fight({})
check(ns.FightsSinceAsk() == 1, "a new fight counts since the check-in")
check(tostring(ButtonCount()):find("1", 1, true) ~= nil, "a fight puts the number back up straight away: " .. tostring(ButtonCount()))
check(#ns.Analyze("session").fights == 4, "this session still has every fight")

-- Ask my AI.
Button("^Ask my AI$").__scripts.OnClick(Button("^Ask my AI$"))
local report = ns.SavedReportText()
check(report:find("NOT WoW Classic", 1, true), "the report tells the AI it's Forever, not Classic")
check(report:find("## How am I doing? (Since my change)", 1, true), "the report has the findings for the period")
check(report:find("To the AI reading this", 1, true) < report:find("## How am I doing?", 1, true), "the instructions to the AI come first, then the findings")
check(report:find("## Talent build check", 1, true), "the report has the talent build check")
check(report:find("## Last 30 days", 1, true) and report:find("- " .. os.date("%Y-%m-%d") .. ": level 24, ", 1, true), "the report has today in the 30-day history")
check(report:find("Everything it looked for could be read", 1, true) or report:find("## What SecondOpinion could read", 1, true), "what couldn't be read is listed")
check(AllTexts():find("|cffffd100Copy|r and paste it into any AI chat", 1, true), "Ask my AI says how to copy it")
check(not Button("^Save %(reloads%)$").__shown and Button("^Copy$").__shown, "the page leads with Copy; Save waits under Other ways")
check(not AllTexts():find("WTF\\Account", 1, true), "and the file path isn't on the first page")
Button("^Other ways$").__scripts.OnClick(Button("^Other ways$"))
check(Button("^Save %(reloads%)$").__shown, "Other ways shows Save")
local promptOnTop = false
for _, f in ipairs(Frames()) do
    if f.__scripts and f.__scripts.OnEscapePressed and f.GetText and tostring(f:GetText()):sub(1, #ns.ASK_PROMPT) == ns.ASK_PROMPT then promptOnTop = true end
end
check(promptOnTop and ns.ASK_PROMPT:find("SO-PLAN", 1, true), "what to ask is at the top of the report to copy, and asks for the SO-PLAN block")
check(AllTexts():find("Save (reloads)", 1, true), "Ask my AI has the Save button, which says it reloads")
check(Button("^Paste my AI's answer$") ~= nil, "and a way to paste the answer back")
check(SecondOpinionDB.reportPeriod == "checkin", "the saved file holds the period asked about")
check(type(SecondOpinionReport) == "table" and #SecondOpinionReport.lines > 10, "Ask my AI also fills the per-character report file, one line per string")
check(SecondOpinionReport.lines[1] == ns.REPORT_ABOUT and SecondOpinionReport.about == ns.REPORT_ABOUT, "the note to the AI is the file's first line")
check(table.concat(SecondOpinionReport.lines, "\n", 3) == report, "the file's lines are the whole report, in order")
check(SecondOpinionDB.report == nil, "the report isn't kept twice in the shared file")
check(AllTexts():find("the SecondOpinion.lua in the Bizzal folder under World of Warcraft\\_forever_\\WTF\\Account", 1, true) ~= nil, "Ask my AI names the file to give the AI")
local reloaded = false
ReloadUI = function() reloaded = true end
IN_COMBAT = true
Button("^Save %(reloads%)$").__scripts.OnClick(Button("^Save %(reloads%)$"))
check(not reloaded and not (ns.ReloadCard() and ns.ReloadCard():IsShown()), "Save doesn't reload in a fight")
IN_COMBAT = false
Button("^Save %(reloads%)$").__scripts.OnClick(Button("^Save %(reloads%)$"))
do
    local card = ns.ReloadCard()
    local function Close() card:Hide(); if card.__scripts.OnHide then card.__scripts.OnHide(card) end end
    check(card:IsShown() and not reloaded and not SecondOpinionWindow:IsShown() and SecondOpinionDB.savePending, "Save opens the reload card, and never reloads by itself")
    check(card.go.__scripts.OnClick == nil and card.go == SecondOpinionReloadGo and card.go.__attributes.macrotext == "/reload", "its button runs nothing of ours, by a name our other addons leave Y to")
    Close()
    check(SecondOpinionDB.savePending == nil and SecondOpinionWindow:IsShown(), "Later: nothing is left waiting, and the Ask page is back")
    Button("^Save %(reloads%)$").__scripts.OnClick(Button("^Save %(reloads%)$"))
    card.__scripts.OnEvent(card, "PLAYER_REGEN_DISABLED")
    check(not card:IsShown() and PRINTED[#PRINTED]:find("/reload after it", 1, true) and SecondOpinionDB.savePending, "a fight closes the card, and /reload after it still finishes")
end
ReloadUI = nil
-- After the reload: it says whether the file was written.
local printedBefore = #PRINTED
Fire("PLAYER_LOGOUT"); Fire("PLAYER_LOGIN"); RunAfters()
check(table.concat(PRINTED, " ", printedBefore + 1):find("report saved", 1, true), "after Save the file, it says the report was saved")
local savedReport = SecondOpinionReport
SecondOpinionDB.savePending = CLOCK
SecondOpinionReport = nil
printedBefore = #PRINTED
Fire("PLAYER_LOGOUT"); Fire("PLAYER_LOGIN")
check(table.concat(PRINTED, " ", printedBefore + 1):find("wasn't saved", 1, true), "when the game didn't write the file (no restart yet), it says to restart")
RunAfters()
SecondOpinionReport = SecondOpinionReport or savedReport
-- B leaves the Ask page before closing the window.
ns.ShowAsk()
check(SecondOpinionWindow.padBack() == true and SecondOpinionWindow.__shown, "B closes the Ask page first, not the window")
check(SecondOpinionWindow.padBack() == false, "with no page open, B closes the window")
local realUnitName = UnitName
UnitName = function(unit) if unit == "player" then return "Shannizz", "Wolfbane" end return realUnitName(unit) end
check(ns.FolderName() == "Shannizz-Wolfbane", "the folder name has the surname, like the game's character folder")
UnitName = realUnitName
SecondOpinionReport = nil
ns.WriteReport()
check(SecondOpinionReport and #SecondOpinionReport.lines > 10, "the logout report fills the file too")
-- The refresh while playing: one part a frame, each part timed.
SecondOpinionReport = nil
local clockNow = 0
debugprofilestop = function() clockNow = clockNow + 5; return clockNow end
local queued = #AFTERS
ns.RefreshSpread()
check(SecondOpinionReport == nil and #AFTERS == queued + 1, "the refresh takes the snapshot, then waits a frame")
table.remove(AFTERS)()
check(SecondOpinionReport == nil and #AFTERS == queued + 1, "reads the fights, then waits another frame")
table.remove(AFTERS)()
check(SecondOpinionReport and #SecondOpinionReport.lines > 10, "then writes the report")
local perf = SecondOpinionDB.perf or {}
check(perf.snapshot and perf.analyze and perf.build, "and keeps how long each part took")
debugprofilestop = nil

-- The line in chat after a fight, when ticked.
SecondOpinionDB.afterFight = true
local before = #PRINTED
Fight({})
local said = table.concat(PRINTED, " ", before + 1)
check(said:find("a second", 1, true) and said:find("idle", 1, true), "after a fight, one line sums it up: " .. said)

-- The minimap button: right-click asks.
SecondOpinionWindow:Hide()
SecondOpinionMinimapButton.__scripts.OnClick(SecondOpinionMinimapButton, "RightButton")
check(SecondOpinionWindow.__shown, "right-click on the minimap button opens the window at Ask my AI")

-- Leveling pace, from SessionRecap.
check(ns.SavedReportText():find("Not available: SessionRecap is not installed", 1, true), "without SessionRecap the report says the pace isn't available")
C_AddOns.IsAddOnLoaded = function(name) return name == "SessionRecap" end
SessionRecapCharDB = {
    current = { start = CLOCK - 3600, last = CLOCK, away = 0, xp = 6000, levels = 1, quests = 7, deaths = 2, flying = 900, flights = 2, earned = 50000, spent = 10000 },
    history = { { start = 0, last = 7200, xp = 24000 }, { start = 0, last = 300, xp = 99999 } },
}
local pace = ns.Pace()
check(pace and pace.xpHour == 6000, "experience an hour from SessionRecap's session (" .. tostring(pace and pace.xpHour) .. ")")
check(pace.usualXPHour == 12000, "the usual pace leaves out sessions under 10 minutes")
check(pace.fightSeconds > 0 and pace.fightShare < 5, "time in fights comes from SecondOpinion's own fights")
check(pace.flyShare == 25, "a quarter of the session was flying")
local paced = ns.Analyze("session")
local found = {}
for _, finding in ipairs(paced.findings) do found[#found + 1] = finding.title .. ": " .. finding.saw end
found = table.concat(found, " | ")
check(found:find("Experience an hour down 50%", 1, true), "a slower session than usual is a finding: " .. found)
check(found:find("2 deaths (each one costs the run back)", 1, true) and found:find("25% of the time flying", 1, true), "it says what the session had in it")
check(found:find("Only 1% of your play time is fighting", 1, true) or found:find("of your play time is fighting", 1, true), "little time in fights is a finding")
SlashCmdList.SECONDOPINION("ask")
check(ns.SavedReportText():find("## Leveling pace (from the SessionRecap addon)", 1, true) and ns.SavedReportText():find("6000 an hour", 1, true), "the report has the leveling pace")
check(AllTexts():find("Leveling pace", 1, true), "the window lists the leveling pace under Your character")

-- Other units' casts don't reach the recorder (registered for the player only).
local castsBefore = #char.fights
IN_COMBAT = true
Fire("PLAYER_REGEN_DISABLED")
Fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "a", 1)
Fire("UNIT_SPELLCAST_SUCCEEDED", "nameplate3", "a", 1)
Wait(5)
IN_COMBAT = false
Fire("PLAYER_REGEN_ENABLED")
for _ = 1, 6 do RunAfters() end
check(#char.fights[#char.fights].casts == 0, "casts by party members and nameplates aren't counted as yours")

-- The saved report follows along while playing; logging out changes nothing
-- (by then the game has emptied the character: no gear, no talents).
SecondOpinionReport = nil
Wait(40)
Fight({})
RunAfters()
check(ns.SavedReportText() and ns.SavedReportText():find("SecondOpinion report", 1, true), "after a fight the saved report is refreshed")
local kept = ns.SavedReportText()
local gearBefore = 0
for _, piece in ipairs(ns.Char().snapshot.gear) do if not piece.empty then gearBefore = gearBefore + 1 end end
local realLink = GetInventoryItemLink
GetInventoryItemLink = function() return nil end
Fire("PLAYER_LOGOUT")
RunAfters()
local gearAfter = 0
for _, piece in ipairs(ns.Char().snapshot.gear) do if not piece.empty then gearAfter = gearAfter + 1 end end
check(gearBefore > 0 and gearAfter == gearBefore, "logging out doesn't overwrite the snapshot with an empty character")
check(ns.SavedReportText() == kept, "logging out doesn't rewrite the report")
GetInventoryItemLink = realLink
Fire("PLAYER_LOGIN")
RunAfters()

-- Gear the game hasn't loaded yet (0.15.3): keeps what the last snapshot
-- knew, says so when there's nothing, and looks again a few seconds later.
do
    pcall(ns.TakeSnapshot)
    local function Find(snap, slot)
        for _, g in ipairs(snap.gear or {}) do if g.slot == slot then return g end end
    end
    check(Find(ns.Char().snapshot, "Chest").name == "Chain Vest" and Find(ns.Char().snapshot, "Chest").id == 5, "a loaded item keeps its name and id")
    local realInfo, realLink = GetItemInfo, GetInventoryItemLink
    local loaded = false
    GetItemInfo = function(link) if loaded then return realInfo(link) end end
    -- Forever's links for items not loaded have an empty name.
    GetInventoryItemLink = function(_, slot)
        if slot == 5 then return "|Hitem:5:0:0|h[]|h" end
        if slot == 7 then return "|Hitem:77:0:0|h[]|h" end
        return realLink(_, slot)
    end
    AFTERS = {}
    pcall(ns.TakeSnapshot)
    local snap = ns.Char().snapshot
    check(Find(snap, "Chest").name == "Chain Vest" and Find(snap, "Chest").level == 22, "the same item, not loaded yet, keeps what was known")
    check(Find(snap, "Legs").loading and not Find(snap, "Legs").level, "a different item not loaded yet is marked as loading")
    check(ns.BuildReport({}):find("Legs: an item (the game hadn't loaded its details yet)", 1, true), "the report says so instead of a blank")
    check(#AFTERS == 1, "and it looks again shortly (" .. #AFTERS .. ")")
    pcall(ns.TakeSnapshot)
    check(#AFTERS == 1, "only one look again at a time")
    loaded = true
    ITEMS[7] = { "Chain Leggings", 21 }
    GetInventoryItemLink = realLink
    RunAfters()
    check(Find(ns.Char().snapshot, "Legs").name == "Chain Leggings" and not Find(ns.Char().snapshot, "Legs").loading, "the next look fills it in")
    GetItemInfo = realInfo
    pcall(ns.TakeSnapshot)
end

-- A rotation macro's "not ready" presses are explained, not blamed.
ns.Char().fights = {}
MACROS[2] = { name = "Ret Rotation", icon = 1, body = "#showtooltip Judgement\n/castsequence reset=combat Seal of Righteousness, Holy Strike\n/cast Judgement" }
pcall(ns.TakeSnapshot)
local function NotReadyFight()
    IN_COMBAT = true
    Fire("PLAYER_REGEN_DISABLED")
    Wait(0.5); Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a", 1)
    for _ = 1, 3 do Fire("UI_ERROR_MESSAGE", 50, "Spell is not ready yet."); Fire("UNIT_SPELLCAST_FAILED", "player", "a", 2) end
    Wait(1.5); Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a", 2)
    Wait(1.5)
    IN_COMBAT = false
    Fire("PLAYER_REGEN_ENABLED")
    for _ = 1, 6 do RunAfters() end
end
NotReadyFight(); NotReadyFight()
local r = ns.Analyze("recent")
local rotationText = ""
for _, finding in ipairs(r.findings) do rotationText = rotationText .. finding.level .. ": " .. finding.title .. ": " .. (finding.saw or "") .. " | " end
check(rotationText:find("good: Your Ret Rotation macro's \"not ready\" messages are harmless", 1, true)
    and not rotationText:find("presses failed: pressed before it was ready", 1, true),
    "not-ready presses from a rotation macro are explained as harmless: " .. rotationText)
check(rotationText:find("mostly Judgement (6 failed casts)", 1, true), "with the spell's own failed-cast count: " .. rotationText)
MACROS[2] = nil
pcall(ns.TakeSnapshot)
r = ns.Analyze("recent")
rotationText = ""
for _, finding in ipairs(r.findings) do rotationText = rotationText .. finding.title .. ": " .. (finding.saw or "") .. " | " end
check(rotationText:find("6 presses failed: pressed before it was ready", 1, true)
    and rotationText:find("Judgement failed most often: 6 failed casts", 1, true),
    "without such a macro they're a finding, with the count named plainly: " .. rotationText)

-- A warrior's Charge Rage: "You are in combat" while running in and
-- Bloodrage "not ready" are by design (0.15.2), with Tank Fill beside it.
do
    ns.Char().fights = {}
    MACROS[3] = { name = "Charge Rage", icon = 1, body = "#showtooltip [combat] Revenge; [nostance:1] Battle Stance; Charge\n/startattack [harm,nodead]\n/cast [combat,stance:2] Bloodrage\n/cast [combat,nostance:2] Defensive Stance; [combat] Revenge; [nostance:1] Battle Stance; Charge" }
    MACROS[4] = { name = "Tank Fill", icon = 1, body = "#showtooltip Sunder Armor\n/startattack [harm,nodead]\n/cast [nostance:2] Defensive Stance; Sunder Armor" }
    SPELLS[100] = "Charge"; SPELLS[2687] = "Bloodrage"; SPELLS[7386] = "Sunder Armor"
    pcall(ns.TakeSnapshot)
    local function ChargeFight()
        IN_COMBAT = true
        Fire("PLAYER_REGEN_DISABLED")
        Wait(0.2); Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a", 100)
        for _ = 1, 3 do Fire("UI_ERROR_MESSAGE", 50, "You are in combat"); Fire("UNIT_SPELLCAST_FAILED", "player", "a", 100) end
        Wait(1.5); Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a", 7386)
        for _ = 1, 2 do Fire("UI_ERROR_MESSAGE", 50, "Ability is not ready yet."); Fire("UNIT_SPELLCAST_FAILED", "player", "a", 2687) end
        Fire("UI_ERROR_MESSAGE", 50, "Not enough rage"); Fire("UNIT_SPELLCAST_FAILED", "player", "a", 7386)
        Wait(1.5)
        IN_COMBAT = false
        Fire("PLAYER_REGEN_ENABLED")
        for _ = 1, 6 do RunAfters() end
    end
    ChargeFight(); ChargeFight()
    local text = ""
    for _, finding in ipairs(ns.Analyze("recent").findings) do text = text .. finding.level .. ": " .. finding.title .. ": " .. (finding.saw or "") .. " | " end
    check(text:find("good: Your Charge Rage macro's failed presses are harmless", 1, true), "Charge Rage's refusals are explained as harmless: " .. text)
    check(text:find("6 times \"You are in combat\"", 1, true) and text:find("and 4 times a spell that wasn't ready", 1, true), "with both kinds counted: " .. text)
    check(not text:find("presses failed: You are in combat", 1, true), "\"You are in combat\" isn't a finding then")
    local said
    local realPrint = ns.Print
    ns.Print = function(s) said = s end
    ns.AfterFightLine(ns.Char().fights[#ns.Char().fights])
    ns.Print = realPrint
    check(said and said:find("1 failed press", 1, true) and not said:find("6 failed", 1, true), "the line after a fight counts only the real one: " .. tostring(said))
    -- Without a Charge macro, "You are in combat" is a real refusal.
    MACROS[3] = nil
    pcall(ns.TakeSnapshot)
    text = ""
    for _, finding in ipairs(ns.Analyze("recent").findings) do text = text .. finding.title .. " | " end
    check(not text:find("Charge Rage", 1, true), "without the macro it isn't excused: " .. text)
    MACROS[4] = nil
    pcall(ns.TakeSnapshot)
    ns.Char().fights = {}
end

-- Idle time and slow starts aren't swung by one odd fight.
ns.Char().fights = {}
local function Quick(firstAt, length)
    IN_COMBAT = true
    Fire("PLAYER_REGEN_DISABLED")
    if firstAt then
        Wait(firstAt); Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a", 1)
        Wait(1.5); Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a", 2)
        Wait(length - firstAt - 1.5)
    else
        Wait(length)
    end
    IN_COMBAT = false
    Fire("PLAYER_REGEN_ENABLED")
    for _ = 1, 6 do RunAfters() end
end
Quick(0.5, 4); Quick(0.6, 4); Quick(0.4, 4); Quick(40, 43); Quick(nil, 10)
local t = ns.Totals(ns.Char().fights)
check(t.noCast == 1 and t.lateStarts == 1, "a fight with no casts and one with a 40-second first cast are recognized")
check(t.idlePct < 50, "they don't swamp idle time (" .. t.idlePct .. "%)")
check(t.medianFirst and t.medianFirst < 1, "the typical first spell is the middle fight's, not the average (" .. tostring(t.medianFirst) .. ")")
r = ns.Analyze("recent")
for _, finding in ipairs(r.findings) do
    if finding.title:find("^Idle") then check(finding.saw:find("Left out: 1 fight where you cast nothing at all", 1, true), "idle says what it left out: " .. finding.saw) end
end

-- Damage down against much tougher enemies is explained, not a finding.
local early, late = {}, {}
for i = 1, 20 do early[i] = { duration = 10, casts = { { t = 0, spell = "Judgement" }, { t = 2, spell = "Holy Strike" } }, idle = 2, level = 13, enemies = { "Mangy Wolf (level 5)" }, meter = { DamageDone = { total = 300 } }, id = i } end
for i = 1, 20 do late[i] = { duration = 10, casts = { { t = 0, spell = "Judgement" }, { t = 2, spell = "Holy Strike" } }, idle = 2, level = 14, enemies = { "Riverpaw Gnoll (level 13)" }, meter = { DamageDone = { total = 190 } }, id = 20 + i } end
local list = {}
for _, f in ipairs(early) do list[#list + 1] = f end
for _, f in ipairs(late) do list[#list + 1] = f end
ns.Char().fights = list
r = ns.Analyze("recent")
local downFinding = false
for _, finding in ipairs(r.findings) do if finding.title:find("Damage per second down", 1, true) then downFinding = true end end
check(not downFinding and r.dpsNote and r.dpsNote:find("1 level below yours (8 levels below before)", 1, true),
    "lower damage against enemies 7 levels tougher is explained instead: " .. tostring(r.dpsNote))
check(ns.FindingsText(r):find("so lower damage a second is expected", 1, true), "and the summary line says so")
for _, f in ipairs(late) do f.enemies = { "Mangy Wolf (level 6)" }; f.level = 13 end
r = ns.Analyze("recent")
downFinding = false
for _, finding in ipairs(r.findings) do if finding.title:find("Damage per second down", 1, true) then downFinding = true end end
check(downFinding, "against the same enemies it's still a finding")

-- The report's small print.
check(ns.StatLabel("ITEM_MOD_SHADOW_RESISTANCE_SHORT") == "Shadow Resistance", "a stat key the game has no text for becomes words")
ITEM_MOD_STAMINA_SHORT = "Stamina"
check(ns.StatLabel("ITEM_MOD_STAMINA_SHORT") == "Stamina", "the game's own text is used when there is one")
BOOK[2][#BOOK[2] + 1] = "Holy Light"
pcall(ns.TakeSnapshot)
local report = ns.BuildReport(ns.Char().fights)
check(report:find("(US)", 1, true) and not report:find("(US )", 1, true), "an empty realm name leaves no gap: (US)")
local _, lights = report:match("## Spells known %(not passive%)\n%- ([^\n]*)"):gsub("Holy Light", "")
check(lights == 1, "a spell known at two ranks is listed once")
ns.Char().fights = { { duration = 10, casts = {}, idle = 9, level = 14, enemies = {}, id = 1,
    meter = { DamageDone = { total = 50, perSecond = 5, spells = { { spell = "Attack", total = 50, from = "" } } },
              HealingDone = { total = 0 }, Interrupts = { total = 0 }, DamageTaken = { total = 0 } } } }
report = ns.BuildReport(ns.Char().fights)
check(not report:find("from  ", 1, true) and report:find("Attack 50 (100%)", 1, true), "no empty source name: " .. (report:match("Damage done[^\n]*") or "?"))
check(not report:find("Healing done", 1, true) and not report:find("Interrupts 0", 1, true), "healing and interrupts at nothing are left out")
check(report:find("Damage taken 0", 1, true) and not report:find("? per second", 1, true), "damage taken stays, with no '? per second'")

-- Spells cast by a macro on a bar or a controller button count as pressable.
check(ns.MacroCasts("/cast [harm] Judgement", "Judgement") and not ns.MacroCasts("/cast Seal of Righteousness", "Seal")
    and not ns.MacroCasts("/cast Improved Judgement", "Judgement") and ns.MacroCasts("/castsequence reset=combat Holy Strike, Consecration", "Consecration"),
    "a macro names a spell only as a whole name")
do
    local savedActions3 = ACTIONS[3]
    ACTIONS[3] = nil                       -- the Seal macro is now only on a controller button
    MACROS[2] = { name = "Ret Rotation", icon = 1, body = "#showtooltip\n/castsequence reset=combat Consecration, Holy Light" }
    MACROS[3] = { name = "Old", icon = 1, body = "/cast Consecration\n/cast Holy Light" }
    local BINDS = { { "MACRO Seal", "PAD3" }, { "SPELL Judgement", "F" } }
    GetNumBindings = function() return #BINDS end
    GetBinding = function(i) return BINDS[i][1], "MACRO", BINDS[i][2] end
    GetBindingAction = function(key) if key == "PAD1" then return "ACTIONBUTTON1" elseif key == "PAD3" then return "MACRO Seal" end return "" end
    pcall(ns.TakeSnapshot)
    report = ns.BuildReport(ns.Char().fights)
    local bars = report:match("## Action bars\n(.-)\n\n") or ""
    check(bars:find("Controller buttons (ACTIONBUTTONn = bar 1's button n): PAD3=MACRO Seal", 1, true) and bars:find("PAD1=ACTIONBUTTON1", 1, true),
        "the controller buttons are listed: " .. bars)
    check(bars:find("Keys bound to a macro, spell or item: F=SPELL Judgement", 1, true), "keys bound to a spell are listed")
    check(bars:find("(these ARE pressable): Seal of Righteousness (Seal)", 1, true), "a spell in a macro on a controller button is pressable: " .. bars)
    check(bars:find("only in a macro that is on no bar or key: Consecration (Ret Rotation), Holy Light (Ret Rotation)", 1, true),
        "a spell only in an unused macro is said so: " .. bars)
    check(bars:find("not on any bar, key or macro: none", 1, true), "nothing is left out: " .. bars)
    ACTIONS[4] = { kind = "macro", id = 2 }
    pcall(ns.TakeSnapshot)
    local places = ns.SpellPlaces(ns.Char().snapshot)
    check(places.viaMacro.Consecration == "Ret Rotation" and not places.idleMacro.Consecration and places.pressed.Judgement,
        "once the rotation macro is on a bar its spells are pressable, and a spell bound to a key counts as pressed")
    -- Forever's controller layout: a slot past 120, and a macro id that
    -- isn't its index (the button's text is the name).
    ACTIONS[4] = nil
    ACTIONS[150] = { kind = "macro", id = 99, text = "Ret Rotation" }
    pcall(ns.TakeSnapshot)
    places = ns.SpellPlaces(ns.Char().snapshot)
    check(places.viaMacro.Consecration == "Ret Rotation" and not places.idleMacro.Consecration,
        "a macro on a controller-layout button past slot 120 counts, named by its button text")
    ACTIONS[150] = nil
    ACTIONS[3], ACTIONS[4], MACROS[2], MACROS[3] = savedActions3, nil, nil, nil
    GetNumBindings, GetBinding, GetBindingAction = nil, nil, nil
    pcall(ns.TakeSnapshot)
end

-- The old shared records (0.5.0 and before, by first name only) move into
-- the character's own file once, when class and race match.
do
    local mine, clock = SecondOpinionChar, CLOCK
    CLOCK = 5000000
    SecondOpinionChar = {}
    SecondOpinionDB.chars = { ["US Bizzal"] = { fights = { { id = 1 } }, snapshot = { class = "Paladin", race = "Human" }, playedAt = CLOCK, lastAsk = 1 },
        ["US Gone"] = { fights = {}, playedAt = 1 } }
    ns.charLoaded = false
    ns.MoveOldRecord()
    check(#SecondOpinionChar.fights == 1 and SecondOpinionDB.chars["US Bizzal"], "before a restart, the old record is copied and kept (the new file isn't written yet)")
    ns.charLoaded = true
    ns.MoveOldRecord()
    check(#SecondOpinionChar.fights == 1 and SecondOpinionChar.lastAsk == 1, "the old record moves into this character's file")
    check(SecondOpinionDB.chars == nil, "the shared file lets go of moved and month-old records")
    SecondOpinionChar = {}
    SecondOpinionDB.chars = { ["US Bizzal"] = { fights = { { id = 1 } }, snapshot = { class = "Warrior", race = "Orc" }, playedAt = CLOCK } }
    ns.MoveOldRecord()
    check(#SecondOpinionChar.fights == 0 and SecondOpinionDB.chars["US Bizzal"], "a namesake of another class keeps its own record")
    SecondOpinionChar, CLOCK = mine, clock
    SecondOpinionDB.chars = nil
end

-- Crafted upgrades: your characters' recipes (AltGlance), judged by Wowhead's stat priority.
check(ns.SpecKey("PRIEST", {}, nil) == "PRIEST/shadow" and ns.SpecKey("PALADIN", { Retribution = 3, Holy = 1 }) == "PALADIN/retribution",
    "the spec: the tree with the most points, else the usual leveling one")
check(ns.StatPageURL("PRIEST/holy"):find("priest/discipline/stat%-priority%-pve%-healer$") ~= nil, "Holy Priest uses the Discipline page (Wowhead has none for Holy)")
check(ns.StatWeights("WARRIOR/fury").dps == 0.9 and ns.StatWeights("PRIEST/shadow").hit == 1, "weapon damage counts for fighters; the first stat counts most")
do
    local lock = ns.StatWeights("WARLOCK/demonology")
    check(ns.GearScore({ ITEM_MOD_FROST_DAMAGE_DONE = 6 }, lock) == 0 and ns.GearScore({ ITEM_MOD_SHADOW_DAMAGE_DONE = 6 }, lock) > 0,
        "Frost Damage is worth nothing to a warlock, Shadow Damage is")
end
-- Attack Power counts for every fighter whose guide names Strength; nobody
-- else's weights have it added.
do
    for key in pairs(ns.STAT_PRIORITY) do
        local weights = ns.StatWeights(key)
        if weights.dps and weights.str then check(weights.ap, "Attack Power counts for " .. key) end
    end
    local arms, fury, prot = ns.StatWeights("WARRIOR/arms"), ns.StatWeights("WARRIOR/fury"), ns.StatWeights("WARRIOR/protection")
    check(arms.ap == arms.str and fury.ap == fury.str, "warriors: Attack Power counts as much as the Strength that gives it")
    local paladin = ns.StatWeights("PALADIN/protection")
    check(paladin.ap == 6 / 14 and paladin.ap == paladin.str, "Protection paladins: as much as Strength, low on their list: " .. tostring(paladin.ap))
    check(prot.ap == 4 / 13, "Protection keeps its guide's own place for it: " .. tostring(prot.ap))
    for _, key in ipairs({ "MAGE/fire", "PRIEST/shadow", "WARLOCK/affliction" }) do check(not ns.StatWeights(key).ap, "no Attack Power for " .. key) end
    check(ns.GearScore({ ITEM_MOD_ATTACK_POWER_SHORT = 20 }, arms) > ns.GearScore({ ITEM_MOD_STAMINA_SHORT = 6 }, arms), "20 Attack Power beats 6 Stamina for Arms")
end
local savedItem, savedAlt = C_Item, AltGlanceDB
local INFO = {
    [2001] = { "Runed Copper Breastplate", 10, "INVTYPE_CHEST", 4, 3 },   -- mail: a paladin wears it now
    [2002] = { "Heavy Plate Legs", 10, "INVTYPE_LEGS", 4, 4 },            -- plate: not before 40
    [2003] = { "Copper Dagger", 5, "INVTYPE_WEAPON", 2, 15 },             -- a paladin can't use daggers
    [2004] = { "Bronze Helm", 22, "INVTYPE_HEAD", 4, 3 },                 -- level 22: soon
}
local STATS = {
    ["item:2001"] = { ITEM_MOD_STRENGTH_SHORT = 5, ITEM_MOD_STAMINA_SHORT = 3, RESISTANCE0_NAME = 150 },
    ["item:2002"] = { ITEM_MOD_STRENGTH_SHORT = 9 }, ["item:2003"] = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 9 },
    ["item:2004"] = { ITEM_MOD_STRENGTH_SHORT = 6 },
}
C_Item = {
    GetItemInfo = function(id)
        local i = INFO[id]
        if i then return i[1], "item:" .. id, 2, 20, i[2], "", "", 1, i[3], 0, 0, i[4], i[5] end
    end,
    GetItemStats = function(link)
        if STATS[link] then return STATS[link] end
        if link:find("Chain Vest", 1, true) then return { ITEM_MOD_STAMINA_SHORT = 2, RESISTANCE0_NAME = 100 } end
        return {}
    end,
}
AltGlanceDB = { chars = { ["Player-2"] = { name = "Smithy" } }, recipes = { ["Player-2"] = { Blacksmithing = { list = {
    { out = 2001, reagents = { { n = 6, name = "Copper Bar" } } }, { out = 2002 }, { out = 2003 }, { out = 2004 } } } } } }
local craftAdded = {}
local part = ns.CraftedPart({ level = 20, trees = { Retribution = 5 } }, nil, function(...) craftAdded[#craftAdded + 1] = { ... } end)
local text = table.concat(part, " | ")
check(text:find("Smithy (Blacksmithing) can make Runed Copper Breastplate for your Chest: +5 Strength, +50 Armor, +1 Stamina over Chain Vest.", 1, true)
    and text:find("Needs: 6 Copper Bar.", 1, true) and text:find("over Chain Vest", 1, true),
    "an alt's recipe that beats what you wear, what it changes and what it needs: " .. text)
check(not text:find("Heavy Plate Legs", 1, true) and not text:find("Copper Dagger", 1, true), "gear your class can't use yet, or ever, is left out")
check(text:find("Bronze Helm for your Head at level 22", 1, true) ~= nil, "an upgrade a couple of levels away says when")
check(text:find("Retribution", 1, true) and text:find("paladin/retribution/stat-priority-pve-dps", 1, true), "it says which spec and where the stat order comes from")
check(#craftAdded == 1 and craftAdded[1][3] == "1 crafted upgrade your characters can make", "and it's in the window's list: " .. tostring(craftAdded[1] and craftAdded[1][3]))
-- Trainer recipes (Wowhead's Forever data) the crafter doesn't know yet, by their skill.
INFO[2865] = { "Rough Bronze Leggings", 16, "INVTYPE_LEGS", 4, 3 }
INFO[2851] = { "Copper Chain Belt", 6, "INVTYPE_WAIST", 4, 3 }
INFO[3836] = { "Green Iron Helm", 29, "INVTYPE_HEAD", 4, 3 }
STATS["item:2865"] = { ITEM_MOD_STRENGTH_SHORT = 4, RESISTANCE0_NAME = 120 }
STATS["item:2851"] = { RESISTANCE0_NAME = 40 }
STATS["item:3836"] = { ITEM_MOD_STRENGTH_SHORT = 9 }
AltGlanceDB.chars["Player-2"].professions = { { name = "Blacksmithing", level = 60, max = 150 }, { name = "Mining", level = 60 } }
craftAdded = {}
text = table.concat(ns.CraftedPart({ level = 20, trees = { Retribution = 5 } }, nil, function(...) craftAdded[#craftAdded + 1] = { ... } end), " | ")
check(text:find("Smithy could learn Copper Chain Belt from a Blacksmithing trainer (1s; Blacksmithing 60 is enough), for your Waist: +40 Armor (the slot is empty).", 1, true)
    and text:find("Needs: Copper Bar x6.", 1, true),
    "a trainer recipe the crafter has the skill for, its cost and what it needs: " .. text)
check(text:find("Rough Bronze Leggings from a Blacksmithing trainer (3s; once Blacksmithing reaches 80 (now 60))", 1, true) ~= nil,
    "one a little past their skill says how much skill it needs")
check(not text:find("Green Iron Helm", 1, true), "far past their skill (145 against 60): left out")
check(text:find("### Recipes your characters already know", 1, true) and text:find("### Recipes they could learn from a trainer", 1, true),
    "known and trainer recipes are listed apart")
check(#craftAdded == 2 and craftAdded[2][3] == "2 upgrades your characters could learn to craft", "and get a row of their own: " .. tostring(craftAdded[2] and craftAdded[2][3]))
AltGlanceDB.recipes["Player-2"].Blacksmithing.list[5] = { out = 2851 }
text = table.concat(ns.CraftedPart({ level = 20, trees = { Retribution = 5 } }, nil), " | ")
check(not text:find("could learn Copper Chain Belt", 1, true), "a recipe they already know isn't offered from the trainer")
check(ns.TRAINER_RECIPES[1][1] == "Blacksmithing" and #ns.TRAINER_RECIPES > 200, "the trainer list is there (" .. #ns.TRAINER_RECIPES .. ")")
local goggles = 0
for _, row in ipairs(ns.TRAINER_RECIPES) do if row.own then goggles = goggles + 1 end end
check(goggles > 10, "engineer-only gear is marked, so it's only offered to the engineer")
AltGlanceDB = nil
check(table.concat(ns.CraftedPart({ level = 20 }, nil), " "):find("Needs the AltGlance addon", 1, true) ~= nil, "without AltGlance, it says what's needed")
C_Item, AltGlanceDB = savedItem, savedAlt

-- Review fixes (0.6.0).
do
    local char = ns.Char()
    -- A cast with a cast time is busy from its start; a channel until it stops;
    -- Auto Shot isn't a press.
    SPELLS[10] = "Frostbolt"; SPELLS[11] = "Arcane Missiles"; SPELLS[75] = "Auto Shot"
    IN_COMBAT = true
    Fire("PLAYER_REGEN_DISABLED")
    Wait(0.2); Fire("UNIT_SPELLCAST_START", "player", "g", 10)
    Wait(3); Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 10)
    Wait(0.1); Fire("UNIT_SPELLCAST_START", "player", "g", 10)
    Wait(3); Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 10)
    Wait(0.1); Fire("UNIT_SPELLCAST_CHANNEL_START", "player", "g", 11); Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 11)
    Wait(4); Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "g", 11)
    Wait(0.5); Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 75)
    Wait(1); Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 75)
    Wait(0.4)
    IN_COMBAT = false
    Fire("PLAYER_REGEN_ENABLED")
    for _ = 1, 6 do RunAfters() end
    local f = char.fights[#char.fights]
    check(f.idle < 0.6, "casting and channelling isn't idle time (" .. tostring(f.idle) .. ")")
    check(f.firstCast < 0.5, "the first press is when the first cast began (" .. tostring(f.firstCast) .. ")")
    check(f.casts[1].from and f.casts[3].to and f.casts[4].auto, "cast starts, channel ends and auto shots are kept for the timeline")

    -- A caster's wand is the filler between spells, not idle (0.15.1).
    SPELLS[172] = "Corruption"; SPELLS[5019] = "Shoot"
    IN_COMBAT = true
    Fire("PLAYER_REGEN_DISABLED")
    Wait(0.2); Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 172)
    for _ = 1, 6 do Wait(2.2); Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 5019) end
    Wait(2)
    IN_COMBAT = false
    Fire("PLAYER_REGEN_ENABLED")
    for _ = 1, 6 do RunAfters() end
    f = char.fights[#char.fights]
    check(f.casts[2].wand and f.casts[2].auto, "a wand shot is marked as one")
    check(f.idle < 0.5, "wanding between spells isn't idle time (" .. tostring(f.idle) .. ")")
    check((f.longestGap or 0) < 3, "nor the longest gap (" .. tostring(f.longestGap) .. ")")
    -- Wand shots saved before 0.15.1 (no .wand) count too; Auto Shot still doesn't.
    local old = { { t = 0, spell = "Corruption" }, { t = 2, spell = "Shoot", auto = true }, { t = 4, spell = "Shoot", auto = true }, { t = 6, spell = "Shoot", auto = true } }
    check(ns.SpanLength((ns.IdleStretches(old, 7, false))) < 0.01, "older saved wand shots count as busy")
    local hunter = { { t = 0, spell = "Arcane Shot" }, { t = 2, spell = "Auto Shot", auto = true }, { t = 4, spell = "Auto Shot", auto = true }, { t = 6, spell = "Auto Shot", auto = true } }
    check(ns.SpanLength((ns.IdleStretches(hunter, 7, false))) > 5, "a hunter's Auto Shot alone is still idle")
    -- A wand stopped for good: the wait after it is idle again.
    local stopped = { { t = 0, spell = "Shoot", wand = true, auto = true }, { t = 10, spell = "Corruption" } }
    check(ns.SpanLength((ns.IdleStretches(stopped, 11, false))) > 8, "a long stop after the wand is idle")
    check(f.wandCounted, "a new fight is already counted with the wand rule")

    -- Wand fights saved before 0.15.1 kept their old idle; they are counted
    -- again once, and their day with them (0.17.1, Shannin's 8 Dec fights).
    do
        local keepF, keepD = char.fights, char.days
        local oldWand = { date = "2026-12-08 20:14:34", duration = 19.6, idle = 13.8, idleAll = 13.8, casts = {
            { t = 2.6, spell = "Smite" }, { t = 6.7, spell = "Shoot", auto = true }, { t = 7.9, spell = "Shoot", auto = true },
            { t = 9.3, spell = "Shoot", auto = true }, { t = 10.6, spell = "Shoot", auto = true }, { t = 11.9, spell = "Shoot", auto = true },
            { t = 13.2, spell = "Shoot", auto = true }, { t = 14.5, spell = "Shoot", auto = true }, { t = 15.8, spell = "Shoot", auto = true },
            { t = 17.1, spell = "Shoot", auto = true }, { t = 18.3, spell = "Shoot", auto = true } } }
        local melee = { date = "2026-12-08 20:20:00", duration = 10, idle = 6, idleAll = 6, casts = { { t = 0, spell = "Smite" } } }
        char.fights = { oldWand, melee }
        char.days = { { date = "2026-12-08", fights = 2, seconds = 29.6, idle = 19.8 } }
        check(ns.RecountWandFights(), "old wand fights are counted again")
        check(oldWand.idle < 5, "an old wand fight's idle drops to the real stops (" .. tostring(oldWand.idle) .. ")")
        check(melee.idle == 6, "a fight with no wand keeps its idle")
        check(char.days[1].idle < 10.5, "the day loses the miscounted seconds (" .. tostring(char.days[1].idle) .. ")")
        local was = oldWand.idle
        check(not ns.RecountWandFights() and oldWand.idle == was, "and only once")
        char.fights, char.days = keepF, keepD
    end

    -- Leaving combat before the death event still records the death.
    UnitIsDeadOrGhost = function() return true end
    IN_COMBAT = true
    Fire("PLAYER_REGEN_DISABLED"); Wait(2); Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a", 1); Wait(2)
    IN_COMBAT = false
    Fire("PLAYER_REGEN_ENABLED")
    for _ = 1, 6 do RunAfters() end
    UnitIsDeadOrGhost = nil
    check(char.fights[#char.fights].died, "a death is caught even when combat ends first")
    check(ns.Day().deaths >= 1, "the day's history counts the death")

    -- The report's fights: the newest first, the newest 15 only.
    local list = {}
    for i = 20, 1, -1 do list[#list + 1] = { id = i, date = "d" .. i, zone = "z", level = 1, enemies = {}, casts = {}, duration = 10 } end
    local text = ns.BuildReport(list)
    check(text:find("### Fight d20", 1, true) and not text:find("### Fight d5,", 1, true), "the report keeps the newest 15 fights")
    check(text:find("### Fight d20", 1, true) < text:find("### Fight d19", 1, true), "newest fight first")
    local oldest = {}
    for i = 1, 20 do oldest[#oldest + 1] = list[21 - i] end
    check(ns.BuildReport(oldest):find("### Fight d20", 1, true), "whatever order the fights come in")

    -- A macro casting "Seal of Righteousness" isn't a macro casting "Seal".
    local names = ns.MacroSpellNames("#showtooltip\n/castsequence reset=3 Seal of Righteousness, Judgement\n/cast [mod] Holy Light; Holy Strike")
    check(#names == 4 and names[1] == "Seal of Righteousness", "a macro's spells are read by whole name")
    check(ns.RotationMacroWith({ macros = { { name = "M", body = "/cast Seal of Righteousness\n/cast Judgement" } } }, "Seal") == nil, "\"Seal\" doesn't match \"Seal of Righteousness\"")

    -- 0.15.5: MacroKit's Shot or Stab: distance messages are harmless.
    local stab = { macros = { { name = "Shot or Stab", body = "#showtooltip Auto Shot\n/targetenemy [noharm][dead]\n/petattack [harm,nodead]\n/startattack [harm,nodead]\n/cast [harm,nodead] Raptor Strike\n/cast [harm,nodead] Mongoose Bite" } } }
    local stabName, stabSet = ns.RotationMacroWith(stab, "Auto Shot", { ["Auto Shot"] = 200, ["Raptor Strike"] = 30 })
    check(stabName == "Shot or Stab" and stabSet["Auto Shot"] and stabSet["Raptor Strike"], "Shot or Stab counts as shooting and stabbing")
    check(ns.MacroExpectedText("Target too close", stabSet) == true and ns.MacroExpectedText("Out of range.", stabSet) == true,
        "and its too-close and out-of-range messages are expected")
    check(ns.MacroExpectedText("Out of range.", { ["Judgement"] = true, ["Holy Strike"] = true }) == false, "but not for other macros")
    local melee = { macros = { { name = "Melee", body = "/cast Raptor Strike\n/cast Mongoose Bite" } } }
    local _, meleeSet = ns.RotationMacroWith(melee, "Raptor Strike")
    check(not meleeSet["Auto Shot"], "a melee-only macro doesn't shoot")

    -- 0.16.0: the macro check.
    do
        local snap = {
            spells = { "Raptor Strike", "Mongoose Bite", "Wing Clip", "Auto Shot", "Arcane Shot", "Freezing Trap" },
            bars = { { name = "macro: Melee" }, { name = "macro: Trap" }, { name = "macro: Arcane" } },
            bindings = {},
            macros = {
                { name = "Melee", perChar = true, body = "/targetenemy [noharm][dead]\n/startattack [harm,nodead]\n/cast [mod:shift] Wing Clip; Raptor Strike\n/cast [nomod,harm,nodead] Mongoose Bite" },
                { name = "Stab", perChar = true, body = "/cast Raptor Strike\n/cast Mongoose Bite" },
                { name = "Stab2", perChar = true, body = "/cast   raptor strike\n/cast Mongoose Bite  " },
                { name = "Old", perChar = true, body = "/cast Fireball" },
                { name = "Blank", perChar = true, body = "  " },
                { name = "Trap", perChar = true, body = "#showtooltip\n/cast [mod:ctrl] Explosive Trap; Freezing Trap" },
                { name = "Arcane", perChar = true, body = "/cast Arcane Shot" },
                { name = "Shared", body = "/cast Fireball" },
            },
            macroKit = {
                { name = "Melee", status = "have", spells = { "Raptor Strike" } },
                { name = "Trap", status = "have", spells = { "Freezing Trap" } },
                { name = "Arcane Shot", status = "ready", desc = "Arcane Shot on mouseover or target", spells = { "Arcane Shot" } },
                { name = "Aspect", status = "needs", spells = { "Aspect of the Hawk" } },
                { name = "Feign Death", status = "ready", manual = true, spells = { "Feign Death" } },
            },
        }
        local fights = {}
        for i = 1, 20 do fights[i] = { casts = { { spell = "Raptor Strike" }, { spell = "Arcane Shot" } } } end
        local found = ns.MacroFindings(snap, fights)
        local all = {}
        for _, f in ipairs(found) do all[#all + 1] = f.title .. ": " .. f.saw end
        local text = table.concat(all, " || ")
        check(text:find("on no bar or key: Not on any button or key: Stab, Stab2, Old and Blank. You use 7 of your 18", 1, true), "macros on no bar or key, this character's only: " .. text)
        check(text:find("The same text: Stab and Stab2; Old and Shared.", 1, true), "copies, whatever the spacing and case: " .. text)
        check(text:find("1 macro that casts no spell you know: Not in your spellbook: Old (Fireball).", 1, true), "macros casting no spell you know, never a shared one (another character may use it): " .. text)
        check(text:find("1 empty macro", 1, true), "an empty one")
        check(text:find("Stab (your Melee casts all of it)", 1, true), "a macro a bigger one on your bars covers")
        check(text:find("didn't press in 20 fights: On your bars, but none of their spells was cast: Trap.", 1, true), "a MacroKit macro on your bars that nothing was pressed from")
        check(text:find("ready for you: Ready to add, with spells you know: Arcane Shot.", 1, true), "MacroKit's ready ones")
        check(text:find("MacroKit's Arcane Shot for your Arcane", 1, true), "and a fuller one for a plain macro of yours")
        check(not text:find("Feign Death", 1, true), "window-only extras aren't pushed while there are ready ones")
        check(#ns.MacroFindings({ macros = {} }) == 0, "nothing to say without macros")
        -- MacroKit's one-button rotation (0.18.0).
        do
            local rot = { name = "Priest Rotation", status = "ready", rotation = true, spells = { "Smite" },
                body = "#showtooltip\n/targetenemy [noharm][dead]\n/castsequence [harm] reset=combat Shadow Word: Pain, Smite" }
            local s = { spells = { "Smite", "Shadow Word: Pain" }, bars = {}, bindings = {},
                macros = { { name = "Mine", perChar = true, body = "/cast Smite" } }, macroKit = { rot } }
            local function Titles(list) local o = {}; for _, f in ipairs(list) do o[#o + 1] = f.title end; return table.concat(o, " || ") end
            local titles = Titles(ns.MacroFindings(s, {}))
            check(titles:find("MacroKit has a one-button rotation for you: Priest Rotation", 1, true)
                and not titles:find("macro ready for you", 1, true), "a rotation ready to add is named on its own: " .. titles)
            rot.status = "have"
            s.macros[#s.macros + 1] = { name = "Priest Rotation", perChar = true, body = rot.body }
            titles = Titles(ns.MacroFindings(s, {}))
            check(titles:find("Your Priest Rotation isn't on a button", 1, true), "made but on no bar: said: " .. titles)
            s.bars = { { name = "macro: Priest Rotation" } }
            titles = Titles(ns.MacroFindings(s, {}))
            check(not titles:find("Priest Rotation", 1, true), "on a bar: nothing to say")
            local line = ns.RotationLine(s)
            check(line and line:find("Priest Rotation, from MacroKit (on a bar)", 1, true)
                and line:find("`#showtooltip / /targetenemy [noharm][dead] / /castsequence", 1, true), "the report shows the AI the rotation and its text: " .. tostring(line))
            check(ns.RotationLine({ macroKit = {} }) == nil, "no rotation, no line")
        end
        snap.macroKit = nil
        local without = ns.MacroFindings(snap, fights)
        for _, f in ipairs(without) do check(not f.title:find("MacroKit", 1, true), "without MacroKit, no MacroKit advice: " .. f.title) end
    end

    -- History: lines and a trend once there are 3 days with fights.
    local clockWas = CLOCK
    CLOCK = os.time()
    local days = ns.Days()
    table.insert(days, 1, { date = os.date("%Y-%m-%d", os.time() - 86400 * 2), fights = 10, seconds = 200, idle = 80, damage = 2000, damageTime = 200, deaths = 2, killers = { ["Hogger"] = 2 } })
    table.insert(days, 2, { date = os.date("%Y-%m-%d", os.time() - 86400), fights = 10, seconds = 200, idle = 40, damage = 3000, damageTime = 200, deaths = 1, killers = { ["Hogger"] = 1 } })
    local trend = table.concat(ns.TrendLines(), " ")
    check(trend:find("Damage per second", 1, true) and trend:find("Hogger killed you 3 times", 1, true), "the trend says what changed and who keeps killing you: " .. trend)
    CLOCK = clockWas
    check(#ns.HistoryLines() == #days and ns.HistoryLines()[1]:find(os.date("%Y-%m-%d"), 1, true), "one line per day, newest first")

    -- A new character isn't told to fill head and shoulders at level 1.
    local level = UnitLevel
    UnitLevel = function() return 1 end
    pcall(ns.TakeSnapshot)
    local early = {}
    for _, finding in ipairs(ns.Analyze("recent").findings) do early[#early + 1] = finding.saw or "" end
    early = table.concat(early, " ")
    check(not early:find("Head", 1, true) and not early:find("Shoulder", 1, true), "no head or shoulder slot finding at level 1")
    UnitLevel = level
    pcall(ns.TakeSnapshot)

    -- Check-in can be undone.
    local mark = char.lastAsk
    ns.CheckIn()
    check(ns.UndoCheckIn() and char.lastAsk == mark, "a check-in can be undone")
end

-- Coaching (0.7.0): the plan, experiments, enemies, the week, alts, best fights.
do
    local char = ns.Char()
    local clockWas = CLOCK
    CLOCK = os.time()
    pcall(ns.TakeSnapshot)

    -- A plan from the player's AI, ticked off by what the game shows.
    SecondOpinionPlan = { [ns.FolderName()] = { written = "2026-12-07", by = "Claude", summary = "Tighter rotation", items = {
        { text = "Benediction 5/5", why = "More mana", talent = "Benediction", rank = 5 },
        { text = "Consecration on a bar", why = "AoE pulls", spell = "Consecration" },
        { text = "Make the Opener macro", why = "One button", macro = "Opener", body = "/cast Judgement\n/startattack" },
        { text = "Read the dungeon guide", why = "Deadmines next" },
        { text = "Reach level 30", level = 30 },
    } } }
    local state = ns.PlanState()
    check(state and #state.items == 5 and state.done == 1, "the plan is read and talents it asks for tick themselves (" .. tostring(state and state.done) .. ")")
    check(ns.TogglePlanItem == nil, "the player can't tick a plan step by hand")
    local watched
    for _, entry in ipairs(state.items) do if entry.item.text == "Read the dungeon guide" then watched = entry end end
    check(watched and watched.watch == 0 and not watched.done, "a step with no check is watched by SecondOpinion instead")
    local watchExp
    for _, e in ipairs(char.experiments or {}) do if e.label == "Read the dungeon guide" then watchExp = e end end
    check(watchExp and watchExp.kind == "plan", "watching it starts an experiment named after the step")
    watchExp.verdict = "It helped."
    check(ns.PlanState().done == 2, "and its verdict after 15 fights ticks it")
    check(ns.MakePlanMacro(SecondOpinionPlan[ns.FolderName()].items[3]), "a plan macro can be made in one press")
    pcall(ns.TakeSnapshot)
    check(ns.PlanState().done == 3, "and then it ticks itself")
    -- 0.17.0: a plan macro goes by itself once no plan asks for it and it's
    -- on no bar; changed by you, or on a bar, it stays.
    check(char.planMacros and char.planMacros.Opener == "/cast Judgement\n/startattack", "the plan macro it made is remembered")
    check(#ns.TidyPlanMacros() == 0 and GetMacroIndexByName("Opener") > 0, "while the plan asks for it, it stays")
    local realPlan = ns.Plan
    ns.Plan = function() return { items = {} } end
    ACTIONS[90] = { kind = "macro", id = 1, text = "Opener" }
    check(#ns.TidyPlanMacros() == 0 and GetMacroIndexByName("Opener") > 0, "on a bar, it stays")
    ACTIONS[90] = nil
    local removed = ns.TidyPlanMacros()
    check(#removed == 1 and GetMacroIndexByName("Opener") == 0 and PRINTED[#PRINTED]:find("your plan no longer uses it", 1, true), "no longer in the plan and on no bar, it's removed")
    CreateMacro("Mine", 1, "/say mine", true)
    char.planMacros.Mine = "/cast something else"
    check(#ns.TidyPlanMacros() == 0 and GetMacroIndexByName("Mine") > 0 and char.planMacros.Mine == nil, "one you changed is yours: forgotten, not removed")
    DeleteMacro(GetMacroIndexByName("Mine"))
    ns.Plan = realPlan
    check(ns.MakePlanMacro(SecondOpinionPlan[ns.FolderName()].items[3]), "made again for the rest of these checks")
    pcall(ns.TakeSnapshot)
    SlashCmdList.SECONDOPINION("")
    SlashCmdList.SECONDOPINION("")
    check(AllTexts():find("Your plan (3 of 5 done, from the plan file)", 1, true), "the window shows the plan at the top, and where it came from")
    local report = ns.BuildReport(char.fights)
    check(report:find("## The plan they're following (3 of 5 done)", 1, true) and report:find("- [ ] Reach level 30", 1, true), "the report shows the plan's progress")
    check(report:find("SecondOpinionPlan[\"" .. ns.FolderName() .. "\"]", 1, true), "the report tells a file-writing AI how to write a plan")

    -- Experiments: a check-in starts one; after 15 fights it has a verdict.
    local count = #(char.experiments or {})
    ns.CheckIn()
    local list = char.experiments
    check(#list == count + 1 and list[#list].kind == "checkin", "a check-in starts an experiment")
    check(ns.UndoCheckIn() and #list == count, "undoing the check-in takes it back")
    for _ = 1, 6 do Wait(40); Fight({ idle = 6 }) end
    ns.StartExperiment("Judgement opener", "plan")
    for _ = 1, 15 do Wait(40); Fight({}) end
    local judged
    for _, x in ipairs(ns.Experiments()) do if x.e.label == "Judgement opener" then judged = x.e end end
    check(judged and judged.verdict and judged.verdict:find("idle", 1, true), "after 15 fights the experiment has a verdict: " .. tostring(judged and judged.verdict))
    local titles = {}
    for _, f in ipairs(ns.Analyze("recent").findings) do titles[#titles + 1] = f.title end
    check(table.concat(titles, " | "):find("Did it help? Judgement opener", 1, true), "the verdict is a finding")
    -- 0.13.0: buffs or gear that change your power get the credit, not the change.
    check(char.fights[#char.fights].power and char.fights[#char.fights].power.attack == 220, "each fight keeps your attack power")
    local realAP = UnitAttackPower
    local function Verdict(label)
        for _, x in ipairs(ns.Experiments()) do if x.e.label == label then return x.e end end
    end
    for _ = 1, 20 do Wait(40); Fight({ idle = 6 }) end
    UnitAttackPower = function() return 200, 240, 0 end
    ns.StartExperiment("Buffed", "checkin")
    for _ = 1, 15 do Wait(40); Fight({}) end
    local e = Verdict("Buffed")
    check(e.mood == "unclear" and e.verdict:find("^Can't tell: your attack power went from 220 to 440"), "a big jump in attack power: can't tell (" .. tostring(e.verdict) .. ")")
    local advice
    for _, f in ipairs(ns.Analyze("recent").findings) do if f.title:find("Buffed", 1, true) then advice = f end end
    check(advice and advice.level == "worth", "and it is neither praised nor blamed")
    -- Same power on both sides: judged as before.
    for _ = 1, 20 do Wait(40); Fight({ idle = 6 }) end
    ns.StartExperiment("Steady", "checkin")
    for _ = 1, 15 do Wait(40); Fight({}) end
    e = Verdict("Steady")
    check(e.mood == "better" and e.verdict:find("^It helped"), "the same power before and after: judged as before (" .. tostring(e.verdict) .. ")")
    -- Hidden at the pull: the last reading out of combat is used.
    Fire("UNIT_ATTACK_POWER", "player")
    UnitAttackPower = function() error("hidden") end
    Wait(40); Fight({})
    check(char.fights[#char.fights].power.attack == 440, "hidden at the pull: the last reading out of combat is used")
    UnitAttackPower = realAP
    -- Not recorded: only "may have".
    for _, f in ipairs(char.fights) do f.power = nil end
    ns.StartExperiment("Old fights", "checkin")
    char.experiments[#char.experiments].from = char.fights[#char.fights - 16].id
    for i, f in ipairs(char.fights) do f.idle = i <= #char.fights - 16 and f.duration * 0.6 or 0 end
    e = Verdict("Old fights")
    check(e.mood == "unclear" and e.verdict:find("^It may have helped"), "power not recorded: only may have helped (" .. tostring(e.verdict) .. ")")
    -- A verdict from before 0.13.0 is softened, once.
    table.insert(char.experiments, { label = "From 0.12", kind = "checkin", from = 1, started = "2026-12-01 10:00", verdict = "It helped: damage per second 15 to 27 (+80%).", mood = "better" })
    e = Verdict("From 0.12")
    local once = e.verdict
    check(e.mood == "unclear" and once:find("^It may have helped: damage per second 15 to 27"), "an older verdict is softened: " .. once)
    check(Verdict("From 0.12").verdict == once, "and only once")
    ns.NoteTalents("Holy 1, Retribution 14")
    ns.NoteTalents("Retribution 15")
    check(char.experiments[#char.experiments].kind == "talents", "a talent change starts an experiment by itself")

    -- 0.8.2: experiments that begin a fight or two apart are judged together.
    ns.StartExperiment("Seal swap", "plan")
    Wait(40); Fight({})
    ns.StartExperiment("Eat less often", "plan")
    for _ = 1, 16 do Wait(40); Fight({}) end
    local group
    for _, g in ipairs(ns.ExperimentGroups()) do
        for _, l in ipairs(g.labels) do if l == "Seal swap" then group = g end end
    end
    check(group and #group.labels >= 2 and ns.GroupLabel(group):find("Eat less often", 1, true) and ns.GroupLabel(group):find("more", 1, true), "experiments a fight apart are one group: " .. tostring(group and ns.GroupLabel(group)))
    local helps = 0
    for _, f in ipairs(ns.Analyze("recent").findings) do
        if f.title:find("Seal swap", 1, true) or f.title:find("Eat less often", 1, true) then helps = helps + 1 end
    end
    check(helps == 1, "a group is one 'Did it help?' finding, not one each: " .. helps)

    -- Enemies: a death is remembered, and targeting the killer again warns.
    Wait(40); Fight({ die = true })
    local foe = char.foes and char.foes["Riverpaw Mystic"]
    check(foe and foe.deaths >= 1 and foe.spells["Fire Bolt"], "the enemy that killed you is remembered with its spell")
    local printed = #PRINTED
    TARGET = "Riverpaw Mystic"
    Fire("PLAYER_TARGET_CHANGED")
    check(table.concat(PRINTED, " ", printed + 1):find("Riverpaw Mystic killed you", 1, true), "targeting it again says how it killed you")
    printed = #PRINTED
    Fire("PLAYER_TARGET_CHANGED")
    check(#PRINTED == printed, "only once in a while, not on every target")
    TARGET = "Defias Pillager"

    -- Best fights: a fight shows the best one against the same enemy.
    local f = char.fights[#char.fights - 1]
    local best = ns.BestFor(f) or ns.BestFor(char.fights[#char.fights - 2])
    check(best and best.dps > 0 and #best.casts > 0, "the best fight against an enemy is kept for the timeline")

    -- The week and the other characters.
    local week = ns.WeekLines()
    check(week and table.concat(week, " "):find("fights", 1, true), "the last 7 days sum up: " .. table.concat(week or {}, " "))
    SecondOpinionDB.alts = SecondOpinionDB.alts or {}
    SecondOpinionDB.alts["Shanbiz-Grimbane"] = { class = "Mage", level = 18, updated = "2026-12-05", fights = 30, dps = 22, idle = 31, deaths = 0.7 }
    ns.NoteAlt(char.snapshot)
    check(SecondOpinionDB.alts[ns.FolderName()] and SecondOpinionDB.alts[ns.FolderName()].level == 24, "each character leaves a summary for the others")
    report = ns.BuildReport(char.fights)
    check(report:find("## Their other characters", 1, true) and report:find("Shanbiz-Grimbane", 1, true) and not report:find("- " .. ns.FolderName() .. " (updated", 1, true), "the report lists the other characters, not this one")
    check(report:find("## Experiments", 1, true) and report:find("## Enemies that killed them", 1, true) and report:find("## Last 7 days", 1, true), "the report has experiments, enemies and the week")

    -- Results (0.8.0): the AI's read beside SecondOpinion's numbers.
    SecondOpinionPlan = nil
    check(ns.ResultsKey() == nil, "no plan file, no results to show")
    pcall(ns.ShowResults)
    check(AllTexts():find("No read from your AI yet", 1, true), "Results without a plan says how to get one")
    local cover = ns.ResultsCover()
    cover:Hide()
    SecondOpinionPlan = { [ns.FolderName()] = { written = "2026-12-07", by = "Claude", summary = "Fill the slots",
        read = { verdict = "Solid start: your talents are right, your gear is thin.",
            top = { { text = "Wear a helmet", why = "The slot is empty" }, "Fight more, wait less" },
            since = "You took Improved Judgement: damage up 6%.", good = "No deaths this week.", next = "Try the new macro for 15 fights." },
        items = { { text = "Reach level 2", why = "x", level = 2 }, { text = "Ask Bizzaal for bracers", why = "y" } } } }
    local printed = #PRINTED
    ns.ResultsOnLogin()
    local texts = AllTexts()
    check(cover.__shown, "new results open by themselves after a reload or login")
    check(table.concat(PRINTED, " ", printed + 1):find("new results from Claude", 1, true), "and chat says where they came from")
    check(texts:find("Solid start", 1, true) and texts:find("1. Wear a helmet", 1, true) and texts:find("2. Fight more, wait less", 1, true)
        and texts:find("Since last time", 1, true) and texts:find("Try the new macro", 1, true), "the AI's read: verdict, top things, since last time, try next")
    check(texts:find("Your plan: 1 of 2 done", 1, true) and texts:find("Did it help?", 1, true), "the plan's progress and the experiments are beside it")
    check(texts:find("Last 30 days", 1, true) and texts:find("Damage per second: up to", 1, true) and texts:find("Idle: up to", 1, true), "the last 30 days as two charts")
    cover:Hide()
    ns.ResultsOnLogin()
    check(not cover.__shown, "seen results don't open again")
    -- By itself: it waits before taking the controller. By hand: it doesn't.
    do
        local waits, realWait, key = 0, ns.DPad.Wait, ns.Char().resultsSeen
        ns.DPad.Wait = function(frame) if frame == SecondOpinionWindow then waits = waits + 1 end end
        SecondOpinionWindow:Hide()
        ns.ShowResults()
        check(waits == 0, "opened by hand, Results has the controller at once")
        SecondOpinionWindow:Hide(); ns.Char().resultsSeen = nil
        ns.ResultsOnLogin()
        check(waits == 1, "opened by itself, it waits until you've let go of the buttons")
        ns.ShowResults(true)
        check(waits == 1, "a window you already have open keeps them")
        ns.DPad.Wait, ns.Char().resultsSeen = realWait, key
        cover:Hide()
    end
    SecondOpinionPlan[ns.FolderName()].read.verdict = "Better: idle is down."
    IN_COMBAT = true
    ns.ResultsOnLogin()
    check(not cover.__shown, "not in a fight")
    IN_COMBAT = false
    ns.ResultsOnLogin()
    check(cover.__shown, "a changed read opens again")
    check(SecondOpinionWindow.padBack() and not cover.__shown, "B leaves Results first")
    -- The plan's gear goals, for AuctionMate.
    table.insert(SecondOpinionPlan[ns.FolderName()].items, { text = "A better two-hander", why = "z", slot = "Main hand", itemLevel = 22 })
    local active = SecondOpinion_ActivePlan()
    check(active and active.by == "Claude" and #active.goals == 1 and active.goals[1].slot == "Main hand" and active.goals[1].itemLevel == 22,
        "AuctionMate gets the plan's gear goals, and only those")
    -- The steps still to do, for the Toolkit's "What should I do next?" page.
    do
        local kept = SecondOpinionPlan[ns.FolderName()].items
        local watched = #(ns.Char().experiments or {})
        SecondOpinionPlan[ns.FolderName()].items = { { text = "Reach 60", level = 60 }, { text = "Try it", experiment = "never tried" },
            { text = "Take it", talent = "No Such Talent", rank = 1 }, { text = "A better two-hander", why = "z", slot = "Main hand", itemLevel = 999 } }
        local steps = SecondOpinion_NextSteps()
        check(#steps == 2 and steps[1].kind == "talent" and steps[2].kind == "gear" and steps[2].why == "z", "the Toolkit gets the steps left to do, not a level or a watched one")
        check(#(ns.Char().experiments or {}) == watched, "and asking starts nothing")
        SecondOpinionPlan[ns.FolderName()].items = kept
    end
    SecondOpinionPlan = nil
    local char = ns.Char()
    local pastedWas, fromWas = char.pastedPlan, char.planFrom
    char.pastedPlan, char.planFrom = nil, nil
    check(SecondOpinion_ActivePlan() == nil and #SecondOpinion_NextSteps() == 0, "no plan: nothing")
    char.pastedPlan, char.planFrom = { by = "ChatGPT", pasted = "2026-12-06", items = { { text = "Ring", slot = "Ring 1", itemLevel = 5 } } }, "paste"
    active = SecondOpinion_ActivePlan()
    check(active and active.by == "ChatGPT" and active.pasted and active.goals[1].slot == "Ring 1", "a pasted plan counts the same")
    char.pastedPlan, char.planFrom = pastedWas, fromWas
    CLOCK = clockWas
end

-- 0.8.3: waiting on cooldowns isn't idle; head and shoulders come later.
do
    local function F(extra)
        local casts = { { t = 0, spell = "Judgement" }, { t = 1.5, spell = "Holy Strike" }, { t = 10, spell = "Judgement" }, { t = 11.5, spell = "Holy Strike" } }
        for _, c in ipairs(extra or {}) do casts[#casts + 1] = c end
        table.sort(casts, function(a, b) return a.t < b.t end)
        return { casts = casts, fails = { Judgement = 2, ["Holy Strike"] = 1 }, errors = { ["Spell is not ready yet."] = 3 }, duration = 14 }
    end
    local history = { F(), F(), F(), F() }
    local cds = ns.Cooldowns(history)
    -- 0.8.4: only "not ready" refusals teach a cooldown, not range or mana.
    local ranged = { F(), F(), F(), F() }
    for _, f in ipairs(ranged) do f.errors = { ["Out of range."] = 3 } end
    check(next(ns.Cooldowns(ranged)) == nil, "presses refused for range teach no cooldown")
    local perSpell = { F(), F(), F(), F() }
    for _, f in ipairs(perSpell) do f.errors = { ["Spell is not ready yet."] = 1 }; f.notReady = { Judgement = 1 } end
    local learned = ns.Cooldowns(perSpell)
    check(learned["Judgement"] == 10 and not learned["Holy Strike"], "since 0.8.4, the refusal is matched to its spell")
    -- A long fight costs little: 400 casts over 20 minutes.
    local long = { casts = {}, duration = 1200 }
    for i = 1, 400 do long.casts[i] = { t = i * 3, spell = (i % 2 == 0) and "Judgement" or "Holy Strike" } end
    local clock0 = os.clock()
    ns.Waiting(long, cds)
    check(os.clock() - clock0 < 0.05, "waiting on a 400-cast fight takes under 50 ms here: " .. (os.clock() - clock0))
    check(cds["Judgement"] == 10 and cds["Holy Strike"] == 10, "cooldowns are learned from your own fights: " .. tostring(cds["Judgement"]) .. ", " .. tostring(cds["Holy Strike"]))
    local short = { casts = { { t = 0, spell = "Judgement" }, { t = 1.5, spell = "Holy Strike" } }, duration = 9, idle = 6 }
    local waiting, names = ns.Waiting(short, cds)
    check(waiting and math.abs(waiting - 6) < 0.05 and names and #names == 2, "both cooling down after the opener: all of the rest is waiting, not idle (" .. tostring(waiting) .. ")")
    ns.TakeOutWaiting(short, cds)
    check(short.idle == 0 and short.idleAll == 6 and short.waiting > 5.9, "the waiting is taken out of the fight's idle, the whole kept")
    check(ns.TakeOutWaiting(short, cds) == 0 and short.idle == 0, "only once")
    local filler = { casts = { { t = 0, spell = "Judgement" }, { t = 2, spell = "Frostbolt" }, { t = 4, spell = "Frostbolt" }, { t = 6, spell = "Frostbolt" } }, duration = 12, idle = 4.5 }
    check(ns.Waiting(filler, cds) == 0, "with a filler spell to press, a pause is still idle")
    local readyAgain = { casts = { { t = 0, spell = "Judgement" }, { t = 1.5, spell = "Holy Strike" } }, duration = 20, idle = 15 }
    local w = ns.Waiting(readyAgain, cds)
    check(w > 6.9 and w < 7.1, "once Judgement is ready again, the pause counts as idle (" .. tostring(w) .. ")")
    check(ns.LATER_SLOTS["Head"] == 20 and ns.LATER_SLOTS["Shoulder"] == 18, "head from 20 and shoulders from 18, as Forever's items allow")
end

-- 0.8.4: the engineering pass.
do
    local char = ns.Char()
    local function Pull(body)
        IN_COMBAT = true; Fire("PLAYER_REGEN_DISABLED")
        Wait(0.5); Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a", 1)
        body()
        Wait(2); IN_COMBAT = false; Fire("PLAYER_REGEN_ENABLED")
    end
    -- A "not ready" message and its failed press, in either order, name that spell.
    Pull(function()
        Wait(1); Fire("UI_ERROR_MESSAGE", 50, "Spell is not ready yet."); Fire("UNIT_SPELLCAST_FAILED", "player", "a", 2)
        Wait(1); Fire("UNIT_SPELLCAST_FAILED", "player", "a", 1); Fire("UI_ERROR_MESSAGE", 50, "Spell is not ready yet.")
        Wait(1); Fire("UI_ERROR_MESSAGE", 50, "Out of range."); Fire("UNIT_SPELLCAST_FAILED", "player", "a", 3)
    end)
    for _ = 1, 6 do RunAfters() end
    local f = char.fights[#char.fights]
    check(f.notReady and f.notReady["Judgement"] == 1 and f.notReady["Holy Strike"] == 1 and not f.notReady["Seal of Righteousness"],
        "a 'not ready' refusal is matched to its spell, in either order; out of range isn't one")

    -- Chain pulls: the meter waits for the next fight to end instead of saving hidden numbers.
    MeterHidden = 1
    Pull(function() end)
    local first = char.fights[#char.fights]
    IN_COMBAT = true; Fire("PLAYER_REGEN_DISABLED")
    for _ = 1, 30 do RunAfters() end
    check(first.meter == nil, "while the next fight goes on, the last one's meter waits")
    Wait(2); IN_COMBAT = false; Fire("PLAYER_REGEN_ENABLED")
    for _ = 1, 30 do RunAfters() end
    check(first.meter and first.meter.DamageDone and first.meter.DamageDone.total == 900, "after it, the meter is read with real numbers")

    -- No damage meter at all: the day, coaching and the window still follow.
    local meterWas = C_DamageMeter
    C_DamageMeter = nil
    local dayFights = ns.Day().fights
    Pull(function() Wait(2); Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a", 2) end)
    for _ = 1, 6 do RunAfters() end
    C_DamageMeter = meterWas
    check(ns.Day().fights == dayFights + 1, "without a damage meter the fight still counts toward the day")

    -- A level-up point isn't a test; a respec is.
    ns.NoteTalents("Retribution 20")
    local before = #char.experiments
    ns.NoteTalents("Retribution 21")
    check(#char.experiments == before, "a new point from a level-up starts no test")
    ns.NoteTalents("Holy 5, Retribution 16")
    check(#char.experiments == math.min(before + 1, 10) and char.experiments[#char.experiments].label:find("New talents", 1, true), "moving points does: " .. tostring(char.experiments[#char.experiments].label))

    -- A plan step's test survives ten newer ones.
    local savedLabels = ns.planLabels
    ns.planLabels = { ["Plan step test"] = true }
    local oldPlan = ns.StartExperiment("Old plan's step", "plan", true)
    local planTest = ns.StartExperiment("Plan step test", "plan", true)
    for i = 1, 12 do ns.StartExperiment("Respec " .. i, "talents") end
    local kept, oldKept = false, false
    for _, e in ipairs(char.experiments) do
        if e == planTest then kept = true end
        if e == oldPlan then oldKept = true end
    end
    check(kept and #char.experiments == 10, "a plan step's test isn't trimmed by newer ones")
    check(not oldKept, "an older plan's step is trimmed like any other")
    -- A full list of the plan's own tests still takes a new change.
    ns.planLabels = {}
    for i = 1, 10 do ns.planLabels["Step " .. i] = true; ns.StartExperiment("Step " .. i, "plan", true) end
    local mine = ns.StartExperiment("Your change at now", "checkin")
    check(char.experiments[#char.experiments] == mine and #char.experiments == 10, "I changed something is kept even when the plan's tests fill the list")
    ns.planLabels = savedLabels

    -- One idle %, one damage per second: the after-fight line and the advice agree.
    local n = ns.FightNumbers(first)
    check(n.dps and math.abs(n.dps - 900 / 12) < 0.01, "a fight's damage per second is over the meter's own seconds")

    -- An old or broken day entry can't break the report.
    table.insert(char.days, 1, { date = ns.Days()[1] and ns.Days()[1].date or "2026-12-06" })
    table.insert(char.days, 1, "junk")
    local okReport, text = pcall(ns.BuildReport)
    check(okReport and type(text) == "string" and text:find("## Last 30 days", 1, true), "a day missing its numbers, or not a table, doesn't break the report")

    -- ns.Try passes every value back, nils in between included.
    local ok, a, b, c = ns.Try("test", function() return 1, nil, 3 end)
    check(ok and a == 1 and b == nil and c == 3, "ns.Try keeps every value")

    -- No snapshot in a fight.
    IN_COMBAT = true
    check(ns.TakeSnapshot() == false, "no snapshot is taken in a fight")
    IN_COMBAT = false

    -- /so clear clears what was measured from the fights too.
    -- 0.13.0: it asks first, and a second /so clear does it.
    local before = #char.fights
    SlashCmdList.SECONDOPINION("clear")
    check(before == 0 or #char.fights == before, "/so clear asks first and keeps the fights")
    SlashCmdList.SECONDOPINION("clear")
    check(#char.fights == 0 and #char.experiments == 0 and next(char.best) == nil, "/so clear also clears tests and best fights")
end

-- 0.9.0: paste your AI's answer back into the game.
do
    local char = ns.Char()
    local me = ns.FolderName()
    SecondOpinionPlan = nil
    char.pastedPlan, char.planFrom, char.filePlanSeen = nil, nil, nil
    -- The report asks every AI for the block, with this character's name.
    local report = ns.BuildReport()
    check(report:find("SO-PLAN 1 " .. me, 1, true) and report:find("END (the number of lines", 1, true), "the report ends by asking for the SO-PLAN block, named for this character")
    check(report:find("## Interface: 16001", 1, true) or report:find("## Interface: ", 1, true), "the plan-file option gives the game's interface number")

    -- A chat answer: coaching first, then the block, with chat formatting on it.
    local answer = table.concat({
        "Here's how you're doing. Your idle time is fine.",
        "",
        "```",
        "SO-PLAN 1 " .. me,
        "**by:** ChatGPT",
        "written: 2026-12-07",
        "summary: Finish Improved Judgement and fill your bars",
        "verdict: Solid: idle is down to 18%.",
        "top: Take Improved Judgment 2/2 | Judgement came back every 9 s",
        "top: Put Consecration on a bar | it's in your spellbook, on no bar",
        "since: First read.",
        "good: No deaths in 20 fights.",
        "next: Pull two at a time.",
        "- item: Reach level 25 | the next talent point | level=25",
        "- item: Take Improved Judgment | shorter cooldown | talent=Improved Judgment; rank=2",
        "item: Make a Seal macro | one button for both seals | macro=Seal Swap; body=/cast Seal of the Crusader\\n/cast Seal of Righteousness",
        "item: Wear shoulders | armor | slot=shoulder; itemLevel=20",
        "item: Read the Deadmines guide | before you go",
        "END 13",
        "```",
        "Good luck!",
    }, "\n")
    local plan, problems, notes = ns.UsePastedAnswer(answer)
    check(plan and #problems == 0, "a pasted answer with the block is read: " .. table.concat(problems or {}, " "))
    check(plan.by == "ChatGPT" and plan.read.verdict == "Solid: idle is down to 18%." and #plan.read.top == 2, "bold, code fences and chat text around the block don't get in the way")
    check(#plan.items == 5 and plan.items[1].level == 25 and plan.items[3].body == "/cast Seal of the Crusader\n/cast Seal of Righteousness", "the steps and their checks are read; \\n in a macro body is a new line")
    check(plan.items[2].talent == "Improved Judgement" and table.concat(notes, " "):find("Spelling fixed", 1, true), "a misspelled talent is fixed to the game's spelling, and it says so")
    check(plan.items[4].slot == "Shoulder", "a slot written in lower case is the game's slot")
    check(ns.Plan() == plan and char.pastedPlan == plan, "the pasted plan is the plan now, kept in the character's own file")
    local state = ns.PlanState()
    check(state and #state.items == 5, "it shows as a checklist")
    check(ns.ResultsKey() ~= nil, "and on the Results page")

    -- A newer plan file wins; pasting again wins back.
    SecondOpinionPlan = { [me] = { written = "2026-12-08", by = "Claude", summary = "From a file", items = { { text = "Step", why = "x" } } } }
    check(ns.Plan().by == "Claude", "a new plan file is the newer plan")
    ns.UsePastedAnswer(answer)
    check(ns.Plan().by == "ChatGPT", "pasting again makes the pasted one current")
    SecondOpinionPlan = nil

    -- Problems are said plainly, and nothing is changed.
    local _, p1 = ns.ParsePlanText("Here's my advice, no block at all.")
    check(p1[1]:find("no SO-PLAN block", 1, true), "no block: it says to ask for one")
    local _, p2 = ns.ParsePlanText("SO-PLAN 1 " .. me .. "\nby: X\nitem: A step | why")
    check(p2[1]:find("no END line", 1, true), "a cut-off paste is caught")
    local _, p3 = ns.ParsePlanText("SO-PLAN 1 Someone-Else\nby: X\nitem: A step | why\nEND 2")
    check(p3[1]:find("is for Someone-Else", 1, true), "a plan for another character is refused, by name")
    check(ns.Plan().by == "ChatGPT", "a refused paste leaves the plan as it was")
    -- Text in the block is only ever text.
    local odd = ns.ParsePlanText("SO-PLAN 1 " .. me .. "\nby: X\nitem: os.exit() | SecondOpinionChar = nil\nEND 2")
    check(odd and odd.items[1].text == "os.exit()" and type(SecondOpinionChar) == "table", "code in the block is just words")
    -- 0.13.1: headings and numbered lines, as AIs write them.
    local md = ns.ParsePlanText("## SO-PLAN 1 " .. me .. "\n**by:** X\n1. item: A step | why\n2) item: Another | why\n# END 3")
    check(md and #md.items == 2, "## headings and numbered steps are read")
    -- No name, or only the first name: taken as this character, with a note.
    local noName = ns.ParsePlanText("SO-PLAN 1\nby: X\nitem: A step | why\nEND 2")
    check(noName and noName.character == me, "a block with no name is for this character")
    local realUnitName = UnitName
    UnitName = function() return "Tester", "Wolfbane" end
    local firstOnly, _, firstNotes = ns.ParsePlanText("SO-PLAN 1 Tester\nby: X\nitem: A step | why\nEND 2")
    check(firstOnly and table.concat(firstNotes, " "):find("taken as Tester-Wolfbane", 1, true), "only the first name is taken, and it says so")
    local _, otherRealm = ns.ParsePlanText("SO-PLAN 1 Tester-Darkbane\nby: X\nitem: A step | why\nEND 2")
    check(otherRealm[1] and otherRealm[1]:find("is for Tester-Darkbane", 1, true), "the same name on another realm is still refused")
    UnitName = realUnitName
    -- A typo is fixed; a different spell one letter away isn't.
    local snapNow = char.snapshot
    char.snapshot = { spells = { "Seal of Might", "Heroic Strike", "Judgement" } }
    local fix = { items = { { text = "a", spell = "Seal of Light" }, { text = "b", spell = "Heroic Strke" }, { text = "c", spell = "Judgment" } } }
    ns.CheckPlanNames(fix)
    check(fix.items[1].spell == "Seal of Light", "Seal of Light isn't changed to Seal of Might")
    check(fix.items[2].spell == "Heroic Strike" and fix.items[3].spell == "Judgement", "real typos are still fixed")
    char.snapshot = snapNow

    -- The page: paste, press Use this plan, and Results shows it.
    local before = #Frames()
    ns.OpenPaste()
    local box
    for i = before + 1, #Frames() do
        local f = Frames()[i]
        if f.__scripts.OnEscapePressed then box = f end
    end
    check(box ~= nil, "the paste page has a box to paste into")
    box:SetText(answer:gsub("ChatGPT", "Gemini"))
    Button("^Use this plan$").__scripts.OnClick(Button("^Use this plan$"))
    check(ns.Plan().by == "Gemini" and ns.ResultsCover() and ns.ResultsCover().__shown, "Use this plan takes it, and Results opens")
    -- A whole answer pasted by the player is used by itself; part of one waits.
    ns.OpenPaste()
    local after = C_Timer.After
    C_Timer.After = function(delay, fn) if delay == 0.4 then fn() end end
    box:SetText((answer:gsub("ChatGPT", "Halfway"):gsub("\nEND.*$", "")))
    box.__scripts.OnTextChanged(box, true)
    check(ns.Plan().by == "Gemini", "part of an answer isn't used by itself")
    box:SetText((answer:gsub("ChatGPT", "Pasted")))
    box.__scripts.OnTextChanged(box, true)
    check(ns.Plan().by == "Pasted", "a whole pasted answer is")
    C_Timer.After = after
    box:SetText("nothing useful")
    ns.OpenPaste()
    Button("^Use this plan$").__scripts.OnClick(Button("^Use this plan$"))
    check(AllTexts():find("no SO-PLAN block", 1, true), "a bad paste says why, on the page")

    -- Plan status: a plan file for other characters only.
    char.pastedPlan, char.planFrom = nil, nil
    SecondOpinionPlan = { ["Other-Name"] = { items = {} } }
    local status = ns.PlanStatus()
    check(status and status.text:find("Other-Name", 1, true) and status.text:find(me, 1, true), "a plan file for someone else says whose it is")
    SecondOpinionPlan = nil
end

-- 0.9.0: "since your plan" gives the AI numbers.
do
    local plan = ns.UsePastedAnswer("SO-PLAN 1 " .. ns.FolderName() .. "\nby: Tester\nverdict: ok\nitem: A step | why\nEND 3")
    check(plan ~= nil, "a small plan pastes")
    SlashCmdList.SECONDOPINION("")
    if not AllTexts():find("Your plan (", 1, true) then SlashCmdList.SECONDOPINION("") end
    check(AllTexts():find("done, pasted " .. date("%H:%M"), 1, true), "the plan heading says it's the pasted one, and when")
    Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a", 3)
    IN_COMBAT = true; Fire("PLAYER_REGEN_DISABLED")
    Wait(0.5); Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a", 1)
    Wait(6); IN_COMBAT = false; Fire("PLAYER_REGEN_ENABLED")
    for _ = 1, 6 do RunAfters() end
    local line = ns.SincePlanLine()
    check(line and line:find("Since this plan arrived", 1, true) and line:find("1 fight", 1, true), "the report says what happened since the plan arrived: " .. tostring(line))
    check(ns.BuildReport():find("Since this plan arrived", 1, true), "it's in the report, under the plan")
end

-- 0.9.1: the short report, key numbers on advice rows, the Help page.
do
    local full = ns.BuildReport(ns.Char().fights)
    local short = ns.BuildShortReport(ns.Char().fights, "## How am I doing? (test)")
    check(#short < 7000 and #short < #full / 2, ("the short report is short: %d bytes against %d"):format(#short, #full))
    check(short:find("SO-PLAN 1 " .. ns.FolderName(), 1, true) and short:find("World of Warcraft: Forever", 1, true), "it still asks for the SO-PLAN block, for Forever")
    check(not short:find("### Fight", 1, true) and not short:find("If you can write files", 1, true), "it leaves out each fight and the plan-file part")
    check(short:find("- Gear (item levels):", 1, true) and short:find("- Talents (", 1, true) and short:find("Summary of the last", 1, true), "it keeps gear, talents and the fight summary on a line each")
    check(ns.AnswerFormat():find("If you can write files", 1, true), "the full report still explains the plan file")

    ns.ShowAsk()
    local size = Button("^Short version$")
    check(size ~= nil, "the Ask page offers a short version")
    size.__scripts.OnClick(size)
    check(Button("^Full version$") ~= nil and AllTexts():find("for phones and free chats", 1, true), "pressing it shows the short one and says so")
    check(ns.SavedReportText():find("### Fight", 1, true) or ns.SavedReportText():find("## Fights", 1, true), "the saved file stays the full report")
    Button("^Full version$").__scripts.OnClick(Button("^Full version$"))
    check(Button("^Short version$") ~= nil, "and back")

    check(ns.FindingKeyLine({ area = "Gear", saw = "Nothing worn in: Neck, Shoulder." }) == "Nothing worn in: Neck, Shoulder", "a finding's second line is its evidence")
    local long = ns.FindingKeyLine({ area = "Rotation", saw = "For 9 of 34 seconds of fighting you pressed nothing you could have. Longest gap: 6 seconds." })
    check(#long <= 60 and long:sub(-3) == "...", "a long one is cut at a word: " .. long)
    check(ns.FindingKeyLine({ area = "Gear" }) == "Gear", "with nothing seen, the area")

    ns.OpenHelp()
    local t = AllTexts()
    check(t:find("How SecondOpinion and your AI work together", 1, true) and t:find("On a controller", 1, true) and t:find("what to ask is at the top", 1, true), "the Help page explains the loop and the controller")
    check(Button("^Help$") ~= nil, "Help is in the title bar")
    local helpText
    for _, r in ipairs(regions) do if r.__text and r.__text:find("How SecondOpinion and your AI work together", 1, true) then helpText = r end end
    local function Visible(frame)
        while frame do if frame.__shown == false then return false end; frame = frame.__parent end
        return true
    end
    check(helpText and Visible(helpText), "the Help text shows")
    SecondOpinionWindow.padBack()
    check(not Visible(helpText), "B leaves the Help page")
end

-- 0.9.2: the game's text box gives a pasted | back as ||.
do
    local answer = "SO-PLAN 1 " .. ns.FolderName() .. [[

by: Claude
verdict: On track.
top: Keep your talents || Matches the build
item: Take Improved Judgement 2/2 || Shorter cooldown || talent=Improved Judgement; rank=2
item: Make an Aura macro || One button || macro=Aura; body=/cast Devotion Aura
item: Reach level 16 || Next talent || level=16
END 6]]
    local plan, problems = ns.ParsePlanText(answer)
    check(plan and #problems == 0, "a paste with doubled bars reads cleanly: " .. table.concat(problems or {}, " / "))
    local items = plan and plan.items or {}
    check(items[1] and items[1].why == "Shorter cooldown" and items[1].talent == "Improved Judgement" and items[1].rank == 2, "the why and the talent check both survive")
    check(items[2] and items[2].macro == "Aura" and items[2].body == "/cast Devotion Aura", "the macro check survives")
    check(items[3] and items[3].level == 16, "the level check survives")
    check(plan and plan.read and plan.read.top and plan.read.top[1] and plan.read.top[1].why == "Matches the build", "a top line's evidence survives")
end

-- 0.9.3: Results columns show whole blocks, never a line cut in half.
do
    ns.ShowResults()
    local c = ns.ResultsCover()
    local function Size(col)
        for _, t in ipairs(col.texts) do
            t.GetStringHeight = function() return 30 end
            t.SetAlpha = function(self, a) self.__alpha = a end
        end
        for _, ch in ipairs(col.charts) do
            ch.GetHeight = function() return 54 end
            ch.SetAlpha = function(self, a) self.__alpha = a end
        end
        col.scroll.GetHeight = function() return 120 end
    end
    Size(c.left); Size(c.right)
    ns.ShowResults()
    local function Visible(col)
        local shown, hidden, cut = 0, 0, false
        local limit = (col.start or 0) - 8 + 120 - 6
        for _, b in ipairs(col.blocks) do
            if b.region.__alpha == 1 then
                shown = shown + 1
                if b.bottom > limit and b.top ~= col.start then cut = true end
            elseif b.top >= (col.start or 0) then hidden = hidden + 1 end
        end
        return shown, hidden, cut
    end
    local shown, hidden, cut = Visible(c.left)
    check(#c.left.blocks >= 3 and shown > 0 and hidden > 0 and not cut, ("a long column shows whole blocks only: %d shown, %d on later pages"):format(shown, hidden))
    check(c.more.label.__text == "More", "More says there's more")
    local firstStart = c.left.start
    c.more.__scripts.OnClick(c.more)
    check(c.left.start > firstStart and not select(3, Visible(c.left)), "More starts the next page at a whole block")
    for _ = 1, 20 do
        if c.more.label.__text == "Back to top" then break end
        c.more.__scripts.OnClick(c.more)
    end
    check(c.more.label.__text == "Back to top", "the last page offers Back to top")
    c.more.__scripts.OnClick(c.more)
    check(c.left.start == 0 and c.more.label.__text == "More", "and Back to top goes back")
    c.left.Step(-1)
    check(c.left.start > 0, "the wheel steps down a block page")
    for _ = 1, 10 do c.left.Step(1) end
    check(c.left.start == 0, "and back up to the top")
end

-- 0.13.0: Protection keeps its shield, and a pasted macro keeps its semicolons.
do
    local savedItem, savedLink, savedDB = C_Item, GetInventoryItemLink, AltGlanceDB
    local INFO3 = {
        ["9101"] = { "Heavy Broadsword", 14, 14, "INVTYPE_2HWEAPON", 2, 8 },
        ["9102"] = { "Bronze Knife", 20, 15, "INVTYPE_WEAPON", 2, 15 },
    }
    local S3 = {
        ["9101"] = { ITEM_MOD_STAMINA_SHORT = 5, ITEM_MOD_STRENGTH_SHORT = 4, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 12.6 },
        ["9102"] = { ITEM_MOD_STAMINA_SHORT = 3, ITEM_MOD_STRENGTH_SHORT = 1, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 10 },
        ["1"] = { ITEM_MOD_STRENGTH_SHORT = 1, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 5.4 },
        ["2"] = { ITEM_MOD_STAMINA_SHORT = 1, ITEM_MOD_STRENGTH_SHORT = 1, RESISTANCE0_NAME = 20 },
    }
    local function Id(link) return tostring(link):match("(%d+)") end
    C_Item = { GetItemInfo = function(link)
            local i = INFO3[Id(link)]
            if i then return i[1], "item:" .. Id(link), 2, i[2], i[3], "", "", 1, i[4], 0, 0, i[5], i[6] end
        end, GetItemStats = function(link) return S3[Id(link)] end }
    GetInventoryItemLink = function(_, slot) return slot == 16 and "item:1" or slot == 17 and "item:2" or nil end
    AltGlanceDB = { chars = {}, recipes = { [UnitGUID and UnitGUID("player") or "me"] = { Blacksmithing = { list = { { out = 9101 }, { out = 9102 } } } } } }
    local function Names(spec, class)
        local out = {}
        for _, item in ipairs(ns.CraftedUpgrades(15, class, spec).list) do out[#out + 1] = item.name end
        return table.concat(out, ",")
    end
    check(Names("WARRIOR/protection", "WARRIOR") == "Bronze Knife", "Protection is offered the one-hander, never the two-hander: " .. Names("WARRIOR/protection", "WARRIOR"))
    check(Names("PALADIN/protection", "PALADIN"):find("Broadsword") == nil, "nor a Protection paladin")
    check(Names("WARRIOR/arms", "WARRIOR") == "Heavy Broadsword", "Arms still gets it: " .. Names("WARRIOR/arms", "WARRIOR"))
    -- A crafted item that only adds Attack Power.
    INFO3["9103"] = { "Fighter's Belt", 14, 14, "INVTYPE_WAIST", 4, 3 }
    S3["9103"] = { ITEM_MOD_ATTACK_POWER_SHORT = 20 }
    check(Names("WARRIOR/arms", "WARRIOR"):find("Belt", 1, true) == nil, "not one of yours to craft yet")
    AltGlanceDB.recipes[UnitGUID and UnitGUID("player") or "me"].Blacksmithing.list[3] = { out = 9103 }
    check(Names("WARRIOR/arms", "WARRIOR"):find("Fighter's Belt", 1, true), "Arms is offered Attack Power: " .. Names("WARRIOR/arms", "WARRIOR"))
    check(Names("WARRIOR/fury", "WARRIOR"):find("Fighter's Belt", 1, true), "and so is Fury: " .. Names("WARRIOR/fury", "WARRIOR"))
    C_Item, GetInventoryItemLink, AltGlanceDB = savedItem, savedLink, savedDB
    local plan = ns.ParsePlanText("SO-PLAN 1 " .. ns.FolderName() .. "\nitem: Make it | why | macro=Rev; body=/startattack\\n/cast [nostance:2] Defensive Stance; Revenge\nEND 1")
    check(plan and plan.items[1].macro == "Rev" and plan.items[1].body == "/startattack\n/cast [nostance:2] Defensive Stance; Revenge",
        "a pasted macro keeps what comes after a semicolon: " .. tostring(plan and plan.items[1].body))
end

-- Plan gear (0.10.0): does an item meet a gear goal of the plan? For
-- tooltips, quest rewards, loot, and other addons (CraftingMate).
do
    local savedItem, savedLink, savedContainer = C_Item, GetInventoryItemLink, C_Container
    local INFO2 = {
        ["item:3001"] = { "Ironforge Maul", 25, 18, "INVTYPE_2HWEAPON", 2, 5 },
        ["item:3002"] = { "Low Maul", 20, 15, "INVTYPE_2HWEAPON", 2, 5 },
        ["item:3003"] = { "Int Staff", 30, 15, "INVTYPE_2HWEAPON", 2, 10 },
        ["item:3004"] = { "Clay Ring", 20, 17, "INVTYPE_FINGER", 4, 0 },
        ["item:3005"] = { "Big Maul", 35, 26, "INVTYPE_2HWEAPON", 2, 5 },
        ["worn:sword"] = { "Old Sword", 19, 10, "INVTYPE_2HWEAPON", 2, 8 },
    }
    local S = {
        ["item:3001"] = { ITEM_MOD_STRENGTH_SHORT = 9, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 15 },
        ["item:3002"] = { ITEM_MOD_STRENGTH_SHORT = 9, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 15 },
        ["item:3003"] = { ITEM_MOD_INTELLECT_SHORT = 20 },
        ["item:3004"] = {},
        ["item:3005"] = { ITEM_MOD_STRENGTH_SHORT = 20, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 20 },
        ["worn:sword"] = { ITEM_MOD_STRENGTH_SHORT = 2, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 10 },
    }
    C_Item = {
        GetItemInfo = function(link)
            local i = INFO2[link]
            if i then return i[1], link, 2, i[2], i[3], "", "", 1, i[4], 0, 0, i[5], i[6] end
        end,
        GetItemStats = function(link) return S[link] end,
    }
    local worn16 = "worn:sword"
    GetInventoryItemLink = function(_, slot) if slot == 16 then return worn16 end end
    local char = ns.Char()
    local pastedWas, fromWas, snapWas = char.pastedPlan, char.planFrom, char.snapshot
    char.pastedPlan, char.planFrom = nil, nil
    char.snapshot = { trees = { Retribution = 5 }, level = 24 }
    SecondOpinionPlan = { [ns.FolderName()] = { by = "Claude", written = "2026-12-06", items = {
        { text = "Better weapon", why = "Auto-attack is most of your damage", slot = "Main hand", itemLevel = 22 },
        { text = "Wear a ring", slot = "Ring 1", itemLevel = 15 } } } }
    ns.ForgetPlanMatches()
    local match = ns.PlanMatch("item:3001")
    check(match and match.lines[1] == "Meets your SecondOpinion plan: Main hand item level 22+ (you wear 19); this is 25."
        and match.lines[2]:find("^For Retribution: %+") and match.lines[#match.lines] == "Plan: Auto-attack is most of your damage",
        "an item that meets a goal says why, briefly: " .. table.concat(match and match.lines or {}, " / "))
    check(ns.PlanMatch("item:3002") == nil, "under the goal's item level: no")
    check(ns.PlanMatch("item:3003") == nil, "worse for the spec: no")
    check(ns.PlanMatch("item:3004") == nil, "no stats known: no")
    check(ns.PlanMatch("item:3005") == nil, "not wearable yet: never suggested")
    local copy = SecondOpinion_PlanMatch("item:3001")
    check(copy and copy[1] == match.lines[1] and copy ~= match.lines, "other addons get a copy of the reason")
    -- Quest rewards.
    GetNumQuestChoices = function() return 2 end
    GetNumQuestRewards = function() return 0 end
    GetQuestItemLink = function(_, i) return i == 1 and "item:3002" or "item:3001" end
    local printed = #PRINTED
    Fire("QUEST_COMPLETE")
    check(table.concat(PRINTED, " ", printed + 1):find("Quest reward item:3001 meets your plan's Main hand goal (choose it).", 1, true),
        "a quest's reward that meets the plan is named: " .. table.concat(PRINTED, " ", printed + 1))
    -- Loot in your bags, named once.
    C_Container = { GetContainerNumSlots = function(bag) return bag == 0 and 2 or 0 end,
        GetContainerItemLink = function(_, slot) return slot == 1 and "item:3003" or "item:3001" end }
    printed = #PRINTED
    Fire("BAG_UPDATE_DELAYED")
    RunAfters()
    check(table.concat(PRINTED, " ", printed + 1):find("item:3001 in your bags meets your plan's Main hand goal: equip it.", 1, true),
        "new gear in your bags that meets the plan is named")
    printed = #PRINTED
    Fire("BAG_UPDATE_DELAYED")
    RunAfters()
    check(#PRINTED == printed, "once")
    -- Your AI's picks (0.11.0): pasted with pick=, marked first, whatever the score says.
    local parsed = ns.ParsePlanText("SO-PLAN 1 " .. ns.FolderName() .. "\nby: T\nverdict: ok\nitem: Better weapon | why | slot=Main hand; itemLevel=22; pick=3002, 3001\nEND 3")
    check(parsed and parsed.items[1].picks and parsed.items[1].picks[1] == 3002 and parsed.items[1].picks[2] == 3001, "pick= is read: the AI's items, best first")
    SecondOpinionPlan[ns.FolderName()].items[1].picks = { 3002 }
    ns.ForgetPlanMatches()
    local picked = ns.PlanMatch("item:3002")
    check(picked and picked.pick == 1 and picked.lines[1]:find("Your AI's pick first for your plan's Main hand goal", 1, true),
        "the AI's pick counts even under the item level, and says so: " .. tostring(picked and picked.lines[1]))
    check(SecondOpinion_ActivePlan().goals[1].picks[1] == 3002, "AuctionMate gets the picks")
    AuctionMate_GearChoices = function() return { when = "2026-12-06 23:00", goals = { { word = "Main hand", itemLevel = 22, worn = 19, picks = { 3002 },
        items = { { id = 3001, name = "Great Maul", itemLevel = 25, price = 12345, change = "+5.0 damage per second" } } } } } end
    local shop = table.concat(ns.ShopPart() or {}, "\n")
    check(shop:find("Great Maul (item 3001), item level 25: +5.0 damage per second; about 1g 23s 45c", 1, true) and shop:find("pick=", 1, true)
        and shop:find("last picks: 3002", 1, true), "the report lists the gear for sale, for the AI to pick from")
    check(ns.BuildReport():find("## Gear for sale that meets their plan", 1, true), "it's in the report")
    AuctionMate_GearChoices = function() return nil end
    check(table.concat(ns.ShopPart() or {}, "\n"):find("still looking", 1, true), "AuctionMate still looking: says so")
    AuctionMate_GearChoices = nil
    check(table.concat(ns.ShopPart() or {}, "\n"):find("AuctionMate isn't on", 1, true), "no AuctionMate: says so")
    SecondOpinionPlan[ns.FolderName()].items[1].picks = nil
    ns.ForgetPlanMatches()
    -- Wearing it meets the goal: nothing else is wanted for that slot.
    worn16 = "item:3001"
    Fire("PLAYER_EQUIPMENT_CHANGED")
    check(ns.PlanMatch("item:3005") == nil, "a goal you meet asks for nothing more")
    SecondOpinionPlan, GetNumQuestChoices, GetNumQuestRewards, GetQuestItemLink = nil, nil, nil, nil
    C_Item, GetInventoryItemLink, C_Container = savedItem, savedLink, savedContainer
    char.pastedPlan, char.planFrom, char.snapshot = pastedWas, fromWas, snapWas
    ns.ForgetPlanMatches()
end

-- 0.10.2: never a step back for your path.
do
    local w = { str = 5, agi = 2, int = 1 }
    check(ns.PlanGearFits({ ITEM_MOD_STRENGTH_SHORT = 1, ITEM_MOD_AGILITY_SHORT = 5 }, { ITEM_MOD_STRENGTH_SHORT = 3 }, w, { classID = 4, subclassID = 3, equipLoc = "INVTYPE_LEGS" }) == false,
        "less of your main stat (Strength for Ret): never suggested")
    check(ns.PlanGearFits({ ITEM_MOD_STRENGTH_SHORT = 4 }, { ITEM_MOD_STRENGTH_SHORT = 3 }, w, { classID = 4, subclassID = 3, equipLoc = "INVTYPE_LEGS" }) == true,
        "more Strength: fine")
end

-- 0.12.1: "Bigger window" survives a refresh, and the screen still caps it.
do
    local L = ns.Look
    if L and L.Layout then
        local w = { notice = { IsShown = function() return false end },
            body = { ClearAllPoints = function() end, SetPoint = function() end, SetHeight = function() end },
            SetHeight = function() end, SetScale = function(self, s) self.scale = s end }
        w.wantScale = 1.2
        L.Layout(w, 420)
        check(w.scale and w.scale > 1, "the bigger window stays bigger after a layout: " .. tostring(w.scale))
        w.wantScale = nil
        L.Layout(w, 420)
        check(w.scale and w.scale <= 1, "and normal size without it")
    end
end

-- 0.13.0: SO Bridge. Without it nothing changes; with it, Copy for me
-- leaves the report for the helper and an answer it brought is used once.
do
    check(not ns.HasBridge(), "no bridge: the Ask page is as before")
    SecondOpinionBridge = { version = 1 }
    check(not ns.HasBridge(), "a Bridge.lua with no stamp doesn't count")
    SecondOpinionBridge = { version = 1, seen = time() - 3 * 3600 }
    check(not ns.HasBridge(), "nor one the helper last stamped hours ago (it isn't running)")
    SecondOpinionBridge = { version = 1, seen = time() - 60 }
    check(ns.HasBridge(), "a fresh stamp: the helper is running")
    local reloaded = false
    ReloadUI = function() reloaded = true end
    local ok = ns.BridgeCopy("line one\nline two")
    check(ok and not reloaded and ns.ReloadCard():IsShown() and SecondOpinionDB.clip.lines[2] == "line two" and SecondOpinionDB.clip.char == ns.FolderName(),
        "Copy for me keeps the report for the helper and asks for the reload")
    ns.ReloadCard():Hide(); ns.ReloadCard().__scripts.OnHide(ns.ReloadCard())
    check(not SecondOpinionDB.clip and not SecondOpinionDB.clipPending and not ns.BridgeWaiting(), "put off: nothing waits for the helper")
    ns.BridgeLoad()
    check(SecondOpinionDB.loadPending and ns.ReloadCard():IsShown(), "Load answer asks for the reload too")
    ns.ReloadCard():Hide(); ns.ReloadCard().__scripts.OnHide(ns.ReloadCard())
    check(not SecondOpinionDB.loadPending, "and can be put off")
    SecondOpinionPlanPaste = { [ns.FolderName()] = { at = 111, text = "Here you go.\nSO-PLAN 1 " .. ns.FolderName() .. "\nby: Bridge AI\nverdict: fine\nitem: A bridged step | why\nEND 3" } }
    ns.Char().pastedPlan = nil
    ns.BridgeOnLogin()
    check(ns.Char().pastedPlan and ns.Char().pastedPlan.by == "Bridge AI", "an answer the helper brought is used at login")
    ns.Char().pastedPlan = nil
    ns.BridgeOnLogin()
    check(ns.Char().pastedPlan == nil, "and only once")
    -- Hours into a session the buttons must still be there.
    local realTime = time
    time = function() return realTime() + 3 * 3600 end
    check(ns.HasBridge(), "three hours after login the helper still counts as running")
    time = realTime
    -- After the copy the Ask page leads with Load answer, until one came.
    SecondOpinionDB.clipPending = nil
    ns.BridgeCopy("x")
    check(ns.BridgeWaiting(), "report copied: waiting for the answer")
    ns.ShowAsk()
    ns.AskSays("next")
    local load, copy
    for _, f in ipairs(Frames()) do
        local words = f.label and f.label.GetText and f.label:GetText()
        if words == "Load answer (reloads)" then load = f elseif words == "Copy again (reloads)" then copy = f end
    end
    check(load and copy and load.yRank < copy.yRank, "Y is Load answer once the report is copied")
    ns.Char().bridgeAsked = nil
    ns.ShowAsk()
    check(load.yRank > copy.yRank and copy.label:GetText() == "Copy for me (reloads)", "and Copy for me before that")
    local clicked = copy.__scripts.OnClick
    clicked(copy)
    check(SecondOpinionDB.clip.lines[1] == ns.ASK_PROMPT, "what to ask is copied along with the report")
    SecondOpinionPlanPaste[ns.FolderName()].at = 222
    ns.BridgeOnLogin()
    check(not ns.BridgeWaiting(), "answer used: not waiting any more")
    ns.Char().pastedPlan = nil
    -- A whole chat: the report's example block, then the answer.
    local example = "SO-PLAN 1 Some-One\nby: (your name, e.g. ChatGPT, Claude, Gemini)\nitem: (a step, short) | (why)\nEND (the number of lines)\n"
    local none, why = ns.ParsePlanText(example)
    check(none == nil and why[1]:find("your report"), "the report itself isn't taken for an answer")
    local plan = ns.ParsePlanText(example .. "Sure!\n**SO-PLAN 1 " .. ns.FolderName() .. "**\nby: Chat AI\nverdict: ok\nEND 2")
    check(plan and plan.by == "Chat AI", "a whole copied chat: the last block is the answer")
    SecondOpinionBridge, SecondOpinionPlanPaste = nil, nil
end

-- 0.14.0: SecondOpinion's own plan, no AI needed.
do
    local char = ns.Char()
    char.pastedPlan, SecondOpinionPlan = nil, nil
    for _ = 1, 4 do Fight({ idle = 8 }) end
    Fight({ die = true }); Fight({ die = true })
    RunAfters()
    check(#(char.fights or {}) >= 3, "there are fights to plan from")
    local plan, why = ns.UseOwnPlan()
    check(plan, "SecondOpinion makes a plan by itself: " .. tostring(why))
    check(plan.by == "SecondOpinion" and plan.own and #plan.items >= 1 and #plan.items <= 5, "up to 5 steps, by SecondOpinion")
    local whys = true
    for _, item in ipairs(plan.items) do if not (item.text ~= "" and item.why and item.why ~= "") then whys = false end end
    check(whys, "every step says why")
    check(plan.read and plan.read.verdict and plan.read.verdict:find("fights:", 1, true), "with a read for Results, from the same numbers")
    check(ns.Plan() == plan, "it's the plan in use")
    -- It reads back as a plan an AI could have written.
    for _, item in ipairs(plan.items) do
        check(ns.PlanWatch(item) or item.talent or item.spell or item.slot, "a step SecondOpinion can tick: " .. item.text)
    end
    ns.ToggleWindow(true)
    ns.RefreshWindow()
    check(AllTexts():find("made by SecondOpinion", 1, true), "the list says where the plan came from")
    -- A step ticking is said in chat, once; steps done at the start aren't news.
    table.insert(plan.items, { text = "Reach level 99", why = "test", level = 99 })
    ns.PlanProgress()
    local before = #PRINTED
    ns.PlanProgress()
    check(#PRINTED == before, "nothing new, nothing said")
    local level = char.snapshot.level
    char.snapshot.level = 99
    ns.PlanProgress()
    check(table.concat(PRINTED, " ", before + 1):find("plan step done:|r Reach level 99", 1, true), "a step that ticks is said in chat")
    before = #PRINTED
    ns.PlanProgress()
    check(#PRINTED == before, "and only once")
    char.snapshot.level = level
    -- Too few fights: it says so instead.
    local fights = char.fights
    char.fights = { fights[#fights] }
    local none, words = ns.OwnPlan()
    check(none == nil and words:find("3", 1, true), "with too few fights it says to play a few more")
    char.fights = fights
    check(SlashCmdList and true, "done")
end

-- 0.15.0: past plans, kept with how each went.
do
    local char = ns.Char()
    char.planHistory = nil
    local me = ns.FolderName()
    local function Answer(by, summary)
        return table.concat({ "SO-PLAN 1 " .. me, "by: " .. by, "written: 2026-12-20", "summary: " .. summary,
            "verdict: Fine.", "item: Reach level 2 | test | level=2", "item: Reach level 99 | test | level=99", "END 6" }, "\n")
    end
    ns.UsePastedAnswer(Answer("First AI", "Plan one"))
    check(char.planHistory and #char.planHistory >= 1, "the plan it replaced is kept")
    ns.UsePastedAnswer(Answer("Second AI", "Plan two"))
    local last = char.planHistory[1]
    check(last.by == "First AI" and #last.done == 1 and #last.open == 1 and last.done[1] == "Reach level 2", "with its steps done and not: " .. tostring(last.by))
    check(last.result and last.result:find("Since this plan arrived", 1, true), "and how the fights went since it arrived")
    local count = #char.planHistory
    ns.UsePastedAnswer(Answer("Second AI", "Plan two"))
    check(#char.planHistory == count, "loading the same answer again keeps nothing twice")
    for i = 1, 7 do ns.UsePastedAnswer(Answer("AI " .. i, "Plan " .. i)) end
    check(#char.planHistory == ns.PLAN_HISTORY, "only the newest 5 are kept")
    local report = ns.BuildReport(ns.Analyze("recent").fights, "")
    check(report:find("## The plans before this one", 1, true) and report:find("Plan from 2026-12-20 by AI 6", 1, true), "the report gives the AI the plans before, with how each went")
    check(select(2, report:gsub("Plan from 2026%-12%-20 by", "")) == 3, "the last 3 of them")
    local short = ns.BuildShortReport(ns.Analyze("recent").fights, "")
    check(short:find("## The plans before this one", 1, true), "the short version has them too")
    ns.ToggleWindow(true)
    ns.RefreshWindow()
    check(AllTexts():find("Past plans", 1, true), "the window lists them under Your character")
end
