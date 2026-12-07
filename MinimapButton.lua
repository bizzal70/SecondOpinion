local addonName, ns = ...

-- A button on the minimap's rim. Click: the window (how you're doing).
-- Right-click: Ask my AI. Drag it around the rim to move it.
-- A number shows the fights recorded since your last marked change.

local button = CreateFrame("Button", addonName .. "MinimapButton", Minimap)
button:SetSize(31, 31)
button:SetFrameStrata("MEDIUM")
button:SetFrameLevel(8)
button:RegisterForDrag("LeftButton")
button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
button:Hide()

local background = button:CreateTexture(nil, "BACKGROUND")
background:SetSize(24, 24)
background:SetPoint("CENTER")
background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")

local icon = button:CreateTexture(nil, "ARTWORK")
icon:SetSize(18, 18)
icon:SetPoint("CENTER")
icon:SetTexture("Interface\\Icons\\INV_Misc_Spyglass_02")
icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

local border = button:CreateTexture(nil, "OVERLAY")
border:SetSize(50, 50)
border:SetPoint("TOPLEFT")
border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

local count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
count:SetPoint("TOPRIGHT", 2, 2)
count:Hide()

local function Place()
    local angle = SecondOpinionDB.minimapAngle or 3.6
    local radius = Minimap:GetWidth() / 2 + 5
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function FollowCursor(self)
    if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
        self:SetScript("OnUpdate", nil)
        return
    end
    local centerX, centerY = Minimap:GetCenter()
    local cursorX, cursorY = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    SecondOpinionDB.minimapAngle = math.atan2(cursorY / scale - centerY, cursorX / scale - centerX)
    Place()
end

button:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", FollowCursor) end)
button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
button:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
button:SetScript("OnClick", function(self, mouse)
    GameTooltip:Hide()
    if mouse == "RightButton" then ns.ShowAsk() else ns.ToggleWindow() end
end)
button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("SecondOpinion")
    local n = ns.FightsSinceAsk()
    GameTooltip:AddLine(n .. " fight" .. (n == 1 and "" or "s") .. " since your last change", 0.88, 0.86, 0.80)
    GameTooltip:AddLine("Click: how you're doing", 1, 1, 1)
    GameTooltip:AddLine("Right-click: Ask my AI", 1, 1, 1)
    GameTooltip:AddLine("Drag: move this button", 0.7, 0.7, 0.7)
    GameTooltip:Show()
end)
button:SetScript("OnLeave", function() GameTooltip:Hide() end)

function ns.UpdateMinimapButton()
    if SecondOpinionDB.minimapButton == false then
        button:Hide()
        return
    end
    Place()
    button:Show()
    -- The count only means something once you've checked in.
    local n = ns.Char().lastAskTime and ns.FightsSinceAsk() or 0
    count:SetText(n > 0 and ("|cff6fc3df" .. n .. "|r") or "")
    count:SetShown(n > 0)
end

-- The game's addon menu (the button by the minimap that lists addons).
function SecondOpinion_OnAddonCompartmentClick(_, mouse)
    if mouse == "RightButton" then ns.ShowAsk() else ns.ToggleWindow() end
end
