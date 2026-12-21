-- Necromancy M2: a real skill (SPEC 8). Wiring only: game.lua touches Unreal, the other modules decide.
-- Second Chance and Clockwork Triplicate are cast from the Spellbook; this file sees the cast and acts.
-- Debug commands come from command.txt in this package's folder: "<number> <command> [argument]".
-- A new number runs the command once. Commands: status, skill, harvest, release [slot], dismiss,
-- and the test tools enemy, xp <amount>, weapon, runes, luck and items. harvest and release stand in for skulls until M3.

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

-- The player's Necromancy level, or nil if the skill isn't registered (probe P15).
local function levelNow()
    local rec = game.necromancy()
    return rec and tonumber(rec.level) or nil
end

-- ---------------------------------------------------------------- session state (reset per world)
local now = 0                -- seconds since load, counted by ticks
local worldKey = nil
local guid = nil             -- character whose souls are loaded
local soulState, revision = nil, 0
local corpseState = corpses.new()
local corpseActors = {}      -- corpse key -> the body, so a body the game has removed is never used
local loggedDespawn = false
local registry = minions.new()
local toRoll = {}                -- monsters waiting for their drop roll: key -> { actor, class, at }
local dropAll = false            -- dropall test command: every monster rolls both drops
local actors = {}            -- minion handle -> actor
local queue = {}             -- summons waiting to run, one at a time (one follower slot)
local active = nil           -- the summon in progress

local function say(msg) log(msg) end

local function giveXP(action, powerLevel)
    local amount = rules.xp(action, powerLevel)
    if amount <= 0 then return end
    local after, err = game.awardXP(amount)
    if after then say(string.format("+%d Necromancy XP (%s), now %d", amount, action, after))
    else fail("XP", err) end
end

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
    toRoll = {}
end

-- ---------------------------------------------------------------- summons
-- A summon is { row, kind, seconds, parent, onDone(handle) , onFail(reason) }. They run one at a time.
local function enqueue(s) table.insert(queue, s) end

-- P12: a new minion is hidden while the appear effect builds, then revealed (Neal: the goblin popped in
-- before the effect). reveals: { actor, at }.
local reveals = {}
local appearDelay = nil          -- appeardelay command override; nil = config.appearRevealSeconds
local strays = {}                -- monsters hidden at birth that weren't ours: un-hide them
local function runReveals()
    for _, obj in ipairs(game.takeBornHidden()) do table.insert(strays, obj) end
    for i = #strays, 1, -1 do
        local key = game.exists(strays[i]) and game.keyOf(strays[i]) or nil
        if not key then table.remove(strays, i)
        elseif minions.get(registry, key) then table.remove(strays, i)        -- ours: its reveal handles it
        elseif not active then game.setHidden(strays[i], false); table.remove(strays, i) end
    end
    for i = #reveals, 1, -1 do
        local r = reveals[i]
        if not game.exists(r.actor) then table.remove(reveals, i)
        elseif game.clock() >= r.at then
            game.setHidden(r.actor, false)
            table.remove(reveals, i)
            say(string.format("appear: revealed %d ms after it was taken; the game un-hid it %d time(s) before that",
                math.floor((game.clock() - r.taken) * 1000), r.unhidden))
        elseif not game.isHidden(r.actor) then      -- the game showed it early: hide it again
            r.unhidden = r.unhidden + 1
            game.setHidden(r.actor, true)
        end
    end
end

-- Takes the active summon's monster if it has appeared. Returns true when it has.
local function takeActive()
    local actor = game.takeSummoned(active.comp)
    if not actor then return false end
    local handle = game.keyOf(actor)
    actors[handle] = actor
    local wasHidden = game.isHidden(actor)
    game.forceHidden(actor)                                              -- P12
    game.appearEffect(actor)
    local clock = game.clock()
    table.insert(reveals, { actor = actor, taken = clock, unhidden = 0,
        at = clock + (appearDelay or config.appearRevealSeconds) })
    local born, stuck = game.births()
    say(string.format("appear: taken %d ms after the summon call; hidden already=%s; spawn watch hits=%d, hidden at birth=%d",
        math.floor((clock - active.clock) * 1000), tostring(wasHidden), born, stuck))
    minions.add(registry, { handle = handle, kind = active.kind, monsterId = active.row.id,
        expiresAt = now + active.seconds, parent = active.parent })
    say(string.format("summoned %s %s for %d s (friendly=%s)", active.kind, active.row.id, active.seconds,
        tostring(game.attitudeToPlayer(actor) == "0")))
    if active.onDone then active.onDone(handle) end
    active = nil
    game.expectSummon(false)
    return true
end

-- While a summon is pending or a minion is waiting for its reveal, look every few ms instead of every
-- tick: at 250 ms the goblin could stand in plain view before we took and hid it (P12, run 3).
local watching = false
local function watchClosely()
    if watching then return end
    watching = true
    LoopAsync(config.summonWatchMs, function()
        if not watching then return true end
        ExecuteInGameThread(function()
            try("summon watch", function()
                if active then takeActive() end
                runReveals()
            end)
            if not active and #reveals == 0 then watching = false end
        end)
        return false
    end)
end

local function runSummons()
    runReveals()
    if active then
        if takeActive() then return
        elseif now - active.started > config.summonTimeoutSeconds then
            local s = active
            active = nil
            game.expectSummon(false)
            if s.onFail then s.onFail("the monster did not appear") end
        end
        return
    end
    local s = table.remove(queue, 1)
    if not s then return end
    game.expectSummon(true)                  -- P12: hide it as it is created
    s.clock = game.clock()
    local comp, err = game.startSummon(s.row)
    if not comp then
        game.expectSummon(false)
        if s.onFail then s.onFail(err) end
        return
    end
    s.comp, s.started = comp, now
    active = s
    takeActive()          -- P12: the follower may already exist; take it now, before it is drawn
    watchClosely()
end

-- ---------------------------------------------------------------- commands
local commands = {}

function commands.status()
    local level = levelNow() or 1
    say(string.format("status: Necromancy %s, raise chance %d%%, up to power level %d, %d stand-in soul(s): [%s], "
        .. "%d minion(s), cap %d, host=%s", tostring(levelNow() or "not found"), math.floor(rules.raiseChance(level) * 100),
        rules.maxPowerLevel(level), soulState and souls.count(soulState) or 0,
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

-- The nearest usable corpse. A body the game has already removed is marked used and skipped.
local function nearestCorpse()
    local p = game.playerPosition()
    if not p then return nil, "no player" end
    while true do
        local c, why = corpses.nearestFresh(corpseState, p.X, p.Y, p.Z, now)
        if not c then return nil, why end
        if game.exists(corpseActors[c.key]) then return c, nil end
        c.used = "gone"
    end
end

function commands.harvest()
    if not soulState then return say("harvest: your souls aren't loaded yet") end
    local c, why = nearestCorpse()
    if not c then return say("harvest: " .. why) end
    local ok, err = corpses.claim(corpseState, c.key, "harvest")
    if not ok then return say("harvest: " .. err) end
    local bound, reason = souls.harvest(soulState, c.monsterId, rules.soulSlots(config.m1.level))
    save()   -- the body is left alone (SPEC 2026-12-17): its loot and the game's own cleanup stay intact
    say(string.format("harvested %s: %s", c.monsterId,
        bound and ("bound into soul slot " .. souls.count(soulState)) or reason))
end

-- Second Chance (SPEC 2): one try per corpse. Hit or miss, the corpse is used up.
local nextRaiseSure = false   -- test tool: the "luck" command

local function castRaise()
    local level = levelNow()
    if not level then return say("Second Chance: the Necromancy skill isn't registered") end
    local c, why = nearestCorpse()
    if not c then return say("Second Chance: " .. why) end
    local row = roster.byId(c.monsterId)
    if row.powerLevel > rules.maxPowerLevel(level) then
        return say(string.format("Second Chance: a %s is too strong for level %d", c.monsterId, level))
    end
    local can, capWhy = minions.canSummon(registry, rules.minionCap(level))
    if not can then return say("Second Chance: " .. capWhy) end
    corpses.claim(corpseState, c.key, "raise")
    local roll = math.random()
    if nextRaiseSure then roll, nextRaiseSure = 0, false; say("luck: this Second Chance always works") end
    if not rules.raiseSucceeds(level, roll) then
        say(string.format("Second Chance failed on the %s (%d%% chance); the corpse is spent", c.monsterId,
            math.floor(rules.raiseChance(level) * 100)))
        return giveXP("raiseMiss", row.powerLevel)
    end
    enqueue({ row = row, kind = "raised", seconds = rules.raiseSeconds(row),
        onDone = function() giveXP("raise", row.powerLevel) end,
        onFail = function(reason) say("Second Chance: the corpse rose but the monster did not appear: " .. reason) end })
end

function commands.release(arg)
    if not soulState then return say("release: your souls aren't loaded yet") end
    local slot = tonumber(arg) or 1
    local level = levelNow()
    if not level then return say("release: the Necromancy skill isn't registered") end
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
        onDone = function() souls.commit(soulState, token); save(); giveXP("summon", row.powerLevel) end, -- SPEC 5 rule 5
        onFail = function(reason) souls.cancel(soulState, token); say("release failed, you keep the soul: " .. reason) end })
end

-- ---------------------------------------------------------------- soulbearer skulls (M3: P11)
-- Using one summons its monster. The game has already taken the skull, so if the summon can't happen
-- the player gets it back (SPEC 5 rule 5).
local skullRows = {}             -- soulbearer item path -> roster row
local skullUses = {}             -- uses seen, waiting for the skull to leave its slot
local summonDelay = nil          -- summondelay command override; nil = config.skullSummonDelaySeconds
local startedInSlot = {}         -- slot -> { item, count, at } from the start of its use animation
for _, row in ipairs(roster.rows) do
    if row.items and row.items.soulbound then skullRows[row.items.soulbound] = row end
end

local function refundSkull(row, why)
    local ok, err = game.giveItem(row.items.soulbound, 1)
    say(string.format("soulbearer %s: %s; %s", row.id, why, ok and "you keep the skull" or ("REFUND FAILED: " .. err)))
end

local function useSkull(row)
    local level = levelNow()
    if not level then return refundSkull(row, "the Necromancy skill isn't registered") end
    if not row.enabled then return refundSkull(row, "this monster can't be summoned in this version") end
    if row.powerLevel > rules.maxPowerLevel(level) then
        return refundSkull(row, string.format("a %s is too strong for level %d", row.id, level))
    end
    local can, capWhy = minions.canSummon(registry, rules.minionCap(level))
    if not can then return refundSkull(row, capWhy) end
    enqueue({ row = row, kind = "summoned", seconds = rules.releaseSeconds(row),
        onDone = function() giveXP("summon", row.powerLevel) end,
        onFail = function(reason) refundSkull(row, "the monster did not appear: " .. reason) end })
end

-- Clockwork Triplicate (SPEC 2): two temporary copies of your newest minion.
local function castTriplicate()
    local level = levelNow()
    if not level then return say("Clockwork Triplicate: the Necromancy skill isn't registered") end
    local target, why = minions.tripleTarget(registry)
    if not target then return say("Clockwork Triplicate: " .. why) end
    local row = roster.byId(target.monsterId)
    for i = 1, config.copies do
        enqueue({ row = row, kind = "copy", seconds = rules.triplicateSeconds(level), parent = target.handle,
            onFail = function(reason) say("copy " .. i .. " failed: " .. reason) end })
    end
end

-- Probe P15/P16: is the skill registered, and at what level and XP.
function commands.skill()
    local rec, why, names = game.necromancy()
    if rec then
        say(string.format("skill: Necromancy found: level %s, %s XP (%s)", tostring(rec.level), tostring(rec.xp), rec.path))
    else
        say("skill: " .. why)
    end
    say("  skills on this character: " .. table.concat(names or {}, ", "))
end

-- Test tool: add XP to Necromancy, e.g. "xp 1000".
function commands.xp(arg)
    local amount = math.tointeger(tonumber(arg) or 0) or 0
    if amount <= 0 then return say("xp: give an amount, e.g. xp 1000") end
    local after, err = game.awardXP(amount)
    say(after and string.format("xp: +%d, now %d XP, level %s", amount, after, tostring(levelNow())) or ("xp: " .. err))
end

function commands.dismiss() dismissAll("dismissed") end

-- Test command (P9): toggle guaranteed drops for monsters seen from now on.
function commands.dropall()
    dropAll = not dropAll
    say("dropall: " .. (dropAll and "on, every new monster drops an ember and its skull" or "off, normal chances"))
end

-- Test command (P12): try how long a new minion stays hidden while its effect builds, until restart.
function commands.appeardelay(arg)
    local s = tonumber(arg)
    if not s or s < 0 or s > 3 then return say("appeardelay: give seconds 0-3, e.g. appeardelay 0.75") end
    appearDelay = s
    say(string.format("appeardelay: new minions appear %.2f s into their effect", s))
end

-- Test command: try a crush delay live (seconds), until the game restarts. Tune config.lua from it.
function commands.summondelay(arg)
    local s = tonumber(arg)
    if not s or s < 0 or s > 4 then return say("summondelay: give seconds 0-4, e.g. summondelay 1.2") end
    summonDelay = s
    say(string.format("summondelay: skulls now summon %.2f s after the use starts", s))
end

-- M1 test helper: a hostile goblin 12 m ahead, to kill or to fight.
function commands.enemy()
    local actor, err = game.spawnHostile(roster.byId("goblin_warrior"), 12)
    say(actor and "a hostile goblin_warrior appeared 12 m ahead" or ("enemy: " .. err))
end

-- Test tools: "weapon" gives a rune scimitar, "runes" gives 50 of each rune our spells use.
local function giveTestItems(kind, count)
    for _, path in ipairs(game.TEST_ITEMS[kind]) do
        local ok, err = game.giveItem(path, count)
        say(string.format("%s: %s x%d %s", kind, (path:match("([^.]+)$")), count, ok and "given" or ("failed: " .. err)))
    end
end
function commands.luck() nextRaiseSure = true; say("luck: your next Second Chance on a body will work") end
function commands.weapon() giveTestItems("weapon", 1) end
-- M3 test tool (P8): 4 embers, 1 skull and 1 soul-bound skull of each enabled monster.
function commands.items()
    for _, row in ipairs(roster.rows) do
        if row.enabled and row.items then
            for kind, count in pairs({ ember = 4, skull = 1, soulbound = 1 }) do
                local ok, err = game.giveItem(row.items[kind], count)
                say(string.format("items: %s %s x%d %s", row.id, kind, count, ok and "given" or ("failed: " .. err)))
            end
        end
    end
end
function commands.runes() giveTestItems("runes", 50) end
-- Test tool (P10): a station's own build cost, read from the game's data, given to you.
-- station [workbench|altar], default workbench.
function commands.station(arg)
    local path = game.TEST_BUILDINGS[arg or "workbench"]
    if not path then return say("station: workbench or altar") end
    local cost, err = game.buildingCost(path)
    if not cost then return say("station: " .. err) end
    for _, c in ipairs(cost) do
        local ok, why = game.giveItem(c.path, c.amount)
        say(string.format("station: %s x%d %s", (c.path:match("([^.]+)$")) or "?", c.amount, ok and "given" or ("failed: " .. why)))
    end
end
-- M3 probe (P11): list item-use functions to hook. Read-only.
function commands.probeuse()
    local lines = game.probeFunctions({ "UseItem", "ItemUse", "OnItemUsed", "StartItemUseAnimation", "ConsumeSuccess" })
    say(string.format("probeuse: %d function(s)", #lines))
    for _, l in ipairs(lines) do say("  " .. l) end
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

-- M3 P9: roll each enemy's drops once, a moment after it is first seen, so a minion of ours
-- (which appears as an ordinary monster) is registered first and never rolls.
local function rollNewDrops()
    for _, a in ipairs(game.takeNewlyAlive()) do toRoll[a.key] = { actor = a.actor, class = a.class, at = now } end
    for key, a in pairs(toRoll) do
        if now - a.at >= config.dropRollDelaySeconds then
            toRoll[key] = nil
            local row = roster.byClass(a.class)
            if row and row.enabled and not minions.get(registry, key) then
                for kind, path in pairs(rules.rollDrops(row, dropAll and 0 or math.random(), dropAll and 0 or math.random())) do
                    local ok, info = game.addLootDrop(a.actor, path)
                    say(string.format("drop: %s will drop its %s%s", row.id, kind,
                        ok and (" (additional loot now " .. tostring(info) .. ")") or (": FAILED, " .. tostring(info))))
                end
            end
        end
    end
end

local function onDeaths()
    for _, d in ipairs(game.scanDeaths(DEATH_RADIUS_M)) do
        local mine = minions.get(registry, d.key)
        if mine then
            minions.remove(registry, d.key)
            actors[d.key] = nil
            say(string.format("your %s %s died", mine.kind, mine.monsterId))
        end
        -- P13: a monster killed by one of our minions gives kill XP (SPEC 3: 10 x its power level).
        local killerMinion = d.killer and minions.get(registry, d.killer) or nil
        say(string.format("death: %s killed by %s (%s)%s", (d.class:match("([^/.]+)$")) or "?",
            d.killer and (d.killer:match("([^.%s]+)$") or d.killer) or "nobody known", tostring(d.killerText),
            killerMinion and " <- your minion" or ""))                                                 -- probe log
        if killerMinion and not mine and d.powerLevel then giveXP("kill", d.powerLevel) end
        local row = roster.byClass(d.class)
        local added = corpses.add(corpseState, { key = d.key, monsterId = row and row.enabled and row.id or nil,
            powerLevel = d.powerLevel, x = d.x, y = d.y, z = d.z, time = now, fromMinion = mine ~= nil })
        if added then
            corpseActors[d.key] = d.actor
            say("a " .. row.id .. " died nearby: its corpse can be raised or harvested")
            if not loggedDespawn then
                loggedDespawn = true
                say("  the game removes this body after " .. tostring(game.despawnSeconds(d.actor)) .. " s (AiDeathComponent.DespawnTime)")
            end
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
        if key then
            say("entered a world"); game.quietSpells()
            say("loot hook: " .. (game.lootDropSignature() or "BP_AddAdditionalLootDrop NOT FOUND"))  -- probe (P9)
        end
    end
    if not worldKey then return end
    if not guid and game.isHost() then loadSouls() end

    for _, cast in ipairs(game.takeCasts()) do
        if cast.mine then
            if cast.spell == game.SPELLS.raise then try("Second Chance", castRaise)
            elseif cast.spell == game.SPELLS.triplicate then try("Clockwork Triplicate", castTriplicate)
            else say("cast seen: " .. cast.spell) end
        end
    end

    for _, r in ipairs(game.takeRemovals()) do                -- probe log only (P11)
        say(string.format("removed: %s x%d (%s)", (r.item:match("([^/.]+)$")) or "?", r.count, r.mine and "yours" or "not yours"))
    end
    -- Soulbearer skulls: a use is seen when it starts; summon only once the skull is really gone
    -- from its slot (the game may wait for the use animation first). SPEC 5 rule 5.
    for _, u in ipairs(game.takeItemUses()) do
        local row = skullRows[u.item or ""]
        say(string.format("item use: slot %d %s x%d (%s)%s", u.slot, ((u.item or "empty"):match("([^/.]+)$")) or "?",
            u.count, u.mine and "yours" or "not yours", row and " <- soulbearer skull" or ""))       -- probe log (P11)
        if row and u.mine then u.row, u.started = row, now; table.insert(skullUses, u) end
    end
    for _, args in ipairs(game.takeAudioItemUses()) do
        for _, a in ipairs(args) do
            -- "start": remember what the slot holds while the animation plays.
            -- "use": the slot may already be empty (last of a stack), so fall back to what start saw.
            if a.phase == "start" and a.slot then
                startedInSlot[a.slot] = { item = a.item, count = a.count, at = now }
            elseif a.phase == "use" and a.slot then
                -- Compare against the count before the use, so a stack of 2 dropping to 1 counts too.
                local seen = startedInSlot[a.slot]
                if seen and now - seen.at <= config.skullUseWaitSeconds and (not a.item or a.item == seen.item) then
                    a.item, a.count = seen.item, seen.count
                end
            end
            if a.phase == "use" and a.slot then startedInSlot[a.slot] = nil end
            local row = a.phase == "use" and a.item and skullRows[a.item] or nil
            say(string.format("item %s (audio): %s%s%s", a.phase == "start" and "use starts" or "used", a.desc,
                a.slot and string.format(" slot %d %s x%d action %s", a.slot,
                    ((a.item or "empty"):match("([^/.]+)$")) or "?", a.count or 0, a.action or "?") or "",
                row and " <- soulbearer skull" or ""))                                            -- probe log (P11)
            -- Same as attempt 3: summon once the skull really leaves the slot. Local player only (SPEC M7).
            if row then
                table.insert(skullUses, { inventory = a.inventory, slot = a.slot, item = a.item, count = a.count,
                    row = row, started = now })
            end
        end
    end
    -- P10: craft XP, per item made. The Result value for success is not known yet: logged.
    for _, c in ipairs(game.takeCrafts()) do
        local row = nil
        for _, r in ipairs(roster.rows) do
            local key = r.enabled and r.items and r.items.recipe
            if key and c.recipe:sub(1, #("RSRecipe_" .. key .. "_")) == "RSRecipe_" .. key .. "_" then row = r end
        end
        say(string.format("crafted: %s x%d (result %s)%s", c.recipe, c.count, c.result,
            row and (" <- " .. row.id .. " soulbearer skull") or ""))                                  -- probe log
        if row then for _ = 1, c.count do giveXP("craft", row.powerLevel) end end
    end
    for i = #skullUses, 1, -1 do
        local u = skullUses[i]
        local path, count = game.slotNow(u.inventory, u.slot)
        local delay = summonDelay or config.skullSummonDelaySeconds
        -- Remember the skull leaving as soon as it is seen: a skull picked up during the wait refills
        -- the stack (Neal's run: 12 -> 11 -> 12) and must not cancel the summon.
        if path ~= u.item or count < u.count then u.consumed = true end
        if u.consumed and now - u.started >= delay then
            table.remove(skullUses, i)
            try("soulbearer skull", function() useSkull(u.row) end)
        elseif now - u.started > math.max(config.skullUseWaitSeconds, delay + 1) then
            table.remove(skullUses, i)
            say("soulbearer " .. u.row.id .. ": the skull was not used up, so nothing was summoned")
        end
    end

    ticks = ticks + 1
    if ticks % 2 == 0 then onDeaths(); try("drops", rollNewDrops) end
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

game.hookCasts()
game.hookRemovals()
game.hookItemUse()
game.hookAudioItemUse()
game.hookCrafts()
do
    local classes = {}
    for _, row in ipairs(roster.rows) do if row.enabled then table.insert(classes, row.class) end end
    game.watchSpawns(classes)
end
say("loaded (M2 skill; commands: status, skill, harvest, release [slot], dismiss, enemy, xp <amount>, weapon, runes, luck, items, probeuse, summondelay <s>, dropall, station [workbench|altar], appeardelay <s>)")
LoopAsync(config.tickMs, function()
    ExecuteInGameThread(function()
        local ok, err = pcall(tick)
        if not ok then fail("tick", err) end
    end)
    return false
end)
