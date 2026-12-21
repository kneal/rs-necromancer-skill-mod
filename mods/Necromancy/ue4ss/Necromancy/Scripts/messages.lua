-- What the player reads on screen. Data only, so wording can change in one place.
local M = {}

-- level = the Necromancy level that unlocks this monster, or nil if none does.
function M.tooStrong(monsterName, level)
    if not level then return monsterName .. " is too strong to summon" end
    return ("%s needs Necromancy level %d"):format(monsterName, level)
end

function M.xpRestored(level) return ("Your Necromancy level %d has been restored"):format(level) end

function M.minionLimit(cap)
    return ("You can only have %d minion%s at your level"):format(cap, cap == 1 and "" or "s")
end

function M.noMinion() return "You have no minion to send" end

function M.noMinionToBless() return "You have no minion to bless" end

function M.noMinionToRupture() return "You have no minion to detonate" end

function M.noMinionInCircle() return "None of your minions are inside the circle" end

function M.nothingInBlast() return "No enemies are close enough to your minions" end

function M.noRoom(monsterName) return monsterName .. " couldn't appear here. Try a more open spot" end

-- The Skills panel puts the percent in front of it. Same words as MinorPerks in skills/10-necromancy.jsonc (tested).
function M.levelBonus() return "Longer lasting minions" end

function M.cantReach() return "Your minion can't get there" end

return M
