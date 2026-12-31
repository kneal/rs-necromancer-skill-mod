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


function M.noRoom(monsterName) return monsterName .. " couldn't appear here. Try a more open spot" end
-- Shown when Second Chance's minion never appears and its runes come back (2026-12-27, Neal: say why items arrive).
-- selftest rites only.
function M.watchBlessing() return "Watch your hatchling: Last Rites in 3 seconds" end
function M.skullKept(monsterName) return monsterName .. " couldn't appear here. You keep its skull" end
function M.raiseRefunded(monsterName) return monsterName .. " couldn't rise here. Your runes were given back" end

-- The Skills panel puts the percent in front of it. Same words as MinorPerks in skills/10-necromancy.jsonc (tested).
function M.levelBonus() return "Longer lasting minions" end

function M.noMinionToCopy() return "You have no minion to copy" end
function M.noCorpse() return "There's no fresh corpse nearby" end
-- A spell that couldn't act gave its runes back: its own warning, then the refund (or the refund alone).
function M.runesBack(text) return (text and (text .. ". ") or "") .. "Your runes were given back" end
function M.cantReach() return "Your minion can't get there" end
function M.hordeAlreadyOut() return "Your horde is already out" end

return M
