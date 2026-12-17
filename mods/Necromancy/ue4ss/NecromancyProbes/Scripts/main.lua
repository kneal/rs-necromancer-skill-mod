-- NecromancyProbes: M0 test harness (docs/probes/01-minions.md). Dev-only; removed before release.
-- THROWAWAY CHARACTER AND WORLD ONLY. Wiring only: every Unreal call is in game.lua.
--
-- Each probe runs from a Ctrl+F key, or from a command file for when UE4SS keys don't fire
-- (they didn't in the DCC spike). See the probe doc for the one-line command.

local game = require("game")
local log, fail, try = game.log, game.fail, game.try

local TICK_MS = 250
local AUTO_STATUS_MS = 5000     -- after entering a world: P2 leftover check and a status line
local AUTO_REFLECT_MS = 15000   -- once per session: log the real signatures we depend on

local actions = {
    keytest = function() log("keytest: this action ran (keys or command file work)") end,
    reflect = game.reflect,
    status = function() game.status("asked") end,
    spawn = game.spawnMarked,       -- P2
    hostile = game.spawnHostile,    -- P3 opponent
    follower = game.nativeFollower, -- P3a
    goblin = game.goblinFollower,   -- P3b (disabled: crashed)
    minion = game.confuseMinion,    -- P3c: spawn a goblin, confuse it 3 s later
    confuse = game.confuseNearest,  -- P3c: confuse the nearest living goblin
    dismiss = game.dismiss,
    three = game.threeToggles,      -- P4a: ToggleFollower three times
    detach = game.threeDetached,    -- P4b: empty the follower slot between summons
    skills = game.skills,           -- P5a: list skills and their XP (read-only)
    xp = game.awardXP,              -- P5b: add 50 XP to Magic
    runes = game.giveRunes,         -- test helper: 100 of each combat rune
    saveread = game.saveRead,       -- P7a: this character's GUID and saved probe section
    savewrite = game.saveWrite,     -- P7b: write count+1 to this character's probe section
    leftovers = game.leftovers,     -- P2 after reload
}

local function run(name, source)
    local action = actions[name]
    if not action then return log("unknown probe command '" .. tostring(name) .. "'") end
    log(string.format("--- %s (%s)", name, source))
    ExecuteInGameThread(function() try(name, action) end)
end

-- ---------------------------------------------------------------- keys
local KEYS = {
    { Key.F3, "status" }, { Key.F5, "reflect" }, { Key.F6, "spawn" },
    { Key.F8, "hostile" }, { Key.F9, "follower" }, { Key.F10, "dismiss" },
}
for _, k in ipairs(KEYS) do
    try("key Ctrl+" .. k[2], function()
        RegisterKeyBind(k[1], { ModifierKey.CONTROL }, function() run(k[2], "key") end)
    end)
end

-- ---------------------------------------------------------------- command file
-- probe-command.txt in this package's folder holds "<number> <command>". A new number runs it once.
local function commandFile()
    local ctx = RuneSchemaUE4SS and RuneSchemaUE4SS.Current
    return ctx and ctx.Root and (tostring(ctx.Root) .. "/probe-command.txt") or nil
end

local lastStamp = nil
local function readCommand()
    local path = commandFile()
    local f = path and io.open(path, "r")
    if not f then return nil end
    local text = f:read("*a") or ""
    f:close()
    return text:match("^%s*(%d+)%s+([%w%-]+)")
end

-- ---------------------------------------------------------------- tick
local worldKey = nil
local reflected = false
local ticks = 0

local function tick()
    local stamp, name = readCommand()
    if lastStamp == nil then
        lastStamp = stamp or "0"   -- a command left over from last session never runs
    elseif stamp and stamp ~= lastStamp then
        lastStamp = stamp
        run(name, "command file")
    end

    local key = game.worldKey()
    if key and key ~= worldKey then
        worldKey = key
        game.forgetWorld()
        log("entered a world: " .. key)
        ExecuteWithDelay(AUTO_STATUS_MS, function()
            ExecuteInGameThread(function()
                try("auto leftovers", game.leftovers)
                try("auto status", function() game.status("world loaded") end)
            end)
        end)
        if not reflected then
            reflected = true
            ExecuteWithDelay(AUTO_REFLECT_MS, function() ExecuteInGameThread(function() try("auto reflect", game.reflect) end) end)
        end
    elseif not key then
        worldKey = nil
    end

    ticks = ticks + 1
    if worldKey and ticks % 2 == 0 then game.deathWatch() end   -- P1, twice a second
    if worldKey then game.castWatch() end                         -- P6, every tick
end

game.hookKills()   -- P1
game.hookCasts()   -- P6

LoopAsync(TICK_MS, function()
    ExecuteInGameThread(function()
        local ok, err = pcall(tick)
        if not ok then fail("tick", err) end
    end)
    return false
end)

log("probe harness loaded. Keys: Ctrl+F3 status, Ctrl+F5 reflect, Ctrl+F6 spawn (P2), "
    .. "Ctrl+F8 hostile goblin, Ctrl+F9 native follower (P3a), Ctrl+F10 dismiss. "
    .. "Command file: " .. tostring(commandFile()))
