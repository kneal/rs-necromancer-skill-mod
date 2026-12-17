-- The ONLY file that touches Unreal objects or function paths (SPEC 7).
-- Every call is from an M0 probe (docs/probes/01-minions.md) unless marked UNPROBED.
local M = {}

local TAG = "[Necromancy] "
function M.log(msg) print(TAG .. msg .. "\n") end
function M.fail(step, err) print(TAG .. "[FAIL] " .. step .. ": " .. tostring(err) .. "\n") end
local log, fail = M.log, M.fail

local GAME_WORLD = "/Game/Maps/World/L_World"

-- ------------------------------------------------------------------ helpers
local function valid(obj) return obj ~= nil and obj.IsValid ~= nil and obj:IsValid() end
M.valid = valid

function M.try(step, fn)
    local ok, result = pcall(fn)
    if not ok then fail(step, result) return nil end
    return result
end
local try = M.try

local function safe(fn, fallback)
    local ok, value = pcall(fn)
    if ok then return value end
    return fallback
end

local function full(obj)
    if not valid(obj) then return nil end
    local name = safe(function() return obj:GetFullName() end, nil)
    return type(name) == "string" and name or nil
end

function M.shortName(obj)
    return ((full(obj) or "<none>"):match("([^/.:]+)$")) or "?"
end

local function loadObject(path)
    local obj = StaticFindObject(path)
    if valid(obj) then return obj end
    LoadAsset(path)
    return StaticFindObject(path)
end

local function location(actor)
    local v = actor:K2_GetActorLocation()
    return { X = v.X, Y = v.Y, Z = v.Z }
end

local function distanceM(a, b)
    local dx, dy, dz = a.X - b.X, a.Y - b.Y, a.Z - b.Z
    return math.sqrt(dx * dx + dy * dy + dz * dz) / 100
end

-- ------------------------------------------------------------------ the player and the world
function M.playerController()
    local pc = FindFirstOf("PlayerController")
    return valid(pc) and pc or nil
end

function M.playerPawn()
    local pc = M.playerController()
    local pawn = pc and pc.Pawn
    return valid(pawn) and pawn or nil
end

-- The host decides everything (SPEC 5 rule 4). P5: HasAuthority on the controller.
function M.isHost()
    local pc = M.playerController()
    return pc ~= nil and safe(function() return pc:HasAuthority() end, false) == true
end

-- A key that changes on every world load, or nil off the main map (probe harness).
function M.worldKey()
    local pawn = M.playerPawn()
    local world = pawn and safe(function() return pawn:GetWorld() end, nil)
    local name = full(world)
    if not name or not name:find(GAME_WORLD, 1, true) then return nil end
    return name .. "@" .. tostring(safe(function() return world:GetAddress() end, ""))
end

function M.playerPosition()
    local pawn = M.playerPawn()
    return pawn and safe(function() return location(pawn) end, nil)
end

-- Metres from the player to an actor handle, or nil.
function M.distanceToPlayer(actor)
    local here = M.playerPosition()
    if not here or not valid(actor) then return nil end
    return safe(function() return distanceM(location(actor), here) end, nil)
end

-- ------------------------------------------------------------------ deaths (P1: polling; the OnAIKilled hook never fired)
-- Each AI within radiusM is checked with HealthComponent:IsDead. Returns new deaths since the last call:
-- { actor, key, class, powerLevel, x, y, z }. `key` is the actor's full name, unique per spawned actor.
local aliveSeen, deadSeen = {}, {}

function M.forgetDeaths() aliveSeen, deadSeen = {}, {} end

function M.scanDeaths(radiusM)
    local here = M.playerPosition()
    if not here then return {} end
    local out = {}
    for _, ai in ipairs(safe(function() return FindAllOf("DominionAICharacter") end, nil) or {}) do
        local key = full(ai)
        if key and safe(function() return distanceM(location(ai), here) <= radiusM end, false) then
            local dead = safe(function() return ai.HealthComponent:IsDead() end, nil)
            if dead == false then
                aliveSeen[key] = true
            elseif dead == true and aliveSeen[key] and not deadSeen[key] then
                deadSeen[key] = true
                local p = safe(function() return location(ai) end, here)
                local class = full(safe(function() return ai:GetClass() end, nil)) or ""
                table.insert(out, { actor = ai, key = key, class = class:match("%s(/.+)$") or class,
                    powerLevel = safe(function() return ai.PowerLevel end, nil), x = p.X, y = p.Y, z = p.Z })
            end
        end
    end
    return out
end

-- UNPROBED: "/Script/Dominion.AiDeathComponent:Despawn" (SPEC 6). M1 run 1 (2026-12-16):
-- GetComponentByClass found no component. The component is the actor's own property
-- DominionAICharacter.AiDeathComponent (usmap; RuneSchema EventRuntime.h:270 reads it the same way).
-- Fallback: K2_DestroyActor (P4; RuneSchema EventRuntime.h:440 treats both as an AI's removal).
function M.removeCorpse(actor)
    if not valid(actor) then return false end
    local comp = safe(function() return actor.AiDeathComponent end, nil)
    if valid(comp) and try("remove corpse (Despawn)", function() comp:Despawn(); return true end) then
        log("corpse removed with AiDeathComponent:Despawn")
        return true
    end
    if try("remove corpse (destroy)", function() actor:K2_DestroyActor(); return true end) then
        log("corpse removed with K2_DestroyActor (no usable AiDeathComponent)")
        return true
    end
    return false
end

-- ------------------------------------------------------------------ minions (P3, P4)
-- Summoning is two steps because the follower appears a moment after ToggleFollower:
--   startSummon(row) -> component;  then each tick takeSummoned(component) -> actor or nil.
-- takeSummoned empties the component's Follower slot (P4b) so the next summon adds a new minion,
-- and so the component's own timer never removes ours: the mod owns every minion's lifetime.
local function followerComponent()
    local pawn = M.playerPawn()
    local comp = pawn and safe(function() return pawn:GetFollowerComponent() end, nil)
    return valid(comp) and comp or nil
end

function M.startSummon(row)
    local comp = followerComponent()
    if not comp then return nil, "no follower component on your character" end
    if valid(safe(function() return comp.Follower end, nil)) then
        return nil, "your follower slot is in use (dismiss your other follower first)"
    end
    local da = loadObject(row.follower)
    if not valid(da) then return nil, "follower data asset not loadable: " .. row.follower end
    if try("ToggleFollower", function() comp:ToggleFollower(da); return true end) ~= true then
        return nil, "ToggleFollower failed"
    end
    return comp, nil
end

function M.takeSummoned(comp)
    if not valid(comp) then return nil end
    local f = safe(function() return comp.Follower end, nil)
    if not valid(f) then return nil end
    comp.Follower = nil
    return f
end

-- Removes a minion without a death (P4b: K2_DestroyActor; toggling the follower off counts as a death).
function M.destroy(actor)
    if not valid(actor) then return false end
    return try("destroy minion", function() actor:K2_DestroyActor(); return true end) == true
end

function M.exists(actor) return valid(actor) end

-- True only when the game says so; an unreadable state is never treated as dead.
function M.isDead(actor)
    return valid(actor) and safe(function() return actor.HealthComponent:IsDead() end, nil) == true
end

-- P3: 0 friendly, 1 neutral, 2 hostile.
function M.attitudeToPlayer(actor)
    local lib = StaticFindObject("/Script/Dominion.Default__DominionAiFunctionLibrary")
    local pawn = M.playerPawn()
    if not (valid(lib) and pawn and valid(actor)) then return "?" end
    return tostring(safe(function() return lib:GetAttitude(actor, pawn) end, "?"))
end

function M.keyOf(actor) return full(actor) end

-- ------------------------------------------------------------------ test helper: a hostile monster (P2)
-- Deferred spawn with bSkipSpudStore and PowerLevel set before it finishes, so it is never saved.
function M.spawnHostile(row, metres)
    local pawn, pc = M.playerPawn(), M.playerController()
    local cls = loadObject(row.class)
    if not (pawn and pc and valid(cls)) then return nil, "no player or monster class" end
    local yaw = math.rad(safe(function() return pc:GetControlRotation().Yaw end, 0))
    local p = location(pawn)
    local where = { X = p.X + math.cos(yaw) * metres * 100, Y = p.Y + math.sin(yaw) * metres * 100, Z = p.Z }
    local transform = { Rotation = { X = 0.0, Y = 0.0, Z = math.sin(yaw / 2), W = math.cos(yaw / 2) },
                        Translation = where, Scale3D = { X = 1.0, Y = 1.0, Z = 1.0 } }
    local gs = StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local actor = try("spawn", function() return gs:BeginDeferredActorSpawnFromClass(pawn, cls, transform, 2, nil, 1) end)
    if not valid(actor) then return nil, "spawn failed" end
    try("spawn settings", function() actor.PowerLevel = row.powerLevel; actor.bSkipSpudStore = true end)
    local done = try("finish spawn", function() return gs:FinishSpawningActor(actor, transform, 1) end)
    if not valid(done) then return nil, "finish spawn failed" end
    try("controller", function() if not valid(done.Controller) then done:SpawnDefaultController() end end)
    return done, nil
end

-- ------------------------------------------------------------------ saves (P7: RSSaves 1.4.0)
function M.characterGuid()
    local pc = M.playerController()
    local ps = pc and safe(function() return pc.PlayerState end, nil)
    local g = valid(ps) and safe(function() return ps.OwnerGuid.CharacterGuid.InnerGuid end, nil) or nil
    if not g then return nil end
    local parts = {}
    for _, k in ipairs({ "A", "B", "C", "D" }) do
        local v = safe(function() return g[k] end, nil)
        if type(v) ~= "number" then return nil end
        table.insert(parts, string.format("%08X", math.tointeger(v) & 0xFFFFFFFF))
    end
    local guid = table.concat(parts)
    if guid == string.rep("0", 32) then return nil end
    return guid
end

local function saveApi()
    return type(RSSavesReadV1) == "function" and type(RSSavesWriteV1) == "function"
end

-- Returns status, revision, payload.
function M.saveRead(guid, owner)
    if not saveApi() then return "unavailable", 0, nil end
    local status, revision, _, payload = RSSavesReadV1(guid, owner, #guid, #owner)
    return status, math.tointeger(revision) or 0, payload
end

-- Returns status, newRevision.
function M.saveWrite(guid, owner, revision, schema, payload)
    if not saveApi() then return "unavailable", revision end
    local status, newRevision = RSSavesWriteV1(guid, owner, revision, schema, payload, #guid, #owner, #payload)
    return status, math.tointeger(newRevision) or revision
end

return M
