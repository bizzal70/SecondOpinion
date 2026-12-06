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

-- pcall that records how it went under a name.
function ns.Read(what, fn, ...)
    if not fn then ns.Note(what, "missing"); return nil end
    local results = { pcall(fn, ...) }
    if not results[1] then
        ns.Note(what, "error " .. tostring(results[2]):sub(1, 120))
        return nil
    end
    if ns.probe[what] == nil then ns.Note(what, "ok") end
    return select(2, unpack(results))
end

function ns.SpellNameOf(id)
    if type(id) ~= "number" then return nil end
    return ns.SpellName(id) or ("spell " .. id)
end

function ns.CharKey()
    local name = UnitName("player") or "?"
    local region = GetCurrentRegionName and GetCurrentRegionName() or ""
    return region .. " " .. name
end

function ns.Char()
    local key = ns.CharKey()
    SecondOpinionDB.chars = SecondOpinionDB.chars or {}
    local char = SecondOpinionDB.chars[key]
    if not char then
        char = { fights = {} }
        SecondOpinionDB.chars[key] = char
        ns.ForgetOldChars(key)
    end
    return char
end

-- Each character keeps up to 60 fights: keep the 20 characters played most
-- recently, so the saved file doesn't grow with every alt ever made.
ns.MAX_CHARS = 20
function ns.ForgetOldChars(keep)
    local list = {}
    for key, char in pairs(SecondOpinionDB.chars or {}) do
        if key ~= keep then list[#list + 1] = { key = key, at = type(char) == "table" and char.playedAt or 0 } end
    end
    table.sort(list, function(a, b) return a.at > b.at end)
    for index = ns.MAX_CHARS, #list do SecondOpinionDB.chars[list[index].key] = nil end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_LOGOUT")
frame:SetScript("OnEvent", function(self, event, arg)
    if event == "ADDON_LOADED" and arg == addonName then
        SecondOpinionDB = SecondOpinionDB or {}
    elseif event == "PLAYER_LOGIN" then
        local char = ns.Char()
        -- "This session": the fights since this login.
        char.sessions = (char.sessions or 0) + 1
        char.playedAt = time and time() or 0
        ns.session = char.sessions
        ns.FightsStart()
        if C_Timer then
            C_Timer.After(3, function() pcall(ns.TakeSnapshot); pcall(ns.WriteReport) end)
        end
        if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
        if not SecondOpinionDB.greeted then
            SecondOpinionDB.greeted = true
            ns.Print("recording your fights. Click the spyglass by the minimap to see how you're doing.")
        end
    elseif event == "PLAYER_LOGOUT" then
        pcall(ns.TakeSnapshot)
        pcall(ns.WriteReport)
    end
end)

SLASH_SECONDOPINION1 = "/so"
SLASH_SECONDOPINION2 = "/secondopinion"
SlashCmdList.SECONDOPINION = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "clear" then
        ns.Char().fights = {}
        ns.Print("fights cleared for this character.")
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
    elseif msg == "help" or msg == "?" then
        ns.Print("/so opens the window; /so ask: the report for your AI; /so checkin: start a new check-in; /so button: the minimap button; /so clear: forget this character's fights. Found a bug? /so errors.")
    else
        ns.ToggleWindow()
    end
end
