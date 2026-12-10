local addonName, ns = ...

-- The look shared by MacroKit and GamepadMacros (the same file in both):
-- a window with a title bar, a strip of counts, a scrolling list with
-- headings on the left, the chosen macro's details on the right, and a row
-- of buttons along the bottom. Drawn from plain colours and the game's own
-- icons and fonts, so it ships no images.
--
-- Built for the mouse, a finger and a controller alike: every row and
-- button is big enough to tap, the list scrolls with the wheel, its bar or
-- the D-pad (DPad.lua scrolls the row it arrives on into sight), and the
-- details follow whatever row the mouse or the controller's cursor is on.
-- Nothing has to be hovered to be read.

local L = {}
ns.Look = L

L.HEAD = 46          -- the title bar
L.STATS = 38         -- the strip of counts
L.FOOT = 54          -- the buttons along the bottom
L.PAD = 12
L.GAP = 10
L.BAR = 16           -- the list's scroll bar: wide enough for a thumb
L.DETAIL = 300       -- the details panel's width
L.WIDTH = 780
L.QUESTION_MARK = 134400

-- Colours, by meaning, used the same way in both addons.
L.GOLD = { 1, 0.82, 0 }          -- ready to add
L.GREEN = { 0.35, 0.95, 0.35 }   -- in your macros
L.BLUE = { 0.45, 0.78, 1 }       -- on your bars
L.GREY = { 0.6, 0.6, 0.6 }       -- not yet
L.CODE = { 0.62, 0.82, 1 }       -- a macro's own text

local function Num(value, default)
    value = tonumber(value)
    if value == nil or value ~= value then return default end
    return value
end
L.Num = Num

function L.Fill(frame, r, g, b, a, layer)
    local texture = frame:CreateTexture(nil, layer or "BACKGROUND")
    texture:SetAllPoints()
    texture:SetColorTexture(r, g, b, a)
    return texture
end

-- A 1-pixel frame around `frame`, in the accent colour unless given one.
function L.Outline(frame, alpha, r, g, b)
    local accent = L.accent or { 0.85, 0.63, 0.40 }
    r, g, b = r or accent[1], g or accent[2], b or accent[3]
    local edges = {}
    local function Edge(point1, point2, isVertical)
        local edge = frame:CreateTexture(nil, "BORDER")
        edge:SetColorTexture(r, g, b, alpha)
        edge:SetPoint(point1)
        edge:SetPoint(point2)
        if isVertical then edge:SetWidth(1) else edge:SetHeight(1) end
        edges[#edges + 1] = edge
    end
    Edge("TOPLEFT", "TOPRIGHT", false)
    Edge("BOTTOMLEFT", "BOTTOMRIGHT", false)
    Edge("TOPLEFT", "BOTTOMLEFT", true)
    Edge("TOPRIGHT", "BOTTOMRIGHT", true)
    return edges
end

function L.Text(parent, font, justify, wrap)
    local text = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    text:SetJustifyH(justify or "LEFT")
    text:SetWordWrap(wrap and true or false)
    text.fontName = font
    return text
end

-- The size of one of the game's fonts as this player has it.
function L.FontSize(fontName)
    local font = fontName and _G[fontName]
    if font and font.GetFont then
        local ok, _, size = pcall(font.GetFont, font)
        if ok and type(size) == "number" and size > 0 then return size end
    end
    return 12
end

-- How wide a text is as drawn, or an estimate from its length.
function L.TextWidth(text)
    local ok, width = pcall(text.GetStringWidth, text)
    if ok and type(width) == "number" and width > 0 then return width end
    local words = tostring(text.GetText and text:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return #words * L.FontSize(text.fontName) * 0.55
end

-- "|cffRRGGBBwords|r" for a colour { r, g, b }.
function L.Paint(colour, words)
    return ("|cff%02x%02x%02x%s|r"):format(colour[1] * 255, colour[2] * 255, colour[3] * 255, words)
end

----------------------------------------------------------------------------
-- Buttons
----------------------------------------------------------------------------

-- style: "go" (green: the main thing to do), "quiet" (no frame until
-- hovered), or nil (framed). SetActive greys it out and lets the
-- controller's Y pass over it. SetLabel resizes it to its words.
function L.Button(parent, text, onClick, style, minWidth, height)
    local button = CreateFrame("Button", nil, parent)
    button.minWidth = minWidth or 64
    button:SetSize(button.minWidth, height or 28)
    if style == "go" then
        button.fill = L.Fill(button, 0.10, 0.30, 0.13, 1)
        L.Outline(button, 0.9, 0.35, 0.85, 0.40)
    elseif style == "quiet" then
        button.fill = L.Fill(button, 1, 1, 1, 0)
    else
        button.fill = L.Fill(button, 1, 1, 1, 0.07)
        L.Outline(button, 0.45)
    end
    -- Strong enough to follow with a controller (the game lights the
    -- button it is on).
    local hover = button:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 0.85, 0.45, 0.22)
    button.label = L.Text(button, style == "go" and "GameFontNormal" or "GameFontHighlight", "CENTER")
    button.label:SetPoint("CENTER")
    button:SetScript("OnClick", function(self)
        if self.active ~= false then
            if ns.Try then ns.Try("press " .. tostring(text), onClick, self) else onClick(self) end
        end
    end)
    function button.SetActive(self, active)
        self.active = active and true or false
        if self.SetEnabled then self:SetEnabled(self.active) end
        self.label:SetAlpha(active and 1 or 0.4)
        if self.fill then self.fill:SetAlpha(active and 1 or 0.45) end
    end
    function button.SetLabel(self, words)
        self.label:SetText(words)
        local glyph = self.yGlyphSize and (self.yGlyphSize + 8) or 0
        local width = math.ceil(L.TextWidth(self.label) + 26 + glyph)
        if not self.fixed then self:SetWidth(math.max(self.minWidth, width)) end
    end
    button:SetLabel(text)
    button.active = true
    return button
end

-- A tick box line: a box, its words, and an optional line under it.
function L.Tick(parent, text, note, onClick)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(note and 40 or 26)
    local box = CreateFrame("Frame", nil, row)
    box:SetSize(18, 18)
    box:SetPoint("TOPLEFT", 2, -4)
    L.Fill(box, 0, 0, 0, 0.55)
    L.Outline(box, 0.8)
    row.tick = box:CreateTexture(nil, "ARTWORK")
    row.tick:SetPoint("TOPLEFT", 4, -4)
    row.tick:SetPoint("BOTTOMRIGHT", -4, 4)
    local accent = L.accent or { 0.85, 0.63, 0.40 }
    row.tick:SetColorTexture(accent[1], accent[2], accent[3], 1)
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 0.85, 0.45, 0.12)
    row.label = L.Text(row, "GameFontHighlight")
    row.label:SetPoint("TOPLEFT", box, "TOPRIGHT", 10, -2)
    row.label:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.label:SetText(text)
    if note then
        row.note = L.Text(row, "GameFontDisableSmall")
        row.note:SetPoint("TOPLEFT", row.label, "BOTTOMLEFT", 0, -3)
        row.note:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        row.note:SetText(note)
    end
    row:SetScript("OnClick", function(self)
        if ns.Try then ns.Try("tick " .. text, onClick, self) else onClick(self) end
    end)
    function row.SetTicked(self, on) self.tick:SetShown(on and true or false) end
    return row
end

----------------------------------------------------------------------------
-- The window
----------------------------------------------------------------------------

-- options: name (the frame's global name), title, icon, accent { r, g, b },
-- db (where the window's place is kept, as windowPoint).
function L.Window(options)
    L.accent = options.accent
    local accent = options.accent
    local window = CreateFrame("Frame", options.name, UIParent)
    window:SetSize(L.WIDTH, 520)
    local saved = options.db and options.db.windowPoint
    if type(saved) == "table" and saved[1] then
        window:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
    else
        window:SetPoint("CENTER")
    end
    window:SetFrameStrata("HIGH")
    window:SetToplevel(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    window:Hide()
    L.Fill(window, 0.045, 0.045, 0.055, 0.97)
    L.Outline(window, 0.6)
    tinsert(UISpecialFrames, options.name)

    -- The title bar: drag it to move the window.
    local head = CreateFrame("Frame", nil, window)
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(L.HEAD)
    head:EnableMouse(true)
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", function() window:StartMoving() end)
    head:SetScript("OnDragStop", function()
        window:StopMovingOrSizing()
        local point, _, relativePoint, x, y = window:GetPoint()
        if point and options.db then options.db.windowPoint = { point, relativePoint, x, y } end
    end)
    L.Fill(head, accent[1] * 0.2, accent[2] * 0.2, accent[3] * 0.2, 1)
    local line = head:CreateTexture(nil, "BORDER")
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(2)
    line:SetColorTexture(accent[1], accent[2], accent[3], 0.8)
    window.head = head

    local icon = head:CreateTexture(nil, "ARTWORK")
    icon:SetSize(30, 30)
    icon:SetPoint("LEFT", L.PAD, 0)
    icon:SetTexture(options.icon or L.QUESTION_MARK)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    window.title = L.Text(head, "GameFontNormalLarge")
    window.title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, 0)
    window.title:SetText(options.title)
    window.title:SetTextColor(1, 0.92, 0.78)
    window.subtitle = L.Text(head, "GameFontHighlightSmall")
    window.subtitle:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 10, 0)

    local close = CreateFrame("Button", nil, head)
    close:SetSize(L.HEAD - 6, L.HEAD - 6)
    close:SetPoint("RIGHT", -3, 0)
    local closeHover = close:CreateTexture(nil, "HIGHLIGHT")
    closeHover:SetAllPoints()
    closeHover:SetColorTexture(0.9, 0.2, 0.2, 0.45)
    -- The cross is two drawn strokes: no font glyph or texture needed.
    for _, direction in ipairs({ 1, -1 }) do
        local stroke = close:CreateLine(nil, "ARTWORK")
        stroke:SetThickness(2)
        stroke:SetColorTexture(0.92, 0.92, 0.92, 1)
        stroke:SetStartPoint("CENTER", close, -7, 7 * direction)
        stroke:SetEndPoint("CENTER", close, 7, -7 * direction)
    end
    close:SetScript("OnClick", function() window:Hide() end)
    window.close = close

    -- The strip of counts under the title bar.
    local stats = CreateFrame("Frame", nil, window)
    stats:SetPoint("TOPLEFT", L.PAD, -(L.HEAD + 6))
    stats:SetPoint("TOPRIGHT", -L.PAD, -(L.HEAD + 6))
    stats:SetHeight(L.STATS - 8)
    stats.chips = {}
    window.stats = stats
    -- The meter: how full the macro list is.
    local meter = CreateFrame("Frame", nil, stats)
    meter:SetSize(170, 30)
    meter:SetPoint("RIGHT")
    meter.label = L.Text(meter, "GameFontHighlightSmall", "RIGHT")
    meter.label:SetPoint("TOPRIGHT", 0, -2)
    local track = meter:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("BOTTOMLEFT", 0, 3)
    track:SetPoint("BOTTOMRIGHT", 0, 3)
    track:SetHeight(6)
    track:SetColorTexture(1, 1, 1, 0.1)
    meter.fill = meter:CreateTexture(nil, "ARTWORK")
    meter.fill:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT")
    meter.fill:SetHeight(6)
    meter.fill:SetColorTexture(accent[1], accent[2], accent[3], 1)
    stats.meter = meter

    -- A line under the counts that comes and goes: a fight, a respec.
    local notice = CreateFrame("Frame", options.name .. "Notice", window)
    notice:SetHeight(30)
    notice:SetPoint("TOPLEFT", L.PAD, -(L.HEAD + L.STATS))
    notice:SetPoint("TOPRIGHT", -L.PAD, -(L.HEAD + L.STATS))
    notice.fill = L.Fill(notice, 0.9, 0.5, 0.1, 0.16)
    L.Outline(notice, 0.5, 0.95, 0.6, 0.2)
    notice.text = L.Text(notice, "GameFontHighlight")
    notice.text:SetPoint("LEFT", 10, 0)
    notice.button = L.Button(notice, "", function() if notice.onClick then notice.onClick() end end, nil, 90, 24)
    notice.button:SetPoint("RIGHT", -3, 0)
    notice.text:SetPoint("RIGHT", notice.button, "LEFT", -8, 0)
    notice:Hide()
    window.notice = notice

    -- The buttons along the bottom.
    local foot = CreateFrame("Frame", nil, window)
    foot:SetPoint("BOTTOMLEFT", 1, 1)
    foot:SetPoint("BOTTOMRIGHT", -1, 1)
    foot:SetHeight(L.FOOT)
    L.Fill(foot, 1, 1, 1, 0.03)
    local footLine = foot:CreateTexture(nil, "BORDER")
    footLine:SetPoint("TOPLEFT")
    footLine:SetPoint("TOPRIGHT")
    footLine:SetHeight(1)
    footLine:SetColorTexture(accent[1], accent[2], accent[3], 0.35)
    foot.hint = L.Text(foot, "GameFontDisableSmall", "RIGHT", true)
    foot.hint:SetPoint("RIGHT", -L.PAD, 0)
    window.foot = foot

    window.body = CreateFrame("Frame", nil, window)
    return window
end

-- The counts: { { label, value, colour } }, and the meter (label, used, most).
function L.SetStats(window, chips, meterLabel, used, most)
    local stats = window.stats
    local x = 0
    for index, chip in ipairs(chips) do
        local frame = stats.chips[index]
        if not frame then
            frame = CreateFrame("Frame", nil, stats)
            frame:SetHeight(28)
            frame.dot = frame:CreateTexture(nil, "ARTWORK")
            frame.dot:SetSize(8, 8)
            frame.dot:SetPoint("LEFT", 0, 0)
            frame.value = L.Text(frame, "GameFontNormalLarge")
            frame.value:SetPoint("LEFT", frame.dot, "RIGHT", 6, 0)
            frame.label = L.Text(frame, "GameFontHighlightSmall")
            frame.label:SetPoint("LEFT", frame.value, "RIGHT", 5, 0)
            stats.chips[index] = frame
        end
        local colour = chip[3] or L.GREY
        frame.dot:SetColorTexture(colour[1], colour[2], colour[3], 1)
        frame.value:SetText(tostring(chip[2]))
        frame.value:SetTextColor(colour[1], colour[2], colour[3])
        frame.label:SetText(chip[1])
        frame.label:SetTextColor(chip[2] == 0 and 0.55 or 0.85, chip[2] == 0 and 0.55 or 0.85, chip[2] == 0 and 0.55 or 0.85)
        local width = 14 + L.TextWidth(frame.value) + 5 + L.TextWidth(frame.label) + 18
        frame:SetWidth(width)
        frame:ClearAllPoints()
        frame:SetPoint("LEFT", x, 0)
        frame:Show()
        x = x + width
    end
    for index = #chips + 1, #stats.chips do stats.chips[index]:Hide() end
    local meter = stats.meter
    if meterLabel and most and most > 0 then
        used = math.max(0, math.min(most, used or 0))
        meter.label:SetText(("%s  %d / %d"):format(meterLabel, used, most))
        local share = used / most
        meter.fill:SetWidth(math.max(1, 170 * share))
        if share >= 1 then meter.fill:SetColorTexture(0.95, 0.3, 0.25, 1)
        elseif share >= 0.85 then meter.fill:SetColorTexture(1, 0.7, 0.2, 1)
        else
            local accent = L.accent
            meter.fill:SetColorTexture(accent[1], accent[2], accent[3], 1)
        end
        meter:Show()
    else
        meter:Hide()
    end
end

-- The notice line: words and an optional button, or nil to hide it.
function L.SetNotice(window, words, buttonText, onClick, warm, active)
    local notice = window.notice
    if not words then notice:Hide(); return end
    notice.text:SetText(words)
    if warm == false then notice.fill:SetColorTexture(0.4, 0.6, 1, 0.14) else notice.fill:SetColorTexture(0.9, 0.5, 0.1, 0.16) end
    notice.onClick = onClick
    if buttonText then
        notice.button:SetLabel(buttonText)
        notice.button:SetActive(active ~= false)
        notice.button:Show()
    else
        notice.button:Hide()
    end
    notice:Show()
end

-- Places the list and details between the counts and the buttons, and fits
-- the window to the screen: on a short screen (a handheld, a big interface
-- scale) the list gets shorter and scrolls; only if even that is not
-- enough is the whole window scaled down. window.wantScale (the "Bigger
-- window" setting) is the size to aim for; the screen can still cap it.
function L.Layout(window, wantBody)
    local want = type(window.wantScale) == "number" and window.wantScale or 1
    local top = L.HEAD + L.STATS + (window.notice:IsShown() and 34 or 0)
    local screenWidth, screenHeight
    local ok, w, h = pcall(function() return UIParent:GetWidth(), UIParent:GetHeight() end)
    if ok and type(w) == "number" and w > 0 and type(h) == "number" and h > 0 then screenWidth, screenHeight = w, h end
    local body = wantBody or 380
    if screenHeight then
        local room = screenHeight * 0.9 / want - top - L.FOOT - L.GAP
        body = math.max(200, math.min(body, room))
    end
    local height = math.floor(top + body + L.GAP + L.FOOT + 0.5)
    window:SetHeight(height)
    window.body:ClearAllPoints()
    window.body:SetPoint("TOPLEFT", L.PAD, -top)
    window.body:SetPoint("TOPRIGHT", -L.PAD, -top)
    window.body:SetHeight(body)
    window.bodyHeight = body
    local scale = want
    if screenWidth then
        scale = math.min(want, screenWidth * 0.96 / L.WIDTH, screenHeight * 0.94 / height)
    end
    window:SetScale(scale)
    return L.WIDTH, height, scale, body
end

----------------------------------------------------------------------------
-- The list: rows with headings between them
----------------------------------------------------------------------------

-- options: rowHeight, onSelect(row), onHover(row or nil), onDrag(row),
-- onAction(row): what the row's own button does.
function L.List(parent, options)
    local list = { rows = {}, heads = {}, at = 0, total = 0 }
    local box = CreateFrame("Frame", nil, parent)
    L.Fill(box, 0.075, 0.07, 0.07, 0.92)
    L.Outline(box, 0.25)
    list.frame = box
    local scroll = CreateFrame("ScrollFrame", nil, box)
    scroll:SetPoint("TOPLEFT", 1, -1)
    scroll:SetPoint("BOTTOMRIGHT", -L.BAR, 1)
    scroll:EnableMouseWheel(true)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(10, 10)
    scroll:SetScrollChild(content)
    list.scroll, list.content = scroll, content

    local bar = CreateFrame("Frame", nil, box)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetPoint("BOTTOMRIGHT", -1, 1)
    bar:SetWidth(L.BAR - 3)
    bar:EnableMouse(true)
    bar:EnableMouseWheel(true)
    L.Fill(bar, 0, 0, 0, 0.35)
    -- Nothing for the controller's cursor to stop on.
    bar.padSkip = true
    if SmartNavigation_MarkFrameIgnored then pcall(SmartNavigation_MarkFrameIgnored, bar) end
    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetWidth(L.BAR - 7)
    thumb:SetPoint("TOP")
    local accent = L.accent
    thumb:SetColorTexture(accent[1], accent[2], accent[3], 0.7)
    list.bar = bar

    local function View() return Num(scroll:GetHeight(), 0) end
    local function Range() return math.max(0, list.total - View()) end
    local function PlaceThumb()
        local range, view = Range(), View()
        bar:SetShown(range > 0)
        if range > 0 and view > 0 then
            local size = math.max(36, view * view / (view + range))
            list.thumbSize = size
            thumb:SetHeight(size)
            thumb:ClearAllPoints()
            thumb:SetPoint("TOP", bar, "TOP", 0, -(list.at / range * (view - size)))
        end
    end
    function list:ScrollTo(offset)
        self.at = math.max(0, math.min(Range(), Num(offset, 0)))
        scroll:SetVerticalScroll(self.at)
        PlaceThumb()
    end
    -- The controller's cursor came to `row`: bring it into sight, with room
    -- for the heading above it.
    function list:Reveal(row)
        local view = View()
        if not row.top or view <= 0 then return end
        local height = row.height or 40
        if row.top - 30 < self.at then self:ScrollTo(row.top - 30)
        elseif row.top + height + 10 > self.at + view then self:ScrollTo(row.top + height + 10 - view) end
    end
    local function Wheel(_, delta) list:ScrollTo(list.at - Num(delta, 0) * 80) end
    scroll:SetScript("OnMouseWheel", Wheel)
    bar:SetScript("OnMouseWheel", Wheel)
    scroll:SetScript("OnVerticalScroll", function(_, offset)
        if type(offset) == "number" then list.at = offset; PlaceThumb() end
    end)
    -- The bar: press or hold anywhere on it to slide the list there.
    local function SlideToPointer()
        local _, y = GetCursorPosition()
        local topEdge = Num(bar:GetTop(), nil)
        local scale = Num(bar:GetEffectiveScale(), 1)
        local view = View()
        if not topEdge or view <= 0 then return end
        local share = (topEdge - y / scale) / view
        list:ScrollTo(share * list.total - view / 2)
    end
    bar:SetScript("OnMouseDown", function()
        SlideToPointer()
        bar:SetScript("OnUpdate", function()
            if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then bar:SetScript("OnUpdate", nil); return end
            SlideToPointer()
        end)
    end)
    bar:SetScript("OnMouseUp", function() bar:SetScript("OnUpdate", nil) end)
    bar:SetScript("OnHide", function() bar:SetScript("OnUpdate", nil) end)

    list.empty = L.Text(box, "GameFontHighlight", "CENTER", true)
    list.empty:SetPoint("TOPLEFT", 24, -40)
    list.empty:SetPoint("TOPRIGHT", -24, -40)
    list.empty:SetTextColor(0.75, 0.75, 0.75)

    local function MakeHead(index)
        local head = CreateFrame("Frame", nil, content)
        head:SetHeight(28)
        head.text = L.Text(head, "GameFontNormalSmall")
        head.text:SetPoint("BOTTOMLEFT", 8, 6)
        head.text:SetTextColor(accent[1], accent[2], accent[3])
        local rule = head:CreateTexture(nil, "ARTWORK")
        rule:SetPoint("BOTTOMLEFT", 8, 2)
        rule:SetPoint("BOTTOMRIGHT", -8, 2)
        rule:SetHeight(1)
        rule:SetColorTexture(accent[1], accent[2], accent[3], 0.3)
        list.heads[index] = head
        return head
    end

    local function MakeRow(index)
        local row = CreateFrame("Button", nil, content)
        row.stripe = L.Fill(row, 1, 1, 1, 0)
        row.chosen = row:CreateTexture(nil, "BACKGROUND", nil, 1)
        row.chosen:SetAllPoints()
        row.chosen:SetColorTexture(accent[1], accent[2], accent[3], 0.16)
        row.chosen:Hide()
        row.mark = row:CreateTexture(nil, "ARTWORK")
        row.mark:SetPoint("TOPLEFT")
        row.mark:SetPoint("BOTTOMLEFT")
        row.mark:SetWidth(3)
        row.mark:SetColorTexture(accent[1], accent[2], accent[3], 1)
        row.mark:Hide()
        local hover = row:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(1, 0.85, 0.45, 0.12)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetPoint("LEFT", 8, 0)
        row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.name = L.Text(row, "GameFontHighlight")
        row.desc = L.Text(row, "GameFontDisableSmall")
        row.tag = L.Text(row, "GameFontNormalSmall")
        row.status = L.Text(row, "GameFontHighlightSmall", "RIGHT")
        -- The row's own button: Add, To bar, or whatever it needs.
        row.add = L.Button(row, "Add", function() if options.onAction then options.onAction(row) end end, nil, 70, 26)
        row.add:SetPoint("RIGHT", -6, 0)
        row.add.lookRow = row
        row.lookRow = row
        row:RegisterForDrag("LeftButton")
        row:SetScript("OnDragStart", function(self) if options.onDrag then ns.Try("drag", options.onDrag, self) end end)
        row:SetScript("OnClick", function(self) if options.onSelect then ns.Try("select", options.onSelect, self) end end)
        row:SetScript("OnEnter", function(self) if options.onHover then ns.Try("hover", options.onHover, self) end end)
        row:SetScript("OnLeave", function() if options.onHover then ns.Try("hover", options.onHover, nil) end end)
        row.padList, row.padIndex = list, index
        list.rows[index] = row
        return row
    end

    -- entries: { { head = "words" } or { item = anything } }. fill(row, item)
    -- sets the row's words, icon and button. Returns the rows shown.
    function list:Set(entries, fill)
        local width = math.max(10, Num(scroll:GetWidth(), parent.listWidth or 400))
        local rowHeight = options.rowHeight and options.rowHeight() or 44
        local y, rowCount, headCount = 0, 0, 0
        local shown = {}
        for _, entry in ipairs(entries) do
            if entry.head then
                headCount = headCount + 1
                local head = self.heads[headCount] or MakeHead(headCount)
                head:ClearAllPoints()
                head:SetPoint("TOPLEFT", 0, -y)
                head:SetWidth(width)
                head.text:SetText(entry.head)
                head:Show()
                y = y + 28
            else
                rowCount = rowCount + 1
                local row = self.rows[rowCount] or MakeRow(rowCount)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", 0, -y)
                row:SetSize(width, rowHeight)
                row.top, row.height = y, rowHeight
                row.stripe:SetColorTexture(1, 1, 1, rowCount % 2 == 0 and 0.03 or 0)
                local iconSize = rowHeight - 10
                row.icon:SetSize(iconSize, iconSize)
                row.name:ClearAllPoints()
                row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 10, -1)
                row.desc:ClearAllPoints()
                row.desc:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 10, 1)
                row.item = entry.item
                fill(row, entry.item)
                -- The words stop short of the status or the button at the right.
                local right = 10
                if row.add:IsShown() then right = right + Num(row.add:GetWidth(), 70) + 6 end
                local statusWidth = 0
                if row.status:GetText() and row.status:GetText() ~= "" then
                    statusWidth = math.min(150, math.ceil(L.TextWidth(row.status)) + 4)
                end
                row.status:ClearAllPoints()
                row.status:SetPoint("RIGHT", row, "RIGHT", -right, 0)
                row.status:SetWidth(statusWidth)
                local textRight = right + statusWidth + 8
                -- A tag ("New") sits above the status: the words stop short of it too.
                local tagText = row.tag:GetText()
                if tagText and tagText ~= "" then
                    textRight = math.max(textRight, right + math.ceil(L.TextWidth(row.tag)) + 8)
                end
                row.name:SetPoint("RIGHT", row, "RIGHT", -textRight, 0)
                row.desc:SetPoint("RIGHT", row, "RIGHT", -textRight, 0)
                row.tag:ClearAllPoints()
                row.tag:SetPoint("BOTTOMRIGHT", row.status, "TOPRIGHT", 0, 1)
                row:Show()
                shown[#shown + 1] = row
                y = y + rowHeight
            end
        end
        for index = rowCount + 1, #self.rows do self.rows[index]:Hide(); self.rows[index].item = nil end
        for index = headCount + 1, #self.heads do self.heads[index]:Hide() end
        self.total = y
        content:SetSize(width, math.max(1, y))
        self:ScrollTo(self.at)
        return shown
    end

    -- The chosen row is lit, with a mark down its left edge.
    function list:Mark(item)
        for _, row in ipairs(self.rows) do
            local on = row:IsShown() and item ~= nil and row.item == item
            row.chosen:SetShown(on)
            row.mark:SetShown(on)
        end
    end
    return list
end

----------------------------------------------------------------------------
-- The details panel
----------------------------------------------------------------------------

function L.Details(parent)
    local panel = CreateFrame("Frame", nil, parent)
    L.Fill(panel, 0.085, 0.08, 0.08, 0.95)
    L.Outline(panel, 0.3)
    panel.icon = panel:CreateTexture(nil, "ARTWORK")
    panel.icon:SetSize(44, 44)
    panel.icon:SetPoint("TOPLEFT", 12, -12)
    panel.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    panel.name = L.Text(panel, "GameFontNormalLarge")
    panel.name:SetPoint("TOPLEFT", panel.icon, "TOPRIGHT", 10, -3)
    panel.name:SetPoint("RIGHT", -10, 0)
    panel.name:SetTextColor(1, 0.92, 0.78)
    panel.status = L.Text(panel, "GameFontHighlightSmall")
    panel.status:SetPoint("BOTTOMLEFT", panel.icon, "BOTTOMRIGHT", 10, 3)
    panel.status:SetPoint("RIGHT", -10, 0)

    panel.howHead = L.Text(panel, "GameFontNormalSmall")
    panel.howHead:SetPoint("TOPLEFT", panel.icon, "BOTTOMLEFT", 0, -12)
    panel.howHead:SetText("WHAT IT DOES")
    panel.how = L.Text(panel, "GameFontHighlightSmall", "LEFT", true)
    panel.how:SetPoint("TOPLEFT", panel.howHead, "BOTTOMLEFT", 0, -5)
    panel.how:SetPoint("RIGHT", -12, 0)
    panel.how:SetJustifyV("TOP")
    panel.how:SetSpacing(2)

    panel.codeHead = L.Text(panel, "GameFontNormalSmall")
    panel.codeHead:SetText("THE MACRO")
    panel.code = CreateFrame("Frame", nil, panel)
    L.Fill(panel.code, 0, 0, 0, 0.5)
    L.Outline(panel.code, 0.2, 1, 1, 1)
    panel.codeText = L.Text(panel.code, "GameFontHighlightSmall", "LEFT", true)
    panel.codeText:SetPoint("TOPLEFT", 8, -7)
    panel.codeText:SetPoint("RIGHT", -8, 0)
    panel.codeText:SetJustifyV("TOP")
    panel.codeText:SetTextColor(L.CODE[1], L.CODE[2], L.CODE[3])
    panel.codeText:SetSpacing(1)

    panel.first = L.Button(panel, "", function() if panel.firstClick then panel.firstClick() end end, "go", 110, 30)
    panel.first:SetPoint("BOTTOMLEFT", 12, 12)
    panel.second = L.Button(panel, "", function() if panel.secondClick then panel.secondClick() end end, nil, 90, 30)
    panel.second:SetPoint("BOTTOMRIGHT", -12, 12)
    panel.note = L.Text(panel, "GameFontDisableSmall", "LEFT", true)
    panel.note:SetPoint("BOTTOMLEFT", 12, 16)
    panel.note:SetPoint("BOTTOMRIGHT", -12, 16)
    return panel
end

-- info: icon, name, status, how, body, note, first / second =
-- { text =, active =, onClick = } (nil for no button).
-- How tall a wrapped text is. It is given room first: on Forever a text
-- with no height of its own reports a single line.
local function Tall(text, fallbackChars, width)
    pcall(text.SetHeight, text, 1000)
    local ok, height = pcall(text.GetStringHeight, text)
    height = ok and Num(height, nil) or nil
    if not height or height <= 0 then
        local size = L.FontSize(text.fontName or "GameFontHighlightSmall")
        local perLine = math.max(10, math.floor(width / (size * 0.5)))
        local lines = 0
        for line in (tostring(fallbackChars or "") .. "\n"):gmatch("(.-)\n") do
            lines = lines + math.max(1, math.ceil(#line / perLine))
        end
        height = lines * (size + 3)
    end
    return math.ceil(height)
end
L.Tall = Tall

function L.ShowDetails(panel, info)
    panel.info = info
    panel.icon:SetTexture(info.icon or L.QUESTION_MARK)
    panel.icon:SetDesaturated(info.grey and true or false)
    panel.name:SetText(info.name or "")
    panel.status:SetText(info.status or "")
    panel.how:SetText(info.how or "")
    -- Everything has to fit between the icon and the buttons: the note
    -- goes first if not, then the explanation is cut to fewer lines.
    local width = Num(panel:GetWidth(), L.DETAIL) - 24
    local body = info.body
    panel.note:SetText(info.note or "")
    local noteHeight = (info.note and info.note ~= "") and (Tall(panel.note, info.note, width) + 8) or 0
    local howHeight = Tall(panel.how, info.how, width)
    local codeHeight = 0
    if body then
        panel.codeText:SetText(body)
        codeHeight = Tall(panel.codeText, body, width - 16) + 14
    end
    local buttons = (info.first or info.second) and 50 or 10
    local room = Num(panel:GetHeight(), 400) - 96 - buttons - (body and 30 or 0) - 8
    if howHeight + codeHeight + noteHeight > room then noteHeight = 0 end
    panel.note:SetShown(noteHeight > 0)
    local lineHeight = L.FontSize("GameFontHighlightSmall") + 4
    if howHeight + codeHeight > room then
        local keep = math.max(lineHeight * 3, room - codeHeight)
        howHeight = math.min(howHeight, keep)
        if howHeight + codeHeight > room then codeHeight = math.max(lineHeight * 2 + 14, room - howHeight) end
    end
    if panel.how.SetMaxLines then pcall(panel.how.SetMaxLines, panel.how, math.max(1, math.floor(howHeight / lineHeight + 0.2))) end
    panel.how:SetHeight(math.max(14, howHeight))
    panel.codeHead:ClearAllPoints()
    panel.codeHead:SetPoint("TOPLEFT", panel.how, "BOTTOMLEFT", 0, -12)
    panel.code:ClearAllPoints()
    panel.code:SetPoint("TOPLEFT", panel.codeHead, "BOTTOMLEFT", 0, -5)
    panel.code:SetPoint("RIGHT", -12, 0)
    panel.codeHead:SetShown(body ~= nil)
    panel.code:SetShown(body ~= nil)
    if body then
        panel.code:SetHeight(codeHeight)
        panel.codeText:SetHeight(codeHeight - 12)
    end
    for _, key in ipairs({ "first", "second" }) do
        local button, want = panel[key], info[key]
        if want then
            button:SetLabel(want.text)
            button:SetActive(want.active ~= false)
            panel[key .. "Click"] = want.onClick
            button:Show()
        else
            panel[key .. "Click"] = nil
            button:Hide()
        end
    end
    panel.note:ClearAllPoints()
    if info.first or info.second then
        panel.note:SetPoint("BOTTOMLEFT", 12, 50)
        panel.note:SetPoint("BOTTOMRIGHT", -12, 50)
    else
        panel.note:SetPoint("BOTTOMLEFT", 12, 14)
        panel.note:SetPoint("BOTTOMRIGHT", -12, 14)
    end
end

----------------------------------------------------------------------------
-- A page laid over the list and details (the options)
----------------------------------------------------------------------------

function L.Cover(window, titleText)
    local cover = CreateFrame("Frame", nil, window.body)
    cover:SetAllPoints()
    cover:SetFrameLevel(Num(window.body:GetFrameLevel(), 1) + 20)
    cover:EnableMouse(true)
    -- DPad.lua keeps the controller's cursor on it while it is shown.
    cover.padCover = true
    L.Fill(cover, 0.06, 0.06, 0.07, 1)
    L.Outline(cover, 0.4)
    cover.title = L.Text(cover, "GameFontNormalLarge")
    cover.title:SetPoint("TOPLEFT", 16, -14)
    cover.title:SetText(titleText)
    cover.done = L.Button(cover, "Done", function() cover:Hide() end, "go", 100, 30)
    cover.done:SetPoint("BOTTOMRIGHT", -14, 14)
    cover:Hide()
    return cover
end

-- Text that says where on the controller things are, for the bottom line.
function L.PadHint()
    return "Drag a macro onto your bars, or choose it and press To bar."
end
