-- Lifetimes, slots and caps (SPEC 3 and 4). Pure Lua, no game calls.
local config = require("config")

local M = {}

function M.releaseSeconds(row)
    if row.seconds then return row.seconds end
    return config.releaseSeconds[row.powerLevel] or config.releaseSeconds[#config.releaseSeconds]
end

function M.raiseSeconds(row)
    return math.floor(M.releaseSeconds(row) * config.raiseFactor)
end

function M.triplicateSeconds(level)
    if level >= config.triplicateLongFromLevel then return config.triplicateSecondsLong end
    return config.triplicateSeconds
end

-- How many of the listed thresholds `level` has reached.
local function reached(thresholds, level)
    local n = 0
    for _, at in ipairs(thresholds) do
        if level >= at then n = n + 1 end
    end
    return n
end

function M.soulSlots(level) return reached(config.soulSlotLevels, level) end
function M.maxPowerLevel(level) return reached(config.powerLevelLevels, level) end

-- Second Chance: the chance grows evenly from level 1 to 99.
function M.raiseChance(level)
    local t = (math.max(1, math.min(99, level)) - 1) / 98
    return config.raiseChanceAt1 + (config.raiseChanceAt99 - config.raiseChanceAt1) * t
end

-- `roll` is a number in [0, 1), so the caller owns the randomness and tests can pick it.
function M.raiseSucceeds(level, roll) return roll < M.raiseChance(level) end

function M.xp(action, powerLevel)
    return (config.xpPerPowerLevel[action] or 0) * powerLevel
end
function M.minionCap(level) return reached(config.minionCapLevels, level) end

return M
