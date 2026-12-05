local addonName, ns = ...

-- SecondOpinion (test build): records this character and its fights into
-- SecondOpinionDB, and writes a report a player's own AI can coach from.
-- The game writes the file at /reload and logout.
--
-- Everything that looks at the game goes through pcall, and every value is
-- checked for Forever's hidden ("secret") combat values: what the game won't
-- show is noted in the report's "What SecondOpinion could read" part, not
-- guessed at.

ns.MAX_FIGHTS = 40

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
function ns.Try(what, fn, ...)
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
    end
    return char
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_LOGOUT")
frame:SetScript("OnEvent", function(self, event, arg)
    if event == "ADDON_LOADED" and arg == addonName then
        SecondOpinionDB = SecondOpinionDB or {}
    elseif event == "PLAYER_LOGIN" then
        ns.Char()
        ns.FightsStart()
        if C_Timer then
            C_Timer.After(3, function() ns.TakeSnapshot(); ns.WriteReport() end)
        end
        if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
        ns.Print("recording (test build). Click the spyglass on the minimap: How am I doing?")
    elseif event == "PLAYER_LOGOUT" then
        pcall(ns.TakeSnapshot)
        pcall(ns.WriteReport)
    end
end)

-- Opens the window. mode "all": the full report, every fight kept.
-- Otherwise "How am I doing?": the fights since the last ask, then marks
-- the spot so the next ask starts from here.
function ns.Ask(mode)
    ns.TakeSnapshot()
    ns.WriteReport()
    if mode == "all" then
        ns.ShowWindow(SecondOpinionDB.report, "the full report, every fight kept")
        return
    end
    local how, since = ns.HowAmIDoing()
    local text = ns.BuildReport(#since > 0 and since or nil, how)
    ns.MarkAsked()
    ns.ShowWindow(text, "How am I doing?")
    if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
end

SLASH_SECONDOPINION1 = "/so"
SLASH_SECONDOPINION2 = "/secondopinion"
SlashCmdList.SECONDOPINION = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "clear" then
        ns.Char().fights = {}
        ns.Print("fights cleared for this character.")
    elseif msg == "button" then
        SecondOpinionDB.minimapButton = SecondOpinionDB.minimapButton == false
        ns.UpdateMinimapButton()
        ns.Print(SecondOpinionDB.minimapButton and "minimap button shown." or "minimap button hidden (/so button brings it back).")
    else
        ns.Ask(msg == "all" and "all" or nil)
    end
end

