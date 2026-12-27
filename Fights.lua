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
local castFrom       -- when the cast in progress began: { spell id, time }
local failedAt, failedSpell, notReadyAt   -- to pair a failed press with a "not ready" message
-- Shots that repeat by themselves: they say nothing about pressing buttons.
local AUTO = { [75] = true, [5019] = true, [6603] = true }
local function IsAuto(id)
    if AUTO[id] then return true end
    local fn = C_Spell and C_Spell.IsAutoRepeatSpell
    if fn then
        local ok, auto = pcall(fn, id)
        if ok and auto == true then return true end
    end
    return false
end

-- A caster's wand (0.15.1). Shoot repeats by itself like Auto Shot, but for
-- a warlock, mage or priest it is the filler between spells, the thing to
-- do instead of standing still, so its shots are busy time. They come one
-- wand-speed apart (slower than a global cooldown), so a gap next to a wand
-- shot is allowed up to WAND_GAP. Older saved fights have no .wand mark:
-- an automatic cast named Shoot is a wand shot too.
local WAND_ID, WAND_GAP = 5019, 3.5
local function IsWand(c)
    if c.wand then return true end
    if not c.auto then return false end
    local name = ns.SpellNameOf and ns.SpellNameOf(WAND_ID)
    return c.spell == (name or "Shoot") or c.spell == "Shoot"
end
ns.IsWandShot = IsWand
-- A cast you did something with: a press, or a wand shot.
function ns.IsBusyCast(c)
    return type(c.t) == "number" and (not c.auto or IsWand(c))
end

---------------------------------------------------------------------------
-- Waiting on cooldowns (0.8.3). A Retribution paladin at level 15 has two
-- spells worth pressing, Judgement and Holy Strike, each on a ten-second
-- cooldown: once both are cast there is nothing to press until one is
-- back, and auto-attack does the work. That isn't idle time to fix, so it
-- is taken out of a fight's idle and kept as f.waiting.
---------------------------------------------------------------------------

-- The stretches of a fight with nothing pressed: each gap longer than a
-- global cooldown between one press's end and the next one's start (the
-- part after the global cooldown), and after the last press until the
-- fight ended (unless you died). A cast with a cast time is busy from when
-- it began; a channel until it stopped. Auto Shot fires by itself and
-- doesn't count; a caster's wand shots do (0.15.1). The one place idle
-- time is worked out.
-- Returns { {from, to}, ... }, the first press's time and the longest gap.
function ns.IdleStretches(casts, duration, died)
    local stretches, longest, previous, first, lastWand = {}, 0, 0, nil, false
    for _, c in ipairs(casts or {}) do
        if ns.IsBusyCast(c) then
            local wand = IsWand(c)
            local from = math.max(c.from or c.t, 0)
            first = first or from
            local gap = from - previous
            local allowed = (wand or lastWand) and WAND_GAP or GCD
            if gap > allowed then stretches[#stretches + 1] = { previous + GCD, from } end
            if gap > longest then longest = gap end
            previous = math.max(previous, c.to or c.t)
            lastWand = wand
        end
    end
    duration = duration or 0
    local tail = duration - previous
    if not died and tail > (lastWand and WAND_GAP or GCD) then
        stretches[#stretches + 1] = { previous + GCD, duration }
        if tail > longest then longest = tail end
    end
    return stretches, first, longest
end

local function Length(spans)
    local n = 0
    for _, s in ipairs(spans) do n = n + (s[2] - s[1]) end
    return n
end
ns.SpanLength = Length

-- Spans sorted and joined where they touch.
local function Merge(spans)
    table.sort(spans, function(a, b) return a[1] < b[1] end)
    local out = {}
    for _, s in ipairs(spans) do
        local last = out[#out]
        if last and s[1] <= last[2] then
            if s[2] > last[2] then last[2] = s[2] end
        else
            out[#out + 1] = { s[1], s[2] }
        end
    end
    return out
end

-- Where two sorted, joined span lists overlap.
local function Overlap(a, b)
    local out, i, j = {}, 1, 1
    while a[i] and b[j] do
        local from, to = math.max(a[i][1], b[j][1]), math.min(a[i][2], b[j][2])
        if to > from then out[#out + 1] = { from, to } end
        if a[i][2] < b[j][2] then i = i + 1 else j = j + 1 end
    end
    return out
end

-- The game's "not ready yet" messages.
function ns.NotReadyText(text)
    if type(text) ~= "string" then return false end
    if text == _G.ERR_SPELL_COOLDOWN or text == _G.SPELL_FAILED_NOT_READY or text == _G.ERR_ABILITY_COOLDOWN then return true end
    local lower = text:lower()
    return (lower:find("not ready", 1, true) or lower:find("can't do that yet", 1, true)) and true or false
end

-- Each spell's cooldown, learned from your own fights: the shortest time
-- between two casts of it in one fight, for a spell seen at least 3 times
-- that way and that the game refused as "not ready" at least once.
-- Forever hides cooldowns from addons in a fight, so this is read from
-- what you did. A press refused for range or mana says nothing about a
-- cooldown, so only "not ready" counts: per spell since 0.8.4
-- (f.notReady); before that, a failed press in a fight with a "not ready"
-- message. { [name] = seconds }
local LEARN_MIN, LEARN_MAX = 4, 30
local function Learn(fights)
    local gaps, refused = {}, {}
    for _, f in ipairs(fights) do
        local last = {}
        for _, c in ipairs(f.casts or {}) do
            local s = c.spell
            if s and not c.auto and type(c.t) == "number" then
                if last[s] then
                    local gap = c.t - last[s]
                    if gap > 0 then
                        local g = gaps[s] or { n = 0 }
                        gaps[s] = g
                        g.n = g.n + 1
                        if not g.min or gap < g.min then g.min = gap end
                    end
                end
                last[s] = c.t
            end
        end
        if type(f.notReady) == "table" then
            for s, n in pairs(f.notReady) do
                if type(n) == "number" and n > 0 then refused[s] = true end
            end
        else
            local said = false
            for text in pairs(f.errors or {}) do
                if ns.NotReadyText(text) then said = true; break end
            end
            if said then
                for s, n in pairs(f.fails or {}) do
                    if type(n) == "number" and n > 0 then refused[s] = true end
                end
            end
        end
    end
    local cds = {}
    for s, g in pairs(gaps) do
        if g.n >= 3 and refused[s] and g.min >= LEARN_MIN and g.min <= LEARN_MAX then cds[s] = g.min end
    end
    return cds
end

-- Learned once per new fight, not on every look.
local cdCache, cdKey
function ns.Cooldowns(fights)
    if fights then return Learn(fights) end
    local list = ns.Char().fights or {}
    local newest = list[#list]
    local key = #list .. ":" .. tostring(newest and newest.id)
    if cdKey ~= key then cdCache, cdKey = Learn(list), key end
    return cdCache
end

-- The idle seconds of a fight when every cooldown spell cast in it was
-- cooling down, and those spells' names. None if a spell without a
-- cooldown was cast 3 or more times (a filler you could have pressed).
-- Worked out from spans, so a long fight costs no more than a short one.
function ns.Waiting(f, cds)
    local casts = f.casts or {}
    local count, rotation = {}, {}
    for _, c in ipairs(casts) do
        if c.spell and not c.auto then count[c.spell] = (count[c.spell] or 0) + 1 end
    end
    for s, n in pairs(count) do
        if cds[s] then rotation[#rotation + 1] = s elseif n >= 3 then return 0 end
    end
    if #rotation == 0 then return 0 end
    table.sort(rotation)
    -- When every one of them was cooling down at once.
    local cooling
    for _, s in ipairs(rotation) do
        local spans = {}
        for _, c in ipairs(casts) do
            if c.spell == s and type(c.t) == "number" then spans[#spans + 1] = { c.t, c.t + cds[s] } end
        end
        spans = Merge(spans)
        cooling = cooling and Overlap(cooling, spans) or spans
    end
    local stretches = ns.IdleStretches(casts, f.duration, f.died)
    local waiting = Length(Overlap(Merge(stretches), cooling))
    return math.floor(waiting * 10 + 0.5) / 10, rotation
end

-- Takes the waiting out of a fight's idle, once (f.idleAll keeps the
-- whole). Returns the seconds taken out.
function ns.TakeOutWaiting(f, cds)
    if f.idleAll then return 0 end
    f.idleAll = f.idle or 0
    local waiting, rotation = ns.Waiting(f, cds or ns.Cooldowns())
    if waiting and waiting > 0 then
        waiting = math.min(waiting, f.idleAll)
        f.waiting, f.waitFor = waiting, rotation
        f.idle = math.max(0, f.idleAll - waiting)
        return waiting
    end
    return 0
end

-- Fights saved before 0.8.3: take their waiting out too (and out of their
-- day), and judge again the experiments that used them.
function ns.RewaitOldFights()
    local char = ns.Char()
    local cds = ns.Cooldowns()
    local changed = false
    for _, f in ipairs(char.fights or {}) do
        if not f.idleAll then
            local taken = ns.TakeOutWaiting(f, cds)
            if taken > 0 then
                changed = true
                local date = type(f.date) == "string" and f.date:sub(1, 10)
                for _, d in ipairs(char.days or {}) do
                    if d.date == date and d.idle then d.idle = math.max(0, d.idle - taken) end
                end
            end
        end
    end
    if changed and ns.Rejudge then pcall(ns.Rejudge) end
    return changed
end

-- Fights saved before 0.15.1 counted a caster's wand shots as standing
-- still, so a priest who finished every mob with the wand (as their plan
-- said) showed 70% idle for those fights. Count them again with today's
-- rule, once (f.wandCounted), take their waiting out again, and take the
-- difference out of their day (0.17.1).
function ns.RecountWandFights()
    local char = ns.Char()
    local cds = ns.Cooldowns()
    local changed = false
    for _, f in ipairs(char.fights or {}) do
        if not f.wandCounted then
            f.wandCounted = true
            local wand = false
            for _, c in ipairs(f.casts or {}) do
                if IsWand(c) then wand = true break end
            end
            if wand then
                local old = f.idle or 0
                local stretches, first, longest = ns.IdleStretches(f.casts, f.duration, f.died)
                local whole = Length(stretches)
                if whole < (f.idleAll or old) then
                    f.idle, f.idleAll, f.waiting, f.waitFor = whole, nil, nil, nil
                    f.firstCast, f.longestGap = first, longest
                    pcall(ns.TakeOutWaiting, f, cds)
                    local taken = old - (f.idle or 0)
                    if taken > 0 then
                        changed = true
                        local date = type(f.date) == "string" and f.date:sub(1, 10)
                        for _, d in ipairs(char.days or {}) do
                            if d.date == date and d.idle then d.idle = math.max(0, d.idle - taken) end
                        end
                    end
                end
            end
        end
    end
    if changed and ns.Rejudge then pcall(ns.Rejudge) end
    return changed
end

-- The newest damage meter session's id, or nil.
local function NewestMeterId()
    local sessions = C_DamageMeter and ns.Read("meter: sessions list", C_DamageMeter.GetAvailableCombatSessions)
    local newest
    for _, s in ipairs(type(sessions) == "table" and sessions or {}) do
        local id = ns.Plain(s.sessionID)
        if type(id) == "number" and (not newest or id > newest) then newest = id end
    end
    return newest
end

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

-- How hard you hit, from gear and buffs: attack power, ranged attack power
-- and spell power. Read at the pull, or the last reading out of combat when
-- the game hides it by then. A new table each time: each fight keeps its own.
local lastPower
local function ReadPower()
    local function Get(name, fn)
        local value = ns.Plain(ns.Read("power: " .. name, fn))
        if type(value) == "number" then return value end
        return lastPower and lastPower[name]
    end
    local power = {
        attack = Get("attack", function() local base, plus, minus = UnitAttackPower("player"); return base + plus + minus end),
        ranged = Get("ranged", function() local base, plus, minus = UnitRangedAttackPower("player"); return base + plus + minus end),
        spell = Get("spell", function()
            local best = 0
            for school = 2, 7 do best = math.max(best, GetSpellBonusDamage(school) or 0) end
            return best
        end),
    }
    return next(power) and power or nil
end
local function NotePower()
    if InCombatLockdown and InCombatLockdown() then return end
    lastPower = ReadPower()
end

local function Start()
    local t = Now()
    fight = {
        date = date("%Y-%m-%d %H:%M:%S"), start = t, zone = GetRealZoneText and GetRealZoneText(),
        level = UnitLevel("player"), casts = {}, fails = {}, notReady = {}, errors = {}, enemies = {}, seen = {}, session = ns.session, at = time and time() or nil,
    }
    -- The meter's sessions before this fight: this fight's is a newer one.
    fight.meterBefore = NewestMeterId() or -1
    -- An opener cast just before the fight (a pull) counts as its first
    -- cast; a buff from seconds before doesn't.
    for _, cast in ipairs(recent) do
        if t - cast.t <= 1.5 then fight.casts[#fight.casts + 1] = { t = cast.t - t, spell = cast.spell } end
    end
    recent = {}
    NoteTarget()
    NoteHealth()
    fight.power = ReadPower()
end

-- The game's damage meter, for the fight that just ended.
-- The fight's own meter session: the first one newer than the sessions
-- there were when it began. Found once, then kept, so a new pull straight
-- after can't swap in the next fight's numbers.
local function FightMeterId(saved)
    if saved.meterId then return saved.meterId end
    local sessions = C_DamageMeter and ns.Read("meter: sessions list", C_DamageMeter.GetAvailableCombatSessions)
    local pick
    for _, s in ipairs(type(sessions) == "table" and sessions or {}) do
        local id = ns.Plain(s.sessionID)
        if type(id) == "number" and id > (saved.meterBefore or -1) and (not pick or id < pick) then pick = id end
    end
    if pick then saved.meterId = pick; return pick end
    -- No newer session (the meter may reuse one): the newest, as before.
    return NewestMeterId()
end

-- A side detail of the meter: left out while hidden, without counting as
-- "still hidden" (only the amounts hold the read back).
local function Side(value)
    if value ~= nil and issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function MeterSession(kind, saved)
    local T = Enum and Enum.DamageMeterType
    if not (C_DamageMeter and T and T[kind]) then return nil end
    local session, source, how
    local id = FightMeterId(saved)
    if id then
        session = ns.Read("meter: session by id", C_DamageMeter.GetCombatSessionFromID, id, T[kind])
        source = ns.Read("meter: your spells by id", C_DamageMeter.GetCombatSessionSourceFromID, id, T[kind], UnitGUID("player"))
        how = "session " .. tostring(id)
    end
    -- "Current" is only this fight while no new one has begun.
    if not session and not fight and Enum.DamageMeterSessionType then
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
                from = Side(spell.creatureName),
                avoidable = Side(spell.isAvoidable),
                deadly = Side(spell.isDeadly),
                overkill = Side(spell.overkillAmount),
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
    local meterId = FightMeterId(saved)
    if meterId and T and T.DamageTaken then
        local session = ns.Read("meter: session by id", C_DamageMeter.GetCombatSessionFromID, meterId, T.DamageTaken)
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

-- Everything after a fight that doesn't need the meter: the death
-- recap, the day, coaching, the window and the report. Runs even when the
-- meter can't be read.
local function FinishFight(saved)
    saved.meterBefore = nil
    if saved.died then pcall(ReadRecap, saved) end
    if ns.AddToDay then pcall(ns.AddToDay, saved) end
    if ns.AfterFightCoach then pcall(ns.AfterFightCoach, saved) end
    if SecondOpinionDB.afterFight then pcall(ns.AfterFightLine, saved) end
    if ns.PlanProgress then pcall(ns.PlanProgress) end
    if ns.RefreshWindow then ns.RefreshWindow(true) end
    -- The snapshot and saved report follow along (at most every 2 minutes).
    if ns.RefreshSoon then ns.RefreshSoon() end
end

-- Forever keeps the meter hidden for a moment after a fight; ask again
-- every half second until it shows (up to 10 seconds). If a new pull
-- starts first, wait for it to end (up to 10 minutes): the numbers are
-- hidden in a fight, and this fight's meter session is already known, so
-- reading it later is safe.
local function ReadMeter(saved, tries, waited)
    waited = waited or 0
    if not (C_DamageMeter and C_DamageMeter.GetCombatSessionFromID) then
        ns.Note("damage meter", "missing")
        FinishFight(saved)
        return
    end
    local available, reason = ns.Read("meter: available", C_DamageMeter.IsDamageMeterAvailable)
    ns.Note("meter: available", tostring(available) .. (reason and reason ~= "" and (" (" .. tostring(reason) .. ")") or ""))
    if InCombatLockdown and InCombatLockdown() and waited < 600 then
        C_Timer.After(1, function() pcall(ReadMeter, saved, tries, waited + 1) end)
        return
    end
    ns.hiddenSeen = 0
    local meter = {}
    for _, kind in ipairs({ "DamageDone", "HealingDone", "DamageTaken", "AvoidableDamageTaken", "Interrupts" }) do
        meter[kind] = MeterSession(kind, saved)
    end
    if ns.hiddenSeen > 0 and tries < 20 then
        C_Timer.After(0.5, function() pcall(ReadMeter, saved, tries + 1, waited) end)
        return
    end
    ns.Note("meter: seconds until it showed", tostring(tries * 0.5 + 0.5) .. (ns.hiddenSeen > 0 and " (still partly hidden)" or ""))
    saved.meter = meter
    FinishFight(saved)
end

local function Stop()
    if not fight then return end
    local t = Now()
    NoteHealth()
    local saved = fight
    fight = nil
    saved.duration = t - saved.start
    saved.seen = nil
    -- Leaving combat on death can come before the death itself.
    if not saved.died and UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then
        saved.died, saved.diedAt = true, math.floor(saved.duration * 10 + 0.5) / 10
    end
    -- Kept for the window's timeline: when a cast began (cast times) and
    -- when a channel stopped, only where they differ from the cast itself.
    local function Round(x) return math.floor(x * 10 + 0.5) / 10 end
    for _, cast in ipairs(saved.casts) do
        if cast.from and cast.t - cast.from >= 0.3 then cast.from = Round(cast.from) else cast.from = nil end
        if cast.to and cast.to - cast.t >= 0.3 then cast.to = Round(cast.to) else cast.to = nil end
        cast.t = Round(cast.t)
        cast.channel = nil
    end
    -- Idle time (see ns.IdleStretches).
    local stretches, first, longest = ns.IdleStretches(saved.casts, saved.duration, saved.died)
    saved.firstCast = first
    saved.idle, saved.longestGap = Length(stretches), longest
    pcall(ns.TakeOutWaiting, saved)
    saved.wandCounted = true
    saved.start = nil
    local char = ns.Char()
    char.nextId = (char.nextId or 0) + 1
    saved.id = char.nextId
    local fights = char.fights
    fights[#fights + 1] = saved
    while #fights > ns.MAX_FIGHTS do table.remove(fights, 1) end
    -- Time in fights for SessionRecap's play session, counted as it goes
    -- (only the newest fights are kept, so they can't be added up later).
    local recap = type(SessionRecapCharDB) == "table" and type(SessionRecapCharDB.current) == "table" and SessionRecapCharDB.current
    if recap and recap.start then
        if char.paceStart ~= recap.start then char.paceStart, char.paceCombat = recap.start, 0 end
        char.paceCombat = (char.paceCombat or 0) + saved.duration
    end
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
    elseif event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
        if unit ~= "player" then return end
        local id = ns.Plain(a3)
        if type(id) == "number" then castFrom = { id = id, at = Now(), channel = event == "UNIT_SPELLCAST_CHANNEL_START" } end
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if unit ~= "player" or not fight then return end
        local last = fight.casts[#fight.casts]
        if last and last.channel then last.to = Now() - fight.start; last.channel = nil end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if unit ~= "player" then return end
        local id = ns.Plain(a3, "your spell in a fight")
        local name = ns.SpellNameOf(id)
        if not name then return end
        if fight then
            if #fight.casts < 400 then
                local t = Now() - fight.start
                local cast = { t = t, spell = name }
                if IsAuto(id) then cast.auto = true end
                if id == WAND_ID then cast.wand = true end
                -- Busy since the cast began (a cast time), or from now
                -- until the channel stops.
                if castFrom and castFrom.id == id and Now() - castFrom.at < 10 then
                    cast.from = castFrom.at - fight.start
                    if castFrom.channel then cast.channel = true end
                end
                castFrom = nil
                fight.casts[#fight.casts + 1] = cast
            end
        else
            recent[#recent + 1] = { t = Now(), spell = name }
            if #recent > 3 then table.remove(recent, 1) end
        end
    elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
        if unit ~= "player" or not fight then return end
        local name = ns.SpellNameOf(ns.Plain(a3))
        if name then
            AddCount(fight.fails, name .. (event == "UNIT_SPELLCAST_INTERRUPTED" and " (interrupted)" or ""))
            if event == "UNIT_SPELLCAST_FAILED" then
                if notReadyAt == Now() then AddCount(fight.notReady, name) end
                failedAt, failedSpell = Now(), name
            end
        end
    elseif event == "UI_ERROR_MESSAGE" then
        if fight then
            local text = ns.Plain(a2)
            if type(text) == "string" then
                AddCount(fight.errors, text)
                if ns.NotReadyText(text) then
                    if failedAt == Now() and failedSpell then AddCount(fight.notReady, failedSpell) end
                    notReadyAt = Now()
                end
            end
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        NoteTarget()
    elseif event == "UNIT_HEALTH" then
        if unit == "player" then NoteHealth() end
    elseif event == "UNIT_ATTACK_POWER" or event == "UNIT_RANGED_ATTACK_POWER" or event == "SPELL_POWER_CHANGED"
        or event == "PLAYER_ENTERING_WORLD" then
        NotePower()
    elseif event == "PLAYER_DEAD" then
        if fight then
            fight.died = true
            fight.diedAt = math.floor((Now() - fight.start) * 10 + 0.5) / 10
        end
    end
end)

function ns.FightsStart()
    for _, name in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "UI_ERROR_MESSAGE",
            "PLAYER_TARGET_CHANGED", "PLAYER_DEAD", "PLAYER_ENTERING_WORLD", "SPELL_POWER_CHANGED" }) do
        pcall(frame.RegisterEvent, frame, name)
    end
    -- Only your own casts and health: in a group or a busy town these fire
    -- for every unit around you.
    for _, name in ipairs({ "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_HEALTH",
            "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
            "UNIT_ATTACK_POWER", "UNIT_RANGED_ATTACK_POWER" }) do
        local ok = frame.RegisterUnitEvent and pcall(frame.RegisterUnitEvent, frame, name, "player")
        if not ok then pcall(frame.RegisterEvent, frame, name) end
    end
end
