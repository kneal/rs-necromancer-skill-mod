-- Lifetimes and caps (SPEC 3 and 4). Pure Lua, no game calls.
local config = require("config")

local M = {}

function M.summonSeconds(row)
    if row.seconds then return row.seconds end
    return config.summonSeconds[row.powerLevel] or config.summonSeconds[#config.summonSeconds]
end

function M.raiseSeconds(row)
    return math.floor(M.summonSeconds(row) * config.raiseFactor)
end

-- A minion's time with the level bonus. Not for copies.
function M.withLevel(seconds, level) return seconds * (1 + config.longerPerLevel * (level - 1)) end

-- Soul Recovery: does a minion whose time ran out leave a wisp? roll is 0 <= r < 1.
function M.recoversWisp(kind, level, roll) return kind == "summoned" and roll < config.recoveryPerLevel * level end

function M.triplicateSeconds(level)
    local share = math.max(0, math.min(1, (level - 45) / (99 - 45)))
    return config.triplicateSecondsAt45 + share * (config.triplicateSecondsAt99 - config.triplicateSecondsAt45)
end

-- How many of the listed thresholds `level` has reached.
local function reached(thresholds, level)
    local n = 0
    for _, at in ipairs(thresholds) do
        if level >= at then n = n + 1 end
    end
    return n
end

function M.maxPowerLevel(level) return reached(config.powerLevelLevels, level) end

-- The Necromancy level that unlocks a power level, or nil if none does.
function M.levelForPower(powerLevel) return config.powerLevelLevels[powerLevel] end

-- A soulbearer recipe is granted once you've picked up its family skull and your level allows its power (Neal,
-- 2026-12-28; the game's own "ALL ITEMS[ Adamant Bolt ] AND SKILL LEVEL 35[ Ranged ]" pattern).
function M.recipeReady(level, powerLevel, pickedUpSkull, alreadyUnlocked)
    return not alreadyUnlocked and pickedUpSkull == true and level >= M.levelForPower(powerLevel)
end

-- The Skillcape's recipe is granted at the skillcape level, like the game's own skillcape perks.
function M.skillcapeReady(level, alreadyUnlocked)
    return not alreadyUnlocked and level >= config.skillcape.level
end

-- The badge on a minion's countdown icon: a copy's mark, else its fighting style's (nil for beasts and large ones).
function M.countdownBadge(role, kind)
    if kind == "copy" then return config.countdownBadges.copy end
    return config.countdownBadges[role]
end

-- Undying Bond: how much a minion with `maxHealth` heals when one of yours makes a kill (0 below its level).
function M.undyingBondHeal(level, maxHealth)
    if level < config.undyingBond.level or type(maxHealth) ~= "number" or maxHealth <= 0 then return 0 end
    return maxHealth * config.undyingBond.healShare
end

-- The trimmed cape (P29 step 2), the game's rule (USkillPerkComponent, read from its code): two or more skills at
-- their max level. skills: { { level, max, mine = true for Necromancy } }; unreadable ones don't count.
function M.trimmedCapeReady(skills, alreadyUnlocked)
    if alreadyUnlocked then return false end
    local maxed, mineMaxed = 0, false
    for _, s in ipairs(skills) do
        if type(s.level) == "number" and type(s.max) == "number" and s.max > 0 and s.level >= s.max then
            maxed = maxed + 1
            if s.mine then mineMaxed = true end
        end
    end
    return mineMaxed and maxed >= 2
end

-- Is a Necromancy cape among the worn item paths? nil (the loadout couldn't be read) counts as no.
function M.wearsSkillcape(wornPaths)
    if type(wornPaths) ~= "table" then return false end
    for _, worn in pairs(wornPaths) do
        for _, cape in ipairs(config.skillcape.items) do
            if worn == cape then return true end
        end
    end
    return false
end

-- A minion's time with the cape's bonus, when worn. Not for copies.
function M.withCape(seconds, wearing) return wearing and seconds * (1 + config.skillcape.longer) or seconds end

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

-- Soul Rupture: what one exploding minion does to each monster in reach. `share` comes from minions.ruptureGroup.
function M.ruptureDamage(powerLevel, share) return config.ruptureDamagePerPowerLevel * powerLevel * share end

function M.minionCap(level) return reached(config.minionCapLevels, level) end

-- M3 P9: what a monster will drop, rolled once when it is first seen (rolls are 0 <= r < 1).
-- Returns item paths keyed by kind ("ember", "skull"). A row may override the chances.
-- `factor` scales both (a runt drops at half).
-- What a kill drops (SPEC 4): a wisp of its region if it was hostile, and its family's skull. kill = { powerLevel,
-- hostile, family (roster family or nil), factor (share of the skull chance) }. Rolls are 0-1. Returns
-- { wisp = region number, skull = item path }, either missing.
function M.rollSoulDrops(kill, wispRoll, skullRoll)
    local out = {}
    if not kill.hostile then return out end
    if wispRoll < config.wispDropChance then out.wisp = M.soulRegion(kill.powerLevel) end
    local family = kill.family
    if family and (family.alwaysSkull or skullRoll < config.skullDropChance * (kill.factor or 1)) then
        out.skull = family.skull
    end
    return out
end

-- Wisps a soulbearer recipe takes for a monster of this power level (SPEC 4 recipe table), by its region.
function M.wispCost(powerLevel) return config.wispCost[M.soulRegion(powerLevel)] end
-- A roster row's recipe wisps: its tier's, times eliteWispFactor for an elite.
function M.recipeWisps(row) return M.wispCost(row.powerLevel) * (row.elite and config.eliteWispFactor or 1) end

-- Health to return to a minion that lost `lost` when `strayed` of it came from another minion's swing (SPEC 5 rule 1).
function M.giveBack(lost, strayed) return math.max(0, math.min(lost, strayed)) end

-- Whether Soul Rupture may hit a creature: hostile to you (attitude "2"), or not a friend and it fought one of your
-- minions within the last few seconds. A peaceful animal nobody is fighting is left alone (SPEC 4).
function M.isFoe(attitude, lastFoughtAt, now)
    if attitude == "2" then return true end
    return attitude ~= "0" and lastFoughtAt ~= nil and now - lastFoughtAt <= config.foeMemorySeconds
end

-- Whether minions should leave a creature alone (SPEC 4, Neal 2026-12-21): it was neutral to you when first seen, and
-- hasn't attacked you or a minion in the last provokedSeconds. A hit turns an animal hostile, so "first seen" counts.
function M.leaveAlone(seenPeaceful, attackedUsAt, now)
    if not seenPeaceful then return false end
    return attackedUsAt == nil or now - attackedUsAt > config.provokedSeconds
end

-- Whether a minion called off a peaceful animal may think again: back within brainWakeM of you, after
-- brainPauseSeconds at most, or when its distance can't be read.
function M.wakeBrain(stoppedAt, now, metresToYou)
    return metresToYou == nil or metresToYou <= config.brainWakeM or now - stoppedAt >= config.brainPauseSeconds
end

-- P22 Crowd: frame times (seconds) sampled over a while -> average frames per second and the longest frame.
function M.frameStats(deltas)
    if #deltas == 0 then return nil, nil end
    local sum, worst = 0, 0
    for _, d in ipairs(deltas) do sum, worst = sum + d, math.max(worst, d) end
    return #deltas / sum, worst
end

-- P22 Crowd: a minion far from you that isn't moving has frozen (beside you it is only idle).
function M.crowdStuck(speedCmS, metres)
    return metres > config.crowdStuckM and speedCmS < config.crowdStillSpeed
end

-- A stuck minion (crowdStuck, no target) is ordered back to you once it has stood stuck unstickAfterSeconds, and
-- again every unstickEverySeconds while it stays stuck (P22: blocked minions go idle and never follow again).
function M.shouldNudge(stuckSince, lastNudge, now)
    if not stuckSince or now - stuckSince < config.unstickAfterSeconds then return false end
    return lastNudge == nil or now - lastNudge >= config.unstickEverySeconds
end

-- The region a soul belongs to, 1-5, from its monster's power level (SPEC 4: 1-2 Brynmoor, 3-4 Ghornfell,
-- 5 Fellhollow, 6 Dowdun Reach, 7 Umbral Sands). Higher levels count as the top region until they're placed.
local REGION_BY_POWER = { 1, 1, 2, 2, 3, 4, 5 }
function M.soulRegion(powerLevel)
    if not powerLevel or powerLevel < 1 then return 1 end
    return REGION_BY_POWER[math.min(math.floor(powerLevel), #REGION_BY_POWER)]
end

-- Night of the Living Dead (SPEC 2): which roster ids rise, in order. Takes one of each kind in turn, so the mix shows
-- from the first few, and never more of a kind than the mix holds.
function M.hordePicks(mix, limit)
    local left, out = {}, {}
    for i, k in ipairs(mix) do left[i] = k.count end
    local any = true
    while #out < limit and any do
        any = false
        for i, k in ipairs(mix) do
            if #out < limit and left[i] > 0 then
                table.insert(out, k.id); left[i] = left[i] - 1; any = true
            end
        end
    end
    return out
end

return M
