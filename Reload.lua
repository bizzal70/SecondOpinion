local addonName, ns = ...

-- "One reload to finish". The game can refuse a reload an addon asks for
-- (seen in Bizzal's Forever Toolkit on a controller, 28 Dec 2026: Reload()
-- blocked). So SecondOpinion never asks: this small card's button is one of
-- the game's own action buttons that runs its /reload, and Y is bound
-- straight to it.
-- Such a button locks its window in a fight, so the card closes when one
-- starts and doesn't open during one.

local L = ns.Look
local WIDTH, PAD = 460, 16
local NAME = addonName .. "Reload"
local GO = addonName .. "ReloadGo"      -- "...Go": other addons' windows leave Y to it

local card, owner
local onLater                           -- what "Later" undoes

local function Fighting() return InCombatLockdown and InCombatLockdown() and true or false end

local function BindY()
    if Fighting() or not (SetOverrideBindingClick and ClearOverrideBindings) then return end
    local ok, action = pcall(GetBindingAction or function() end, "PAD4", true)
    if ok and action == "CLICK " .. GO .. ":LeftButton" then return end
    ClearOverrideBindings(owner)
    SetOverrideBindingClick(owner, true, "PAD4", GO)
end

local function Create()
    owner = CreateFrame("Frame")
    card = CreateFrame("Frame", NAME, UIParent)
    card:SetFrameStrata("DIALOG")
    card:SetClampedToScreen(true)
    card:EnableMouse(true)
    card:SetPoint("CENTER")
    card:SetSize(WIDTH, 172)
    L.Fill(card, 0.045, 0.045, 0.055, 0.97)
    L.Outline(card, 0.6)
    tinsert(UISpecialFrames, NAME)
    if ns.CloseWithPadB then ns.CloseWithPadB(card, NAME) end
    card.padHints = function() return { close = "Later" } end

    local title = L.Text(card, "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", PAD, -PAD)
    title:SetText("One reload to finish")
    card.text = L.Text(card, "GameFontHighlight", "LEFT", true)
    card.text:SetPoint("TOPLEFT", PAD, -46)
    card.text:SetWidth(WIDTH - PAD * 2)
    if card.text.SetSpacing then card.text:SetSpacing(4) end

    -- Made first, so the controller's cursor starts on it. No OnClick of ours:
    -- the game's own runs the /reload.
    local go = CreateFrame("Button", GO, card, "SecureActionButtonTemplate")
    go:SetSize(210, 36)
    go:SetPoint("BOTTOMLEFT", PAD, PAD)
    go:RegisterForClicks("AnyUp", "AnyDown")
    go:SetAttribute("type", "macro")
    go:SetAttribute("macrotext", "/reload")
    L.Fill(go, 0.10, 0.30, 0.13, 1)
    local hover = go:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.10)
    go.label = L.Text(go, "GameFontNormal", "CENTER")
    go.label:SetPoint("CENTER")
    go.label:SetText("Reload now")
    go.padDoes = "Reload now"
    card.go = go
    if ns.DPad then ns.DPad.Go(go, -1) end       -- the Y picture and the hint
    card.later = L.Button(card, "Later", function() card:Hide() end, nil, 210, 36)
    card.later:SetPoint("LEFT", go, "RIGHT", 8, 0)

    card:HookScript("OnHide", function()
        if ClearOverrideBindings and not Fighting() then ClearOverrideBindings(owner) end
        -- Later, B or Escape: as if it was never pressed.
        local undo = onLater
        onLater = nil
        if undo then ns.Try("later", undo) end
    end)
    local since = 0
    card:HookScript("OnUpdate", function(_, elapsed)     -- the game's menus take Y back
        since = since + (elapsed or 0)
        if since < 0.3 then return end
        since = 0
        BindY()
    end)
    -- Comes just before the game locks such windows.
    card:RegisterEvent("PLAYER_REGEN_DISABLED")
    card:HookScript("OnEvent", function()
        if not card:IsShown() then return end
        onLater = nil
        card:Hide()
        ns.Print("a fight started. Type /reload after it to finish.")
    end)
    card:Hide()
end

-- what: what the reload does, in a sentence. later: undoes what waits for
-- the reload, when it is put off.
function ns.AskReload(what, later)
    if not card then Create() end
    local window = _G[addonName .. "Window"]
    if window then
        if window.GetScale then pcall(card.SetScale, card, window:GetScale()) end
        window:Hide()
    end
    card.text:SetText(what .. "\nIt takes a few seconds. Typing /reload does the same.")
    onLater = later
    card:Show()
    BindY()
end

function ns.ReloadCard() return card end
