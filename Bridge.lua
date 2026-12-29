local addonName, ns = ...

-- The clipboard bridge (0.13.0), for controllers and handhelds: no keyboard
-- needed to give your report to your AI or to bring its answer back.
-- Addons can't touch the clipboard (CopyToClipboard is Blizzard's only),
-- so a small helper outside the game does it: SO Bridge (tools/so_bridge.ps1
-- in this addon's repository), running on the same computer.
--
--   1. "Copy for me (reloads)" on the Ask page asks for it: the report goes
--      into SecondOpinionDB.clip and the game reloads, which writes it to
--      disk. The helper sees it and puts it on the clipboard.
--   2. You paste it into your AI and copy its answer (the AI's own copy
--      button). The helper sees an SO-PLAN block on the clipboard and
--      writes it into the SecondOpinionPlan companion addon (Paste.lua).
--   3. "Load my AI's answer (reloads)": after the reload SecondOpinion
--      reads it as if it had been pasted.
--
-- The helper says it's there by writing SecondOpinionPlan's Bridge.lua
-- (SecondOpinionBridge); without it the Ask and Paste pages are as before.

-- Whether the helper is running on this computer: it stamps Bridge.lua
-- (seen = when) when the game starts and every 30 minutes while it runs.
-- A file left behind by a helper that isn't running (a reboot, the
-- checker closed, another device's copy through OneDrive) is too old, so
-- the keyboard way shows instead of buttons that would do nothing.
-- Judged against when the game loaded this, not against now: the stamp is
-- only read at a login or reload, so in a long session it always looks old.
local ALIVE = 40 * 60
local loadedAt = time and time() or 0
function ns.HasBridge()
    local bridge = SecondOpinionBridge
    if type(bridge) ~= "table" or type(bridge.seen) ~= "number" then return false end
    return math.abs(loadedAt - bridge.seen) < ALIVE
end

local MAX_AGE = 10 * 60   -- a request older than this is cleared at login
local WAITING = 2 * 3600  -- how long the helper watches for the AI's answer

-- Whether this character's report was copied and its answer hasn't come
-- back: the Ask page then leads with Load answer.
function ns.BridgeWaiting()
    local at = ns.Char().bridgeAsked
    return type(at) == "number" and (time and time() or 0) - at < WAITING
end

-- Back on the Ask page after a reload, with words on what's next. Not over
-- a fight.
local function Reopen(words)
    if not (C_Timer and ns.ShowAsk) then return end
    C_Timer.After(2, function()
        if InCombatLockdown and InCombatLockdown() then return end
        ns.ShowAsk(true)
        if ns.AskSays then ns.AskSays(words) end
    end)
end

-- Puts this report in the saved data for the helper, then reloads.
function ns.BridgeCopy(text)
    if InCombatLockdown and InCombatLockdown() then return false, "Not in a fight: press it again when it's over." end
    local lines = {}
    for line in ((text or "") .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
    SecondOpinionDB.clip = { at = time and time() or 0, char = ns.FolderName(), lines = lines }
    SecondOpinionDB.savePending = time and time() or 0
    SecondOpinionDB.clipPending = time and time() or 0
    local askedBefore = ns.Char().bridgeAsked
    ns.Char().bridgeAsked = time and time() or 0
    ns.AskReload("Your report goes on the clipboard when the screen reloads.", function()
        SecondOpinionDB.clip, SecondOpinionDB.savePending, SecondOpinionDB.clipPending = nil, nil, nil
        ns.Char().bridgeAsked = askedBefore
        ns.ShowAsk()
    end)
    return true
end

-- back: the page to return to when the reload is put off (else Ask).
function ns.BridgeLoad(back)
    if InCombatLockdown and InCombatLockdown() then return false, "Not in a fight: press it again when it's over." end
    SecondOpinionDB.loadPending = time and time() or 0
    pcall(ns.TakeSnapshot)
    pcall(ns.WriteReport)
    ns.AskReload("Your AI's answer comes in when the screen reloads.", function()
        SecondOpinionDB.loadPending = nil
        if back then back() else ns.ShowAsk() end
    end)
    return true
end

-- The answer the helper brought for this character, if it's new.
function ns.BridgeAnswer()
    local all = type(SecondOpinionPlanPaste) == "table" and SecondOpinionPlanPaste
    local mine = all and all[ns.FolderName()]
    if type(mine) ~= "table" or type(mine.text) ~= "string" or mine.text == "" then return nil end
    local key = tostring(mine.at)
    if ns.Char().bridgeAnswerAt == key then return nil end
    return mine.text, key
end

-- At login: say how the copy went, and use an answer the helper brought.
function ns.BridgeOnLogin()
    local now = time and time() or 0
    local clip = SecondOpinionDB.clip
    if type(clip) == "table" and now - (clip.at or 0) > MAX_AGE then SecondOpinionDB.clip = nil end
    local asked = SecondOpinionDB.clipPending
    SecondOpinionDB.clipPending = nil
    if asked and now - asked < MAX_AGE then
        if ns.HasBridge() then
            ns.Print("your report is going on the clipboard (give it a few seconds): paste it into your AI and send, then copy its whole answer with the AI's copy button.")
            Reopen("Copied. Paste it into your AI, copy its answer, then come back and press Load answer.")
        else
            ns.Char().bridgeAsked = nil
            ns.Print("|cffff6060SO Bridge isn't running on this computer,|r so nothing went on the clipboard. Use Copy and Ctrl+C instead.")
        end
    end
    local loading = SecondOpinionDB.loadPending
    SecondOpinionDB.loadPending = nil
    local text, key = ns.BridgeAnswer()
    if not text then
        if loading and now - loading < MAX_AGE then
            ns.Print("no new answer from your AI yet. Copy its whole answer (it ends with the SO-PLAN block) with the AI's copy button, wait a few seconds, then press Load answer again.")
            Reopen("No new answer yet. Copy your AI's whole answer, wait a few seconds, then press Load answer again.")
        end
        return
    end
    local plan, problems, notes = ns.UsePastedAnswer(text)
    ns.Char().bridgeAnswerAt = key
    if plan then ns.Char().bridgeAsked = nil end
    if not plan then
        ns.Print("|cffff6060your AI's answer couldn't be used:|r " .. table.concat(problems or {}, " "))
        if loading and now - loading < MAX_AGE then Reopen(table.concat(problems or {}, " ")) end
        return
    end
    for _, note in ipairs(notes or {}) do ns.Print(note) end
    local steps = #(plan.items or {})
    ns.Print(("your AI's answer came in from the clipboard: %d step%s from %s. /so results shows it."):format(steps, steps == 1 and "" or "s", tostring(plan.by)))
    -- Results open by themselves a moment later (ns.ResultsOnLogin).
end
