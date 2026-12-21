-- Living minions: timers, leash, cap and copies (SPEC 2, 3, 5). Pure Lua, no game calls.
-- A minion is { handle, kind = "raised" | "summoned" | "copy", monsterId, expiresAt, parent }.
local config = require("config")

local M = {}

function M.new() return { list = {} } end

function M.add(reg, minion) table.insert(reg.list, minion) end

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

-- The minion Scout, Last Rites and Rupture act on: your newest that isn't a copy (SPEC 2).
function M.newest(reg)
    for i = #reg.list, 1, -1 do
        if reg.list[i].kind ~= "copy" then return reg.list[i], nil end
    end
    return nil, "no minion to send"
end

-- Minions to dismiss now, as a list of { handle, reason }. distanceM(handle) gives metres to the owner.
function M.due(reg, now, distanceM)
    local out = {}
    for _, m in ipairs(reg.list) do
        if now >= m.expiresAt then
            table.insert(out, { handle = m.handle, reason = "time is up" })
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
