local addonName, ns = ...

-- The test window: the report in a box, already selected, to copy into any
-- AI chat. Escape or Close shuts it.

local window

local function Build()
    window = CreateFrame("Frame", "SecondOpinionWindow", UIParent, "BackdropTemplate")
    window:SetSize(720, 520)
    window:SetPoint("CENTER")
    window:SetFrameStrata("DIALOG")
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    window:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1,
    })
    window:SetBackdropColor(0.05, 0.06, 0.08, 0.95)
    window:SetBackdropBorderColor(0.44, 0.76, 0.87, 1)
    tinsert(UISpecialFrames, "SecondOpinionWindow")

    local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText("SecondOpinion")
    title:SetPoint("RIGHT", -14, 0)
    title:SetJustifyH("LEFT")
    window.title = title
    local hint = window:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    hint:SetPoint("RIGHT", -14, 0)
    hint:SetJustifyH("LEFT")
    hint:SetText("Press Ctrl+C to copy the report, then paste it into Claude, ChatGPT or any AI chat. It's also saved in WTF\\...\\SavedVariables\\SecondOpinion.lua after /reload or logout.")
    window.hint = hint

    local scroll = CreateFrame("ScrollFrame", nil, window, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -60)
    scroll:SetPoint("BOTTOMRIGHT", -34, 44)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFontObject(ChatFontNormal)
    box:SetWidth(660)
    box:SetScript("OnEscapePressed", function() window:Hide() end)
    -- Typing in it does nothing: the report stays as written.
    box:SetScript("OnTextChanged", function(self, user)
        if user then self:SetText(window.text or ""); self:HighlightText() end
    end)
    scroll:SetScrollChild(box)
    window.box = box

    local close = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    close:SetSize(100, 24)
    close:SetPoint("BOTTOMRIGHT", -14, 12)
    close:SetText(CLOSE or "Close")
    close:SetScript("OnClick", function() window:Hide() end)

    local select = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    select:SetSize(140, 24)
    select:SetPoint("RIGHT", close, "LEFT", -8, 0)
    select:SetText("Select all")
    select:SetScript("OnClick", function() window.box:SetFocus(); window.box:HighlightText() end)

    local full = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    full:SetSize(120, 24)
    full:SetPoint("RIGHT", select, "LEFT", -8, 0)
    full:SetText("Full report")
    full:SetScript("OnClick", function() ns.Ask("all") end)

    local count = window:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    count:SetPoint("BOTTOMLEFT", 14, 18)
    window.count = count
end

function ns.ShowWindow(text, heading)
    if not window then Build() end
    text = text or SecondOpinionDB.report or ""
    window.title:SetText("SecondOpinion" .. (heading and (": " .. heading) or ""))
    window.text = text
    window.box:SetText(text)
    local fights = #(ns.Char().fights or {})
    window.count:SetText(("%d fights recorded, %d characters of report"):format(fights, #text))
    window:Show()
    window.box:SetFocus()
    window.box:HighlightText()
end
