local addonName, ns = ...

-- SecondOpinion: records this character and its fights into
-- SecondOpinionDB, and writes a report a player's own AI can coach from.
-- The game writes the file at /reload and logout.
--
-- Everything that looks at the game goes through pcall, and every value is
-- checked for Forever's hidden ("secret") combat values: what the game won't
-- show is noted in the report's "What SecondOpinion could read" part, not
-- guessed at.

ns.MAX_FIGHTS = 60
ns.ICON = "Interface\\Icons\\INV_Misc_Spyglass_02"

function ns.Print(msg)
    print("|cff6fc3dfSecondOpinion|r: " .. tostring(msg))
end

-- What the game let us read: probe[name] = "ok" | "missing" | "hidden" | "error ...".
ns.probe = {}
function ns.Note(name, result)
    ns.probe[name] = result
end

-- A value we can use, or nil when Forever hides it.
function ns.Plain(value, what)
    if value ~= nil and issecretvalue and issecretvalue(value) then
        ns.hiddenSeen = (ns.hiddenSeen or 0) + 1
        if what then ns.Note(what, "hidden") end
        return nil
    end
    return value
end

-- pcall that records how it went under a name. Every value comes back,
-- nils in between included (a table of them would lose some in Lua 5.1).
local function Pass(what, ok, ...)
    if not ok then
        ns.Note(what, "error " .. tostring((...)):sub(1, 120))
        return nil
    end
    if ns.probe[what] == nil then ns.Note(what, "ok") end
    return ...
end
function ns.Read(what, fn, ...)
    if not fn then ns.Note(what, "missing"); return nil end
    return Pass(what, pcall(fn, ...))
end

function ns.SpellNameOf(id)
    if type(id) ~= "number" then return nil end
    return ns.SpellName(id) or ("spell " .. id)
end

-- The key 0.5.0 and older used in SecondOpinionDB.chars: the first name
-- only, so two characters with the same first name shared a record.
function ns.CharKey()
    local name = UnitName("player") or "?"
    local region = GetCurrentRegionName and GetCurrentRegionName() or ""
    return region .. " " .. name
end

-- Everything about this character lives in its own saved file
-- (SavedVariablesPerCharacter), so characters never mix and the shared
-- file only holds settings.
function ns.Char()
    if type(SecondOpinionChar) ~= "table" then SecondOpinionChar = {} end
    SecondOpinionChar.fights = SecondOpinionChar.fights or {}
    return SecondOpinionChar
end

-- Moves this character's record out of the old shared file, once. The old
-- record went by first name only: it's taken only when its class and race
-- match, so a namesake's fights don't move in.
local OLD_KEEP_DAYS = 30
function ns.MoveOldRecord()
    local char = ns.Char()
    local chars = SecondOpinionDB.chars
    if type(chars) ~= "table" then return end
    if not char.moved then
        local key = ns.CharKey()
        local old = chars[key]
        local snap = type(old) == "table" and old.snapshot
        local _, classFile = UnitClass("player")
        local sameClass = snap and (snap.class == UnitClass("player") or snap.class == classFile)
        if old and #char.fights == 0 and (not snap or (sameClass and snap.race == UnitRace("player"))) then
            for field, value in pairs(old) do if char[field] == nil then char[field] = value end end
            char.fights = old.fights or {}
            char.moved = true
            old.moved = true
        end
    end
    -- The old copy goes only once the game has shown it keeps this
    -- character's own file (it loaded one): until the game is restarted
    -- after the update, the new file isn't written, and the old record is
    -- all there is.
    if ns.charLoaded then
        for key, old in pairs(chars) do
            if type(old) == "table" and old.moved then chars[key] = nil end
        end
    end
    -- Old records nobody played in a month go.
    local now = time and time() or 0
    for key, old in pairs(chars) do
        if type(old) ~= "table" or (old.playedAt or 0) < now - OLD_KEEP_DAYS * 86400 then chars[key] = nil end
    end
    if next(chars) == nil then SecondOpinionDB.chars = nil end
end

-- The snapshot and the saved report are kept fresh while playing: after a
-- fight and when gear, level or talents change. Never at logout: by then
-- the game has emptied the character (no gear, no talents).
local refreshPending, lastRefresh = false, -999
function ns.RefreshSoon(delay)
    if refreshPending or not C_Timer then return end
    refreshPending = true
    local now = GetTime and GetTime() or 0
    C_Timer.After(math.max(delay or 2, lastRefresh + 30 - now), function()
        refreshPending = false
        if ns.loggingOut then return end
        if InCombatLockdown and InCombatLockdown() then ns.RefreshSoon(5); return end
        lastRefresh = GetTime and GetTime() or 0
        pcall(ns.TakeSnapshot)
        pcall(ns.WriteReport)
    end)
end

-- Told after "Save the file" reloads: was the file written?
local function SaveNotice()
    local asked = SecondOpinionDB.savePending
    SecondOpinionDB.savePending = nil
    if not asked or (time and time() or 0) - asked > 600 then return end
    if type(SecondOpinionReport) == "table" and type(SecondOpinionReport.lines) == "table" then
        ns.Print("report saved. Tell your AI: read " .. ns.ReportFilePath())
    else
        ns.Print("|cffff6060the report file wasn't saved.|r Quit the game and start it again once (a /reload isn't enough after an update), then press Save the file again.")
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_LOGOUT")
frame:SetScript("OnEvent", function(self, event, arg)
    if event == "ADDON_LOADED" and arg == addonName then
        -- Did the game load this character's own file? (Not until a restart
        -- after the update that added it.)
        ns.charLoaded = type(SecondOpinionChar) == "table"
        SecondOpinionDB = SecondOpinionDB or {}
        -- For anyone (or any AI) opening the shared file by mistake.
        SecondOpinionDB.readme = "Settings only. Each character's fights, history and coaching report are in WTF\\Account\\(account)\\(server)\\(First-Last)\\SavedVariables\\SecondOpinion.lua."
        SecondOpinionDB.report, SecondOpinionDB.reportFor, SecondOpinionDB.probe = nil, nil, nil
    elseif event == "PLAYER_LOGIN" then
        ns.loggingOut = false
        pcall(ns.MoveOldRecord)
        if ns.RewaitOldFights then pcall(ns.RewaitOldFights) end
        local char = ns.Char()
        -- "This session": the fights since this login. A /reload (Save the
        -- file reloads) comes back within moments and keeps the session.
        local now = time and time() or 0
        if not (char.sessions and char.leftAt and now - char.leftAt < 120) then
            char.sessions = (char.sessions or 0) + 1
        end
        char.leftAt = nil
        char.playedAt = now
        ns.session = char.sessions
        ns.FightsStart()
        if ns.FoeWatchStart then ns.FoeWatchStart() end
        if C_Timer then
            C_Timer.After(3, function() pcall(ns.TakeSnapshot); pcall(ns.WriteReport) end)
        end
        for _, name in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP", "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE" }) do
            pcall(self.RegisterEvent, self, name)
        end
        if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
        pcall(SaveNotice)
        if C_Timer and ns.WeeklyNotice then C_Timer.After(6, function() pcall(ns.WeeklyNotice) end) end
        -- New results from the AI (its plan file changed): open them.
        if C_Timer and ns.ResultsOnLogin then C_Timer.After(5, function() pcall(ns.ResultsOnLogin) end) end
        if not SecondOpinionDB.greeted then
            SecondOpinionDB.greeted = true
            ns.Print("recording your fights. Click the spyglass by the minimap to see how you're doing.")
        end
    elseif event == "PLAYER_LOGOUT" then
        -- Nothing is read now: the game has already emptied the character.
        -- The report and history were kept up to date while playing.
        ns.loggingOut = true
        ns.Char().leftAt = time and time() or 0
    elseif event ~= "ADDON_LOADED" then
        ns.RefreshSoon()
    end
end)

-- Key bindings (Bindings.xml): Options > Key Bindings > AddOns, where a
-- controller button can be given to them too.
BINDING_HEADER_SECONDOPINION = "SecondOpinion"
BINDING_NAME_SECONDOPINION_TOGGLE = "Open or close the window"
BINDING_NAME_SECONDOPINION_ASK = "Ask my AI"
function SecondOpinion_Toggle() if ns.ToggleWindow then ns.ToggleWindow() end end
function SecondOpinion_Ask() if ns.ShowAsk then ns.ShowAsk() end end

SLASH_SECONDOPINION1 = "/so"
SLASH_SECONDOPINION2 = "/secondopinion"
SlashCmdList.SECONDOPINION = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "clear" then
        -- Everything measured from those fights goes too: experiments
        -- would be judged against fights that are gone, and best-fight
        -- ghosts would point at them.
        local char = ns.Char()
        char.fights, char.experiments, char.best = {}, {}, {}
        char.lastAsk, char.undoAsk = nil, nil
        ns.Print("fights cleared for this character (and the tests and best fights measured from them).")
        if ns.RefreshWindow then ns.RefreshWindow() end
    elseif msg == "button" then
        SecondOpinionDB.minimapButton = SecondOpinionDB.minimapButton == false
        ns.UpdateMinimapButton()
        ns.Print(SecondOpinionDB.minimapButton ~= false and "minimap button shown." or "minimap button hidden (/so button brings it back).")
    elseif msg == "ask" or msg == "ai" then
        ns.ShowAsk()
    elseif msg == "checkin" or msg == "check in" then
        ns.CheckIn()
        ns.Print("checked in: Since check-in counts from here.")
        if ns.RefreshWindow then ns.RefreshWindow() end
    elseif msg == "results" then
        if ns.ShowResults then ns.ShowResults() end
    elseif msg == "logtest" then
        -- Can an addon write to the game's own log files (Logs folder)
        -- right away, with no /reload? This finds out.
        local mark = "SecondOpinion log test " .. date("%Y-%m-%d %H:%M:%S")
        local tried = {}
        for _, name in ipairs({ "LogMessage", "LogWarningMessage", "LogErrorMessage" }) do
            local fn = C_Log and C_Log[name]
            if fn then
                local ok, err = pcall(fn, mark .. " (" .. name .. ")")
                tried[#tried + 1] = name .. (ok and " sent" or (" failed: " .. tostring(err)))
            else
                tried[#tried + 1] = name .. " missing"
            end
        end
        ns.Print("log test '" .. mark .. "': " .. table.concat(tried, "; ") .. ". Look for that line in the game's Logs folder.")
    elseif msg == "help" or msg == "?" then
        ns.Print("/so opens the window; /so ask: the report for your AI; /so checkin: start a new check-in; /so results: your AI's read; /so button: the minimap button; /so clear: forget this character's fights. Found a bug? /so errors.")
    else
        ns.ToggleWindow()
    end
end
