import pathlib, sys
try:
    import lupa.lua51 as lupa
except ImportError:
    import lupa
root = pathlib.Path(sys.argv[1])
L = lupa.LuaRuntime(unpack_returned_tuples=True)
stub = r'''
local t = 100
function GetTime() return t end
function Advance(s) t = t + s end
timers = {}
C_Timer = { After = function(s, fn) timers[#timers+1] = fn end }
function RunTimers() local list = timers; timers = {}; for _, fn in ipairs(list) do fn() end end
frames = {}
local Frame = {}
Frame.__index = function(self, k) if Frame[k] then return Frame[k] end if k == "events" or k == "OnEvent" or k == "text" then return nil end return function() return self end end
function Frame:RegisterEvent(e) self.events = self.events or {}; self.events[e] = true end
function Frame:SetScript(name, fn) self[name] = fn end
function Frame:CreateFontString() return setmetatable({}, Frame) end
function Frame:GetText() return self.text end
function Frame:SetText(x) self.text = x end
function CreateFrame() local f = setmetatable({}, Frame); frames[#frames+1] = f; return f end
function Fire(event, ...) for _, f in ipairs(frames) do if f.events and f.events[event] and f.OnEvent then f.OnEvent(f, event, ...) end end end
UIParent = {}; Minimap = setmetatable({ GetWidth = function() return 140 end }, Frame); GameTooltip = setmetatable({}, Frame); function InCombatLockdown() return false end; UISpecialFrames = {}; function tinsert(t, v) table.insert(t, v) end
SlashCmdList = {}
function print(...) end
function UnitName(u) if u == "target" then return "Defias Thug" end return "Bizzal" end
function GetCurrentRegionName() return "US" end
function GetRealmName() return "Forever" end
function UnitClass() return "Paladin", "PALADIN" end
function UnitRace() return "Human" end
function UnitLevel() return 12 end
function GetRealZoneText() return "Westfall" end
function UnitXP() return 500 end function UnitXPMax() return 2000 end
function GetMoney() return 12345 end
function UnitExists() return true end
function UnitCanAttack() return true end
function UnitClassification() return "normal" end
function UnitHealth() return 300 end function UnitHealthMax() return 400 end
function UnitPowerMax() return 200 end
function UnitStat(_, i) return 10, 20 + i end
function UnitArmor() return 100, 300 end
function UnitAttackPower() return 100, 20, 0 end
function GetCritChance() return 5.2 end
function GetSpellCritChance() return 3 end
function GetSpellBonusDamage() return 12 end
function GetInventoryItemLink(_, slot) if slot == 16 then return "|cff1eff00|Hitem:1234:0:0|h[Rusty Sword]|h|r" end end
function GetItemInfo(link) return "Rusty Sword", link, 2, 12, 10, "Weapon", "Two-Handed Swords", 1, "INVTYPE_2HWEAPON" end
function GetItemStats() return { ITEM_MOD_STRENGTH_SHORT = 4 } end
function GetActionInfo(slot) if slot == 1 then return "spell", 1 elseif slot == 2 then return "macro", 1 end end
function GetMacroInfo(i) if i == 1 then return "Ret Rotation", 1, "#showtooltip\n/startattack" end end
C_Spell = { GetSpellName = function(id) return ({ [1] = "Holy Strike", [2] = "Judgement", [3] = "Seal of the Crusader" })[id] end }
function UnitGUID() return "Player-1" end
date = os.date
function GetNumTalentTabs() return 3 end
local TABS = { "Holy", "Protection", "Retribution" }
local TAL = { Holy = { { "Spiritual Focus", 0, 5 } }, Protection = { { "Toughness", 2, 5 } }, Retribution = { { "Benediction", 1, 5 }, { "Improved Judgement", 0, 2 } } }
function GetTalentTabInfo(tab) return nil, TABS[tab] end
function GetNumTalents(tab) return #TAL[TABS[tab]] end
function GetTalentInfo(tab, i) local t = TAL[TABS[tab]][i]; return t[1], nil, nil, nil, t[2], t[3] end
function UnitCharacterPoints() return 0 end
C_AddOns = { IsAddOnLoaded = function() return false end, DoesAddOnExist = function() return false end }

Enum = { DamageMeterType = { DamageDone = 0, HealingDone = 2, DamageTaken = 7 }, DamageMeterSessionType = { Overall = 0, Current = 1 } }
C_DamageMeter = {
  IsDamageMeterAvailable = function() return true, "" end,
  GetAvailableCombatSessions = function() return { { sessionID = 7, name = "Defias Thug" } } end,
  GetCombatSessionFromID = function(id, kind) return { durationSeconds = 10, totalAmount = 500, combatSources = { { isLocalPlayer = true, totalAmount = 500, amountPerSecond = 50 } } } end,
  GetCombatSessionSourceFromID = function(id, kind) return { totalAmount = 500, combatSpells = { { spellID = 1, totalAmount = 300, amountPerSecond = 30 }, { spellID = 2, totalAmount = 200, amountPerSecond = 20 } } } end,
}
'''
L.execute(stub)
for name in ["Talents.lua", "Builds.lua", "BuildCheck.lua", "Core.lua", "Snapshot.lua", "Fights.lua", "Report.lua", "Coach.lua", "Window.lua", "MinimapButton.lua"]:
    code = (root / name).read_text(encoding="utf-8")
    L.execute("local f = assert(loadstring(...)); f('SecondOpinion', ns_table)", code) if False else None
L.execute("ns_table = {}")
for name in ["Talents.lua", "Builds.lua", "BuildCheck.lua", "Core.lua", "Snapshot.lua", "Fights.lua", "Report.lua", "Coach.lua", "Window.lua", "MinimapButton.lua"]:
    code = (root / name).read_text(encoding="utf-8")
    fn = L.eval("function(code, name) local f, err = loadstring(code, name); if not f then error(err) end; f('SecondOpinion', ns_table) end")
    fn(code, name)
L.execute('''
local orig = ns_table.ShowWindow; ns_table.ShowWindow = function(t, h) lastText = (h or '') .. ' || ' .. t; orig(t, h) end
Fire("ADDON_LOADED", "SecondOpinion")
Fire("PLAYER_LOGIN")
RunTimers()
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 3)
Advance(1)
Fire("PLAYER_REGEN_DISABLED")
Advance(0.5) Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 1)
Advance(4) Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 2)
Fire("UI_ERROR_MESSAGE", 1, "Out of range.")
Fire("UNIT_SPELLCAST_FAILED", "player", "x", 2)
Advance(3)
Fire("PLAYER_REGEN_ENABLED")
RunTimers()
SlashCmdList.SECONDOPINION("")
Fire("PLAYER_REGEN_DISABLED")
Advance(2) Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 1)
Fire("UI_ERROR_MESSAGE", 1, "Out of range.") Fire("UI_ERROR_MESSAGE", 1, "Out of range.")
Advance(6)
Fire("PLAYER_REGEN_ENABLED")
RunTimers()
_G["SecondOpinionMinimapButton"] = nil
SlashCmdList.SECONDOPINION("")
''')
print(L.eval("frames_text()") if False else "")
print(L.eval("lastText"))
