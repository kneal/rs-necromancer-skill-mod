-- Kill tracking and one-use claims (SPEC 2: every corpse has one use). Pure Lua, no game calls.
-- Positions are Unreal centimetres; distances in config are metres.
local config = require("config")

local M = {}

function M.new() return { byKey = {} } end

-- c = { key, monsterId, powerLevel, x, y, z, time, fromMinion }. Returns true if it is a new usable corpse.
-- Minions and copies never leave a usable corpse, and a victim is recorded only once.
function M.add(state, c)
    if c.fromMinion or not c.monsterId or state.byKey[c.key] then return false end
    state.byKey[c.key] = { key = c.key, monsterId = c.monsterId, powerLevel = c.powerLevel,
        x = c.x, y = c.y, z = c.z, time = c.time, used = nil }
    return true
end

local function distanceM(c, x, y, z)
    local dx, dy, dz = c.x - x, c.y - y, c.z - z
    return math.sqrt(dx * dx + dy * dy + dz * dz) / 100.0
end

-- The nearest unused corpse within reach that died less than corpseFreshSeconds ago.
function M.nearestFresh(state, x, y, z, now)
    local best, bestM = nil, nil
    for _, c in pairs(state.byKey) do
        if not c.used and now - c.time <= config.corpseFreshSeconds then
            local d = distanceM(c, x, y, z)
            if d <= config.claimRadiusM and (not bestM or d < bestM) then best, bestM = c, d end
        end
    end
    if not best then return nil, "no fresh corpse in range" end
    return best, nil
end

function M.claim(state, key, use)
    local c = state.byKey[key]
    if not c then return false, "no such corpse" end
    if c.used then return false, "already used" end
    c.used = use
    return true, nil
end

-- A claimed corpse whose raise never appeared becomes usable again (the refund, 2026-12-27). False if it wasn't claimed.
function M.release(state, key)
    local c = state.byKey[key]
    if not c or not c.used then return false end
    c.used = nil
    return true
end

-- Forget corpses long past use; keep used ones a while so a repeat death report stays ignored.
function M.prune(state, now)
    for key, c in pairs(state.byKey) do
        if now - c.time > config.corpseFreshSeconds * 10 then state.byKey[key] = nil end
    end
end

return M
