local addonName, ns = ...

-- A look through your macros (0.16.0): what to clean up, and where MacroKit
-- has a better one. Read from the snapshot, so the report and its Results
-- page say the same thing:
--   * macros on no bar or key (delete them to free a slot);
--   * two macros that do the same thing;
--   * macros that cast no spell you know;
--   * MacroKit macros ready to add, and ones that do what yours do and more;
--   * macros another one already covers, and MacroKit macros on your bars
--     that weren't pressed in the fights looked at (MacroKit's bloat).

local MAX_SLOTS = 18

-- A body with spacing and case evened out, to spot copies.
local function Plain(body)
    local lines = {}
    for line in (tostring(body or "") .. "\n"):gmatch("([^\n]*)\n") do
        line = line:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " "):lower()
        if line ~= "" then lines[#lines + 1] = line end
    end
    return table.concat(lines, "\n")
end

-- Whether a macro does more than cast spells (targets, attacks, uses an
-- item, runs a script): then a spell it casts that you don't know yet isn't
-- the whole story.
local function DoesMore(body)
    for line in (tostring(body or "") .. "\n"):gmatch("([^\n]*)\n") do
        local command = line:match("^%s*(/%a+)")
        if command and command ~= "/cast" and command ~= "/castsequence" and command ~= "/castrandom"
                and command ~= "/stopcasting" then
            return true
        end
    end
    return false
end

local function Words(list, most)
    most = most or 5
    local shown = {}
    for index = 1, math.min(most, #list) do shown[index] = list[index] end
    local text = #shown > 1 and (table.concat(shown, ", ", 1, #shown - 1) .. " and " .. shown[#shown]) or (shown[1] or "")
    if #list > most then text = text .. (" and %d more"):format(#list - most) end
    return text
end
ns.MacroWords = Words

-- The findings, each as { level, title, saw, todo }.
-- MacroKit's one-button rotation for this character (0.18.0): the offer,
-- and whether it's on a bar or key. MacroKit 0.32.0 writes it with only
-- the spells the character knows, for its spec, and writes it again as it
-- levels, trains or respecs.
function ns.RotationOffer(snap)
    local offers = type(snap) == "table" and type(snap.macroKit) == "table" and snap.macroKit or {}
    for _, offer in ipairs(offers) do
        if offer.rotation and not offer.skipped and offer.status ~= "needs" then
            local places = ns.SpellPlaces(snap)
            return offer, places.usedMacros[offer.name] and true or false
        end
    end
end

-- One line for the report: the rotation macro and what it does now.
function ns.RotationLine(snap)
    local offer, onBar = ns.RotationOffer(snap)
    if not offer then return nil end
    local where = offer.status == "have" and (onBar and "on a bar" or "made but NOT on any bar or key") or "not added yet"
    local text = tostring(offer.body or ""):gsub("|", "/"):gsub("\n", " / ")
    return ("- One-button rotation: %s, from MacroKit (%s). MacroKit rewrites it by itself as they level, train or respec, with the spells they know for their spec. Its text now: `%s`. Coach around this button; a better rotation is a change to MacroKit's, not a new macro."):format(
        offer.name, where, text)
end

-- fights: the fights the report looks at (for what was cast).
function ns.MacroFindings(snap, fights)
    local out = {}
    local macros = snap and snap.macros
    if type(macros) ~= "table" or #macros == 0 then return out end
    local function Add(level, title, saw, todo) out[#out + 1] = { level = level, title = title, saw = saw, todo = todo } end
    local places = ns.SpellPlaces(snap)
    local known = {}
    for _, spell in ipairs(snap.spells or {}) do known[spell] = true end
    local offers = type(snap.macroKit) == "table" and snap.macroKit or {}
    local fromKit = {}
    for _, offer in ipairs(offers) do fromKit[offer.name] = offer end

    -- On no bar or key. Only this character's own macros: account-wide
    -- ones may be another character's.
    local unused, own = {}, 0
    for _, macro in ipairs(macros) do
        if macro.perChar then
            own = own + 1
            if not places.usedMacros[macro.name] then unused[#unused + 1] = macro.name end
        end
    end
    if #unused > 0 then
        Add("worth", ("%d macro%s on no bar or key"):format(#unused, #unused == 1 and "" or "s"),
            ("Not on any button or key: %s. You use %d of your %d character macro slots."):format(Words(unused), own, MAX_SLOTS),
            "Put the ones you use on a button. Delete the rest in the macro window (type /macro) to free slots for new ones.")
    end

    -- Copies.
    local byBody, copies = {}, {}
    for _, macro in ipairs(macros) do
        local key = Plain(macro.body)
        if key ~= "" then
            if byBody[key] and byBody[key] ~= macro.name then
                copies[#copies + 1] = ("%s and %s"):format(byBody[key], macro.name)
            else
                byBody[key] = macro.name
            end
        end
    end
    if #copies > 0 then
        Add("worth", ("%d macro%s that %s the same as another"):format(#copies, #copies == 1 and "" or "s", #copies == 1 and "does" or "do"),
            "The same text: " .. table.concat(copies, "; ", 1, math.min(3, #copies)) .. (#copies > 3 and ("; and %d more"):format(#copies - 3) or "") .. ".",
            "Keep one of each and delete the other in the macro window (/macro).")
    end

    -- Empty, or casting nothing you know. Only this character's own: a
    -- shared one can be right for another character (GamepadMacros' Fish, on
    -- a character without Fishing).
    local empty, dead = {}, {}
    if next(known) then
        for _, macro in ipairs(macros) do
            local names = ns.MacroSpellNames(macro.body)
            if Plain(macro.body) == "" then
                empty[#empty + 1] = macro.name
            elseif macro.perChar and #names > 0 and not DoesMore(macro.body) and not fromKit[macro.name] then
                local any = false
                for _, name in ipairs(names) do if known[name] then any = true; break end end
                if not any then dead[#dead + 1] = ("%s (%s)"):format(macro.name, names[1]) end
            end
        end
    end
    if #empty > 0 then
        Add("worth", ("%d empty macro%s"):format(#empty, #empty == 1 and "" or "s"),
            "Nothing written in: " .. Words(empty) .. ".", "Delete them in the macro window (/macro), or write something in.")
    end
    if #dead > 0 then
        Add("worth", ("%d macro%s no spell you know"):format(#dead, #dead == 1 and " that casts" or "s that cast"),
            "Not in your spellbook: " .. Words(dead) .. ". A misspelled name, a spell from another class, or one you haven't learned yet does nothing when pressed. (An item's name works too: ignore those.)",
            "Check the spelling against your spellbook (P), or delete the macro.")
    end

    -- One macro inside another: every spell it casts, a second macro on
    -- your bars casts too (with two or more spells, so a heal on yourself
    -- and a heal on your mouseover aren't taken for copies).
    local sets = {}
    for _, macro in ipairs(macros) do
        local names = ns.MacroSpellNames(macro.body)
        if #names >= 2 then
            local set = {}
            for _, name in ipairs(names) do set[name] = true end
            sets[#sets + 1] = { macro = macro, names = names, set = set }
        end
    end
    local inside, said = {}, {}
    for _, a in ipairs(sets) do
        for _, b in ipairs(sets) do
            if a ~= b and #a.names < #b.names and places.usedMacros[b.macro.name] and not said[a.macro.name] then
                local all = true
                for _, name in ipairs(a.names) do if not b.set[name] then all = false; break end end
                if all then
                    said[a.macro.name] = true
                    inside[#inside + 1] = ("%s (your %s casts all of it)"):format(a.macro.name, b.macro.name)
                end
            end
        end
    end
    if #inside > 0 then
        Add("worth", ("%d macro%s another one covers"):format(#inside, #inside == 1 and "" or "s"),
            "Everything these cast, a bigger macro on your bars casts too: " .. Words(inside, 3) .. ".",
            "Keep the bigger one on your bars and delete the other, unless it does something the bigger one doesn't (a different target, say).")
    end

    -- MacroKit's own macros on your bars that nothing was pressed from.
    if type(fights) == "table" and #fights >= 20 then
        local cast = {}
        for _, fight in ipairs(fights) do
            for _, c in ipairs(fight.casts or {}) do
                if type(c.spell) == "string" then cast[(c.spell:gsub(" %(interrupted%)$", ""))] = true end
            end
        end
        local idle = {}
        for _, macro in ipairs(macros) do
            local names = ns.MacroSpellNames(macro.body)
            if fromKit[macro.name] and places.usedMacros[macro.name] and #names > 0 then
                local used = false
                for _, name in ipairs(names) do if cast[name] then used = true; break end end
                local anyKnown = false
                for _, name in ipairs(names) do if known[name] then anyKnown = true; break end end
                if not used and anyKnown then idle[#idle + 1] = macro.name end
            end
        end
        if #idle > 0 then
            Add("worth", ("%d MacroKit macro%s you didn't press in %d fights"):format(#idle, #idle == 1 and "" or "s", #fights),
                "On your bars, but none of their spells was cast: " .. Words(idle) .. ".",
                "Keep the ones for emergencies (a big heal, an escape). Take the rest off your bars to make room, and delete them in MacroKit (/macrokit) if you'll never use them.")
        end
    end

    -- The one-button rotation (0.18.0): made and on a button, or said.
    local rotation, rotationOnBar = ns.RotationOffer(snap)
    if rotation and rotation.status == "ready" then
        Add("worth", "MacroKit has a one-button rotation for you: " .. rotation.name,
            "It does your whole rotation on one button, with only the spells you know, and MacroKit keeps it up to date as you level, train or respec.",
            "Open MacroKit (/macrokit), add " .. rotation.name .. " and put it on your main button.")
    elseif rotation and rotation.status == "have" and not rotationOnBar then
        Add("worth", "Your " .. rotation.name .. " isn't on a button",
            "MacroKit made it and keeps it up to date as you level, train or respec, but it's on no bar or key, so it can't help yet.",
            "Drag it from the macro window (/macro) onto your main button and press it again and again through each fight.")
    end

    -- MacroKit: ready to add, and better versions of yours.
    if #offers > 0 then
        local ready, manual = {}, {}
        for _, offer in ipairs(offers) do
            if offer.status == "ready" and not offer.skipped and offer ~= rotation then
                if offer.manual then manual[#manual + 1] = offer.name else ready[#ready + 1] = offer.name end
            end
        end
        if #ready > 0 then
            Add("worth", ("MacroKit has %d macro%s ready for you"):format(#ready, #ready == 1 and "" or "s"),
                "Ready to add, with spells you know: " .. Words(ready) .. ".",
                "Open MacroKit (/macrokit) and press Add, or switch on adding them by itself in its options.")
        end
        -- Yours that cast one spell MacroKit has a fuller macro for.
        local better = {}
        for _, macro in ipairs(macros) do
            local names = ns.MacroSpellNames(macro.body)
            if not fromKit[macro.name] and #names == 1 then
                for _, offer in ipairs(offers) do
                    if offer.status == "ready" and not offer.skipped and offer.spells and offer.spells[1] == names[1] then
                        better[#better + 1] = ("MacroKit's %s for your %s (%s)"):format(offer.name, macro.name, offer.desc or names[1])
                        break
                    end
                end
            end
        end
        if #better > 0 then
            Add("worth", ("%d of your macros MacroKit can improve"):format(#better),
                "MacroKit has a fuller one that casts the same spell: " .. Words(better, 3) .. ".",
                "Add MacroKit's from its window (/macrokit), try it in a few fights, then delete yours if it's better.")
        end
        if #manual > 0 and #ready == 0 then
            Add("worth", ("%d extra MacroKit macro%s you could add"):format(#manual, #manual == 1 and "" or "s"),
                "Not added by itself, but ready from its window: " .. Words(manual) .. ".",
                "Open MacroKit (/macrokit) to read what each does, and add the ones you want.")
        end
    end
    return out
end
