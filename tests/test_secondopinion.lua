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
check(texts:find("Your character", 1, true) and texts:find("Talents: Retribution", 1, true), "the character rows include the talent build")
check(texts:find("What we saw", 1, true) and texts:find("What to do", 1, true), "the details show what was seen and what to do")
check(texts:find("Since check-in", 1, true) and texts:find("This session", 1, true) and texts:find("Last 20", 1, true), "the three periods are in the title bar")

-- Check in: the period starts over.
Button("^Check in now$").__scripts.OnClick(Button("^Check in now$"))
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
check(SecondOpinionDB.report:find("NOT WoW Classic", 1, true), "the report tells the AI it's Forever, not Classic")
check(SecondOpinionDB.report:find("## How am I doing? (Since check-in)", 1, true), "the report starts with the findings for the period")
check(SecondOpinionDB.report:find("## Talent build check", 1, true), "the report has the talent build check")
check(AllTexts():find("Ctrl+C", 1, true), "Ask my AI says how to copy it")
check(SecondOpinionDB.reportPeriod == "checkin", "the saved file holds the period asked about")
check(type(SecondOpinionReport) == "table" and #SecondOpinionReport.lines > 10, "Ask my AI also fills the per-character report file, one line per string")
check(table.concat(SecondOpinionReport.lines, "\n") == SecondOpinionDB.report, "the file's lines are the whole report, in order")
check(SecondOpinionReport.about:find("read every line", 1, true) ~= nil, "the file tells the AI how to read it")
check(AllTexts():find("Bizzal\\SavedVariables\\SecondOpinion.lua", 1, true) ~= nil, "Ask my AI names the file to give the AI")
local reloaded = false
ReloadUI = function() reloaded = true end
Button("^Save the file$").__scripts.OnClick(Button("^Save the file$"))
check(reloaded, "Save the file reloads the UI so the game writes it")
ReloadUI = nil
local realUnitName = UnitName
UnitName = function(unit) if unit == "player" then return "Shannizz", "Wolfbane" end return realUnitName(unit) end
check(ns.FolderName() == "Shannizz-Wolfbane", "the folder name has the surname, like the game's character folder")
UnitName = realUnitName
SecondOpinionReport = nil
ns.WriteReport()
check(SecondOpinionReport and #SecondOpinionReport.lines > 10, "the logout report fills the file too")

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
check(SecondOpinionDB.report:find("Not available: SessionRecap is not installed", 1, true), "without SessionRecap the report says the pace isn't available")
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
check(SecondOpinionDB.report:find("## Leveling pace (from the SessionRecap addon)", 1, true) and SecondOpinionDB.report:find("6000 an hour", 1, true), "the report has the leveling pace")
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

-- The saved report isn't rebuilt after every fight, only at /reload, logout or Ask my AI.
SecondOpinionDB.report = "old"
Fight({})
check(SecondOpinionDB.report == "old", "a fight doesn't rebuild the saved report")
Fire("PLAYER_LOGOUT")
check(SecondOpinionDB.report ~= "old" and SecondOpinionDB.report:find("SecondOpinion report", 1, true), "logging out (or /reload) writes it")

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
check(t.noCast == 1 and t.lateStarts == 1, "a fight with no casts and one with a 40-second first cast are recognised")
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
    ACTIONS[3], ACTIONS[4], MACROS[2], MACROS[3] = savedActions3, nil, nil, nil
    GetNumBindings, GetBinding, GetBindingAction = nil, nil, nil
    pcall(ns.TakeSnapshot)
end

-- Old characters are forgotten past 20.
for i = 1, 25 do SecondOpinionDB.chars["US Alt" .. i] = { fights = {}, playedAt = i } end
ns.ForgetOldChars(ns.CharKey())
local count, kept = 0, SecondOpinionDB.chars["US Alt25"] ~= nil
for _ in pairs(SecondOpinionDB.chars) do count = count + 1 end
check(count == 20 and kept and SecondOpinionDB.chars[ns.CharKey()] and not SecondOpinionDB.chars["US Alt1"],
    "only the 20 characters played most recently are kept (" .. count .. ")")

-- Crafted upgrades: your characters' recipes (AltGlance), judged by Wowhead's stat priority.
check(ns.SpecKey("PRIEST", {}, nil) == "PRIEST/shadow" and ns.SpecKey("PALADIN", { Retribution = 3, Holy = 1 }) == "PALADIN/retribution",
    "the spec: the tree with the most points, else the usual leveling one")
check(ns.StatPageURL("PRIEST/holy"):find("priest/discipline/stat%-priority%-pve%-healer$") ~= nil, "Holy Priest uses the Discipline page (Wowhead has none for Holy)")
check(ns.StatWeights("WARRIOR/fury").dps == 0.9 and ns.StatWeights("PRIEST/shadow").hit == 1, "weapon damage counts for fighters; the first stat counts most")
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
