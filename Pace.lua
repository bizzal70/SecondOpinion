local addonName, ns = ...

-- Leveling pace, from SessionRecap (same author) when it's running: its
-- tally of this play session (time played, experience, levels, quests,
-- deaths, flying, money) read from its saved data, SessionRecapCharDB,
-- and set beside SecondOpinion's own fights, so the time in combat is
-- known too. Without SessionRecap there is no pace, and the window says
-- what it would add.
--
-- SessionRecapCharDB.current = { start, last, away, earned, spent, xp, levels,
--   quests, deaths, flying, flights, ... }; .history = earlier sessions,
--   newest first. Times are time() seconds.
--
-- ns.Pace() -> nil, state ("not installed" | "installed, not running" | "no session yet")
--   or { seconds, xp, xpHour, usualXPHour, levels, quests, deaths, flying, flights,
--        net, moneyHour, fightSeconds, fightShare, flyShare, toLevel }

local function Number(value)
    return type(value) == "number" and value == value and not (issecretvalue and issecretvalue(value)) and value or nil
end

local function Seconds(session)
    local start, last = Number(session.start), Number(session.last)
    if not start then return 0 end
    return math.max(0, (last or start) - start - (Number(session.away) or 0))
end

local function State()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("SessionRecap")
    if loaded then return "running" end
    local exists = C_AddOns and C_AddOns.DoesAddOnExist and C_AddOns.DoesAddOnExist("SessionRecap")
    return exists and "installed, not running" or "not installed"
end

function ns.Pace()
    local state = State()
    if state ~= "running" then return nil, state end
    local char = type(SessionRecapCharDB) == "table" and SessionRecapCharDB
    local session = char and type(char.current) == "table" and char.current
    if not session then return nil, "no session yet" end
    local pace = { seconds = Seconds(session) }
    if pace.seconds < 60 then return nil, "no session yet" end
    local hours = pace.seconds / 3600
    pace.xp = Number(session.xp) or 0
    pace.xpHour = pace.xp > 0 and pace.xp / hours or nil
    pace.levels = Number(session.levels) or 0
    pace.quests = Number(session.quests) or 0
    pace.deaths = Number(session.deaths) or 0
    pace.flying = Number(session.flying) or 0
    pace.flights = Number(session.flights) or 0
    pace.net = (Number(session.earned) or 0) - (Number(session.spent) or 0)
    pace.moneyHour = pace.seconds >= 300 and pace.net ~= 0 and pace.net / hours or nil
    pace.flyShare = ns.Pct(pace.flying, pace.seconds)
    -- The usual pace: earlier sessions of 10 minutes or more.
    local xp, seconds = 0, 0
    for _, old in ipairs(type(char.history) == "table" and char.history or {}) do
        local s = Seconds(old)
        if s >= 600 and (Number(old.xp) or 0) > 0 then xp = xp + old.xp; seconds = seconds + s end
    end
    pace.usualXPHour = seconds > 0 and xp / seconds * 3600 or nil
    -- Time in fights since the session began (SecondOpinion's own fights).
    local start = Number(session.start) or 0
    local fight = 0
    local mine = ns.Char()
    if mine.paceStart == session.start and Number(mine.paceCombat) then
        fight = mine.paceCombat
    else
        for _, f in ipairs(mine.fights or {}) do
            if f.at and f.at >= start then fight = fight + (f.duration or 0) end
        end
        -- Older fights than the ones kept can't be counted: no share then.
        local oldest = mine.fights and mine.fights[1]
        if oldest and oldest.at and oldest.at > start and #mine.fights >= ns.MAX_FIGHTS then pace.fightUnknown = true end
    end
    pace.fightSeconds = fight
    pace.fightShare = ns.Pct(fight, pace.seconds)
    -- Time to the next level at this pace.
    local okXP, have, need = pcall(function() return UnitXP("player"), UnitXPMax("player") end)
    have, need = okXP and Number(have), okXP and Number(need)
    if pace.xpHour and have and need and need > have then pace.toLevel = (need - have) / pace.xpHour * 3600 end
    return pace
end

function ns.Duration(seconds)
    seconds = math.floor(seconds or 0)
    if seconds < 60 then return seconds .. "s" end
    local hours, minutes = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60)
    if hours > 0 then return ("%dh %02dm"):format(hours, minutes) end
    return minutes .. "m"
end

-- Plain lines about the pace, for the window and the report.
function ns.PaceLines(pace)
    local lines = {}
    local function Add(text) lines[#lines + 1] = text end
    Add(("Played %s this session: %s experience%s, %d level%s, %d quest%s, %d death%s."):format(ns.Duration(pace.seconds),
        ns.Fmt(pace.xp), pace.xpHour and (" (" .. ns.Fmt(pace.xpHour) .. " an hour)") or "",
        pace.levels, pace.levels == 1 and "" or "s", pace.quests, pace.quests == 1 and "" or "s", pace.deaths, pace.deaths == 1 and "" or "s"))
    if pace.usualXPHour then Add(("Your usual pace in earlier sessions: %s experience an hour."):format(ns.Fmt(pace.usualXPHour))) end
    Add(("Time in fights: %s (%d%%). Flying: %s (%d%%)%s. The rest is travel on foot, questing, looting, eating and drinking."):format(
        ns.Duration(pace.fightSeconds), pace.fightShare, ns.Duration(pace.flying), pace.flyShare,
        pace.flights > 0 and (" over " .. pace.flights .. " flight" .. (pace.flights == 1 and "" or "s")) or ""))
    if pace.toLevel then Add(("Next level in about %s at this pace."):format(ns.Duration(pace.toLevel))) end
    if pace.moneyHour then
        local gold = pace.moneyHour / 10000
        Add(("Money: %s%.1f gold an hour."):format(gold < 0 and "losing " or "", math.abs(gold)))
    end
    return lines
end

-- Findings for the analysis (area "Pace").
function ns.PaceFindings(Add)
    local pace = ns.Pace()
    if not pace or pace.seconds < 15 * 60 then return end
    if pace.xpHour and pace.usualXPHour and pace.usualXPHour > 0 then
        local change = ns.Pct(pace.xpHour - pace.usualXPHour, pace.usualXPHour)
        if change <= -20 then
            local why = {}
            if pace.deaths > 0 then why[#why + 1] = pace.deaths .. " death" .. (pace.deaths == 1 and "" or "s") .. " (each one costs the run back)" end
            if pace.fightShare < 25 then why[#why + 1] = "only " .. pace.fightShare .. "% of the time in fights" end
            if pace.flyShare >= 20 then why[#why + 1] = pace.flyShare .. "% of the time flying" end
            Add("worth", "Pace", ("Experience an hour down %d%%"):format(-change),
                ("%s an hour this session, against %s usually%s."):format(ns.Fmt(pace.xpHour), ns.Fmt(pace.usualXPHour),
                    #why > 0 and ("; this session had " .. table.concat(why, ", ")) or ""),
                "Take quests that send you to the same area together, hand them in together, and keep pulls to what you can handle without dying.")
        elseif change >= 15 then
            Add("good", "Pace", ("Experience an hour up %d%%"):format(change),
                ("%s an hour this session, against %s usually."):format(ns.Fmt(pace.xpHour), ns.Fmt(pace.usualXPHour)), "Good session.")
        end
    end
    if pace.seconds >= 30 * 60 and pace.fightShare < 20 and pace.xp > 0 and not pace.fightUnknown then
        Add("worth", "Pace", ("Only %d%% of your play time is fighting"):format(pace.fightShare),
            ("In %s you spent %s in fights and %s flying."):format(ns.Duration(pace.seconds), ns.Duration(pace.fightSeconds), ns.Duration(pace.flying)),
            "Time between fights is where leveling slows: grab every quest in an area before setting off, kill what's on the way, and eat or drink only when you need it.")
    end
end
