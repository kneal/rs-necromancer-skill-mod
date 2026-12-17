-- Necromancy M1: the goblin loop (SPEC 8). Wiring only: game.lua touches Unreal, the other modules decide.
-- Debug commands come from command.txt in this package's folder: "<number> <command> [argument]".
-- A new number runs the command once. Commands: status, raise, harvest, release [slot], triple, dismiss, enemy (test helper).

local config = require("config")
local roster = require("roster")
local rules = require("rules")
local corpses = require("corpses")
local souls = require("souls")
local minions = require("minions")
local game = require("game")
local log, fail, try = game.log, game.fail, game.try

local SAVE_OWNER = "kneal.necromancy"     -- permanent: RSSaves section id
local DEATH_RADIUS_M = 60                 -- deaths are noticed this close to the player
local level = config.m1.level             -- M1: no skill yet (SPEC 8 scope note)

-- ---------------------------------------------------------------- session state (reset per world)
local now = 0                -- seconds since load, counted by ticks
local worldKey = nil
local guid = nil             -- character whose souls are loaded
local soulState, revision = nil, 0
local corpseState = corpses.new()
local corpseActors = {}      -- corpse key -> actor, for removal
local registry = minions.new()
local actors = {}            -- minion handle -> actor
local queue = {}             -- summons waiting to run, one at a time (one follower slot)
local active = nil           -- the summon in progress

local function say(msg) log(msg) end

local function save()
    if not (guid and soulState) then return end
    local status, newRevision = game.saveWrite(guid, SAVE_OWNER, revision, souls.SCHEMA, souls.encode(soulState))
    if status == "ok" then
        revision = newRevision
    else
        fail("save", "RSSaves write returned " .. tostring(status) .. "; your souls are kept for the next try")
    end
end

local function loadSouls()
    local g = game.characterGuid()
    if not g then return false end
    local status, rev, payload = game.saveRead(g, SAVE_OWNER)
    if status == "missing" then
        soulState, revision = souls.new(), 0
    elseif status == "ok" then
        local state, err = souls.decode(payload)
        if not state then
            -- Never overwrite data we can't read (SPEC 5 rule 3 spirit): stay read-only this session.
            fail("load souls", err .. "; souls are disabled until this is fixed")
            guid = nil
            return true
        end
        soulState, revision = state, rev
    else
        fail("load souls", "RSSaves read returned " .. tostring(status))
        return false
    end
    guid = g
    say(string.format("souls loaded for %s: %d soul(s), revision %d", g, souls.count(soulState), revision))
    return true
end

local function dismiss(handle, reason)
    local m = minions.remove(registry, handle)
    local actor = actors[handle]
    actors[handle] = nil
    if actor then game.destroy(actor) end
    if m then say(string.format("dismissed %s %s: %s", m.kind, m.monsterId, reason)) end
end

local function dismissAll(reason)
    for _, m in ipairs({ table.unpack(minions.all(registry)) }) do dismiss(m.handle, reason) end
end

local function resetWorld()
    corpseState, corpseActors = corpses.new(), {}
    registry, actors, queue, active = minions.new(), {}, {}, nil
    guid, soulState, revision = nil, nil, 0
    game.forgetDeaths()
end

-- ---------------------------------------------------------------- summons
-- A summon is { row, kind, seconds, parent, onDone(handle) , onFail(reason) }. They run one at a time.
local function enqueue(s) table.insert(queue, s) end

local function runSummons()
    if active then
        local actor = game.takeSummoned(active.comp)
        if actor then
            local handle = game.keyOf(actor)
            actors[handle] = actor
            minions.add(registry, { handle = handle, kind = active.kind, monsterId = active.row.id,
                expiresAt = now + active.seconds, parent = active.parent })
            say(string.format("summoned %s %s for %d s (friendly=%s)", active.kind, active.row.id, active.seconds,
                tostring(game.attitudeToPlayer(actor) == "0")))
            if active.onDone then active.onDone(handle) end
            active = nil
        elseif now - active.started > config.summonTimeoutSeconds then
            local s = active
            active = nil
            if s.onFail then s.onFail("the monster did not appear") end
        end
        return
    end
    local s = table.remove(queue, 1)
    if not s then return end
    local comp, err = game.startSummon(s.row)
    if not comp then
        if s.onFail then s.onFail(err) end
        return
    end
    s.comp, s.started = comp, now
    active = s
end

-- ---------------------------------------------------------------- commands
local commands = {}

function commands.status()
    say(string.format("status: level %d (M1), %d/%d soul(s): [%s], %d minion(s), cap %d, host=%s",
        level, soulState and souls.count(soulState) or 0, rules.soulSlots(level),
        soulState and table.concat(soulState.souls, ", ") or "not loaded", minions.count(registry),
        rules.minionCap(level), tostring(game.isHost())))
    for _, m in ipairs(minions.all(registry)) do
        say(string.format("  %s %s: %d s left, %s m away, friendly=%s", m.kind, m.monsterId,
            math.max(0, math.floor(m.expiresAt - now)), tostring(math.floor(game.distanceToPlayer(actors[m.handle]) or -1)),
            tostring(game.attitudeToPlayer(actors[m.handle]) == "0")))
    end
    local p = game.playerPosition()
    local c = p and corpses.nearestFresh(corpseState, p.X, p.Y, p.Z, now)
    say("  nearest fresh corpse: " .. (c and c.monsterId or "none in range"))
end

local function nearestCorpse()
    local p = game.playerPosition()
    if not p then return nil, "no player" end
    return corpses.nearestFresh(corpseState, p.X, p.Y, p.Z, now)
end

function commands.harvest()
    if not soulState then return say("harvest: your souls aren't loaded yet") end
    local c, why = nearestCorpse()
    if not c then return say("harvest: " .. why) end
    local ok, err = corpses.claim(corpseState, c.key, "harvest")
    if not ok then return say("harvest: " .. err) end
    local bound, reason = souls.harvest(soulState, c.monsterId, rules.soulSlots(level))
    local removed = game.removeCorpse(corpseActors[c.key])
    corpseActors[c.key] = nil
    save()
    say(string.format("harvested %s: %s, corpse removed=%s", c.monsterId,
        bound and ("bound into soul slot " .. souls.count(soulState)) or reason, tostring(removed)))
end

function commands.raise()
    local c, why = nearestCorpse()
    if not c then return say("raise: " .. why) end
    local can, capWhy = minions.canSummon(registry, rules.minionCap(level))
    if not can then return say("raise: " .. capWhy) end
    local row = roster.byId(c.monsterId)
    corpses.claim(corpseState, c.key, "raise")   -- claimed now so it can't be used twice while summoning
    enqueue({ row = row, kind = "raised", seconds = rules.raiseSeconds(row),
        onDone = function() game.removeCorpse(corpseActors[c.key]); corpseActors[c.key] = nil end,
        onFail = function(reason) c.used = nil; say("raise failed, the corpse is still usable: " .. reason) end })
end

function commands.release(arg)
    if not soulState then return say("release: your souls aren't loaded yet") end
    local slot = tonumber(arg) or 1
    local can, capWhy = minions.canSummon(registry, rules.minionCap(level))
    if not can then return say("release: " .. capWhy) end
    local token, monsterId = souls.reserve(soulState, slot)
    if not token then return say("release: " .. monsterId) end
    local row = roster.byId(monsterId)
    if not (row and row.enabled) then
        souls.cancel(soulState, token)
        return say("release: " .. monsterId .. " can't be summoned in this version; the soul is kept")
    end
    enqueue({ row = row, kind = "released", seconds = rules.releaseSeconds(row),
        onDone = function() souls.commit(soulState, token); save() end,                         -- SPEC 5 rule 5
        onFail = function(reason) souls.cancel(soulState, token); say("release failed, you keep the soul: " .. reason) end })
end

function commands.triple()
    local target, why = minions.tripleTarget(registry)
    if not target then return say("triple: " .. why) end
    local row = roster.byId(target.monsterId)
    for i = 1, config.copies do
        enqueue({ row = row, kind = "copy", seconds = rules.triplicateSeconds(level), parent = target.handle,
            onFail = function(reason) say("copy " .. i .. " failed: " .. reason) end })
    end
end

function commands.dismiss() dismissAll("dismissed") end

-- M1 test helper: a hostile goblin 12 m ahead, to kill or to fight.
function commands.enemy()
    local actor, err = game.spawnHostile(roster.byId("goblin_warrior"), 12)
    say(actor and "a hostile goblin_warrior appeared 12 m ahead" or ("enemy: " .. err))
end

local function run(name, arg)
    local cmd = commands[name]
    if not cmd then return say("unknown command '" .. tostring(name) .. "'") end
    if not game.isHost() then return say(name .. ": only the host can do this") end
    say(string.format("--- %s %s", name, arg or ""))
    try(name, function() cmd(arg) end)
end

-- ---------------------------------------------------------------- command file
local function commandFile()
    local ctx = RuneSchemaUE4SS and RuneSchemaUE4SS.Current
    return ctx and ctx.Root and (tostring(ctx.Root) .. "/command.txt") or nil
end

local lastStamp = nil
local function readCommand()
    local path = commandFile()
    local f = path and io.open(path, "r")
    if not f then return nil end
    local text = f:read("*a") or ""
    f:close()
    return text:match("^%s*(%d+)%s+([%w%-]+)%s*(%S*)")
end

-- ---------------------------------------------------------------- tick
local ticks = 0

local function onDeaths()
    for _, d in ipairs(game.scanDeaths(DEATH_RADIUS_M)) do
        local mine = minions.get(registry, d.key)
        if mine then
            minions.remove(registry, d.key)
            actors[d.key] = nil
            say(string.format("your %s %s died", mine.kind, mine.monsterId))
        end
        local row = roster.byClass(d.class)
        local added = corpses.add(corpseState, { key = d.key, monsterId = row and row.enabled and row.id or nil,
            powerLevel = d.powerLevel, x = d.x, y = d.y, z = d.z, time = now, fromMinion = mine ~= nil })
        if added then
            corpseActors[d.key] = d.actor
            say("a " .. row.id .. " died nearby: its corpse can be raised or harvested")
        end
    end
end

local function tick()
    now = now + config.tickMs / 1000

    local stamp, name, arg = readCommand()
    if lastStamp == nil then
        lastStamp = stamp or "0"              -- a command left over from last session never runs
    elseif stamp and stamp ~= lastStamp then
        lastStamp = stamp
        run(name, arg ~= "" and arg or nil)
    end

    local key = game.worldKey()
    if key ~= worldKey then
        if worldKey then dismissAll("you left the world") end   -- SPEC 5 rule 6
        resetWorld()
        worldKey = key
        if key then say("entered a world") end
    end
    if not worldKey then return end
    if not guid and game.isHost() then loadSouls() end

    ticks = ticks + 1
    if ticks % 2 == 0 then onDeaths() end
    runSummons()
    for _, d in ipairs(minions.due(registry, now, function(h) return game.distanceToPlayer(actors[h]) end)) do
        dismiss(d.handle, d.reason)
    end
    for _, m in ipairs({ table.unpack(minions.all(registry)) }) do
        if not game.exists(actors[m.handle]) then
            minions.remove(registry, m.handle)
            actors[m.handle] = nil
            say(string.format("your %s %s is gone", m.kind, m.monsterId))
        end
    end
    if minions.count(registry) > 0 and game.isDead(game.playerPawn()) then
        dismissAll("you died")                                  -- SPEC 5 rule 6
    end
    if ticks % 240 == 0 then corpses.prune(corpseState, now) end
end

say("loaded (M1 goblin loop; commands: status, raise, harvest, release [slot], triple, dismiss, enemy)")
LoopAsync(config.tickMs, function()
    ExecuteInGameThread(function()
        local ok, err = pcall(tick)
        if not ok then fail("tick", err) end
    end)
    return false
end)
