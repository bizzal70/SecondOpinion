local addonName, ns = ...

-- The last 30 days, one small dated entry per day played, kept in this
-- character's own file (ns.Char().days, oldest first). Fights add to the
-- day as they end; the snapshot (level, talents, gear) and the day's top
-- findings are filled in when the report is refreshed. The report and the
-- window read them for trends: is damage going up, idle going down, are
-- the deaths always the same kind.

ns.HISTORY_DAYS = 30

local function Today() return date("%Y-%m-%d") end

local function Cutoff()
    local now = time and time() or 0
    local cutoff = date("%Y-%m-%d", math.max(86400, now - ns.HISTORY_DAYS * 86400))
    return type(cutoff) == "string" and cutoff or ""
end

function ns.Days()
    local char = ns.Char()
    char.days = type(char.days) == "table" and char.days or {}
    -- An entry from an older version (or a hand-edited file) can't break
    -- the report: missing numbers count as 0, and non-tables go.
    for i = #char.days, 1, -1 do
        local d = char.days[i]
        if type(d) ~= "table" or type(d.date) ~= "string" then
            table.remove(char.days, i)
        else
            for _, key in ipairs({ "fights", "seconds", "idle", "damage", "damageTime", "deaths" }) do
                if type(d[key]) ~= "number" then d[key] = 0 end
            end
            if type(d.killers) ~= "table" then d.killers = {} end
        end
    end
    local cutoff = Cutoff()
    while char.days[1] and (char.days[1].date or "") < cutoff do table.remove(char.days, 1) end
    return char.days
end

function ns.Day()
    local days = ns.Days()
    local today = Today()
    local day = days[#days]
    if not day or day.date ~= today then
        day = { date = today, fights = 0, seconds = 0, idle = 0, damage = 0, damageTime = 0, deaths = 0, killers = {} }
        days[#days + 1] = day
    end
    return day
end

local function Killer(f)
    local recap = f.recap
    local last = recap and recap[#recap]
    local name = last and last.from
    if type(name) == "string" and name ~= "" then return name end
    local enemy = f.enemies and f.enemies[1]
    return type(enemy) == "string" and enemy:gsub("%s*%(.*$", "") or "unknown"
end

-- A fight that just ended (with its meter read).
function ns.AddToDay(f)
    local day = ns.Day()
    day.fights = day.fights + 1
    -- The same numbers as the advice (ns.FightNumbers): tiny fights and
    -- fights with nothing cast don't count toward idle or damage.
    local n = ns.FightNumbers and ns.FightNumbers(f) or { time = f.duration or 0, idle = f.idle or 0 }
    if not n.tiny then
        day.seconds = day.seconds + n.time
        day.idle = day.idle + n.idle
        if n.dps then
            day.damage = day.damage + n.damage
            day.damageTime = day.damageTime + n.damageTime
        end
    end
    if f.died then
        day.deaths = day.deaths + 1
        local who = Killer(f)
        day.killers[who] = (day.killers[who] or 0) + 1
    end
    local level = tonumber(f.level)
    if level then
        day.levelFrom = day.levelFrom or level
        day.levelTo = level
    end
end

-- The character as it is, and the day's top findings (from a refresh).
function ns.NoteDay(snap, a)
    local day = ns.Day()
    if type(snap) == "table" then
        if snap.level then
            day.levelFrom = day.levelFrom or snap.level
            day.levelTo = snap.level
        end
        if type(snap.trees) == "table" then
            local parts = {}
            for tree, points in pairs(snap.trees) do
                if points > 0 then parts[#parts + 1] = tree .. " " .. points end
            end
            table.sort(parts)
            day.talents = table.concat(parts, ", ")
            if ns.NoteTalents then pcall(ns.NoteTalents, day.talents) end
        end
        if type(snap.gear) == "table" then
            local empty, levels, n = 0, 0, 0
            for _, piece in ipairs(snap.gear) do
                if piece.empty then
                    -- Only slots worth filling at this level, as the advice counts them.
                    if not (ns.SKIP_EMPTY or {})[piece.slot] and (snap.level or 0) >= ((ns.LATER_SLOTS or {})[piece.slot] or 0) then
                        empty = empty + 1
                    end
                elseif tonumber(piece.level) then levels = levels + piece.level; n = n + 1 end
            end
            day.emptySlots = empty
            day.itemLevel = n > 0 and math.floor(levels / n * 10 + 0.5) / 10 or nil
        end
    end
    if type(a) == "table" and type(a.findings) == "table" then
        local top = {}
        for _, f in ipairs(a.findings) do
            if f.level == "fix" and #top < 3 then top[#top + 1] = f.title end
        end
        day.fixFirst = top
    end
end

local function Pct(part, whole) return whole > 0 and math.floor(part / whole * 100 + 0.5) or 0 end

function ns.DayDPS(day)
    return day.damageTime > 0 and day.damage / day.damageTime or nil
end

-- One plain line per day, newest first.
function ns.HistoryLines(limit)
    local days, lines = ns.Days(), {}
    for index = #days, math.max(1, #days - (limit or ns.HISTORY_DAYS) + 1), -1 do
        local d = days[index]
        local parts = {}
        if d.levelFrom and d.levelTo and d.levelTo ~= d.levelFrom then
            parts[#parts + 1] = ("level %d to %d"):format(d.levelFrom, d.levelTo)
        elseif d.levelTo then
            parts[#parts + 1] = "level " .. d.levelTo
        end
        parts[#parts + 1] = ("%d fight%s, %s fighting"):format(d.fights, d.fights == 1 and "" or "s", ns.Duration and ns.Duration(d.seconds) or (math.floor(d.seconds) .. "s"))
        if d.fights > 0 then parts[#parts + 1] = "idle " .. Pct(d.idle, d.seconds) .. "%" end
        local dps = ns.DayDPS(d)
        if dps then parts[#parts + 1] = ("%d damage per second"):format(math.floor(dps + 0.5)) end
        if d.deaths > 0 then
            local who = {}
            for name, n in pairs(d.killers or {}) do who[#who + 1] = name .. (n > 1 and (" x" .. n) or "") end
            table.sort(who)
            parts[#parts + 1] = ("%d death%s (%s)"):format(d.deaths, d.deaths == 1 and "" or "s", table.concat(who, ", "))
        else
            parts[#parts + 1] = "no deaths"
        end
        if d.talents and d.talents ~= "" then parts[#parts + 1] = "talents " .. d.talents end
        if d.itemLevel then parts[#parts + 1] = "gear item level " .. d.itemLevel end
        if d.emptySlots and d.emptySlots > 0 then parts[#parts + 1] = d.emptySlots .. " empty gear slots" end
        if d.fixFirst and #d.fixFirst > 0 then parts[#parts + 1] = "addon's fix-first: " .. table.concat(d.fixFirst, "; ") end
        lines[#lines + 1] = "- " .. d.date .. ": " .. table.concat(parts, ", ")
    end
    return lines
end

-- The change over the days kept: the first days against the last ones.
-- Returns nil until there are 3 days with fights.
function ns.Trend()
    local played = {}
    for _, d in ipairs(ns.Days()) do if d.fights >= 3 then played[#played + 1] = d end end
    if #played < 3 then return nil end
    local half = math.max(1, math.floor(#played / 2))
    local function Sum(from, to)
        local s = { seconds = 0, idle = 0, damage = 0, damageTime = 0, deaths = 0, fights = 0 }
        for i = from, to do
            local d = played[i]
            for key in pairs(s) do s[key] = s[key] + (d[key] or 0) end
        end
        return s
    end
    local before, after = Sum(1, half), Sum(#played - half + 1, #played)
    local t = { days = #played, from = played[1].date, to = played[#played].date }
    t.idleBefore, t.idleAfter = Pct(before.idle, before.seconds), Pct(after.idle, after.seconds)
    t.dpsBefore = before.damageTime > 0 and before.damage / before.damageTime or nil
    t.dpsAfter = after.damageTime > 0 and after.damage / after.damageTime or nil
    t.deathsBefore = before.fights > 0 and before.deaths / before.fights * 10 or 0
    t.deathsAfter = after.fights > 0 and after.deaths / after.fights * 10 or 0
    -- The killer that keeps coming back.
    local killers = {}
    for _, d in ipairs(played) do
        for name, n in pairs(d.killers or {}) do killers[name] = (killers[name] or 0) + n end
    end
    for name, n in pairs(killers) do
        if n >= 3 and (not t.killerCount or n > t.killerCount) then t.killer, t.killerCount = name, n end
    end
    return t
end

-- Plain sentences about the trend, for the window and the report.
function ns.TrendLines()
    local t = ns.Trend()
    if not t then return {} end
    local lines = {}
    if t.dpsBefore and t.dpsAfter and t.dpsBefore > 0 then
        local change = math.floor((t.dpsAfter - t.dpsBefore) / t.dpsBefore * 100 + 0.5)
        lines[#lines + 1] = ("Damage per second: %d then, %d lately (%s%d%%)."):format(
            math.floor(t.dpsBefore + 0.5), math.floor(t.dpsAfter + 0.5), change >= 0 and "+" or "", change)
    end
    lines[#lines + 1] = ("Idle: %d%% then, %d%% lately."):format(t.idleBefore, t.idleAfter)
    lines[#lines + 1] = ("Deaths per 10 fights: %.1f then, %.1f lately."):format(t.deathsBefore, t.deathsAfter)
    if t.killer then lines[#lines + 1] = ("%s killed you %d times in these days."):format(t.killer, t.killerCount) end
    return lines, t
end
