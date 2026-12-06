local addonName, ns = ...

-- The fight recorder. A fight runs from entering combat to leaving it. In
-- it: every spell you cast (with the time), failed casts and the game's
-- red error messages, the enemies you targeted, your lowest health, and a
-- death. When it ends, the game's own damage meter (C_DamageMeter) is read
-- for your damage, healing and damage taken, each spell by spell: Forever
-- hides those numbers during a fight but shows them after.

local GCD = 1.5
local fight          -- the fight going on, or nil
local recent = {}    -- the last casts out of combat (an opener cast just before the fight)

local function Now() return GetTime() end

local function AddCount(list, key)
    list[key] = (list[key] or 0) + 1
end

local function TargetInfo()
    if not UnitExists("target") or not UnitCanAttack("player", "target") then return nil end
    local name = ns.Plain(UnitName("target"), "target name in a fight")
    if not name then return nil end
    local level = ns.Plain(UnitLevel("target"))
    local kind = ns.Plain(UnitClassification("target"))
    return name .. " (level " .. tostring(level == -1 and "??" or level) .. (kind and kind ~= "normal" and (", " .. kind) or "") .. ")"
end

local function NoteTarget()
    if not fight then return end
    local info = TargetInfo()
    if info and not fight.seen[info] and #fight.enemies < 12 then
        fight.seen[info] = true
        fight.enemies[#fight.enemies + 1] = info
    end
end

local function NoteHealth()
    if not fight then return end
    local health = ns.Plain(UnitHealth("player"), "your health in a fight")
    local max = ns.Plain(UnitHealthMax("player"))
    if health and max and max > 0 then
        local pct = math.floor(health / max * 100 + 0.5)
        if not fight.lowest or pct < fight.lowest then fight.lowest = pct end
    end
end

local function Start()
    local t = Now()
    fight = {
        date = date("%Y-%m-%d %H:%M:%S"), start = t, zone = GetRealZoneText and GetRealZoneText(),
        level = UnitLevel("player"), casts = {}, fails = {}, errors = {}, enemies = {}, seen = {}, session = ns.session, at = time and time() or nil,
    }
    -- An opener cast up to 3 seconds before the fight counts as its first cast.
    for _, cast in ipairs(recent) do
        if t - cast.t <= 3 then fight.casts[#fight.casts + 1] = { t = cast.t - t, spell = cast.spell } end
    end
    recent = {}
    NoteTarget()
    NoteHealth()
end

-- The game's damage meter, for the fight that just ended.
local function MeterSession(kind)
    local T = Enum and Enum.DamageMeterType
    if not (C_DamageMeter and T and T[kind]) then return nil end
    local session, source, how
    local sessions = ns.Read("meter: sessions list", C_DamageMeter.GetAvailableCombatSessions)
    local last = type(sessions) == "table" and sessions[#sessions]
    if last and last.sessionID then
        session = ns.Read("meter: session by id", C_DamageMeter.GetCombatSessionFromID, last.sessionID, T[kind])
        source = ns.Read("meter: your spells by id", C_DamageMeter.GetCombatSessionSourceFromID, last.sessionID, T[kind], UnitGUID("player"))
        how = "session " .. tostring(last.sessionID) .. " (" .. tostring(ns.Plain(last.name)) .. ")"
    end
    if not session and Enum.DamageMeterSessionType then
        local current = Enum.DamageMeterSessionType.Current
        session = ns.Read("meter: current session", C_DamageMeter.GetCombatSessionFromType, current, T[kind])
        source = source or ns.Read("meter: your spells (current)", C_DamageMeter.GetCombatSessionSourceFromType, current, T[kind], UnitGUID("player"))
        how = "current session"
    end
    if type(session) ~= "table" then return nil end
    local out = { how = how, duration = ns.Plain(session.durationSeconds, "meter duration") }
    for _, who in ipairs(session.combatSources or {}) do
        if ns.Plain(who.isLocalPlayer, "meter: which one is you") then
            out.total = ns.Plain(who.totalAmount, "meter amounts")
            out.perSecond = ns.Plain(who.amountPerSecond, "meter amounts")
        end
    end
    out.groupTotal = ns.Plain(session.totalAmount)
    out.sources = #(session.combatSources or {})
    if type(source) == "table" then
        out.spells = {}
        for _, spell in ipairs(source.combatSpells or {}) do
            out.spells[#out.spells + 1] = {
                spell = ns.SpellNameOf(ns.Plain(spell.spellID)),
                total = ns.Plain(spell.totalAmount, "meter: spell amounts"),
                perSecond = ns.Plain(spell.amountPerSecond),
                from = ns.Plain(spell.creatureName),
                avoidable = ns.Plain(spell.isAvoidable),
                deadly = ns.Plain(spell.isDeadly),
                overkill = ns.Plain(spell.overkillAmount),
            }
        end
        table.sort(out.spells, function(a, b) return (a.total or 0) > (b.total or 0) end)
        if not out.total then out.total = ns.Plain(source.totalAmount) end
    end
    return out
end

-- The game's death recap: the last hits before you died, oldest first.
local function ReadRecap(saved)
    if not (C_DeathRecap and C_DeathRecap.GetRecapEvents) then ns.Note("death recap", "missing"); return end
    local id
    local T = Enum and Enum.DamageMeterType
    local sessions = C_DamageMeter and ns.Read("meter: sessions list", C_DamageMeter.GetAvailableCombatSessions)
    local last = type(sessions) == "table" and sessions[#sessions]
    if last and T and T.DamageTaken then
        local session = ns.Read("meter: session by id", C_DamageMeter.GetCombatSessionFromID, last.sessionID, T.DamageTaken)
        for _, who in ipairs(type(session) == "table" and session.combatSources or {}) do
            if ns.Plain(who.isLocalPlayer) then id = ns.Plain(who.deathRecapID, "death recap id") end
        end
    end
    if not id or id <= 0 then ns.Note("death recap", "no recap id"); return end
    local events = ns.Read("death recap", C_DeathRecap.GetRecapEvents, id)
    if type(events) ~= "table" then return end
    local hits, newest = {}, nil
    for _, e in ipairs(events) do
        local at = ns.Plain(e.timestamp)
        if at and (not newest or at > newest) then newest = at end
    end
    for _, e in ipairs(events) do
        hits[#hits + 1] = {
            before = newest and ns.Plain(e.timestamp) and (newest - e.timestamp) or nil,
            spell = ns.Plain(e.spellName) or (ns.Plain(e.event) == "SWING_DAMAGE" and "melee hit") or ns.Plain(e.event),
            from = ns.Plain(e.sourceName), amount = ns.Plain(e.amount), health = ns.Plain(e.currentHP),
        }
    end
    table.sort(hits, function(a, b) return (a.before or 0) > (b.before or 0) end)
    while #hits > 6 do table.remove(hits, 1) end
    saved.recap = hits
end

-- Forever keeps the meter hidden for a moment after a fight; ask again
-- every half second until it shows (up to 10 seconds).
local function ReadMeter(saved, tries)
    if not C_DamageMeter then ns.Note("damage meter", "missing"); return end
    local available, reason = ns.Read("meter: available", C_DamageMeter.IsDamageMeterAvailable)
    ns.Note("meter: available", tostring(available) .. (reason and reason ~= "" and (" (" .. tostring(reason) .. ")") or ""))
    if InCombatLockdown and InCombatLockdown() and tries < 20 then
        C_Timer.After(0.5, function() pcall(ReadMeter, saved, tries + 1) end)
        return
    end
    ns.hiddenSeen = 0
    local meter = {}
    for _, kind in ipairs({ "DamageDone", "HealingDone", "DamageTaken", "AvoidableDamageTaken", "Interrupts" }) do
        meter[kind] = MeterSession(kind)
    end
    if ns.hiddenSeen > 0 and tries < 20 then
        C_Timer.After(0.5, function() pcall(ReadMeter, saved, tries + 1) end)
        return
    end
    ns.Note("meter: seconds until it showed", tostring(tries * 0.5 + 0.5) .. (ns.hiddenSeen > 0 and " (still partly hidden)" or ""))
    saved.meter = meter
    if saved.died then pcall(ReadRecap, saved) end
    -- The saved report is written at /reload and logout (and by Ask my
    -- AI), not after every fight: building it reads every fight again.
    if SecondOpinionDB.afterFight then pcall(ns.AfterFightLine, saved) end
    if ns.RefreshWindow then ns.RefreshWindow() end
end

local function Stop()
    if not fight then return end
    local t = Now()
    NoteHealth()
    local saved = fight
    fight = nil
    saved.duration = t - saved.start
    saved.seen = nil
    -- Idle time: gaps between casts longer than a global cooldown.
    local idle, longest, previous = 0, 0, 0
    for _, cast in ipairs(saved.casts) do
        local at = math.max(cast.t, 0)
        local gap = at - previous
        if gap > GCD then idle = idle + (gap - GCD) end
        if gap > longest then longest = gap end
        previous = at
    end
    -- After the last cast until the fight ended counts too (unless you died).
    local tail = saved.duration - previous
    if not saved.died and tail > GCD then idle = idle + (tail - GCD); if tail > longest then longest = tail end end
    saved.firstCast = saved.casts[1] and math.max(saved.casts[1].t, 0) or nil
    saved.idle, saved.longestGap = idle, longest
    for _, cast in ipairs(saved.casts) do cast.t = math.floor(cast.t * 10 + 0.5) / 10 end
    saved.start = nil
    local char = ns.Char()
    char.nextId = (char.nextId or 0) + 1
    saved.id = char.nextId
    local fights = char.fights
    fights[#fights + 1] = saved
    while #fights > ns.MAX_FIGHTS do table.remove(fights, 1) end
    -- One more since the check-in, on the minimap button.
    if ns.UpdateMinimapButton then pcall(ns.UpdateMinimapButton) end
    -- The meter settles a moment after the fight.
    if C_Timer then C_Timer.After(0.5, function() pcall(ReadMeter, saved, 0) end) end
end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(self, event, unit, a2, a3)
    if event == "PLAYER_REGEN_DISABLED" then
        Start()
    elseif event == "PLAYER_REGEN_ENABLED" then
        Stop()
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if unit ~= "player" then return end
        local name = ns.SpellNameOf(ns.Plain(a3, "your spell in a fight"))
        if not name then return end
        if fight then
            if #fight.casts < 400 then fight.casts[#fight.casts + 1] = { t = Now() - fight.start, spell = name } end
        else
            recent[#recent + 1] = { t = Now(), spell = name }
            if #recent > 3 then table.remove(recent, 1) end
        end
    elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
        if unit ~= "player" or not fight then return end
        local name = ns.SpellNameOf(ns.Plain(a3))
        if name then AddCount(fight.fails, name .. (event == "UNIT_SPELLCAST_INTERRUPTED" and " (interrupted)" or "")) end
    elseif event == "UI_ERROR_MESSAGE" then
        if fight then
            local text = ns.Plain(a2)
            if type(text) == "string" then AddCount(fight.errors, text) end
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        NoteTarget()
    elseif event == "UNIT_HEALTH" then
        if unit == "player" then NoteHealth() end
    elseif event == "PLAYER_DEAD" then
        if fight then
            fight.died = true
            fight.diedAt = math.floor((Now() - fight.start) * 10 + 0.5) / 10
        end
    end
end)

function ns.FightsStart()
    for _, name in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "UI_ERROR_MESSAGE",
            "PLAYER_TARGET_CHANGED", "PLAYER_DEAD" }) do
        pcall(frame.RegisterEvent, frame, name)
    end
    -- Only your own casts and health: in a group or a busy town these fire
    -- for every unit around you.
    for _, name in ipairs({ "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_HEALTH" }) do
        local ok = frame.RegisterUnitEvent and pcall(frame.RegisterUnitEvent, frame, name, "player")
        if not ok then pcall(frame.RegisterEvent, frame, name) end
    end
end
