-- Necromancy M2: a real skill (SPEC 8). Wiring only: game.lua touches Unreal, the other modules decide.
-- Second Chance, Scout, Last Rites, Clockwork Triplicate and Soul Rupture are cast from the Spellbook; this file sees the cast and acts.
-- Debug commands come from command.txt in this package's folder: "<number> <command> [argument]".
-- A new number runs the command once. Commands: status, skill, dismiss,
-- and the test tools enemy, xp <amount>, weapon, runes, luck, items and reload.

local host = require("host")
local config = require("config")
local roster = require("roster")
local rules = require("rules")
local corpses = require("corpses")
local souls = require("souls")
local minions = require("minions")
local messages = require("messages")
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
-- While a selftest runs (Neal, 2026-12-23): what the hit, death and summon code saw, for its PASS/FAIL checks.
local st = nil
local summonNotes = {}       -- handle -> { glow, guarded, template, friendly } from the moment it appeared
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
local ruptured = {}          -- monster key -> true: our blast killed it, so its death gives kill XP
local checking = nil         -- { at, before, hit }: the safety check a second later, for the log
local queue = {}             -- summons waiting to run, one at a time (one follower slot)
local active = nil           -- the summon in progress: called, waiting for its monster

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
        fail("save", "RSSaves write returned " .. tostring(status) .. "; your XP copy is kept for the next try")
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
            fail("load save", err .. "; kept XP is disabled until this is fixed")
            guid = nil
            return true
        end
        soulState, revision = state, rev
    else
        fail("load save", "RSSaves read returned " .. tostring(status))
        return false
    end
    guid = g
    say(string.format("save loaded for %s: %d XP kept, revision %d", g, soulState.xp, revision))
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

-- P25: gives back XP the skill lost (the mod was removed and installed again), then keeps our copy current.
local xpCheckAt = nil            -- when to compare next; nil until the souls are loaded
local xpChecked = false          -- the first compare in this world is done
local function guardXP()
    if not (guid and soulState) then return end
    if not xpCheckAt then xpCheckAt = now + config.xpCheckDelaySeconds end
    if now < xpCheckAt then return end
    xpCheckAt = now + config.xpKeepSeconds
    local rec = game.necromancy()
    if not (rec and type(rec.xp) == "number") then return end
    if not xpChecked then
        local lost = souls.lostXP(soulState, rec.xp)
        if lost > 0 then
            local after, err = game.awardXP(lost)
            if not after then return fail("restore XP", err) end      -- tried again next time
            say(string.format("restored %d Necromancy XP: the skill had %d, now %d", lost, rec.xp, after))
            game.warn(messages.xpRestored(levelNow() or 1))
        end
        xpChecked = true
        return
    end
    if souls.rememberXP(soulState, rec.xp) then save() end
end

-- The recipe gate (M5, Neal 2026-12-28): a soulbearer recipe is granted once you've picked up its family's skull and
-- your Necromancy level allows the monster's power (rules.recipeReady). Checked every few seconds; logs each change.
local recipeCheckAt, recipeSeen = 0, {}
-- complexity: three gates in one pass (soulbearer recipes, skillcape, trimmed cape), each read, logged and unlocked.
-- Risk: a recipe unlocked early or never. The rules are unit tested; this wiring only by selftest trimcape (trim gate).
local function checkRecipes(force)
    if not force and now < recipeCheckAt then return end
    recipeCheckAt = now + config.recipeCheckSeconds
    local level = levelNow()
    if not level then return end
    for _, row in ipairs(roster.rows) do
        if row.enabled and row.items and row.items.recipe then
            local skull = roster.families[row.family].skull
            local picked, unlocked = game.recipeState(row.items.recipe, skull)
            local state = picked == nil and ("unreadable: " .. tostring(unlocked))
                or string.format("skull picked up %s, level %d of %d, unlocked %s", tostring(picked), level,
                    rules.levelForPower(row.powerLevel), tostring(unlocked))
            if recipeSeen[row.id] ~= state or force then say("recipe gate: " .. row.id .. ": " .. state) end
            recipeSeen[row.id] = state
            if picked ~= nil and rules.recipeReady(level, row.powerLevel, picked, unlocked) then
                local ok, err = game.unlockRecipe(row.items.recipe)
                say("recipe gate: " .. row.id .. (ok and ": UNLOCKED" or (": unlock FAILED, " .. tostring(err))))
                recipeSeen[row.id] = nil
            end
        end
    end
    -- The Necromancy Skillcape (SPEC M5): no skull, only the level, like the game's own skillcape perks.
    local cape = config.skillcape.recipe
    local unlocked, why = game.recipeUnlocked(cape)
    local state = unlocked == nil and ("unreadable: " .. tostring(why))
        or string.format("level %d of %d, unlocked %s", level, config.skillcape.level, tostring(unlocked))
    if recipeSeen.skillcape ~= state or force then say("recipe gate: skillcape: " .. state) end
    recipeSeen.skillcape = state
    if unlocked ~= nil and rules.skillcapeReady(level, unlocked) then
        local ok, err = game.unlockRecipe(cape)
        say("recipe gate: skillcape" .. (ok and ": UNLOCKED" or (": unlock FAILED, " .. tostring(err))))
        recipeSeen.skillcape = nil
    end
    -- The trimmed cape (P29 step 2): the game's own rule, Necromancy and at least one more skill at max level.
    local trim = config.skillcape.trimmedRecipe
    local trimUnlocked, trimWhy = game.recipeUnlocked(trim)
    local skills, skillsWhy = game.skillLevels()
    local maxed = {}
    for _, sk in ipairs(skills or {}) do
        if sk.level and sk.max and sk.level >= sk.max then table.insert(maxed, sk.name) end
    end
    local trimState = (trimUnlocked == nil and ("unreadable: " .. tostring(trimWhy)))
        or (not skills and ("skills unreadable: " .. tostring(skillsWhy)))
        or string.format("%d skill(s) at max (%s), unlocked %s", #maxed, table.concat(maxed, ", "), tostring(trimUnlocked))
    if recipeSeen.trimmedcape ~= trimState or force then say("recipe gate: trimmed cape: " .. trimState) end
    recipeSeen.trimmedcape = trimState
    if trimUnlocked ~= nil and skills and rules.trimmedCapeReady(skills, trimUnlocked) then
        local ok, err = game.unlockRecipe(trim)
        say("recipe gate: trimmed cape" .. (ok and ": UNLOCKED" or (": unlock FAILED, " .. tostring(err))))
        recipeSeen.trimmedcape = nil
    end
end

local function resetWorld()
    xpCheckAt, xpChecked = nil, false
    recipeCheckAt, recipeSeen = 0, {}
    corpseState, corpseActors = corpses.new(), {}
    registry, actors, queue, active = minions.new(), {}, {}, nil
    guid, soulState, revision = nil, nil, 0
    game.forgetDeaths()
    toRoll, ruptured, checking = {}, {}, nil
end

-- ---------------------------------------------------------------- summons
-- A summon is { row, kind, seconds, parent, onDone(handle) , onFail(reason) }. They run one at a time.
local function enqueue(s) table.insert(queue, s) end

-- Takes the active summon's monster if it has appeared. Returns true when it has.
local function takeActive()
    local actor = game.takeSummoned(active.comp)
    if not actor then return false end
    local handle = game.keyOf(actor)
    actors[handle] = actor
    if not active.noAppearEffect then game.appearEffect(actor) end    -- P12: on the monster, the moment it lands
    say(string.format("appear: effect %d ms after the call", math.floor((game.clock() - active.called) * 1000)))
    minions.add(registry, { handle = handle, kind = active.kind, monsterId = active.row.id,
        startedAt = now, seconds = active.seconds, expiresAt = now + active.seconds, parent = active.parent })
    say(string.format("summoned %s %s for %.0f s (friendly=%s)", active.kind, active.row.id, active.seconds,
        tostring(game.attitudeToPlayer(actor) == "0")))
    say("aim: minion targetable " .. game.untargetable(actor))
    local note = { friendly = game.attitudeToPlayer(actor) == "0" }
    if config.friendlyFireGuard then
        note.guarded, note.template = game.guarded(actor), game.guardOff(active.row.class)
        say(string.format("guard: minion carries it: %s; template %s", tostring(note.guarded), note.template))
    end
    if config.soulGlow then
        -- The soul glow (Neal, 2026-12-23): wisp-green body (Ensouled monsters only), edge in the soul's region colour.
        local region = rules.soulRegion(active.row.powerLevel)
        note.glow = game.glow(actor, config.soulEdgeColours[region], 1, config.soulBodyColour)
        say(string.format("glow: region %d: %s", region, note.glow))
    end
    -- The boss bar across the screen (Neal, 2026-12-28: "more like a boss and less a minion"): off on our minions.
    -- OFF (2026-12-28 20:36): adding the small bar with AddComponentByClass crashed the game (Fatal Error) right
    -- after the abyssal demon's summon. Only "bossbar" (test tool) calls it until that is understood.
    if config.hideBossBar then
        note.bossBar = game.hideBossBar(actor)
        say("boss bar: " .. note.bossBar)
    end
    summonNotes[handle] = note
    if active.onDone then active.onDone(handle) end
    active = nil
    return true
end

-- The game picks where the monster lands, 60-140 ms after the call. A tick (250 ms) would play the effect
-- visibly late, so look every few ms until it is there (P12: hiding it or aiming ahead both looked worse).
local watching = false
local function watchClosely()
    if watching then return end
    watching = true
    host.loop(config.summonWatchMs, function()
        if active then try("summon watch", takeActive) end
        if not active then watching = false; return true end
    end)
end

-- A summon given up on can still land later (14:59): it would be a stray follower with no glow or guard. Until
-- lateSummonWatchSeconds have passed, or the next summon starts, anything landing in that slot is removed at once.
local late = nil   -- { comp, untilT, id }
local function removeLate()
    if not late then return end
    local actor = game.takeSummoned(late.comp)
    if actor then
        local removed = game.destroy(actor)
        say(string.format("summon: a %s landed after we gave up on it; removed: %s", late.id, tostring(removed)))
        if st then st.lateRemoved = st.lateRemoved + (removed and 1 or 0) end
        late = nil
    elseif now > late.untilT then
        late = nil
    end
end

local function giveUp(s)
    if config.summonTrace then say("summon trace: giving up") end
    active = nil
    late = { comp = s.comp, untilT = now + config.lateSummonWatchSeconds, id = s.row.id }
    if config.friendlyFireGuard then say("guard: template " .. game.guardOff(s.row.class)) end
    if s.onFail then s.onFail("the monster did not appear") end
end

-- The game froze inside a summon's start (2026-12-27 21:43:40: the log stopped before "guard: on"). Each step is logged
-- first while config.summonTrace is on, so the last "trace:" line names the call that hung.
local function trace(what) if config.summonTrace then say("summon trace: " .. what) end end
local function runSummons()
    if not active then
        if late then trace("checking for a late arrival") end
        removeLate()
    end
    if active then
        if not takeActive() and now - active.started > config.summonTimeoutSeconds then giveUp(active) end
        return
    end
    local s = table.remove(queue, 1)
    if not s then return end
    late = nil   -- the slot is shared: from here, whatever lands is this summon's (and it is guarded)
    s.called = game.clock()
    if config.friendlyFireGuard then
        trace("guard on " .. tostring(s.row.id))
        say("guard: " .. game.guardOn(s.row.class))
        -- Buildings too (SPEC 5 rule 1): hatchling splash destroyed a bench and an altar (15:38-15:41). A piece's kind is
        -- guarded on its template, so pieces built later are born with it; standing ones get it too.
        trace("guard on buildings")
        say("guard: buildings: " .. game.guardBuildings())
    end
    trace("start summon")
    local comp, err = game.startSummon(s.row)
    trace("start summon returned " .. tostring(comp ~= nil))
    if not comp then
        if config.friendlyFireGuard then game.guardOff(s.row.class) end
        if s.onFail then s.onFail(err) end
        return
    end
    s.comp, s.started = comp, now
    active = s
    if s.giveUpAtOnce then return giveUp(s) end     -- selftest "late": as if the monster were too slow
    if not takeActive() then watchClosely() end
end

-- ---------------------------------------------------------------- commands
local commands = {}

function commands.status()
    local level = levelNow() or 1
    say(string.format("status: Necromancy %s, raise chance %d%%, up to power level %d, "
        .. "%d minion(s), cap %d, host=%s", tostring(levelNow() or "not found"), math.floor(rules.raiseChance(level) * 100),
        rules.maxPowerLevel(level), minions.count(registry),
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

-- Why this monster can't be summoned right now, for the log, or nil. Also warns the player on screen (P24).
local function refusal(row, level)
    if row.powerLevel > rules.maxPowerLevel(level) then
        game.warn(messages.tooStrong(row.name, rules.levelForPower(row.powerLevel)))
        return string.format("a %s is too strong for level %d", row.id, level)
    end
    local cap = rules.minionCap(level)
    local can, why = minions.canSummon(registry, cap)
    if not can then game.warn(messages.minionLimit(cap)); return why end
    return nil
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

-- Second Chance (SPEC 2): one try per corpse. A miss uses the corpse up; a minion that never appears doesn't.
local refundRaise
-- A new raised or summoned minion's time: its own, the level bonus, then the Skillcape's while worn (P29 step 4).
-- Read when the minion is made; taking the cape off later doesn't shorten it.
local function wearingSkillcape()
    local worn, why = game.wornItems()
    if not worn then say("skillcape: can't read what you wear (" .. tostring(why) .. "); no bonus") end
    return rules.wearsSkillcape(worn)
end
local function minionSeconds(kind, row, level)
    local base = kind == "raised" and rules.raiseSeconds(row) or rules.summonSeconds(row)
    return rules.withCape(rules.withLevel(base, level), wearingSkillcape())
end
-- Test tool: "cape" lists what you wear, slot by slot, and whether the Skillcape's bonus is on.
function commands.cape()
    local worn, why = game.wornItems()
    if not worn then return say("cape: can't read what you wear: " .. tostring(why)) end
    local n = 0
    for slot, path in pairs(worn) do n = n + 1; say(string.format("cape: slot %d: %s", slot, path)) end
    say(string.format("cape: %d item(s) worn; Skillcape bonus %s", n, rules.wearsSkillcape(worn) and "ON" or "off"))
end

local nextRaiseFails = false  -- selftest "refund"
local nextRaiseSure = false   -- test tool: the "luck" command

local nextRecoverySure = false   -- "luck" too

-- Soul Recovery (SPEC 3): a skull minion whose time ran out sometimes leaves one wisp of its region.
local function recoverWisp(m)
    local roll = math.random()
    if nextRecoverySure then roll, nextRecoverySure = 0, false end
    if not rules.recoversWisp(m.kind, levelNow() or 0, roll) then return end
    local region = rules.soulRegion(roster.byId(m.monsterId).powerLevel)
    local ok, err = game.giveItem(roster.wisps[region], 1)
    say("Soul Recovery: " .. (ok and ("one region " .. region .. " wisp back") or "FAILED, " .. tostring(err)))
end

-- The refund (Neal 2026-12-23): Second Chance's minion never appeared, so the spell's runes come back, and the corpse
-- is usable again if its body is still there (the game removes it after AiDeathComponent.DespawnTime, 3 s for a
-- goblin). A failed roll is different: that spends the corpse by design (SPEC 2).
-- Gives a spell's runes back (config.spellCosts). Returns one log text, e.g. "Earth x2 back, Nature x1 back".
local function giveRunesBack(spell)
    local back = {}
    for _, r in ipairs(config.spellCosts[spell]) do
        local ok, err = game.giveItem(r.item, r.count)
        table.insert(back, string.format("%s x%d %s", r.item:match("ITEM_Rune_(%w+)$") or r.item, r.count,
            ok and "back" or ("NOT given back: " .. tostring(err))))
    end
    if st then st.refunds = (st.refunds or 0) + 1 end
    return table.concat(back, ", ")
end

-- A spell that can't act (Neal 2026-12-31: Triplicate with no minion took his runes). The game has already taken the
-- runes and started the cooldown, and we know no way to stop a cast before that, so the runes come back with the
-- warning. Only for a real cast (castingSpell, set where casts arrive): the test commands cast nothing, so give nothing.
local castingSpell = nil
local SPELL_KEYS = {}             -- spell asset path -> its key in config.spellCosts
for key, path in pairs({ Raise = game.SPELLS.raise, Scout = game.SPELLS.scout, LastRites = game.SPELLS.lastRites,
    Rupture = game.SPELLS.rupture, Triplicate = game.SPELLS.triplicate, Horde = game.SPELLS.horde }) do SPELL_KEYS[path] = key end
local function refuse(spell, name, warnText, why)
    local refund = castingSpell == spell
    if warnText or refund then game.warn(refund and messages.runesBack(warnText) or warnText) end
    say(string.format("%s: %s%s", name, why, refund and ("; refund: " .. giveRunesBack(spell)) or ""))
end

function refundRaise(c, row, reason)
    local back = { giveRunesBack("Raise") }
    local bodyThere = game.exists(corpseActors[c.key])
    local freed = bodyThere and corpses.release(corpseState, c.key)
    game.warn(messages.raiseRefunded(row.name))
    say(string.format("Second Chance: no %s (%s); refund: %s; corpse %s", c.monsterId, reason,
        table.concat(back, ", "), freed and "usable again" or "gone"))
end

local function castRaise()
    local level = levelNow()
    if not level then return say("Second Chance: the Necromancy skill isn't registered") end
    local c, why = nearestCorpse()
    if not c then return refuse("Raise", "Second Chance", messages.noCorpse(), why) end
    local row = roster.byId(c.monsterId)
    local refused = refusal(row, level)          -- warns by itself (too strong, minion limit)
    if refused then return refuse("Raise", "Second Chance", nil, refused) end
    corpses.claim(corpseState, c.key, "raise")
    local roll = math.random()
    if nextRaiseSure then roll, nextRaiseSure = 0, false; say("luck: this Second Chance always works") end
    if not rules.raiseSucceeds(level, roll) then
        say(string.format("Second Chance failed on the %s (%d%% chance); the corpse is spent", c.monsterId,
            math.floor(rules.raiseChance(level) * 100)))
        return giveXP("raiseMiss", row.powerLevel)
    end
    local failNow = nextRaiseFails   -- selftest "refund": as if the monster never appeared
    nextRaiseFails = false
    enqueue({ row = row, kind = "raised", seconds = minionSeconds("raised", row, level), giveUpAtOnce = failNow,
        onDone = function() giveXP("raise", row.powerLevel) end,
        onFail = function(reason) refundRaise(c, row, reason) end })
end

-- ---------------------------------------------------------------- soulbearer skulls (M3: P11)
-- Using one summons its monster. The game has already taken the skull, so if the summon can't happen
-- the player gets it back (SPEC 5 rule 5).
local skullRows = {}             -- soulbearer item path -> roster row
local skullUses = {}             -- uses seen, waiting for the skull to leave its slot
local summonDelay = nil          -- summondelay command override; nil = config.skullSummonDelaySeconds
local startedInSlot = {}         -- slot -> { item, count, at } from the start of its use animation
for _, row in ipairs(roster.rows) do
    if row.items and row.items.soulbearer then skullRows[row.items.soulbearer] = row end
end

local function refundSkull(row, why)
    local ok, err = game.giveItem(row.items.soulbearer, 1)
    say(string.format("soulbearer %s: %s; %s", row.id, why, ok and "you keep the skull" or ("REFUND FAILED: " .. err)))
end

local function useSkull(row)
    local level = levelNow()
    if not level then return refundSkull(row, "the Necromancy skill isn't registered") end
    if not row.enabled then return refundSkull(row, "this monster can't be summoned in this version") end
    local refused = refusal(row, level)
    if refused then return refundSkull(row, refused) end
    enqueue({ row = row, kind = "summoned", seconds = minionSeconds("summoned", row, level),
        onDone = function() giveXP("summon", row.powerLevel) end,
        onFail = function(reason) game.warn(messages.skullKept(row.name)); refundSkull(row, reason) end })
end

-- Clockwork Triplicate (SPEC 2): two temporary copies of your newest minion.
local function castTriplicate()
    local level = levelNow()
    if not level then return say("Clockwork Triplicate: the Necromancy skill isn't registered") end
    local target, why = minions.tripleTarget(registry)
    if not target then return refuse("Triplicate", "Clockwork Triplicate", messages.noMinionToCopy(), why) end
    local row = roster.byId(target.monsterId)
    for i = 1, config.copies do
        enqueue({ row = row, kind = "copy", seconds = rules.triplicateSeconds(level), parent = target.handle,
            onFail = function(reason) say("copy " .. i .. " failed: " .. reason) end })
    end
end

function commands.triple() castTriplicate() end    -- test tool: the same thing without the spell or its cooldown

-- Scout (SPEC 2, P19): send all your minions to where you're looking. One order each is enough: they fight whatever
-- is there, and the game brings them back to you when the fight is over.
local scouting = {}          -- list of { handle, spot, started, nextLog, arrivedAt }, for the log only
local SCOUT_LOG_SECONDS = 40
local function castScout()
    if #minions.all(registry) == 0 then return refuse("Scout", "Scout", messages.noMinion(), "no minion out") end
    local spot, noSpot = game.lookSpot(config.scoutRangeM)
    if not spot then return refuse("Scout", "Scout", messages.cantReach(), noSpot) end
    local sent = minions.sendAll(registry, function(handle)
        if not game.exists(actors[handle]) then return false end
        local result, err = game.walkTo(actors[handle], spot)
        if result and result ~= 0 then return true end
        say("Scout: order refused: " .. (result and "no way there" or tostring(err)))
        return false
    end)
    if #sent == 0 then return refuse("Scout", "Scout", messages.cantReach(), "no minion could go") end
    game.markSpot(spot)
    scouting = {}
    for _, m in ipairs(sent) do
        table.insert(scouting, { handle = m.handle, spot = spot, started = now, nextLog = now })
    end
    say(string.format("Scout: sent %d of your %d minions", #sent, #minions.all(registry)))
end
function commands.scout() castScout() end    -- test tool: the same thing without the spell

local function watchScout()
    for i = #scouting, 1, -1 do
        local s = scouting[i]
        local id = tostring(s.handle):match("(%d+)$") or "?"
        local actor = actors[s.handle]
        local r = game.exists(actor) and game.walkReport(actor, s.spot) or nil
        if not r or not minions.get(registry, s.handle) or now - s.started > SCOUT_LOG_SECONDS then
            table.remove(scouting, i)
            say(string.format("scout %s: %s", id, r and "watch finished" or "the minion is gone"))
        else
            if not s.arrivedAt and r.toSpotM <= config.scoutArriveM then
                s.arrivedAt = now
                say(string.format("scout %s: ARRIVED after %.1f s", id, now - s.started))
            end
            if now >= s.nextLog then
                s.nextLog = now + 4
                say(string.format("scout %s: %4.1f s, %.1f m from the spot, %.1f m from you, move status %s, friendly %s, follows %s",
                    id, now - s.started, r.toSpotM, r.toPlayerM, r.status, r.confused, r.follows))
            end
        end
    end
end

-- Last Rites (SPEC 2): for 30 s, each kill your newest minion makes adds to its life. onDeaths does the adding.
local function castLastRites()
    local target, why = minions.newest(registry)
    if not target then return refuse("LastRites", "Last Rites", messages.noMinionToBless(), why) end
    minions.bless(registry, target.handle, now)
    local fx = game.blessEffect(actors[target.handle])
    say(string.format("Last Rites: blessed your %s %s for %d s; it has %d s left (effect sent: %s)", target.kind, target.monsterId,
        config.blessSeconds, math.floor(target.expiresAt - now), tostring(fx)))
end
function commands.bless() castLastRites() end    -- test tool: the same thing without the spell

-- Night of the Living Dead (SPEC 2, Neal 2026-12-27): 10 skeletons climb out of the ground around you for 3 minutes. They
-- rise by themselves (the game's own animation, seen for each kind), skip the minion cap and never fail for a level.
-- A horde still out from before only gets topped up to the limit.
local hordeCount
local function castHorde()
    local room = config.hordeLimit - hordeCount()
    if room <= 0 then return refuse("Horde", "Night of the Living Dead", messages.hordeAlreadyOut(), "the horde is already out") end
    local picks = rules.hordePicks(config.hordeMix, room)
    local risen, failed = 0, 0
    for i, id in ipairs(picks) do
        local row = roster.byId(id)
        enqueue({ row = row, kind = "horde", seconds = config.hordeSeconds,
            onDone = function()
                risen = risen + 1
                if risen + failed == #picks then
                    say(string.format("Night of the Living Dead: %d of %d risen (%d horde out)", risen, #picks, hordeCount()))
                end
            end,
            onFail = function(reason)
                failed = failed + 1
                say(string.format("Night of the Living Dead: skeleton %d (%s) did not rise: %s", i, id, reason))
            end })
    end
    say(string.format("Night of the Living Dead: raising %d: %s", #picks, table.concat(picks, ", ")))
end
function commands.horde() castHorde() end    -- test tool: the same thing without the spell or its cooldown
-- Test tool (Night of the Living Dead's rise, UNPROBED): "rise [monster]" summons one, sinks it riseDepthCm into the
-- ground as it lands, and lifts it back over riseSeconds under the Dark Altar effect. Logs the height it reads back
-- part way, so a game that snaps it to the ground shows.
function commands.rise(arg)
    local row = roster.byId(arg or "goblin_warrior")
    if not row then return say("rise: no such monster: " .. tostring(arg)) end
    enqueue({ row = row, kind = "skull", seconds = 120, noAppearEffect = true,   -- the rise has its own effect
        onFail = function(why) say("rise: " .. row.id .. " did not appear: " .. why) end,
        onDone = function(h)
            local a = actors[h]
            local p, err = game.riseStart(a, config.riseDepthCm)
            if not p then return say("rise: " .. tostring(err)) end
            say(string.format("rise: %s sunk %d cm at z=%.0f", row.id, config.riseDepthCm, p.z))
            local t0, steps, logged = game.clock(), 0, {}
            host.loop(config.riseStepMs, function()
                if not minions.get(registry, h) then return true end
                local frac = math.min(1, (game.clock() - t0) / config.riseSeconds)
                local eased = 1 - (1 - frac) ^ 2
                steps = steps + 1
                if frac >= 1 then
                    local z = game.riseEnd(a, p)
                    say(string.format("rise: done in %d steps; z=%s (should be %.0f)", steps, z and string.format("%.0f", z) or "?", p.z))
                    return true
                end
                local z = game.riseStep(a, p, config.riseDepthCm, eased)
                local mark = math.floor(frac * 4)
                if not logged[mark] then
                    logged[mark] = true
                    say(string.format("rise: %d%% up, z=%s (asked %.0f)", math.floor(eased * 100), z and string.format("%.0f", z) or "?",
                        p.z - config.riseDepthCm * (1 - eased)))
                end
            end)
        end })
end

-- Test tool: "blessfx <1-4>" plays a candidate effect for Last Rites on your newest minion (game.BLESS_FX_CANDIDATES).
function commands.blessfx(arg)
    local n = tonumber(arg or "1")
    local path = n and game.BLESS_FX_CANDIDATES[n]
    if not path then return say("blessfx: pick 1 to " .. #game.BLESS_FX_CANDIDATES) end
    local target = minions.newest(registry)
    if not target then return say("blessfx: you have no minion") end
    say(string.format("blessfx %d: %s on your %s: sent %s", n, path:match("([^.]+)$"), target.monsterId,
        tostring(game.tryEffect(actors[target.handle], path))))
end

-- Rupture's outline: while you aim, the minions inside the circle glow green (Neal, 2026-12-21). These are
-- exactly the ones the cast takes, since both use minions.inCircle with the same radius.
local lit = {}               -- handle -> true while outlined
local aimLogged = false
local lastSpot = nil         -- probe: where the circle was last logged
local glowedAt = {}          -- handle -> game.clock() when it last glowed; the cast takes what glowed just before it
local circleSeenAt = -1      -- game.clock() when the circle was last seen
-- complexity: finds the aimed circle, logs it, then turns each minion's outline on or off to match what's inside.
-- Risk: a stale or missing glow, so Rupture takes other minions than shown. inCircle is unit tested; no selftest.
local function updateOutline()
    local spot = minions.count(registry) > 0 and game.aimCircle(now, config.ruptureCircleM) or nil
    local want = spot and minions.inCircle(registry, function(h) return game.metresTo(actors[h], spot) end,
        (spot.radiusM or config.ruptureCircleM) + config.ruptureBodyM) or {}
    if spot and (not lastSpot or math.abs(spot.x - lastSpot.x) + math.abs(spot.y - lastSpot.y) > 100) then
        local parts = {}
        for _, m in ipairs(minions.all(registry)) do
            local metres = game.metresTo(actors[m.handle], spot)
            table.insert(parts, (m.handle:match("(%d+)$") or "?") .. " " .. (metres and string.format("%.1f m", metres) or "?"))
        end
        say(string.format("outline: circle at %.0f, %.0f, radius %s m (%s); %s", spot.x, spot.y,
            spot.radiusM and string.format("%.1f", spot.radiusM) or "?", spot.fromSphere and "sphere" or "actor", table.concat(parts, ", ")))
        lastSpot = spot
    end
    if not spot then lastSpot = nil else
        local t = game.clock()
        circleSeenAt = t
        for handle in pairs(want) do glowedAt[handle] = t end
    end
    for handle in pairs(want) do
        if not lit[handle] then
            local ok = game.outline(actors[handle], true)
            say("outline: on " .. (handle:match("(%d+)$") or "?") .. (ok and "" or " FAILED"))
            if ok then lit[handle] = true end
        end
    end
    for handle in pairs(lit) do
        if not want[handle] then
            local ok = game.outline(actors[handle], false)
            say("outline: off " .. (handle:match("(%d+)$") or "?") .. (ok and "" or " FAILED"))
            lit[handle] = nil
        end
    end
    if spot and not aimLogged then
        local n = 0
        for _ in pairs(want) do n = n + 1 end
        say(string.format("outline: aiming at %.0f, %.0f, %d of your minions inside", spot.x, spot.y, n))
    end
    aimLogged = spot ~= nil
end
host.loop(config.outlineMs, function() try("outline", updateOutline) end)

-- When each creature last hit or was hit by one of your minions (Rupture's targets; filled by watchHits).
local foughtAt = {}

-- Soul Rupture (SPEC 2, P21): the minions inside the circle you aimed explode at once. We pick the targets one by one, so players,
-- buildings and your other minions can't be hit (SPEC 5 rule 1).
local detonate
local function castRupture(spot)
    local inside = nil
    local t = game.clock()
    if t - circleSeenAt <= 1 then
        local chosen = minions.glowedRecently(glowedAt, circleSeenAt, config.ruptureGraceSeconds)
        glowedAt = {}
        say("Soul Rupture: taking the minions that glowed")
        inside = function(handle) return chosen[handle] == true end
    elseif spot and spot.x then
        local metresOf = function(handle)
            local metres = game.metresTo(actors[handle], spot)
            say(string.format("Soul Rupture: your %s is %s m from where you aimed (circle %s m)", handle:match("(%d+)$") or "?",
                metres and string.format("%.1f", metres) or "?", config.ruptureCircleM))
            return metres
        end
        local set = minions.inCircle(registry, metresOf, config.ruptureCircleM + config.ruptureBodyM)
        inside = function(handle) return set[handle] == true end
    else say("Soul Rupture: no aim spot; taking every minion") end
    local group, why = minions.ruptureGroup(registry, inside)
    if not group then
        return refuse("Rupture", "Soul Rupture", why == "no minion in the circle" and messages.noMinionInCircle()
            or messages.noMinionToRupture(), why)
    end
    -- Chosen at the click, set off when the cast animation hits, as Splinter's logs pop (Neal, 15:33: "not right
    -- when you click that feels awkward").
    local delay = game.ruptureBlastAt or config.ruptureDelaySeconds
    say(string.format("Soul Rupture: %d chosen; blast in %.2f s", #group, delay))
    local fired = false
    host.loop(math.max(1, math.floor(delay * 1000)), function()
        if fired then return true end
        fired = true
        try("Soul Rupture blast", function() detonate(group) end)
        return true
    end)
end

-- Sets off the minions chosen by castRupture that are still out.
detonate = function(chosen)
    local group = {}
    for _, g in ipairs(chosen) do if minions.get(registry, g.handle) then table.insert(group, g) end end
    if #group == 0 then return say("Soul Rupture: the chosen minions are gone") end
    local blasts, targets = {}, {}
    for _, g in ipairs(group) do
        local keys = {}
        for _, h in ipairs(game.exists(actors[g.handle]) and game.hostilesNear(config.ruptureRadiusM, actors[g.handle],
            function(attitude, key) return rules.isFoe(attitude, foughtAt[key], now) end) or {}) do
            targets[h.key] = h.actor
            table.insert(keys, h.key)
        end
        table.insert(blasts, { damage = rules.ruptureDamage(roster.byId(g.monsterId).powerLevel, g.share), targets = keys })
    end
    local hits = minions.blastHits(registry, blasts)
    -- Aimed, so it always goes off, even with no enemy near (Neal, 2026-12-21: "you highlight then boom").
    say("Soul Rupture: " .. #group .. " exploding, " .. #hits .. " enemies in reach")
    checking = { at = now + 1, before = game.healthSnapshot(25), hit = {} }
    for _, g in ipairs(group) do
        checking.hit[g.handle] = true
        game.ruptureEffect(actors[g.handle])
        dismiss(g.handle, "Soul Rupture")
    end
    for _, h in ipairs(hits) do
        local before = game.healthOf(targets[h.key])
        checking.hit[h.key] = true
        if type(before) == "number" and before <= h.damage then ruptured[h.key] = true end
        local ok, err = game.hurt(targets[h.key], h.damage, "health")
        if not ok then ruptured[h.key] = nil end
        say(string.format("Soul Rupture: %s takes %.0f of %s health%s", h.key:match("([^.]+)$"), h.damage, tostring(before),
            ok and "" or (": FAILED, " .. tostring(err))))
    end
end
function commands.rupture() castRupture() end    -- test tool: the same thing without the spell

local function checkRupture()
    if not checking or now < checking.at then return end
    local c = checking
    checking = nil
    local safeCount = 0
    for key, b in pairs(c.before) do
        if not c.hit[key] then
            local after = game.exists(b.actor) and game.healthOf(b.actor) or nil
            if after and b.health and after >= b.health then safeCount = safeCount + 1
            else say(string.format("rupture check: %s (attitude %s) went %s -> %s", b.name, b.attitude, tostring(b.health), tostring(after))) end
        end
    end
    say(string.format("rupture check: %d others nearby lost nothing", safeCount))
end

-- Probe (M4 countdown): "buffs" gives a potion, a drink and a meal; "trace" logs what the game shows while they run.
local tracing = nil          -- { ends, seen = key -> what, liveAt }
local TRACE_SECONDS, TRACE_LINES = 180, 400
function commands.trace()
    tracing = { ends = now + TRACE_SECONDS, seen = {}, liveAt = now, next = now, lines = 0 }
    say(string.format("trace: watching timed effects for %d s", TRACE_SECONDS))
end
-- complexity: a probe that diffs the game's timed effects each half second (new, changed, gone, live) with a line cap.
-- Risk: log noise only, and only after the debug 'trace' command. Not covered by any test.
local function runTrace()
    local t = tracing
    if not t or now < t.next then return end
    if now > t.ends or t.lines > TRACE_LINES then tracing = nil; return say("trace: finished") end
    t.next = now + 0.5
    local function put(line) t.lines = t.lines + 1; say("trace: " .. line) end
    local found, showLive = game.timedEffects(), now >= t.liveAt
    if showLive then t.liveAt = now + 5 end
    local first = next(t.seen) == nil         -- what was already there is remembered, not logged (about 50 perks)
    for key, f in pairs(found) do
        if first and key:find("^effect") then
            t.seen[key] = f.what
        elseif t.seen[key] ~= f.what then
            put((t.seen[key] and "changed " or "new ") .. key .. ": " .. f.what .. (f.live and " | " .. f.live or ""))
            t.seen[key] = f.what
        elseif showLive and f.live and f.what:find("visible=true", 1, true) then
            put("live " .. (key:match("([^.:]+)$") or key) .. ": " .. f.live)
        end
    end
    for key in pairs(t.seen) do
        if not found[key] then t.seen[key] = nil; put("gone " .. key) end
    end
end

-- Probe P21: hurt the nearest hostile monster that isn't ours. hurt = Unreal's damage call; hurt health = set its
-- health; hurt kill = the same, enough to kill it (who gets the XP and drops?).
local hurting = nil          -- { actor, key, before, at }: read its health again a moment later
function commands.hurt(arg)
    local target = nil
    for _, h in ipairs(game.hostilesNear(25)) do
        if not target and not minions.get(registry, h.key) then target = h end
    end
    if not target then return say("hurt: no hostile monster within 25 m") end
    local before, most = game.healthOf(target.actor)
    if type(before) ~= "number" then return say("hurt: can't read its health") end
    local amount = arg == "kill" and before or math.min(10, before / 2)
    say(string.format("hurt: %s, %.0f m away, health %.1f of %s", target.key:match("([^.]+)$"), target.metres, before, tostring(most)))
    local done, err = game.hurt(target.actor, amount, arg and "health" or "damage")
    say(string.format("hurt: asked for %.1f: %s", amount, done and tostring(done) or err))
    hurting = { actor = target.actor, before = before, at = now + 1 }
end
local function watchHurt()
    if not hurting or now < hurting.at then return end
    local h = hurting
    hurting = nil
    if not game.exists(h.actor) then return say("hurt: the monster is gone") end
    say(string.format("hurt: health %.1f -> %s, dead=%s", h.before, tostring((game.healthOf(h.actor))), tostring(game.isDead(h.actor))))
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

-- Probe (peaceful animals): which targeting functions exist, then what each minion is targeting, every second for
-- 20 s. Read-only.
local targetWatch = nil
function commands.targets()
    local found = game.targetFunctions()
    say("targets: functions found: " .. (#found > 0 and table.concat(found, ", ") or "none"))
    targetWatch = { untilT = now + 20, next = now }
end
local function watchTargets()
    if not targetWatch or now < targetWatch.next then return end
    if now > targetWatch.untilT then targetWatch = nil return say("targets: watch finished") end
    targetWatch.next = now + 1
    for _, m in ipairs(minions.all(registry)) do
        say(string.format("targets: %s %s: %s", m.kind, m.handle:match("(%d+)$") or "?", game.targetInfo(actors[m.handle])))
    end
end

-- Peaceful animals (SPEC 4): a minion going for a creature that was neutral to you when first seen, and hasn't
-- attacked you or a minion lately, is ordered back to you. Whether the order beats the chase is UNPROBED.
local peacefulSeen = {}      -- creature -> true once seen neutral to you
local attackedUsAt = {}      -- creature -> when it last hit you or a minion
local calledOffAt = {}       -- minion -> when it was last called off
local stoppedAt = {}         -- minion -> when its AI was stopped to call it off
-- complexity: wakes minions stopped earlier, then calls off any minion chasing a creature that was peaceful to you.
-- Risk: a minion left frozen or one attacking animals. leaveAlone and wakeBrain are unit tested; no selftest.
local function keepPeace()
    for handle, at in pairs(stoppedAt) do
        local actor = actors[handle]
        if not minions.get(registry, handle) or not game.exists(actor) then stoppedAt[handle] = nil
        elseif rules.wakeBrain(at, now, game.distanceToPlayer(actor)) then
            stoppedAt[handle] = nil
            say(string.format("peace: your minion %s thinks again (AI running %s)", handle:match("(%d+)$") or "?",
                tostring(game.setThinking(actor, true))))
        end
    end
    if not config.leavePeacefulAlone or minions.count(registry) == 0 then return end
    for _, m in ipairs(minions.all(registry)) do
        local actor = actors[m.handle]
        local target = game.exists(actor) and not stoppedAt[m.handle] and game.currentTarget(actor) or nil
        local key = target and game.keyOf(target)
        if key and not minions.get(registry, key) then
            if peacefulSeen[key] == nil then peacefulSeen[key] = game.attitudeToPlayer(target) == "1" end
            if rules.leaveAlone(peacefulSeen[key], attackedUsAt[key], now) and now - (calledOffAt[m.handle] or -10) >= 1 then
                calledOffAt[m.handle] = now
                local running = game.setThinking(actor, false)
                if running == false then stoppedAt[m.handle] = now end
                local here = game.playerPosition()
                local status = here and game.walkTo(actor, { x = here.X, y = here.Y, z = here.Z })
                say(string.format("peace: called your %s %s off %s (AI running %s, walk order %s)", m.kind, m.handle:match("(%d+)$") or "?",
                    (key:match("BP_AI_(.-)_Character") or "a creature") .. " " .. (key:match("(%d+)$") or "?"), tostring(running), tostring(status)))
            end
        end
    end
end

-- P22: a minion far from you, standing still with nothing to fight, has given up following (in a crowd they block each
-- other at rocks and go idle for good). After a few seconds it is ordered back to you, and again while it stays stuck.
local stuckSince = {}        -- minion -> when it was first seen stuck
local nudgedAt = {}          -- minion -> when it was last ordered back
local function unstick()
    local seen = {}
    for _, m in ipairs(minions.all(registry)) do
        local actor = actors[m.handle]
        local speed, metres = game.motion(actor)
        if speed and rules.crowdStuck(speed, metres) and not game.currentTarget(actor) then
            seen[m.handle] = true
            stuckSince[m.handle] = stuckSince[m.handle] or now
            if rules.shouldNudge(stuckSince[m.handle], nudgedAt[m.handle], now) then
                nudgedAt[m.handle] = now
                local here = game.playerPosition()
                local status, err = nil, "you have no position"
                if here then status, err = game.walkTo(actor, { x = here.X, y = here.Y, z = here.Z }) end
                say(string.format("unstick: ordered your %s %s back from %.1f m (stuck %.0f s; walk order %s)", m.kind,
                    m.handle:match("(%d+)$") or "?", metres, now - stuckSince[m.handle], tostring(status or err)))
            end
        end
    end
    for handle in pairs(stuckSince) do if not seen[handle] then stuckSince[handle], nudgedAt[handle] = nil, nil end end
end

-- Probe (peaceful animals): the effects on each minion, and the follower data's summon effect.
function commands.effects()
    for _, m in ipairs(minions.all(registry)) do
        say(string.format("effects: %s %s: %s", m.kind, m.handle:match("(%d+)$") or "?", table.concat(game.effectsOn(actors[m.handle]), "; ")))
    end
    for _, m in ipairs(minions.all(registry)) do say("effects: controller " .. game.controllerParts(actors[m.handle])) end
    if minions.count(registry) == 0 then say("effects: no minion out") end
end

-- Probe (peaceful animals): "peace" hides every creature near you that is neutral to you from targeting
-- (bIsTargetable), every 2 s, so we can see whether minions then leave them alone; "peace off" undoes it.
local peaceful = nil         -- key -> actor, while the probe runs
local peaceNext = 0
function commands.peace(arg)
    if arg == "off" then
        local n = 0
        for _, actor in pairs(peaceful or {}) do if game.setTargetable(actor, true) then n = n + 1 end end
        peaceful = nil
        return say("peace: off, " .. n .. " creatures targetable again")
    end
    peaceful, peaceNext = peaceful or {}, 0
    say("peace: on; creatures neutral to you within 40 m are hidden from targeting")
end
local function watchPeace()
    if not peaceful or now < peaceNext then return end
    peaceNext = now + 2
    local names = {}
    for _, n in ipairs(game.neutralsNear(40)) do
        if not minions.get(registry, n.key) and not peaceful[n.key] then
            if game.setTargetable(n.actor, false) then
                peaceful[n.key] = n.actor
                table.insert(names, (n.key:match("BP_AI_(.-)_Character") or "creature") .. " " .. (n.key:match("(%d+)$") or "?"))
            end
        end
    end
    if #names > 0 then say("peace: hid " .. table.concat(names, ", ")) end
end

-- Test tool: raise one skill to the test level, e.g. "maxskill Woodcutting" to unlock Splinter. Never lowers a skill.
function commands.maxskill(arg)
    local want = (arg or ""):lower()
    if want == "" then return say("maxskill: give a skill name, e.g. maxskill Woodcutting") end
    for _, s in ipairs(game.skills()) do
        if tostring(s.name):lower() == want then
            if type(s.xp) ~= "number" or s.xp >= config.test.combatXP then return say("maxskill: " .. s.name .. " is already level " .. tostring(s.level)) end
            local after, err = game.awardSkillXP(s.path, config.test.combatXP - s.xp)
            return say(string.format("maxskill: %s was level %s, %s", s.name, tostring(s.level), after and ("now " .. after .. " XP") or err))
        end
    end
    say("maxskill: no skill called " .. arg)
end

-- Test tool: more health and higher combat skills, so farming goes faster. Skills are never lowered.
function commands.tough()
    local wanted = {}
    for _, name in ipairs(config.test.combatSkills) do wanted[name] = true end
    for _, s in ipairs(game.skills()) do
        if wanted[s.name] and type(s.xp) == "number" and s.xp < config.test.combatXP then
            local after, err = game.awardSkillXP(s.path, config.test.combatXP - s.xp)
            say(string.format("tough: %s was level %s (%d XP), %s", s.name, tostring(s.level), s.xp, after and ("now " .. after .. " XP") or err))
        end
    end
    for _, s in ipairs(game.skills()) do say(string.format("tough: skill %s level %s, %s XP", s.name, tostring(s.level), tostring(s.xp))) end
    local health, max, before = game.boostHealth(config.test.maxHealth)
    say(health and string.format("tough: health %.0f of %.0f (maximum was %.0f)", health, max, before)
        or ("tough: health unchanged: " .. tostring(max)))
end

function commands.dismiss() dismissAll("dismissed") end

-- Test command (P9): toggle guaranteed drops for monsters seen from now on.
function commands.dropall()
    dropAll = not dropAll
    say("dropall: " .. (dropAll and "on, every new hostile monster drops a wisp, and a family member its skull" or "off, normal chances"))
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

-- Probe P22 Crowd: "crowd N" adds N friendly goblins as a horde (not counted against the cap), and from then on
-- logs the frame rate every few seconds; "crowd 0" only measures; "crowd off" stops measuring ("dismiss" clears them).
local frames = nil           -- { deltas, next } while measuring
function hordeCount()
    local n = 0
    for _, m in ipairs(minions.all(registry)) do if m.kind == "horde" then n = n + 1 end end
    return n
end
function commands.crowd(arg)
    if arg == "off" then frames = nil; return say("crowd: measuring stopped") end
    local n = tonumber(arg) or config.crowdStep
    local row = roster.byId("goblin_warrior")
    for i = 1, n do
        enqueue({ row = row, kind = "horde", seconds = config.crowdSeconds,
            onFail = function(reason) say("crowd: goblin " .. i .. " failed: " .. reason) end })
    end
    say(string.format("crowd: adding %d goblins, %d horde out now", n, hordeCount()))
    if frames then return end
    frames = { deltas = {}, next = now + config.crowdReportSeconds }
    host.loop(1, function()
        if not frames then return true end
        local d = game.frameSeconds()
        if d then table.insert(frames.deltas, d) end
    end)
end
-- Test tool (2026-12-23): "big <roster id>" summons that monster as your minion for 2 minutes, through its row's own
-- follower data asset (default dragon_green); the log names what appeared.
function commands.big(arg)
    local row = roster.byId(arg or "dragon_green")
    if not row then return say("big: give a roster id, e.g. dragon_green or goblin_warrior") end
    enqueue({ row = row, kind = "skull", seconds = 120,
        onDone = function(handle)
            local hp, most = game.healthOf(actors[handle])
            say(string.format("big: %s appeared as %s, health %s of %s", row.id, game.shortName(actors[handle]), tostring(hp), tostring(most)))
        end,
        onFail = function(reason) say("big: " .. row.id .. " failed: " .. reason) end })
    say("big: summoning a " .. row.name)
end
-- Probe: a minion locked on to an enemy but standing idle deals it 1 damage, to start the fight (game.provoke).
-- Then watches targets for 20 s, so the log shows whether the minion moved in and whom each side is hurt by.
function commands.provoke()
    local any = false
    for _, m in ipairs(minions.all(registry)) do
        any = true
        local target, why = game.provoke(actors[m.handle])
        say(string.format("provoke: %s %s -> %s", m.kind, m.handle:match("(%d+)$") or "?",
            target and ("hit " .. game.shortName(target) .. " for 1") or why))
    end
    if not any then return say("provoke: no minions") end
    targetWatch = { untilT = now + 20, next = now }
end
-- Probe: the Dark Altar's soul glow on every minion, in a colour (game.glow). Test colours only; the real ones come
-- with the wisp art. Usage: glow <name> [brightness] or glow <r> <g> <b> [brightness]; brightness multiplies the
-- edge's glow strength (default 1); the body always stays at the original strength. The body is always config.soulBodyColour; the colour named is the edge.
local GLOW_COLOURS = { purple = { 0.6, 0.1, 1.0 }, red = { 1.0, 0.05, 0.05 }, green = { 0.1, 1.0, 0.2 },
    blue = { 0.1, 0.3, 1.0 }, gold = { 1.0, 0.7, 0.05 }, orange = { 1.0, 0.4, 0.0 }, white = { 1.0, 1.0, 1.0 }, cyan = { 0.0, 0.9, 1.0 } }
function commands.glow(arg)
    arg = arg or "gold"
    local name, bright = arg:match("^(%a+)%s*([%d.]*)$")
    local rgb = name and GLOW_COLOURS[name]
    if not rgb then
        local r, g, b
        r, g, b, bright = arg:match("^([%d.]+)%s+([%d.]+)%s+([%d.]+)%s*([%d.]*)$")
        if r then rgb = { tonumber(r), tonumber(g), tonumber(b) } end
    end
    bright = tonumber(bright) or 1
    if not rgb then return say("glow: give purple, red, green, blue, gold, orange, white, cyan or three numbers") end
    say("glow: " .. game.soulOverlayParams())
    local any = false
    for _, m in ipairs(minions.all(registry)) do
        any = true
        say(string.format("glow: %s %s: %s", m.kind, m.handle:match("(%d+)$") or "?", game.glow(actors[m.handle], rgb, bright, config.soulBodyColour)))
    end
    if not any then say("glow: no minions") end
end
-- Probe P22: which of the game's AI lists each minion is in (the crowd froze at 25, 2026-12-22).
function commands.aiload()
    local keys = {}
    for _, m in ipairs(minions.all(registry)) do table.insert(keys, m.handle) end
    local load, err = game.aiLoad(keys)
    if not load then return say("aiload: " .. err) end
    local parts = {}
    for label, n in pairs(load.lists) do table.insert(parts, label .. " " .. tostring(n)) end
    table.sort(parts)
    say("aiload: " .. table.concat(parts, "; "))
    for _, line in ipairs(load.managers) do say("aiload: movement " .. line) end
    for _, m in ipairs(minions.all(registry)) do
        local speed, metres = game.motion(actors[m.handle])
        say(string.format("aiload: %s %s: %s; speed %s cm/s, %s m from you", m.kind, m.handle:match("(%d+)$") or "?",
            load.member[m.handle], speed and string.format("%.0f", speed) or "?", metres and string.format("%.1f", metres) or "?"))
        if speed and rules.crowdStuck(speed, metres) then
            say(string.format("aiload: STUCK %s: %s", m.handle:match("(%d+)$") or "?", game.stuckInfo(actors[m.handle])))
        end
    end
end
local function reportFrames()
    if not frames or now < frames.next then return end
    local fps, worst = rules.frameStats(frames.deltas)
    local moving, stuck = 0, 0
    for _, m in ipairs(minions.all(registry)) do
        local speed, metres = game.motion(actors[m.handle])
        if speed and speed >= config.crowdStillSpeed then moving = moving + 1 end
        if speed and rules.crowdStuck(speed, metres) then stuck = stuck + 1 end
    end
    say(string.format("crowd: %d minions out (%d horde), %d moving, %d stuck, %s fps, worst frame %s ms, %d samples",
        minions.count(registry), hordeCount(), moving, stuck, fps and string.format("%.0f", fps) or "?",
        worst and string.format("%.0f", worst * 1000) or "?", #frames.deltas))
    frames.deltas, frames.next = {}, now + config.crowdReportSeconds
end

-- Test tool (P22 battle): "enemies N" spawns N hostile goblin warriors ahead of you, in rows of 5, 2 m apart.
local lastEnemies = {}
function commands.enemies(arg)
    local n, made = tonumber(arg) or config.enemiesStep, 0
    local row = roster.byId("goblin_warrior")
    lastEnemies = {}
    for i = 0, n - 1 do
        local rank, file = i // 5, i % 5
        local actor, err = game.spawnHostile(row, config.enemiesAheadM + rank * 2, (file - 2) * 2)
        if actor then made = made + 1; table.insert(lastEnemies, actor) else say("enemies: goblin " .. (i + 1) .. " failed: " .. err) end
    end
    say(string.format("enemies: %d of %d hostile goblin warriors appeared %d m ahead", made, n, config.enemiesAheadM))
end

-- Test tool (M4): "boss" spawns the Garou King and logs its health as it drops.
local boss = nil             -- { actor, health, next }
function commands.boss()
    local actor, err = game.spawnHostile(game.TEST_BOSS, 20)
    if not actor then return say("boss: " .. err) end
    boss = { actor = actor, next = now + 1 }
    say("boss: the Garou King appeared 20 m ahead")
end
local function watchBoss()
    if not boss or now < boss.next then return end
    boss.next = now + 1
    if not game.exists(boss.actor) then boss = nil; return say("boss: gone") end
    local health, most = game.healthOf(boss.actor)
    if health == boss.health then return end
    say(string.format("boss: health %s of %s, power level %s, attitude %s", tostring(health), tostring(most),
        tostring(game.powerLevelOf(boss.actor)), tostring(game.attitudeToPlayer(boss.actor))))
    boss.health = health
    if game.isDead(boss.actor) then boss = nil; say("boss: dead") end
end

-- Probe: "friends" asks the game which of our minions (and the boss) can damage each other, then counts for 60 s how
-- often the game asks by itself.
local asking = nil           -- { ends, next }
function commands.friends()
    local ok, err = game.watchFriendQuestions()
    say("friends: hook " .. (ok and "on" or ("failed: " .. tostring(err))))
    game.friendQuestions()
    local list = {}
    for _, m in ipairs(minions.all(registry)) do table.insert(list, { name = "minion " .. (m.handle:match("(%d+)$") or "?"), actor = actors[m.handle] }) end
    if boss then table.insert(list, { name = "boss", actor = boss.actor }) end
    for _, a in ipairs(list) do
        for _, b in ipairs(list) do
            if a ~= b then say(string.format("friends: %s can damage %s: %s", a.name, b.name, game.canDamage(a.actor, b.actor))) end
        end
    end
    say("friends: our own calls reached the hook " .. game.friendQuestions() .. " times")
    asking = ok and { ends = now + 60, next = now + 5 } or nil
end
local function watchFriends()
    if not asking or now < asking.next then return end
    asking.next = now + 5
    say("friends: the game asked " .. game.friendQuestions() .. " times in 5 s")
    if now >= asking.ends then asking = nil; say("friends: watch finished") end
end

-- Our minions' swings catch each other (SPEC 5 rule 1), and the game gives no way to stop it (friends probe), so what
-- a stray swing took is given back. Also logs every hit on them and who was within reach.
local lastHealth = {}
local strays = {}            -- victim -> { amount, until_ }: the loss can show a tick after the hit
local function whose(key)
    return (minions.get(registry, key) and "OURS " or "") .. (key:match("BP_AI_(.-)_Character") or key) .. " " .. (key:match("(%d+)$") or "")
end
-- complexity: sorts each new hit by who hit whom for the selftest counts, fight times and peace, then gives back
-- stray-hit health. Risk: a missed give-back or a wrong count; covered by selftests guard, player, building, roster.
local function watchHits()
    if minions.count(registry) > 0 then
        for _, h in ipairs(game.newHits(config.leashM)) do
            local byOurs, onOurs = minions.get(registry, h.by) ~= nil, minions.get(registry, h.victim) ~= nil
            if byOurs and not onOurs and h.victim then foughtAt[h.victim] = now end
            if onOurs and not byOurs and h.by then foughtAt[h.by] = now end
            if (onOurs or h.victim == "YOU") and not byOurs and h.by then attackedUsAt[h.by] = now end
            if st then
                if byOurs and onOurs then st.ownHits, st.ownDamage = st.ownHits + 1, st.ownDamage + (h.amount or 0) end
                if h.victim and h.victim:find("^BUILDING ") then
                    -- A guarded piece still logs the hit, "for 0" (20:50): only a hit that does damage counts against us.
                    if byOurs and (h.amount or 0) > 0 then st.oursHitBuildings = st.oursHitBuildings + 1
                    elseif byOurs then st.oursBlockedOnBuildings = st.oursBlockedOnBuildings + 1
                    else st.othersHitBuildings = st.othersHitBuildings + 1 end
                elseif h.victim == "YOU" then
                    if byOurs then st.oursHitYou = st.oursHitYou + 1 else st.othersHitYou = st.othersHitYou + 1 end
                elseif onOurs and not byOurs then st.enemyHits = st.enemyHits + 1
                elseif byOurs then st.oursHits = st.oursHits + 1 end
            end
            if byOurs and onOurs then
                local s = strays[h.victim]
                strays[h.victim] = { amount = (s and s.amount or 0) + (h.amount or 0), until_ = now + 0.5 }
            end
            say(string.format("attack: %s hit %s for %.0f (%.1f m from the recorded spot)%s", whose(h.by), whose(h.victim), h.amount or -1,
                h.metres, minions.get(registry, h.by) and minions.get(registry, h.victim) and " <- OUR OWN" or ""))
        end
    end
    local seen = {}
    for _, m in ipairs(minions.all(registry)) do
        local actor = actors[m.handle]
        local health = game.exists(actor) and game.healthOf(actor) or nil
        local before = lastHealth[m.handle]
        if health and before and health < before then
            local near = {}
            for _, a in ipairs(game.around(actor, 5)) do
                table.insert(near, string.format("%s %s %.1f m (sees it %s, seen %s)", minions.get(registry, a.key) and "OURS" or "other",
                    (a.key:match("BP_AI_(.-)_Character") or "creature") .. " " .. (a.key:match("(%d+)$") or "?"), a.metres, a.seesMe, a.iSee))
            end
            say(string.format("hit: your %s %s lost %.0f, %.0f left; near: %s", m.kind, m.handle:match("(%d+)$") or "?", before - health,
                health, #near > 0 and table.concat(near, "; ") or "nobody"))
            local back = rules.giveBack(before - health, strays[m.handle] and strays[m.handle].amount or 0)
            local after = back > 0 and game.heal(actor, back) or nil
            if after then
                say(string.format("stray hit: gave back %.0f to your %s %s, now %.0f", back, m.kind, m.handle:match("(%d+)$") or "?", after))
                if st then st.giveBacks = st.giveBacks + 1 end
                health, strays[m.handle] = after, nil
            end
        end
        seen[m.handle] = health
    end
    lastHealth = seen
    for key, s in pairs(strays) do if now > s.until_ then strays[key] = nil end end
end

-- Test tools: "weapon" gives a rune scimitar, "runes" gives 50 of each rune our spells use.
local function giveTestItems(kind, count)
    for _, path in ipairs(game.TEST_ITEMS[kind]) do
        local ok, err = game.giveItem(path, count)
        say(string.format("%s: %s x%d %s", kind, (path:match("([^.]+)$")), count, ok and "given" or ("failed: " .. err)))
    end
end
function commands.luck()
    nextRaiseSure, nextRecoverySure = true, true
    say("luck: your next Second Chance on a body will work, and your next skull minion to run out of time leaves a wisp")
end
function commands.buffs() giveTestItems("buffs", 2) end
function commands.weapon() giveTestItems("weapon", 1) end
function commands.staff() giveTestItems("staff", 1); giveTestItems("staffRunes", 200) end    -- fire spells near our minions
function commands.dragon() giveTestItems("dragon", 1); giveTestItems("food", 5) end
function commands.meal() giveTestItems("food", 5); giveTestItems("water", 5) end    -- food and water only, no gear
function commands.axe() giveTestItems("axe", 1) end
-- Test tools (Dark Altar look, 2026-12-23): "bones" gives 5 of each family's ensouled remains; "prayer [level]" raises
-- Prayer to that level (default 99) so every reanimation tier is open; "altar" puts the Dark Altar in front of you,
-- "altar off" takes it away.
function commands.bones() giveTestItems("ensouled", 5) end
-- Test tool (P28, 2026-12-31): "skulls" gives one skull of every family, so the recipe gate can open every region's
-- tab on the Ossuary Altar. Whether a given item counts as picked up (HasPickedUpItem) is what the gate log shows.
function commands.skulls()
    local names = {}
    for name in pairs(roster.families) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
        local ok, err = game.giveItem(roster.families[name].skull, 1)
        say(string.format("skulls: %s %s", name, ok and "given" or ("failed: " .. tostring(err))))
    end
    checkRecipes(true)
end
local function prayerLevel()
    for _, s in ipairs(game.skills()) do if s.name == "Prayer" then return s end end
end
function commands.prayer(arg)
    local want = math.tointeger(tonumber(arg) or 99) or 99
    local s = prayerLevel()
    if not s then return say("prayer: no Prayer skill on this character") end
    local step, tries = 1000, 0
    while (s.level or 0) < want and tries < 40 do
        local _, err = game.awardSkillXP(s.path, step)
        if err then return say("prayer: " .. err) end
        step, tries = step * 2, tries + 1
        s = prayerLevel()
    end
    say(string.format("prayer: level %s, %s XP", tostring(s.level), tostring(s.xp)))
end
local altar = nil
function commands.altar(arg)
    if game.exists(altar) then game.remove(altar); altar = nil; say("altar: removed") end
    if arg == "off" then return end
    local a, err = game.spawnAhead(game.TEST_ALTAR, 4)
    altar = a
    say(a and "altar: Dark Altar placed 4 m ahead. Drop ensouled remains on it, then use it" or ("altar: " .. err))
end      -- P24: a stone axe, to try on an oak
-- Test tool (P24): show the level warning, which a high-level character can't trigger with a goblin.
-- warn [1-4] picks the notification tag; warn fixed shows the game's own axe warning, as a control.
function commands.warn(arg)
    if arg == "fixed" then
        return say("warn fixed: " .. (game.warnFixed(game.WARN_TAGS[1]) and "sent" or "failed"))
    end
    local tag = game.WARN_TAGS[tonumber(arg) or 1]
    if not tag then return say("warn: give 1-" .. #game.WARN_TAGS .. ", or fixed") end
    local row = roster.byId("goblin_warrior")
    local text = messages.tooStrong(row.name, rules.levelForPower(row.powerLevel))
    say("warn: " .. text .. " [" .. tag .. "]" .. (game.warn(text, tag) and " (sent)" or " (failed)"))
end
-- Test tool (P8; SPEC 4 since 2026-12-23): 4 wisps of every region, 1 skull of every family, and 1 soulbearer
-- skull of each enabled monster.
function commands.items()
    local function give(what, path, count)
        local ok, err = game.giveItem(path, count)
        say(string.format("items: %s x%d %s", what, count, ok and "given" or ("failed: " .. err)))
    end
    for region, path in ipairs(roster.wisps) do give("region " .. region .. " wisp", path, 4) end
    for id, family in pairs(roster.families) do give(id .. " skull", family.skull, 1) end
    for _, row in ipairs(roster.rows) do
        if row.enabled and row.items then give(row.id .. " soulbearer", row.items.soulbearer, 1) end
    end
end
function commands.rows()                -- probe: the pictures on the open Skills page
    local rows = game.skillRows()
    say("rows: " .. #rows .. " on screen")
    for _, r in ipairs(rows) do say("rows: " .. r) end
end
function commands.altarcost() giveTestItems("altarCost", 20) end    -- stone and undead bones for the Ossuary Altar (P27)
function commands.logs() giveTestItems("logs", 50) end       -- ash logs, to build next to a blast (P21)
-- Test tool (P29): everything to build a Mystic Forge, where the Skillcapes are crafted.
function commands.forge() giveTestItems("forgeBronze", 6); giveTestItems("logs", 20); giveTestItems("forgeThread", 8); giveTestItems("forgeCore", 1) end
function commands.runes() giveTestItems("runes", 50) end
-- Test tool (P10): a station's own build cost, read from the game's data, given to you.
-- station [workbench|altar|ossuary|crate], default workbench.
function commands.station(arg)
    local path = game.TEST_BUILDINGS[arg or "workbench"]
    if not path then return say("station: workbench, altar, ossuary or crate") end
    local cost, err = game.buildingCost(path)
    if not cost then return say("station: " .. err) end
    for _, c in ipairs(cost) do
        local ok, why = game.giveItem(c.path, c.amount)
        say(string.format("station: %s x%d %s", (c.path:match("([^.]+)$")) or "?", c.amount, ok and "given" or ("failed: " .. why)))
    end
end
-- M3 probe (P11): list item-use functions to hook. Read-only.
-- Probes (M5 recipe gate, 2026-12-28), read-only: "probefns Recipe Unlock" lists Dominion functions whose names hold
-- any of the words; "recipes" reads your learned-recipe sets.
function commands.probefns(arg)
    local words = {}
    for w in tostring(arg or ""):gmatch("%S+") do table.insert(words, w) end
    if #words == 0 then return say("probefns: give one or more words, e.g. probefns Recipe Unlock") end
    local lines = game.probeFunctions(words)
    say(string.format("probefns: %d function(s)", #lines))
    for _, l in ipairs(lines) do say("  " .. l) end
end
function commands.recipegate() checkRecipes(true) end    -- logs every recipe's state now
-- Test tools (P29, throwaway characters only): "trimcape" grants the trimmed Skillcape's recipe, which has no rule of
-- its own yet (step 2); "forgetcape" takes the plain one away again so the gate can grant it anew.
function commands.trimcape()
    local ok, err = game.unlockRecipe(config.skillcape.trimmedRecipe)
    say("trimcape: " .. (ok and "unlocked" or ("FAILED, " .. tostring(err))))
end
function commands.forgetcape()
    local ok, err = game.forgetRecipe(config.skillcape.recipe)
    say("forgetcape: " .. (ok and "forgotten" or ("FAILED, " .. tostring(err))))
end
-- Test tool: "forgettrim" takes the trimmed cape's recipe away again, to retest its rule (P29 step 2).
function commands.forgettrim()
    local ok, err = game.forgetRecipe(config.skillcape.trimmedRecipe)
    say("forgettrim: " .. (ok and "forgotten" or ("FAILED, " .. tostring(err))))
end
-- Test tool, throwaway characters only: "forgetrecipe" takes the goblin recipe out of what you've learned.
function commands.forgetrecipe(arg)
    local row = roster.byId(arg or "goblin_warrior")
    if not (row and row.items and row.items.recipe) then return say("forgetrecipe: no recipe for " .. tostring(arg)) end
    local ok, err = game.forgetRecipe(row.items.recipe)
    say("forgetrecipe: " .. row.id .. (ok and ": forgotten" or (": FAILED, " .. tostring(err))))
end
function commands.recipes(arg)
    for _, l in ipairs(game.recipeProbe(arg or "Necromancy")) do say("recipes: " .. l) end
end
function commands.stations()
    for _, l in ipairs(game.stationProbe()) do say("stations: " .. l) end
end
function commands.probeuse()
    local lines = game.probeFunctions({ "UseItem", "ItemUse", "OnItemUsed", "StartItemUseAnimation", "ConsumeSuccess" })
    say(string.format("probeuse: %d function(s)", #lines))
    for _, l in ipairs(lines) do say("  " .. l) end
end

-- Probe (friendly fire, 2026-12-23): which game functions a hit passes through, so one between two of our minions can
-- be stopped before it lands. probedamage lists the candidates that exist; watchdamage hooks them all for 90 s and logs
-- each call (the first 5 per function in full, then counts). Watching only: nothing is changed.
function commands.probedamage()
    local found = game.damageFunctions()
    say(string.format("probedamage: %d function(s)", #found))
    for _, f in ipairs(found) do say("  " .. f.path .. "(" .. f.params .. ")") end
end
local damageWatch = nil
local damageFns = nil   -- the lookup takes ~13 s in game, so it is done once
function commands.watchdamage()
    damageFns = damageFns or game.damageFunctions()
    damageWatch = { untilT = now + 90, counts = {} }
    local hooked = 0
    for _, f in ipairs(damageFns) do
        local path = f.path
        local ok, err = host.hook(path, function(self, ...)
            if not damageWatch or now > damageWatch.untilT then return end
            local n = (damageWatch.counts[path] or 0) + 1
            damageWatch.counts[path] = n
            if n <= 5 then
                say(string.format("watchdamage: %s on %s: %s", path:match(":(.+)$"), game.shortName(select(2, pcall(function() return self:get() end))),
                    game.describeArgs(...)))
            end
        end)
        if ok then hooked = hooked + 1 else say("watchdamage: can't hook " .. path .. ": " .. tostring(err):sub(1, 80)) end
    end
    say(string.format("watchdamage: watching %d function(s) for 90 s; start a fight with two minions close together", hooked))
end
local function watchDamage()
    if damageWatch and now > damageWatch.untilT then
        for path, n in pairs(damageWatch.counts) do say(string.format("watchdamage: %s called %d time(s)", path, n)) end
        if next(damageWatch.counts) == nil then say("watchdamage: none of them were called") end
        say("watchdamage: finished")
        damageWatch = nil
    end
end

-- Probe (friendly fire, 2026-12-23): "probemods" lists the damage modifiers on you and each minion. "probemods add"
-- also gives your goblin minion (else your newest) the game's DA_ExcludeAIDamage and counts its ModifyDamage calls for 90 s: if the game
-- runs a modifier added this late, that minion takes nothing from any creature (enemies too), so it's only a test.
-- "probemods cdo" puts it on the goblin class's default object instead, so goblins spawned after start with it.
local modWatch = nil
-- complexity: a debug probe with three modes (list, add, cdo) and a temporary hook on the game's ModifyDamage.
-- Risk: debug command only (not in the release build); a test minion that takes no damage. Not covered by any test.
function commands.probemods(arg)
    local function show(name, actor)
        local list, info = game.damageModifiers(actor)
        say(string.format("probemods: %s: %s", name, list and (#list .. " [" .. table.concat(list, ", ") .. "] on " .. tostring(info)) or info))
    end
    show("you", game.playerPawn())
    local all = minions.all(registry)
    for _, m in ipairs(all) do show(m.kind .. " " .. tostring(m.monsterId) .. " " .. (m.handle:match("(%d+)$") or "?"), actors[m.handle]) end
    if arg == "cdo" then
        local goblin
        for _, m in ipairs(all) do if m.monsterId == "goblin_warrior" then goblin = actors[m.handle]; break end end
        if not goblin then return say("probemods: summon a goblin first; its class template is found from it") end
        for _, l in ipairs(game.addTemplateDamageModifier(goblin, game.EXCLUDE_AI_DAMAGE)) do say("probemods: " .. l) end
        say("probemods: now summon another goblin, probemods, then probemods add")
        return
    end
    if arg ~= "add" then return end
    local newest = all[#all]
    for _, m in ipairs(all) do if m.monsterId == "goblin_warrior" and m.kind ~= "copy" then newest = m; break end end
    if not newest then return say("probemods: no minion to add it to") end
    local list, err = game.addDamageModifier(actors[newest.handle], game.EXCLUDE_AI_DAMAGE)
    say(string.format("probemods: added to %s %s: %s", newest.monsterId, newest.handle:match("(%d+)$") or "?",
        list and (#list .. " [" .. table.concat(list, ", ") .. "]") or err))
    modWatch = { untilT = now + 90, calls = 0 }
    local path = "/Game/Gameplay/DamageModifiers/BP_DamageModifier_ExcludeAIDamage.BP_DamageModifier_ExcludeAIDamage_C:ModifyDamage"
    local ok, herr = host.hook(path, function(self, amount)
        if modWatch and now <= modWatch.untilT then
            modWatch.calls = modWatch.calls + 1
            if modWatch.calls <= 5 then
                say("probemods: ModifyDamage called, amount " .. tostring(select(2, pcall(function() return amount:get() end))))
            end
        end
    end)
    say("probemods: ModifyDamage hook " .. (ok and "on for 90 s; start a fight" or ("failed: " .. tostring(herr):sub(1, 100))))
end
local function watchMods()
    if modWatch and now > modWatch.untilT then
        say("probemods: ModifyDamage was called " .. modWatch.calls .. " time(s) in 90 s")
        modWatch = nil
    end
end

-- Test tool (P32): swaps in the scripts now on disk. Hooks and timers stay; minions are dismissed.
function commands.reload()
    local ok, why = host.reload()
    say(ok and ("reload: done" .. (why and (", but the old copy did not stop cleanly: " .. tostring(why)) or ""))
        or ("reload: nothing changed: " .. tostring(why)))
end

local function run(name, arg)
    local cmd = commands[name]
    if not cmd then return say("unknown command '" .. tostring(name) .. "'") end
    if name ~= "reload" and not game.isHost() then return say(name .. ": only the host can do this") end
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
    return text:match("^%s*(%d+)%s+([%w%-]+)%s*(.-)%s*$")
end

-- ---------------------------------------------------------------- tick
local ticks = 0
local stopped = false            -- set when a reload has replaced this copy

-- M3 P9: roll each enemy's drops once, a moment after it is first seen, so a minion of ours
-- (which appears as an ordinary monster) is registered first and never rolls (SPEC 4: no farming loops).
-- SPEC 4 (2026-12-23): a hostile creature drops a wisp of its region, a family member its family's skull.
-- complexity: queues newly seen creatures, then after a delay rolls and adds their wisp and skull drops.
-- Risk: drops on our own minions or none at all. rollSoulDrops is unit tested; no selftest (dropall, by hand).
local function rollNewDrops()
    for _, a in ipairs(game.takeNewlyAlive()) do toRoll[a.key] = { actor = a.actor, class = a.class, at = now } end
    for key, a in pairs(toRoll) do
        if now - a.at >= config.dropRollDelaySeconds then
            toRoll[key] = nil
            if not minions.get(registry, key) and game.exists(a.actor) then
                local family, factor = roster.familyOf(a.class)
                local kill = { powerLevel = game.powerLevelOf(a.actor), hostile = game.attitudeToPlayer(a.actor) == "2",
                    family = family, factor = factor }
                local got = rules.rollSoulDrops(kill, dropAll and 0 or math.random(), dropAll and 0 or math.random())
                for kind, what in pairs(got) do
                    local path = kind == "wisp" and roster.wisps[what] or what
                    local ok, info = game.addLootDrop(a.actor, path)
                    say(string.format("drop: %s (power %s) will drop a %s%s", a.class:match("([^/.]+)$"),
                        tostring(kill.powerLevel), kind == "wisp" and ("region " .. what .. " wisp") or (family.id .. " skull"),
                        ok and (" (additional loot now " .. tostring(info) .. ")") or (": FAILED, " .. tostring(info))))
                end
            end
        end
    end
end

-- Undying Bond (level 95, Neal 2026-12-31): one of your minions made a kill, so each of yours heals a share of its
-- maximum health. Returns how many were healed.
local function undyingBond(killer)
    local level = levelNow()
    if not level or level < config.undyingBond.level then return 0 end
    local healed = {}
    for _, m in ipairs(minions.all(registry)) do
        local a = actors[m.handle]
        local before, most
        if a then before, most = game.healthOf(a) end      -- both values: "a and f()" would keep only the first
        local amount = rules.undyingBondHeal(level, most)
        if amount > 0 and type(before) == "number" and before < most then
            local after = game.heal(a, amount)
            if type(after) == "number" and after > before then
                table.insert(healed, string.format("%s %.0f->%.0f of %.0f", m.monsterId, before, after, most))
            end
        end
    end
    say(string.format("Undying Bond: %s made a kill; %s", killer and (minions.get(registry, killer) or {}).monsterId or "a minion",
        #healed > 0 and ("healed " .. table.concat(healed, ", ")) or "no minion was hurt"))
    return #healed
end

-- complexity: each death updates minions, selftest counts, kill XP, Last Rites time, Undying Bond and raisable corpses.
-- Risk: lost XP, time or corpses. Selftests guard, rites, roster, refund; corpses.add, killed unit tested.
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
        if st and mine then
            st.minionDeaths = st.minionDeaths + 1
            if killerMinion then st.ownKills = st.ownKills + 1 end
        end
        -- Hits are read from melee attack records only, so arrows and spells never count (2026-12-28: the goblin
        -- archer and shock mage showed 0 hits). A kill credited to our minion counts for selftest roster too.
        if st and killerMinion and not mine then st.oursKills = st.oursKills + 1 end
        say(string.format("death: %s killed by %s (%s)%s", (d.class:match("([^/.]+)$")) or "?",
            d.killer and (d.killer:match("([^.%s]+)$") or d.killer) or "nobody known", tostring(d.killerText),
            killerMinion and " <- your minion" or ""))                                                 -- probe log
        if (killerMinion or ruptured[d.key]) and not mine and d.powerLevel then giveXP("kill", d.powerLevel) end
        ruptured[d.key] = nil
        if killerMinion and not mine then
            local added, blessed = minions.killed(registry, d.killer, now)
            if added then
                if st then
                    local bm = minions.get(registry, blessed)
                    st.blessKills = (st.blessKills or 0) + 1
                    st.blessAdded = (st.blessAdded or 0) + added
                    if bm and bm.expiresAt > bm.startedAt + bm.seconds * config.blessMaxFactor + 0.01 then st.blessOverCap = true end
                end
                if added > 0 then game.blessEffect(actors[blessed]) end
                say(string.format("Last Rites: +%d s, your minion now has %d s left%s", added,
                    math.floor(minions.get(registry, blessed).expiresAt - now), added == 0 and " (at its longest)" or ""))
            end
            undyingBond(d.killer)
        end
        local row = roster.byClass(d.class)
        local added = corpses.add(corpseState, { key = d.key, monsterId = row and row.enabled and row.id or nil,
            powerLevel = d.powerLevel, x = d.x, y = d.y, z = d.z, time = now, fromMinion = mine ~= nil })
        if added then
            corpseActors[d.key] = d.actor
            say("a " .. row.id .. " died nearby: its corpse can be raised")
            if not loggedDespawn then
                loggedDespawn = true
                say("  the game removes this body after " .. tostring(game.despawnSeconds(d.actor)) .. " s (AiDeathComponent.DespawnTime)")
            end
        end
    end
end

local rowsQuiet = false
-- ---------------------------------------------------------------- selftest (Neal, 2026-12-23)
-- "selftest" runs every scenario below; "selftest <name>" runs one. Stand in open ground at full health: it summons,
-- fights and dismisses by itself and logs "selftest: PASS|FAIL <check>: <detail>", then a summary. Only checks the log
-- can judge; how things look is still Neal's. Uses the same summon, Triplicate and dismiss code as play.
-- No coroutines: UE4SS refuses game calls (even print) from a coroutine's Lua state (15:11). So a scenario is a list
-- of steps: a function (may return seconds to wait), or { until_ = fn(c), timeout = s } to wait for something.
local run_ = nil             -- { steps, i, wakeAt, waitStart, c, passes, fails, failed, name, started }
local function check(name, ok, detail)
    if ok then run_.passes = run_.passes + 1 else run_.fails = run_.fails + 1; table.insert(run_.failed, name) end
    say(string.format("selftest: %s %s%s", ok and "PASS" or "FAIL", name, detail and (": " .. detail) or ""))
end
-- A check the log can't decide: Claude takes a screenshot and judges it (bodies after a dismiss, 2026-12-23).
local function look(name, detail)
    run_.looks = (run_.looks or 0) + 1
    say(string.format("selftest: LOOK %s%s", name, detail and (": " .. detail) or ""))
end
local function freshStats()
    return { ownHits = 0, ownDamage = 0, oursHitYou = 0, othersHitYou = 0, enemyHits = 0, oursHits = 0, giveBacks = 0,
        minionDeaths = 0, ownKills = 0, oursKills = 0, lateRemoved = 0, oursHitBuildings = 0, othersHitBuildings = 0, oursBlockedOnBuildings = 0 }
end
local function append(list, more) for _, step in ipairs(more) do table.insert(list, step) end return list end
-- Summons `id` into c[key] = { handle | fail }.
local function summonSteps(key, id, seconds, extra)
    return {
        function(c)
            local r = {}
            c[key] = r
            local s_ = { row = roster.byId(id), kind = "skull", seconds = seconds or 120,
                onDone = function(h) r.handle = h end, onFail = function(why) r.fail = why end }
            for k, v in pairs(extra or {}) do s_[k] = v end
            enqueue(s_)
        end,
        { until_ = function(c) return c[key].handle or c[key].fail end, timeout = config.summonTimeoutSeconds + 3 },
    }
end
local function checkSummoned(label, handle, failure)
    check(label .. " appears", handle ~= nil, failure or (handle and game.shortName(actors[handle])) or "nothing happened")
    if not handle then return end
    local n = summonNotes[handle] or {}
    check(label .. " is friendly", n.friendly == true)
    if config.soulGlow then check(label .. " glows", tostring(n.glow):find("overlay put true", 1, true) ~= nil, n.glow and n.glow:sub(1, 60)) end
    if config.friendlyFireGuard then
        check(label .. " carries the guard", n.guarded == true)
        check(label .. " leaves the template clean", n.template == "off", n.template)
    end
end
local function copiesOf(handle)
    local out = {}
    for _, m in ipairs(minions.all(registry)) do if m.kind == "copy" and m.parent == handle then table.insert(out, m.handle) end end
    return out
end
local function dismissStep() return function() dismissAll("selftest") end end

local scenarios = {}
function scenarios.summon()
    return append(append(append({ dismissStep() }, summonSteps("g", "goblin_warrior")), {
        function(c) checkSummoned("goblin", c.g.handle, c.g.fail) end }), append(summonSteps("d", "dragon_green"), {
        function(c)
            checkSummoned("hatchling", c.d.handle, c.d.fail)
            check("goblin and hatchling out together", (c.g.handle and c.d.handle and minions.get(registry, c.g.handle)
                and minions.get(registry, c.d.handle)) and true or false)
        end }))
end
function scenarios.triple()
    return append(scenarios.summon(), {
        function(c) if c.d.handle then castTriplicate() end end,
        { until_ = function(c) return not c.d.handle or #copiesOf(c.d.handle) >= config.copies end, timeout = 2 * (config.summonTimeoutSeconds + 1) },
        function(c)
            local copies = c.d.handle and copiesOf(c.d.handle) or {}
            check("Triplicate makes " .. config.copies .. " copies", #copies == config.copies, #copies .. " made")
            for i, h in ipairs(copies) do checkSummoned("copy " .. i, h, nil) end
        end,
    })
end
local function enemiesDead()
    for _, a in ipairs(lastEnemies) do if game.exists(a) and not game.isDead(a) then return false end end
    return true
end
function scenarios.guard()
    return append(scenarios.triple(), {
        function()
            st = freshStats()
            commands.enemies("3")
            check("3 enemies appear", #lastEnemies == 3, #lastEnemies .. " appeared")
        end,
        { until_ = enemiesDead, timeout = 45 },
        function()
            local s_, dead = st, enemiesDead()
            check("our minions kill the enemies", dead, dead and "all dead" or "some still alive after 45 s")
            check("our minions land hits on enemies", s_.oursHits > 0, s_.oursHits .. " hits")
            check("own hits do no damage", s_.ownDamage == 0, string.format("%d own hit(s), %.0f damage", s_.ownHits, s_.ownDamage))
            check("no health had to be given back", s_.giveBacks == 0, s_.giveBacks .. " give-back(s)")
            check("no minion killed by another", s_.ownKills == 0, s_.minionDeaths .. " minion death(s), " .. s_.ownKills .. " by ours")
            check("our minions never hit you", s_.oursHitYou == 0, s_.oursHitYou .. " hit(s)")
            say(string.format("selftest: info: enemies hit our minions %d time(s) and you %d time(s)", s_.enemyHits, s_.othersHitYou))
            if s_.ownHits == 0 then say("selftest: info: no own hit happened, so the guard wasn't tested this time") end
        end,
    })
end
function scenarios.cleanup()
    return {
        function(c)
            c.kept = {}
            for _, m in ipairs(minions.all(registry)) do c.kept[m.handle] = actors[m.handle] end
            say(string.format("selftest: info: dismissing %d minion(s)", minions.count(registry)))
            dismissAll("selftest")
            return config.selftestGoneSeconds
        end,
        function(c)
            local left = 0
            for _, a in pairs(c.kept) do if game.gone(a) ~= true then left = left + 1 end end
            check("dismiss empties the list", minions.count(registry) == 0, minions.count(registry) .. " left")
            if left == 0 then check("dismiss removes every body", true)
            else look("no minion bodies on screen", left .. " not yet marked destroyed after " .. config.selftestGoneSeconds .. " s") end
        end,
    }
end
function scenarios.late()
    return append(append({ dismissStep(), function(c) c.before = st.lateRemoved end },
        summonSteps("l", "goblin_warrior", 120, { giveUpAtOnce = true })), {
        function(c) check("given-up summon is not adopted", c.l.handle == nil, c.l.fail) end,
        { until_ = function(c) return st.lateRemoved > c.before end, timeout = 5 },
        function(c)
            local removed = st.lateRemoved > c.before
            check("a summon landing late is removed", removed, removed and "removed" or "none removed in 5 s")
            check("no minion left behind", minions.count(registry) == 0, minions.count(registry) .. " minion(s)")
        end,
    })
end
function scenarios.expiry()
    return append(append({ dismissStep() }, summonSteps("e", "goblin_warrior", 3)), {
        function(c) check("short-lived goblin appears", c.e.handle ~= nil, c.e.fail); c.actor = c.e.handle and actors[c.e.handle] end,
        { until_ = function(c) return not c.e.handle or not minions.get(registry, c.e.handle) end, timeout = 8 },
        function() return config.selftestGoneSeconds end,
        function(c)
            if not c.e.handle then return end
            check("it leaves the list when its time is up", not minions.get(registry, c.e.handle))
            if game.gone(c.actor) == true then check("its body is removed", true)
            else look("no goblin body on screen", "not marked destroyed after " .. config.selftestGoneSeconds .. " s") end
        end,
    })
end
-- Rule 1's other half (2026-12-23): our minions' splash must never land on you or on anything you built.
-- A hatchling and its copies fight goblins spawned `metres` ahead of you.
local unlessSkipped
local function closeFightSteps(metres)
    return unlessSkipped({
        function(c)
            st = freshStats()
            lastEnemies = {}
            local row = roster.byId("goblin_warrior")
            for i = 1, 3 do
                local a = game.spawnHostile(row, metres, (i - 2) * 2)
                if a then table.insert(lastEnemies, a) end
            end
            check("3 enemies appear " .. metres .. " m ahead", #lastEnemies == 3, #lastEnemies .. " appeared")
            c.hp = game.playerHealth()
        end,
        { until_ = enemiesDead, timeout = 45 },
    })
end
-- Without a hatchling, these show nothing: it's the one with the area attack.
local function splashSetup()
    return append(append({ dismissStep() }, summonSteps("d", "dragon_green")), {
        function(c) if c.d.handle then castTriplicate() end end,
        { until_ = function(c) return not c.d.handle or #copiesOf(c.d.handle) >= config.copies end, timeout = 2 * (config.summonTimeoutSeconds + 1) },
        function(c)
            check("hatchling and copies out", c.d.handle ~= nil,
                c.d.handle and (#copiesOf(c.d.handle) .. " copies") or ("no hatchling: " .. tostring(c.d.fail or "it never landed")))
            -- No minion, no fight: 20:44 the goblins came anyway and killed Neal.
            if not c.d.handle then c.skip = true; say("selftest: info: no hatchling, so no enemies are sent") end
        end,
    })
end
function scenarios.player()
    return append(append({
        function(c)
            say("selftest: info: you carry the guard: " .. tostring(game.playerGuarded()) .. " (guardme gives it)")
            game.boostHealth(config.selftestPlayerHealth)
            c.base0 = game.playerHealth()
            return 10
        end,
        -- Hunger, thirst and tiredness drained Neal 99 health in 45 s (15:26), which hides any splash; measure it first.
        function(c)
            local hp = game.playerHealth()
            c.drainPerS = (type(c.base0) == "number" and type(hp) == "number") and math.max(0, (c.base0 - hp) / 10) or 0
            say(string.format("selftest: info: you lose %.1f health a second with no fight", c.drainPerS))
            local health, most = game.boostHealth(config.selftestPlayerHealth)
            say(string.format("selftest: info: your health raised to %s of %s for the test", tostring(health), tostring(most)))
            c.fightStart = now
        end }, splashSetup()), append(closeFightSteps(3), {
        function(c)
            local s_ = st
            check("our minions fight beside you", s_.oursHits > 0, s_.oursHits .. " hits on enemies")
            check("our minions never hit you", s_.oursHitYou == 0, s_.oursHitYou .. " hit(s) from ours")
            -- The hit tracker guesses victims by distance and missed splash on Neal (15:22: 95 -> 1, no hit on "YOU").
            -- So health is the judge: more lost than enemies' hits on you and starvation could explain is a FAIL.
            local hp = game.playerHealth()
            local lost = (type(c.hp) == "number" and type(hp) == "number") and (c.hp - hp) or nil
            local drained = c.drainPerS * (now - (c.fightStart or now))
            local explained = s_.othersHitYou * config.selftestEnemyHitMax + drained + config.selftestPlayerDrainAllowance
            local detail = string.format("health %s -> %s; enemies hit you %d time(s) and hunger took about %.0f, so up to %.0f is explained",
                tostring(c.hp), tostring(hp), s_.othersHitYou, drained, explained)
            if c.drainPerS > config.selftestMaxDrainPerS then
                look("eat and drink first", "you drain too fast to judge; " .. detail)
            else
                check("you lose no health to our minions", lost ~= nil and lost <= explained, detail)
            end
            say("selftest: info: you carry the guard: " .. tostring(game.playerGuarded()))
        end,
    }))
end
-- Last Rites (2026-12-27): a hatchling summoned for only 20 s, so double its time is 40 s and two kills reach the cap in a
-- short fight; blessed, then 3 goblins close by. Each kill while blessed adds up to blessKillSeconds, never past double.
function scenarios.rites()
    return append(append(append({ dismissStep() }, summonSteps("d", "dragon_green", 20)), {
        function(c)
            check("hatchling appears", c.d.handle ~= nil, c.d.handle and "" or ("no hatchling: " .. tostring(c.d.fail)))
            if not c.d.handle then c.skip = true; say("selftest: info: no hatchling, so no enemies are sent"); return end
            game.warn(messages.watchBlessing())   -- Neal missed the effect twice (2026-12-27); warn first
            return 3
        end,
        function(c)
            if c.skip then return end
            castLastRites()
            local m = minions.get(registry, c.d.handle)
            check("it is blessed", m and m.blessedUntil ~= nil)
            look("the blessing's effect on the hatchling", "Neal: did you see an effect on it just now?")
            c.start = m and m.expiresAt
        end }), append(closeFightSteps(4), {
        function(c)
            if c.skip then return end
            local m = minions.get(registry, c.d.handle)
            local kills, added = st.blessKills or 0, st.blessAdded or 0
            check("its kills add time", kills > 0 and added > 0, string.format("%d kill(s) while blessed, +%d s", kills, added))
            check("never past double its time", not st.blessOverCap and (not m or m.expiresAt <= m.startedAt + m.seconds * config.blessMaxFactor + 0.01),
                m and string.format("ends at %d s of its life, cap %d s", math.floor(m.expiresAt - m.startedAt),
                    math.floor(m.seconds * config.blessMaxFactor)) or "it's gone")
        end,
        dismissStep(),
    }))
end

-- A minion living the longest Last Rites allows (240 s, double a goblin's 120): the game's follower asset says
-- FollowerLifetime 90 s, and none has been watched past 98 s (probe notes 05). Checks it stays friendly and near you.
function scenarios.longlife()
    local steps = append({ dismissStep() }, summonSteps("g", "goblin_warrior", 240))
    table.insert(steps, function(c)
        check("goblin appears", c.g.handle ~= nil, c.g.handle and "" or ("no goblin: " .. tostring(c.g.fail)))
        if not c.g.handle then c.skip = true end
        c.bad = 0
    end)
    for _, at in ipairs({ 60, 100, 150, 200, 235 }) do
        table.insert(steps, { until_ = function(c) return c.skip or (c.g.handle and minions.get(registry, c.g.handle)
            and now - minions.get(registry, c.g.handle).startedAt >= at) or not minions.get(registry, c.g.handle or "") end,
            timeout = 250 })
        table.insert(steps, function(c)
            if c.skip then return end
            local m = minions.get(registry, c.g.handle)
            if not m then   -- dismissed (you died or left: 2026-12-27 Neal died at ~120 s), so later checks can't run
                look("the goblin was dismissed before " .. at .. " s", "did you die or leave? the checks stop here")
                c.skip = true
                return
            end
            local a = actors[c.g.handle]
            local friendly = m and game.attitudeToPlayer(a) == "0"
            local metres = m and game.distanceToPlayer(a)
            check(string.format("at %d s it is still yours, friendly and near", at),
                m ~= nil and friendly and type(metres) == "number" and metres < config.leashM,
                m and string.format("friendly=%s, %s m away", tostring(friendly),
                    type(metres) == "number" and string.format("%.0f", metres) or "?") or "it's gone")
        end)
    end
    table.insert(steps, dismissStep())
    return steps
end

-- The Skillcape's bonus (P29 step 4): what you wear is readable, and a summoned goblin's time is its own with the
-- level bonus, plus a quarter when a Necromancy cape is worn. Run it once with a cape on and once without.
function scenarios.cape()
    return {
        dismissStep(),
        function(c)
            local worn, why = game.wornItems()
            check("what you wear can be read", worn ~= nil, why)
            c.wearing = rules.wearsSkillcape(worn)
            say("selftest: info: wearing a Necromancy cape: " .. tostring(c.wearing))
            local level, row = levelNow() or 1, roster.byId("goblin_warrior")
            c.want = rules.withLevel(rules.summonSeconds(row), level) * (c.wearing and 1 + config.skillcape.longer or 1)
            c.g = {}
            enqueue({ row = row, kind = "skull", seconds = minionSeconds("summoned", row, level),
                onDone = function(h) c.g.handle = h end, onFail = function(why_) c.g.fail = why_ end })
        end,
        { until_ = function(c) return c.g.handle or c.g.fail end, timeout = config.summonTimeoutSeconds + 3 },
        function(c)
            check("goblin appears", c.g.handle ~= nil, c.g.fail)
            local m = c.g.handle and minions.get(registry, c.g.handle)
            check(string.format("its time is %.1f s (%s)", c.want, c.wearing and "cape on: a quarter longer" or "no cape"),
                m ~= nil and math.abs(m.seconds - c.want) < 0.01, m and string.format("%.1f s", m.seconds) or "no goblin")
        end,
        dismissStep(),
    }
end

-- The trimmed cape's rule (P29 step 2): takes the recipe away, runs the real recipe gate, and checks it unlocks again
-- exactly when Necromancy and at least one other skill are at max level (maxskill / xp raise other skills).
function scenarios.trimcape()
    return { function()
        local skills, why = game.skillLevels()
        check("every skill's level can be read", skills ~= nil, why)
        if not skills then return end
        local maxed = {}
        for _, sk in ipairs(skills) do
            if sk.level and sk.max and sk.level >= sk.max then table.insert(maxed, sk.name) end
        end
        local expect = rules.trimmedCapeReady(skills, false)
        say(string.format("selftest: info: %d skill(s) at max (%s); the trimmed cape should be %s", #maxed,
            table.concat(maxed, ", "), expect and "unlocked" or "locked"))
        local forgot, ferr = game.forgetRecipe(config.skillcape.trimmedRecipe)
        check("the trimmed recipe can be taken away", forgot ~= nil and game.recipeUnlocked(config.skillcape.trimmedRecipe) == false, ferr)
        checkRecipes(true)
        local now_ = game.recipeUnlocked(config.skillcape.trimmedRecipe)
        check("the gate " .. (expect and "unlocks" or "leaves locked") .. " the trimmed cape", now_ == expect, "unlocked " .. tostring(now_))
    end }
end

-- Undying Bond (level 95): a summoned goblin is hurt to half its health, then a kill by it is reported to the bond as
-- the death scan would. It should heal 15% of its maximum health. Needs level 95 or more.
function scenarios.bond()
    return append(append({ dismissStep() }, summonSteps("g", "goblin_warrior")), {
        function(c)
            check("goblin appears", c.g.handle ~= nil, c.g.fail)
            local a = c.g.handle and actors[c.g.handle]
            if not a then c.skip = true; return end
            local health, most = game.healthOf(a)
            game.hurt(a, health - most / 2, "health")
            c.before, c.most = game.healthOf(a)
            check("the goblin is hurt to half", type(c.before) == "number" and math.abs(c.before - c.most / 2) < 1,
                string.format("%s of %s", tostring(c.before), tostring(c.most)))
            undyingBond(c.g.handle)
            local after = game.healthOf(a)
            local want = math.min(c.most, c.before + rules.undyingBondHeal(levelNow() or 1, c.most))
            check(string.format("Undying Bond heals it to %.0f", want), type(after) == "number" and math.abs(after - want) < 1,
                string.format("%s of %s", tostring(after), tostring(c.most)))
        end,
        dismissStep(),
    })
end

-- Refusals give runes back (Neal 2026-12-31): with no minion out, each spell that needs one is cast as if from the
-- spellbook and must give back exactly its own runes, with its warning.
function scenarios.refusals()
    local casts = {
        { "Triplicate", "Clockwork Triplicate", function() castTriplicate() end },
        { "LastRites", "Last Rites", function() castLastRites() end },
        { "Scout", "Scout", function() castScout() end },
        { "Rupture", "Soul Rupture", function() castRupture(nil) end },
    }
    local steps = { dismissStep() }
    for _, k in ipairs(casts) do
        table.insert(steps, function()
            local before = {}
            for i, r in ipairs(config.spellCosts[k[1]]) do before[i] = game.countItem(r.item) end
            castingSpell = k[1]
            local ok, err = pcall(k[3])
            castingSpell = nil
            local got = {}
            local right = ok
            for i, r in ipairs(config.spellCosts[k[1]]) do
                local after = game.countItem(r.item)
                local name = r.item:match("ITEM_Rune_(%w+)$") or "?"
                table.insert(got, string.format("%s %s->%s", name, tostring(before[i]), tostring(after)))
                if type(before[i]) ~= "number" or after ~= before[i] + r.count then right = false end
            end
            check(k[2] .. " with no minion gives its runes back", right, ok and table.concat(got, ", ") or tostring(err))
        end)
    end
    return steps
end

-- The countdown icons (M5, 2026-12-31): one minion of each style (sword goblin, goblin archer, Garou druid) and a green
-- hatchling with Triplicate's two copies, held 15 s for a screenshot. Each icon should show its monster's journal
-- portrait; a badge for Attack, Ranged or Magic; none on the hatchling; the cog mark on both copies.
function scenarios.icons()
    local steps = { dismissStep() }
    for _, id in ipairs({ "goblin_warrior", "goblin_archer", "garou_druid", "dragon_green" }) do
        append(steps, summonSteps("m_" .. id, id))
    end
    append(steps, {
        function(c) if c.m_dragon_green.handle then castTriplicate() end end,
        { until_ = function(c) return not c.m_dragon_green.handle or #copiesOf(c.m_dragon_green.handle) >= config.copies end,
          timeout = 2 * (config.summonTimeoutSeconds + 1) },
        function()
            local n = 0
            for _, t in ipairs(minions.countdowns(registry, now)) do
                local row = roster.byId(t.monsterId)
                n = n + 1
                say(string.format("selftest: info: icon %d: %s %s, portrait %s, badge %s", n, t.kind, t.monsterId,
                    tostring(row and row.portrait and row.portrait:match("([^.]+)$")),
                    tostring(row and (rules.countdownBadge(row.role, t.kind) or "none"):match("([^./]+)$"))))
            end
            check("six countdown icons", n == 6, n .. " minions out")
            look("each icon shows its own monster and badge", "screenshot now")
            return 15
        end,
        dismissStep(),
    })
    return steps
end

-- Second Chance's refund (2026-12-27): a goblin is killed in front of you, Second Chance is cast on it from code (the
-- game hasn't taken runes for this one, so you end up 3 runes richer), and its summon is made to fail.
function scenarios.refund()
    return {
        dismissStep(),
        function(c)
            local before = 0
            for _ in pairs(corpseState.byKey) do before = before + 1 end
            c.enemy = game.spawnHostile(roster.byId("goblin_warrior"), 4, 0)
            check("a goblin appears", c.enemy ~= nil)
            if not c.enemy then c.skip = true; return end
            return 2
        end,
        function(c)
            if c.skip then return end
            local hp = game.healthOf(c.enemy)
            local done, err = game.hurt(c.enemy, type(hp) == "number" and hp or 1000, "health")
            check("it is killed", done ~= nil, err)
        end,
        { until_ = function(c) return c.skip or nearestCorpse() ~= nil end, timeout = 3 },
        function(c)
            if c.skip then return end
            c.corpse = nearestCorpse()
            check("its corpse can be raised", c.corpse ~= nil)
            if not c.corpse then c.skip = true; return end
            st = freshStats()
            nextRaiseSure, nextRaiseFails = true, true
            castRaise()
        end,
        { until_ = function(c) return c.skip or (st.refunds or 0) > 0 end, timeout = config.summonTimeoutSeconds + 3 },
        function(c)
            if c.skip then return end
            check("the runes come back with a message", (st.refunds or 0) == 1, (st.refunds or 0) .. " refund(s); see the Second Chance line")
            local held = corpseState.byKey[c.corpse.key]
            say("selftest: info: the corpse is " .. (held and not held.used and "usable again" or "spent or gone (the body may have despawned)"))
            check("no minion was left out", #minions.all(registry) == 0, #minions.all(registry) .. " minion(s)")
        end,
    }
end

-- How much health you lose in 45 s with nothing around: the baseline for "selftest player" (hunger, thirst and
-- tiredness drained Neal fast, 2026-12-23 15:25).
function scenarios.drain()
    return {
        dismissStep(),
        function(c)
            game.boostHealth(config.selftestPlayerHealth)
            c.hp = game.playerHealth()
            return 45
        end,
        function(c)
            local hp = game.playerHealth()
            say(string.format("selftest: info: with no fight, your health went %s -> %s in 45 s", tostring(c.hp), tostring(hp)))
        end,
    }
end

-- The building test with the guard put on the buildings first (2026-12-23 15:41).
function scenarios.guardedbuilding()
    return append({ function() say("selftest: info: guard on buildings: " .. game.guardBuildings()) end }, scenarios.building())
end

-- The same steps, doing nothing once c.skip is set.
function unlessSkipped(list)
    local out = {}
    for _, step in ipairs(list) do
        if type(step) == "table" then
            local cond = step.until_
            table.insert(out, { until_ = function(c) return c.skip or cond(c) end, timeout = step.timeout })
        else
            table.insert(out, function(c) if not c.skip then return step(c) end end)
        end
    end
    return out
end
function scenarios.building()
    return append(append({
        function(c)
            local why
            c.pieces, why = game.buildingsNear(config.selftestBuildingM)
            say(string.format("selftest: info: %d building piece(s) with health within %d m (%s)", #c.pieces, config.selftestBuildingM, tostring(why)))
            if #c.pieces == 0 then
                look("stand beside something you built", "no building piece found to watch; skipping the fight")
                c.skip = true
            end
        end }, unlessSkipped(splashSetup())), unlessSkipped(append(closeFightSteps(4), {
        function(c)
            if c.skip then return end
            local hurt = {}
            for _, p in ipairs(c.pieces) do
                local now_ = game.buildingHealth(p.actor)
                if type(now_) == "number" and now_ < p.health then
                    table.insert(hurt, string.format("%s %.0f -> %.0f", p.name, p.health, now_))
                end
            end
            check("our minions fight beside the building", st.oursHits > 0, st.oursHits .. " hits on enemies")
            check("no building piece loses health", #hurt == 0, #hurt == 0 and (#c.pieces .. " watched") or table.concat(hurt, "; "))
            check("our minions never damage a building", st.oursHitBuildings == 0,
                string.format("%d damaging hit(s) from ours, %d zeroed by the guard", st.oursHitBuildings, st.oursBlockedOnBuildings))
            say(string.format("selftest: info: enemies hit a building %d time(s)", st.othersHitBuildings))
        end,
    })))
end

-- A full run: guard (which summons and triples first, checking both), then cleanup, late and expiry. ~1 minute.
local order = { "guard", "cleanup", "late", "expiry" }

-- M5 (Neal, 2026-12-28: "it would be nice if this could be automated"): each roster candidate in turn is summoned and
-- checked: appears friendly, glowing and guarded; stays with you; fights 3 goblins and never hits you; then its time
-- runs out and it leaves no body. Enemies left when the fight ends (or the minion dies) are killed, so you aren't.
-- "selftest roster" runs every candidate, "selftest roster 5" those of power level 5, "selftest roster zombie" one.
local function rosterRows(param)
    local out = {}
    for _, row in ipairs(roster.rows) do
        if row.id == param or (row.candidate and (param == nil or tostring(row.powerLevel) == param)) then table.insert(out, row) end
    end
    return out
end
local function rosterSteps(row)
    local key, label = "m_" .. row.id, row.id
    -- 2026-12-28 Neal died in the power-7 run (about 40 goblin hits over it) and the run went on summoning. Now each
    -- monster starts with you healed to full, the run stops if you are dead, and a fight is cut short at half health.
    local steps = { function(c)
        c.skip = false
        local you = game.playerPawn()
        if not you or game.isDead(you) then
            check("you are alive for " .. row.id, false, "stopping the run")
            run_.i = #run_.steps
            return
        end
        local healed = game.heal(you, 1000000)
        say("selftest: --- roster " .. row.id .. " (power " .. row.powerLevel .. "); you healed to " .. tostring(healed))
    end, dismissStep() }
    append(steps, summonSteps(key, row.id, 90))
    append(steps, {
        function(c)
            local r = c[key]
            checkSummoned(label, r.handle, r.fail)
            c.cur, c.skip = r.handle, r.handle == nil
            if c.skip then say("selftest: info: no " .. row.id .. ", so no enemies are sent") end
            return 4
        end })
    append(steps, unlessSkipped({
        function(c)
            local d = game.distanceToPlayer(actors[c.cur])
            check(label .. " stays with you", type(d) == "number" and d < config.leashM, type(d) == "number" and string.format("%.0f m away", d) or "not found")
            st = freshStats()
            lastEnemies = {}
            for i = 1, 3 do
                local a = game.spawnHostile(roster.byId("goblin_warrior"), config.rosterFightM, (i - 2) * 2)
                if a then table.insert(lastEnemies, a) end
            end
            check("3 enemies appear for " .. label, #lastEnemies == 3, #lastEnemies .. " appeared")
            c.fightAt = now
        end,
        { until_ = function(c)
            local hp, most = game.healthOf(game.playerPawn())
            if type(hp) == "number" and type(most) == "number" and most > 0 and hp < most * config.rosterStopAtHealth then
                if not c.lowSaid then say(string.format("selftest: info: you are at %.0f of %.0f health, so the fight stops", hp, most)) end
                c.lowSaid = true
                return true
            end
            return enemiesDead() or not minions.get(registry, c.cur)
        end, timeout = config.rosterFightSeconds },
        function(c)
            c.lowSaid = nil
            local alive, left = minions.get(registry, c.cur) ~= nil, 0
            for _, a in ipairs(lastEnemies) do
                if game.exists(a) and not game.isDead(a) then left = left + 1; game.hurt(a, 100000, "health") end
            end
            check(label .. " fights", st.oursHits > 0 or st.oursKills > 0, string.format("%d melee hit(s), %d kill(s) in %.0f s",
                st.oursHits, st.oursKills, now - c.fightAt))
            check(label .. " never hits you", st.oursHitYou == 0, st.oursHitYou .. " hit(s) from ours")
            say(string.format("selftest: info: %s %s; %d enemy(ies) left were killed by the test", label,
                alive and "survived the fight" or "died in the fight", left))
            if not alive then
                check(label .. " leaves the list when it dies", true)
                c.skip = true
                return
            end
            local m = minions.get(registry, c.cur)
            c.body = actors[c.cur]
            m.expiresAt = now + 1             -- its time runs out now
        end,
        { until_ = function(c) return not minions.get(registry, c.cur) end, timeout = 8 },
        function() return config.selftestGoneSeconds end,
        function(c)
            check(label .. " leaves the list when its time is up", not minions.get(registry, c.cur))
            if game.gone(c.body) == true then check(label .. "'s body is removed", true)
            else look(label .. " leaves no body", "not marked destroyed after " .. config.selftestGoneSeconds .. " s") end
        end,
    }))
    return steps
end
function scenarios.roster(param)
    local rows, steps = rosterRows(param), {}
    if #rows == 0 then return { function() check("roster candidates found", false, "none match " .. tostring(param)) end } end
    for _, row in ipairs(rows) do append(steps, rosterSteps(row)) end
    return steps
end

function commands.selftest(arg)
    if run_ then return say("selftest: already running " .. run_.name) end
    local first, param = (arg or ""):match("^(%S*)%s*(.-)$")
    local names = first ~= "" and { first } or order
    local steps = {}
    for _, n in ipairs(names) do
        if not scenarios[n] then
            return say("selftest: no scenario " .. n .. " (summon, triple, guard, cleanup, late, expiry, player, building,"
                .. " guardedbuilding, drain, refund, rites, longlife, cape, trimcape, bond, refusals, icons, roster [id|power])")
        end
        table.insert(steps, function() say("selftest: --- " .. n); st = freshStats() end)
        append(steps, scenarios[n](param ~= "" and param or nil))
    end
    table.insert(steps, dismissStep())
    run_ = { name = table.concat(names, ", "), steps = steps, i = 1, wakeAt = now, c = {}, passes = 0, fails = 0, failed = {}, started = now }
    say("selftest: running " .. run_.name .. "; stay back from the fight")
end
-- Test tool: "guardme" gives you the friendly-fire guard now (it's also given on entering a world).
-- Probe (M5, 2026-12-28): "hbar" lists the health-bar component and the HUD's boss-bar API for each minion out.
function commands.hbar()
    local any = false
    for _, m in ipairs(minions.all(registry)) do
        any = true
        say("hbar: --- " .. m.monsterId)
        for _, line in ipairs(game.healthBarProbe(actors[m.handle])) do say("hbar: " .. line) end
    end
    if not any then say("hbar: no minion out (try big dragon_blue first)") end
end
-- Attempt 2 at the small bar (2026-12-28; attempt 1 crashed the game): "bossbar" hides the boss bar on the newest
-- boss-bar minion, then adds the small bar one step per tick, logging each step before it runs.
local barSteps = nil
function commands.bossbar()
    local target
    for _, m in ipairs(minions.all(registry)) do target = m end
    if not target then return say("bossbar: no minion out (big abyssal_demon first)") end
    local actor = actors[target.handle]
    say("bossbar: " .. target.monsterId .. ": hiding the boss bar")
    say("bossbar: hide: " .. game.hideBossBarOnly(actor))
    barSteps = { list = game.smallBarSteps(actor), i = 1 }
end
local function runBarSteps()
    if not barSteps then return end
    local step = barSteps.list[barSteps.i]
    if not step then say("bossbar: all steps done"); barSteps = nil; return end
    say("bossbar: step " .. barSteps.i .. ": " .. step[1] .. " ...")
    local ok, result, why = pcall(step[2])
    if not ok then say("bossbar: step " .. barSteps.i .. " ERROR: " .. tostring(result)); barSteps = nil; return end
    if result == nil then say("bossbar: step " .. barSteps.i .. " stopped: " .. tostring(why)); barSteps = nil; return end
    say("bossbar: step " .. barSteps.i .. " ok: " .. tostring(result))
    barSteps.i = barSteps.i + 1
end
function commands.guardme() say("guard: you: " .. game.guardPlayer()) end
-- Test tool: "guardbuildings" gives every building piece (and its kind's template) the guard. Not automatic until
-- "selftest guardedbuilding" shows it works.
function commands.guardbuildings() say("guard: buildings: " .. game.guardBuildings()) end
function commands.stopselftest()
    if not run_ then return say("selftest: not running") end
    run_.i = #run_.steps + 1
    say("selftest: stopped")
end
-- Enemies a selftest spawned must not outlive it (2026-12-31): after a failed rites run (Tester died), its 3 goblins
-- kept chasing Tester for half an hour, in ruins, and the game crashed during the next run.
local function removeLeftoverEnemies()
    local removed = 0
    for _, a in ipairs(lastEnemies) do
        if game.exists(a) and not game.isDead(a) then
            say("selftest: leftover " .. game.deathInfo(a))
            if game.remove(a) then removed = removed + 1 end
        end
    end
    lastEnemies = {}
    if removed > 0 then say("selftest: removed " .. removed .. " leftover enemies") end
end
local function finishSelftest()
    removeLeftoverEnemies()
    say(string.format("selftest: done in %.0f s: %d passed, %d failed%s%s", now - run_.started, run_.passes, run_.fails,
        run_.fails > 0 and (" (" .. table.concat(run_.failed, "; ") .. ")") or "",
        (run_.looks or 0) > 0 and (", " .. run_.looks .. " to check on screen") or ""))
    run_, st = nil, nil
end
local function runSelftest()
    if not run_ or now < run_.wakeAt then return end
    while run_.i <= #run_.steps do
        local step = run_.steps[run_.i]
        if type(step) == "table" then
            run_.waitStart = run_.waitStart or now
            local ok, done = pcall(step.until_, run_.c)
            if not ok then check("selftest step ran", false, tostring(done)); run_.i = #run_.steps + 1; break end
            if not done and now - run_.waitStart < step.timeout then return end
            run_.waitStart, run_.i = nil, run_.i + 1
        else
            local ok, waitS = pcall(step, run_.c)
            run_.i = run_.i + 1
            if not ok then check("selftest step ran", false, tostring(waitS)); run_.i = #run_.steps + 1; break end
            if type(waitS) == "number" then run_.wakeAt = now + waitS; return end
        end
    end
    finishSelftest()
end

-- complexity: the mod's main loop: commands, world changes, casts, item uses, crafts, skulls, every watcher and expiry.
-- Risk: an error here stops everything for that tick. Each part runs in every selftest; the order is not unit tested.
local function tick()
    now = now + config.tickMs / 1000

    if config.debugCommands then              -- off in the release build (tools/release.py)
        local stamp, name, arg = readCommand()
        if lastStamp == nil then
            lastStamp = stamp or "0"          -- a command left over from last session never runs
        elseif stamp and stamp ~= lastStamp then
            lastStamp = stamp
            run(name, arg ~= "" and arg or nil)
            if stopped then return end        -- the reload command replaced this copy
        end
    end

    if not rowsQuiet then rowsQuiet = game.quietRows(messages.levelBonus()) end        -- before the world, so before the character
    local key = game.worldKey()
    if key ~= worldKey then
        if worldKey then dismissAll("you left the world") end   -- SPEC 5 rule 6
        resetWorld()
        boss = nil
        worldKey = key
        if key then
            say("entered a world"); game.quietSpells(); try("aim like Splinter", game.aimLikeSplinter)
            if config.friendlyFireGuard then say("guard: buildings: " .. game.guardBuildings()) end
            -- Not yet automatic: first prove whether minion splash hurts the player at all (2026-12-23 15:22: Neal lost
            -- 94 health, but was also starving, thirsty and tired). Test with and without "guardme".
            say("loot hook: " .. (game.lootDropSignature() or "BP_AddAdditionalLootDrop NOT FOUND"))  -- probe (P9)
        end
    end
    if not worldKey then return end
    if not guid and game.isHost() then loadSouls() end
    guardXP()
    try("recipe gate", checkRecipes)
    runBarSteps()

    for _, cast in ipairs(game.takeCasts()) do
        if cast.mine then
            castingSpell = SPELL_KEYS[cast.spell]     -- a real cast: refusals give its runes back
            if cast.spell == game.SPELLS.raise then try("Second Chance", castRaise)
            elseif cast.spell == game.SPELLS.scout then try("Scout", castScout)
            elseif cast.spell == game.SPELLS.lastRites then try("Last Rites", castLastRites)
            elseif cast.spell == game.SPELLS.horde then try("Night of the Living Dead", castHorde)
            elseif cast.spell == game.SPELLS.rupture then try("Soul Rupture", function() castRupture(cast.spot) end)
            elseif cast.spell == game.SPELLS.triplicate then try("Clockwork Triplicate", castTriplicate)
            else
                local here, s = game.playerPosition(), cast.spot
                say("cast seen: " .. cast.spell .. (s and string.format(" aimed at %.0f, %.0f, %.0f (scale %s, %s m from you)", s.x or 0, s.y or 0,
                    s.z or 0, tostring(s.scale),
                    here and string.format("%.1f", math.sqrt(((s.x or 0) - here.X) ^ 2 + ((s.y or 0) - here.Y) ^ 2) / 100) or "?")
                    or " (no aim spot)"))
            end
            castingSpell = nil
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
            local recipeKey = r.enabled and r.items and r.items.recipe
            if recipeKey and c.recipe:sub(1, #("RSRecipe_" .. recipeKey .. "_")) == "RSRecipe_" .. recipeKey .. "_" then row = r end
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
    try("scout", watchScout)
    try("trace", runTrace)
    try("hurt", watchHurt)
    try("rupture check", checkRupture)
    try("boss watch", watchBoss)
    try("crowd", reportFrames)
    try("hit watch", watchHits)
    try("target watch", watchTargets)
    try("damage watch", watchDamage)
    try("modifier watch", watchMods)
    try("selftest", runSelftest)
    try("peace watch", watchPeace)
    try("keep the peace", keepPeace)
    try("unstick", unstick)
    try("friends watch", watchFriends)
    for _, d in ipairs(minions.due(registry, now, function(h) return game.distanceToPlayer(actors[h]) end)) do
        local m = minions.get(registry, d.handle)
        dismiss(d.handle, d.reason)
        if m and d.reason == minions.TIME_UP then try("Soul Recovery", function() recoverWisp(m) end) end
    end
    for _, m in ipairs({ table.unpack(minions.all(registry)) }) do
        if not game.exists(actors[m.handle]) then
            minions.remove(registry, m.handle)
            actors[m.handle] = nil
            say(string.format("your %s %s is gone", m.kind, m.monsterId))
        end
    end
    local timers = minions.countdowns(registry, now)
    for _, t in ipairs(timers) do              -- which minion each icon is (M5): its portrait and badge
        local row = roster.byId(t.monsterId)
        t.picture = row and row.portrait
        t.badge = row and rules.countdownBadge(row.role, t.kind)
    end
    game.showCountdowns(timers, ticks % 2 == 0)
    if minions.count(registry) > 0 and game.isDead(game.playerPawn()) then
        dismissAll("you died")                                  -- SPEC 5 rule 6
    end
    if ticks % 40 == 0 then                                      -- probe log: does a long life stay friendly?
        for _, m in ipairs(minions.all(registry)) do
            if m.blessedUntil then
                say(string.format("Last Rites: %s is %d s old, %d s left, friendly=%s", m.monsterId, math.floor(now - m.startedAt),
                    math.floor(m.expiresAt - now), tostring(game.attitudeToPlayer(actors[m.handle]) == "0")))
            end
        end
    end
    if ticks % 240 == 0 then corpses.prune(corpseState, now) end
end

game.hookCasts()
game.hookRemovals()
game.hookItemUse()
game.hookAudioItemUse()
game.hookCrafts()
game.watchNotifications()
if config.debugCommands then
    say("loaded (debug build; test commands in command.txt: status, skill, dismiss, selftest <name>, meal, skulls, enemies <n>, reload and more)")
else
    say("loaded (release build: test commands off)")
end
host.loop(config.tickMs, function()
    local ok, err = pcall(tick)
    if not ok then fail("tick", err) end
end)

return {
    -- Why a reload has to wait, or nil. A skull already used up must get its monster first (SPEC 5 rule 5).
    busy = function()
        for _, seen in pairs(startedInSlot) do
            if now - seen.at <= config.skullUseWaitSeconds then return "an item is being used" end
        end
        if active or #queue > 0 or #skullUses > 0 then return "a summon is in progress" end
    end,
    -- Minions belong to this copy, so they can't outlive it (SPEC 5 rule 2).
    stop = function() stopped = true; dismissAll("reloading"); game.removeCountdowns() end,
}
