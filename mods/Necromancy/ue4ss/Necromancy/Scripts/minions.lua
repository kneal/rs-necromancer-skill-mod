-- Living minions: timers, leash, cap and copies (SPEC 2, 3, 5). Pure Lua, no game calls.
-- A minion is { handle, kind = "raised" | "summoned" | "copy", monsterId, startedAt, seconds, expiresAt, parent, blessedUntil }.
local config = require("config")

local M = {}

M.TIME_UP = "time is up"

function M.new() return { list = {} } end

-- A copy remembers what kind it was copied from, for when the original is gone.
function M.add(reg, minion)
    local parent = minion.parent and M.get(reg, minion.parent)
    if parent then minion.parentKind = parent.kind end
    table.insert(reg.list, minion)
end

function M.get(reg, handle)
    for _, m in ipairs(reg.list) do
        if m.handle == handle then return m end
    end
    return nil
end

function M.remove(reg, handle)
    for i, m in ipairs(reg.list) do
        if m.handle == handle then table.remove(reg.list, i) return m end
    end
    return nil
end

function M.count(reg) return #reg.list end

function M.all(reg) return reg.list end

-- Copies don't count against the cap (SPEC 3).
function M.canSummon(reg, cap)
    local n = 0
    for _, m in ipairs(reg.list) do
        if m.kind ~= "copy" then n = n + 1 end
    end
    if n >= cap then return false, ("minion limit reached (%d)"):format(cap) end
    return true, nil
end

-- The minion Triplicate copies: your newest real minion (Neal, 2026-12-17). One set of copies at a
-- time (SPEC 3: 4 + 2).
function M.tripleTarget(reg)
    local target = nil
    for _, m in ipairs(reg.list) do
        if m.kind == "copy" then return nil, "already tripled" end
        target = m
    end
    if not target then return nil, "no minion to copy" end
    return target, nil
end

-- Scout (SPEC 2): asks every minion, copies too, to go; returns those that `order(handle)` says can.
function M.sendAll(reg, order)
    local sent = {}
    for _, m in ipairs(reg.list) do
        if order(m.handle) then table.insert(sent, m) end
    end
    return sent
end

-- The minion Last Rites and Rupture act on: your newest that isn't a copy (SPEC 2).
function M.newest(reg)
    for i = #reg.list, 1, -1 do
        if reg.list[i].kind ~= "copy" then return reg.list[i], nil end
    end
    return nil, "no minion out"
end

-- Soul Rupture (SPEC 2): your newest minion, its own copies, and copies whose original has died, as
-- { handle, monsterId, share of full damage }.
local function shareOf(kind) return kind == "raised" and config.ruptureRaisedFactor or 1 end
function M.ruptureGroup(reg)
    local out = {}
    local target, why = M.newest(reg)
    if target then table.insert(out, { handle = target.handle, monsterId = target.monsterId, share = shareOf(target.kind) }) end
    for _, m in ipairs(reg.list) do
        if m.kind == "copy" and ((target and m.parent == target.handle) or not M.get(reg, m.parent)) then
            table.insert(out, { handle = m.handle, monsterId = m.monsterId, share = shareOf(m.parentKind) * config.copyFactor })
        end
    end
    if #out == 0 then return nil, why end
    return out
end

-- Adds up overlapping blasts, each { damage, targets = { key, ... } }, into { key, damage } per monster. Your own
-- minions are never in the result (SPEC 5 rule 1).
function M.blastHits(reg, blasts)
    local out, byKey = {}, {}
    for _, b in ipairs(blasts) do
        for _, key in ipairs(b.targets) do
            if byKey[key] then byKey[key].damage = byKey[key].damage + b.damage
            elseif not M.get(reg, key) then
                byKey[key] = { key = key, damage = b.damage }
                table.insert(out, byKey[key])
            end
        end
    end
    return out
end

-- Last Rites (SPEC 2).
function M.bless(reg, handle, now)
    local m = M.get(reg, handle)
    if m then m.blessedUntil = now + config.blessSeconds end
end

-- A minion made a kill. Returns the seconds Last Rites added and the handle that got them (0 = already at its
-- longest), or nil if no blessing applies. A copy's kill counts for its original; a copy's own time never grows.
function M.killed(reg, handle, now)
    local m = M.get(reg, handle)
    if m and m.kind == "copy" then m = M.get(reg, m.parent) end
    if not (m and m.blessedUntil and now <= m.blessedUntil) then return nil end
    local latest = m.startedAt + m.seconds * config.blessMaxFactor
    local added = math.max(0, math.min(config.blessKillSeconds, latest - m.expiresAt))
    m.expiresAt = m.expiresAt + added
    if added > 0 then m.flashUntil = now + config.countdownFlashSeconds end
    return added, m.handle
end

-- What the countdown icons show, one per minion, oldest first: { left = whole seconds, percent = 0 to 1, flash }.
function M.countdowns(reg, now)
    local out = {}
    for _, m in ipairs(reg.list) do
        local left = math.max(0, m.expiresAt - now)
        table.insert(out, { left = math.ceil(left), percent = math.min(1, left / m.seconds),
            flash = m.flashUntil ~= nil and now <= m.flashUntil })
    end
    return out
end

-- Minions to dismiss now, as a list of { handle, reason }. distanceM(handle) gives metres to the owner.
function M.due(reg, now, distanceM)
    local out = {}
    for _, m in ipairs(reg.list) do
        if now >= m.expiresAt then
            table.insert(out, { handle = m.handle, reason = M.TIME_UP })
        else
            local d = distanceM(m.handle)
            if d and d > config.leashM then
                table.insert(out, { handle = m.handle, reason = "too far from you" })
            end
        end
    end
    return out
end

return M
