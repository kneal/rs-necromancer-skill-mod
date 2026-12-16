-- M0 probes: every Unreal call lives here. Dev-only package; it does not ship.
-- Sources for each path or name are in docs/probes/01-minions.md ("Where each name comes from").
-- Every call is wrapped and logged: "it ran" is not a pass, the logged read-backs are.
local M = {}

local TAG = "[Necromancy:probe] "
function M.log(msg) print(TAG .. msg .. "\n") end
function M.fail(step, err) print(TAG .. "[FAIL] " .. step .. ": " .. tostring(err) .. "\n") end
local log, fail = M.log, M.fail

-- ------------------------------------------------------------------ names (see the probe doc)
local GOBLIN = "/Game/Gameplay/AI/GoblinFaction/MeleeGoblin/BP_AI_MeleeGoblin_Character.BP_AI_MeleeGoblin_Character_C"
local KALPHITE_FRIEND_DA = "/UmbralSands/Gameplay/AI/Kalphite_Faction/Kalphite_Friend/DA_Kalphite_Friend.DA_Kalphite_Friend"
local GE_CONFUSE = "/Game/Gameplay/UtilityMagic/PerkSpells/Confuse/GE_Confuse.GE_Confuse_C"
local GAME_WORLD = "/Game/Maps/World/L_World"
local MARK_POWER_LEVEL = 5          -- P2 goblins get this power level: a leftover after reload is easy to spot
local CAPSULE_HALF_CM = 90.0

-- Functions whose real parameter lists we log before relying on them.
M.SIGNATURES = {
    "/Script/Dominion.ProgressComponent:OnAIKilled",
    "/Script/Dominion.DominionPlayerCharacter:GetFollowerComponent",
    "/Script/Dominion.FollowerComponent:ToggleFollower",
    "/Script/Dominion.FollowerComponent:SpawnFollower",
    "/Script/Dominion.DominionAICharacter:IsConfused",
    "/Script/Dominion.DominionAICharacter:ShouldFollowConfuser",
    "/Script/Dominion.DominionAiFunctionLibrary:GetAttitude",
    "/Script/Dominion.AiDeathComponent:Despawn",
    "/Script/Dominion.SkillComponent:AwardSkillXP",
    "/Script/Engine.GameplayStatics:BeginDeferredActorSpawnFromClass",
    "/Script/Engine.GameplayStatics:FinishSpawningActor",
}
-- Any native function whose class or name contains one of these is listed too (P3 follow-up, P5, P6).
M.SIGNATURE_WORDS = { "Follower", "Confus", "GameplayEffect", "AwardSkillXP", "OnAIKilled", "Spell" }

-- ------------------------------------------------------------------ helpers
local function valid(obj)
    return obj ~= nil and obj.IsValid ~= nil and obj:IsValid()
end
M.valid = valid

local function try(step, fn)
    local ok, result = pcall(fn)
    if not ok then fail(step, result) return nil end
    return result
end
M.try = try

local function safe(fn, fallback)
    local ok, value = pcall(fn)
    if ok then return value end
    return fallback
end

local function full(obj)
    if not valid(obj) then return "<none>" end
    local name = safe(function() return obj:GetFullName() end, nil)
    return type(name) == "string" and name or "<unreadable>"
end

local function fmt(v)
    if not v then return "nil" end
    return string.format("(%.0f, %.0f, %.0f)", v.X, v.Y, v.Z)
end

local function loadObject(path)
    local obj = StaticFindObject(path)
    if valid(obj) then return obj end
    LoadAsset(path)
    return StaticFindObject(path)
end

local function shortName(obj)
    return (full(obj):match("([^/.:]+)$")) or "?"
end

-- ------------------------------------------------------------------ the player and the world
function M.playerPawn()
    local pc = FindFirstOf("PlayerController")
    if not valid(pc) then return nil end
    local pawn = pc.Pawn
    if not valid(pawn) then return nil end
    return pawn
end

-- Returns a key that changes on every world load (same name, new object), or nil off the main map.
function M.worldKey()
    local pawn = M.playerPawn()
    if not pawn then return nil end
    local world = pawn:GetWorld()
    if not valid(world) then return nil end
    local name = world:GetFullName()
    if not name:find(GAME_WORLD, 1, true) then return nil end
    return name .. "@" .. tostring(world.GetAddress and world:GetAddress() or "")
end

local function location(actor)
    local v = actor:K2_GetActorLocation()
    return { X = v.X, Y = v.Y, Z = v.Z }
end

local function ahead(pawn, metres)
    local pc = FindFirstOf("PlayerController")
    local yaw = math.rad(pc:GetControlRotation().Yaw)
    local p = location(pawn)
    return { X = p.X + math.cos(yaw) * metres * 100, Y = p.Y + math.sin(yaw) * metres * 100, Z = p.Z }, math.deg(yaw)
end

local function distanceM(a, b)
    local dx, dy, dz = a.X - b.X, a.Y - b.Y, a.Z - b.Z
    return math.sqrt(dx * dx + dy * dy + dz * dz) / 100
end

-- ------------------------------------------------------------------ reflection
-- One "name:Type" entry per parameter, or nil if UE4SS can't list them.
function M.params(fn)
    local out = {}
    local ok = pcall(function()
        fn:ForEachProperty(function(prop)
            local name = safe(function() return prop:GetFName():ToString() end, nil)
            local kind = safe(function() return prop:GetClass():GetFName():ToString() end, nil)
            if not (name and kind) then
                -- Fallback: "ObjectProperty /Script/X.Class:Function:Param"
                local f = safe(function() return prop:GetFullName() end, "?")
                kind = kind or f:match("^(%S+)")
                name = name or f:match("([^:]+)$")
            end
            table.insert(out, string.format("%s:%s", tostring(name), tostring(kind)))
        end)
    end)
    if not ok then return nil end
    return out
end

local function signature(path)
    local fn = StaticFindObject(path)
    if not valid(fn) then return path .. "  NOT FOUND" end
    local ps = M.params(fn)
    return path .. "(" .. (ps and table.concat(ps, ", ") or "<params unreadable>") .. ")"
end

-- Logs the listed functions, then every native function matching SIGNATURE_WORDS.
function M.reflect()
    log("reflect: named functions")
    for _, path in ipairs(M.SIGNATURES) do log("  sig " .. signature(path)) end
    local seen, listed = {}, 0
    for _, fn in ipairs(safe(function() return FindAllOf("Function") end, nil) or {}) do
        local path = full(fn):match("^Function (.+)$")
        if path and path:find("^/Script/") and not seen[path] then
            for _, word in ipairs(M.SIGNATURE_WORDS) do
                if path:find(word, 1, true) then
                    seen[path] = true
                    listed = listed + 1
                    log("  sig " .. signature(path))
                    break
                end
            end
        end
    end
    log(string.format("reflect: listed %d matching native functions", listed))
    M.listFunctions()
    -- What the game's own confuse effect is set to (ConfuseGameplayEffectData fields, from the .usmap).
    local ge = try("load GE_Confuse", function() return loadObject(GE_CONFUSE) end)
    local cdo = valid(ge) and safe(function() return ge:GetCDO() end, nil)
    if not valid(cdo) then
        cdo = StaticFindObject("/Game/Gameplay/UtilityMagic/PerkSpells/Confuse/GE_Confuse.Default__GE_Confuse_C")
    end
    if valid(cdo) then
        log(string.format("GE_Confuse defaults: bShouldFollowConfuser=%s bTakingDamageCanRemoveConfuse=%s bShouldAgroPulse=%s",
            tostring(safe(function() return cdo.bShouldFollowConfuser end, "?")),
            tostring(safe(function() return cdo.bTakingDamageCanRemoveConfuse end, "?")),
            tostring(safe(function() return cdo.bShouldAgroPulse end, "?"))))
    else
        log("GE_Confuse defaults: class " .. (valid(ge) and "loaded but no CDO" or "not loaded"))
    end
end

-- ------------------------------------------------------------------ describing AI
local function attitude(ai, target)
    local lib = StaticFindObject("/Script/Dominion.Default__DominionAiFunctionLibrary")
    if not valid(lib) then return "?" end
    return tostring(safe(function() return lib:GetAttitude(ai, target) end, "?"))
end

function M.describeAI(ai, pawn)
    return string.format("%s PL=%s skipSave=%s hp-dead=%s confused=%s followsConfuser=%s attitudeToYou=%s owner=%s instigator=%s controller=%s at %s (%.1f m)",
        shortName(ai),
        tostring(safe(function() return ai.PowerLevel end, "?")),
        tostring(safe(function() return ai.bSkipSpudStore end, "?")),
        tostring(safe(function() return ai.HealthComponent:IsDead() end, "?")),
        tostring(safe(function() return ai:IsConfused() end, "?")),
        tostring(safe(function() return ai:ShouldFollowConfuser() end, "?")),
        pawn and attitude(ai, pawn) or "?",
        shortName(safe(function() return ai.Owner end, nil)),
        shortName(safe(function() return ai.Instigator end, nil)),
        shortName(safe(function() return ai.Controller end, nil)),
        fmt(safe(function() return location(ai) end, nil)),
        pawn and safe(function() return distanceM(location(ai), location(pawn)) end, -1) or -1)
end

-- Every AI character within `radiusM` of you.
function M.nearbyAI(radiusM)
    local pawn = M.playerPawn()
    if not pawn then return {} end
    local here = location(pawn)
    local out = {}
    for _, ai in ipairs(safe(function() return FindAllOf("DominionAICharacter") end, nil) or {}) do
        if valid(ai) and safe(function() return distanceM(location(ai), here) <= radiusM end, false) then
            table.insert(out, ai)
        end
    end
    return out
end

function M.status(why)
    local pawn = M.playerPawn()
    if not pawn then return log("status: no player pawn") end
    log(string.format("status (%s): you at %s authority=%s", why, fmt(location(pawn)),
        tostring(safe(function() return pawn:HasAuthority() end, "?"))))
    local list = M.nearbyAI(50)
    log(string.format("  %d AI within 50 m", #list))
    for _, ai in ipairs(list) do log("  ai " .. M.describeAI(ai, pawn)) end
    local comp = safe(function() return pawn:GetFollowerComponent() end, nil)
    if valid(comp) then
        log(string.format("  follower component %s: Follower=%s DataAsset=%s timeLeft=%s",
            shortName(comp), shortName(safe(function() return comp.Follower end, nil)),
            shortName(safe(function() return comp.FollowerDataAsset end, nil)),
            tostring(safe(function() return comp.FollowerRealTimeRemaining end, "?"))))
    else
        log("  follower component: none found via GetFollowerComponent")
    end
end

-- P2 leftover check: our marked goblins must never come back after a reload.
function M.leftovers()
    local n = 0
    for _, ai in ipairs(safe(function() return FindAllOf("DominionAICharacter") end, nil) or {}) do
        if valid(ai) and full(ai):find("BP_AI_MeleeGoblin_Character", 1, true)
            and safe(function() return ai.PowerLevel end, nil) == MARK_POWER_LEVEL then
            n = n + 1
            log("P2 LEFTOVER " .. M.describeAI(ai, M.playerPawn()))
        end
    end
    log(string.format("P2 leftover check: %d marked goblin(s) (PL=%d) in the world", n, MARK_POWER_LEVEL))
end

-- ------------------------------------------------------------------ P1: kills
local seenVictims = {}   -- victim address -> calls; OnAIKilled can fire once per credited player
local function get(param) return safe(function() return param:get() end, param) end

function M.onAIKilled(self, killed, instigator, damageEvent)
    local victim = get(killed)
    local key = tostring(safe(function() return victim:GetAddress() end, full(victim)))
    seenVictims[key] = (seenVictims[key] or 0) + 1
    if seenVictims[key] > 1 then
        return log(string.format("P1 kill repeat #%d for %s (credited to %s), ignored", seenVictims[key],
            shortName(victim), shortName(get(self))))
    end
    local event = get(damageEvent)
    log(string.format("P1 KILL class=%s PL=%s at %s instigator=%s fatal=%s component=%s",
        full(safe(function() return victim:GetClass() end, nil)),
        tostring(safe(function() return victim.PowerLevel end, "?")),
        fmt(safe(function() return location(victim) end, nil)),
        full(get(instigator)),
        tostring(safe(function() return event.bIsFatalHit end, "?")),
        full(get(self))))
end

-- P1, attempt 3: the OnAIKilled hook registered but never fired (2026-12-16, goblin and Kebbit kills).
-- Poll instead: log once when an AI near you goes from alive to dead. No killer, by design.
local aliveSeen, deathLogged = {}, {}
local DEATH_WATCH_M = 60
function M.deathWatch()
    for _, ai in ipairs(M.nearbyAI(DEATH_WATCH_M)) do
        local key = tostring(safe(function() return ai:GetAddress() end, nil) or full(ai))
        local dead = safe(function() return ai.HealthComponent:IsDead() end, nil)
        if dead == false then
            aliveSeen[key] = true
        elseif dead == true and aliveSeen[key] and not deathLogged[key] then
            deathLogged[key] = true
            log(string.format("P1 DEATH class=%s PL=%s at %s", full(safe(function() return ai:GetClass() end, nil)),
                tostring(safe(function() return ai.PowerLevel end, "?")), fmt(safe(function() return location(ai) end, nil))))
        end
    end
end

-- Lists a class's own functions with parameters, to find a real death event (UE4SS ForEachFunction).
M.FUNCTION_CLASSES = {
    "/Script/Dominion.AiDeathComponent", "/Script/Dominion.HealthComponent",
    "/Script/Dominion.ProgressComponent", "/Script/Dominion.FollowerComponent",
}
function M.listFunctions()
    for _, path in ipairs(M.FUNCTION_CLASSES) do
        local cls = StaticFindObject(path)
        if not valid(cls) then
            log("functions of " .. path .. ": class NOT FOUND")
        else
            local names = {}
            local ok, err = pcall(function()
                cls:ForEachFunction(function(fn)
                    local ps = M.params(fn)
                    table.insert(names, shortName(fn) .. "(" .. (ps and table.concat(ps, ", ") or "?") .. ")")
                end)
            end)
            log(string.format("functions of %s: %d%s", path, #names, ok and "" or (" (ForEachFunction failed: " .. tostring(err) .. ")")))
            for _, n in ipairs(names) do log("  fn " .. n) end
        end
    end
end

function M.hookKills()
    local ok, err = pcall(RegisterHook, "/Script/Dominion.ProgressComponent:OnAIKilled", M.onAIKilled)
    if ok then log("P1: hooked ProgressComponent:OnAIKilled") else fail("P1 hook", err) end
end

-- ------------------------------------------------------------------ P2/P3: spawning
local spawned = {}   -- actors this probe spawned, for dismiss

local function finishAI(actor, label)
    local ctrl = try(label .. " controller", function()
        if not valid(actor.Controller) then actor:SpawnDefaultController() end
        return actor.Controller
    end)
    table.insert(spawned, actor)
    log(label .. ": " .. M.describeAI(actor, M.playerPawn())
        .. (valid(ctrl) and "" or "  (NO CONTROLLER: it will stand still)"))
end

-- P2: deferred spawn so PowerLevel and bSkipSpudStore are set before construction finishes.
function M.spawnMarked()
    local pawn = M.playerPawn()
    if not pawn then return fail("P2 spawn", "no player pawn") end
    local cls = loadObject(GOBLIN)
    if not valid(cls) then return fail("P2 spawn", "class not found: " .. GOBLIN) end
    local where, yaw = ahead(pawn, 6)
    local half = math.rad(yaw) / 2
    local transform = {
        Rotation = { X = 0.0, Y = 0.0, Z = math.sin(half), W = math.cos(half) },
        Translation = where,
        Scale3D = { X = 1.0, Y = 1.0, Z = 1.0 },
    }
    local gs = StaticFindObject("/Script/Engine.Default__GameplayStatics")
    -- ESpawnActorCollisionHandlingMethod 2 = AdjustIfPossibleButAlwaysSpawn; ESpawnActorScaleMethod 1 = MultiplyWithRoot
    local actor = try("P2 BeginDeferredActorSpawnFromClass", function()
        return gs:BeginDeferredActorSpawnFromClass(pawn, cls, transform, 2, nil, 1)
    end)
    if not valid(actor) then
        return fail("P2 spawn", "deferred spawn returned nothing (see the line above). P2 is a FAIL for the deferred route")
    end
    local set = try("P2 set before finish", function()
        actor.PowerLevel = MARK_POWER_LEVEL
        actor.bSkipSpudStore = true
        return true
    end)
    log(string.format("P2 before finish: set=%s PL=%s skipSave=%s", tostring(set == true),
        tostring(safe(function() return actor.PowerLevel end, "?")),
        tostring(safe(function() return actor.bSkipSpudStore end, "?"))))
    local done = try("P2 FinishSpawningActor", function() return gs:FinishSpawningActor(actor, transform, 1) end)
    if not valid(done) then return fail("P2 spawn", "FinishSpawningActor returned nothing") end
    finishAI(done, "P2 SPAWNED")
end

-- P3 opponent: an ordinary hostile goblin, spawned the proven way (DCC spike, 2026-12-09).
function M.spawnHostile()
    local pawn = M.playerPawn()
    if not pawn then return fail("hostile", "no player pawn") end
    local cls = loadObject(GOBLIN)
    if not valid(cls) then return fail("hostile", "class not found: " .. GOBLIN) end
    local where, yaw = ahead(pawn, 12)
    local actor = try("hostile SpawnActor", function()
        return pawn:GetWorld():SpawnActor(cls, where, { Pitch = 0.0, Yaw = yaw + 180.0, Roll = 0.0 })
    end)
    if not valid(actor) then return fail("hostile", "SpawnActor returned nothing") end
    try("hostile skip save", function() actor.bSkipSpudStore = true end)
    finishAI(actor, "HOSTILE SPAWNED")
end

-- P3a: the game's own follower route, exactly as BP_SMBG_SpawnKalphiteFollower does it:
-- Caster -> GetFollowerComponent -> ToggleFollower(DA_Kalphite_Friend).
-- Called only if ToggleFollower takes exactly one parameter: we don't guess its signature.
function M.nativeFollower()
    local pawn = M.playerPawn()
    if not pawn then return fail("P3a", "no player pawn") end
    local fn = StaticFindObject("/Script/Dominion.FollowerComponent:ToggleFollower")
    local ps = valid(fn) and M.params(fn) or nil
    log("P3a ToggleFollower signature: " .. (ps and table.concat(ps, ", ") or "unreadable"))
    if not ps or #ps ~= 1 or not ps[1]:find("ObjectProperty", 1, true) then
        return fail("P3a", "ToggleFollower is not (one object parameter); not calling it. Send me this log")
    end
    local comp = try("P3a GetFollowerComponent", function() return pawn:GetFollowerComponent() end)
    if not valid(comp) then return fail("P3a", "no follower component on your character") end
    local da = try("P3a load DA_Kalphite_Friend", function() return loadObject(KALPHITE_FRIEND_DA) end)
    if not valid(da) then return fail("P3a", "DA_Kalphite_Friend not loadable (Umbral Sands content)") end
    log(string.format("P3a data asset: FollowerLifetime=%s FollowerCooldown=%s FollowerPowerLevel=%s Effect=%s",
        tostring(safe(function() return da.FollowerLifetime end, "?")),
        tostring(safe(function() return da.FollowerCooldown end, "?")),
        tostring(safe(function() return da.FollowerPowerLevel end, "?")),
        shortName(safe(function() return da.EffectToApplyDuringSummon end, nil))))
    log("P3a calling ToggleFollower (if the game freezes here, that is the result: note it)")
    try("P3a ToggleFollower", function() comp:ToggleFollower(da) end)
    log("P3a ToggleFollower returned")
    for _, ms in ipairs({ 1000, 5000 }) do
        ExecuteWithDelay(ms, function()
            ExecuteInGameThread(function()
                local f = safe(function() return comp.Follower end, nil)
                if valid(f) then
                    log(string.format("P3a after %d ms: FOLLOWER %s timeLeft=%s", ms, M.describeAI(f, M.playerPawn()),
                        tostring(safe(function() return comp.FollowerRealTimeRemaining end, "?"))))
                else
                    log(string.format("P3a after %d ms: no follower on the component", ms))
                end
            end)
        end)
    end
end

-- Remove everything this probe spawned. The native follower is dismissed by toggling it again.
function M.dismiss()
    local n = 0
    for _, a in ipairs(spawned) do
        if valid(a) and try("dismiss", function() a:K2_DestroyActor(); return true end) then n = n + 1 end
    end
    spawned = {}
    log(string.format("dismiss: destroyed %d probe actor(s)", n))
    local pawn = M.playerPawn()
    local comp = pawn and safe(function() return pawn:GetFollowerComponent() end, nil)
    local da = comp and safe(function() return comp.FollowerDataAsset end, nil)
    if valid(comp) and valid(safe(function() return comp.Follower end, nil)) and valid(da) then
        try("dismiss native follower", function() comp:ToggleFollower(da) end)
        log("dismiss: toggled the native follower off")
    end
end

function M.forgetWorld()
    spawned = {}
    seenVictims = {}
    aliveSeen, deathLogged = {}, {}
end

return M
