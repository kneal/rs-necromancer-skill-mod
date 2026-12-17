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
    -- P3c: where InstantiateGameplayEffect / ApplyGameplayEffect live (classes BP_ConfuseProjectile imports)
    "/Script/Dominion.DominionGameplayEffectsComponent", "/Script/Dominion.GameplayAttributeEffectInterface",
    "/Script/Dominion.DominionRuntimeBlueprintLibrary", "/Script/Dominion.ConfuseGameplayEffectData",
    "/Script/Dominion.DominionStatusEffectData",
}
function M.listFunctions(paths)
    for _, path in ipairs(paths or M.FUNCTION_CLASSES) do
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

-- The player's follower component, checked against the logged signature (one object parameter).
local function followerComponent(label)
    local pawn = M.playerPawn()
    if not pawn then return fail(label, "no player pawn") end
    local fn = StaticFindObject("/Script/Dominion.FollowerComponent:ToggleFollower")
    local ps = valid(fn) and M.params(fn) or nil
    if not ps or #ps ~= 1 or not ps[1]:find("ObjectProperty", 1, true) then
        return fail(label, "ToggleFollower is not (one object parameter): " .. (ps and table.concat(ps, ", ") or "unreadable"))
    end
    local comp = try(label .. " GetFollowerComponent", function() return pawn:GetFollowerComponent() end)
    if not valid(comp) then return fail(label, "no follower component on your character") end
    return comp
end

local function describeAsset(label, da)
    log(string.format("%s data asset %s: FollowerLifetime=%s FollowerCooldown=%s FollowerPowerLevel=%s Effect=%s",
        label, shortName(da),
        tostring(safe(function() return da.FollowerLifetime end, "?")),
        tostring(safe(function() return da.FollowerCooldown end, "?")),
        tostring(safe(function() return da.FollowerPowerLevel end, "?")),
        shortName(safe(function() return da.EffectToApplyDuringSummon end, nil))))
end

-- Toggle the follower on, then report it after 1 s and 5 s.
local function summon(label, comp, da)
    log(label .. " calling ToggleFollower (if the game freezes here, that is the result: note it)")
    try(label .. " ToggleFollower", function() comp:ToggleFollower(da) end)
    log(label .. " ToggleFollower returned")
    for _, ms in ipairs({ 1000, 5000 }) do
        ExecuteWithDelay(ms, function()
            ExecuteInGameThread(function()
                local f = safe(function() return comp.Follower end, nil)
                if valid(f) then
                    log(string.format("%s after %d ms: FOLLOWER %s", label, ms, M.describeAI(f, M.playerPawn())))
                else
                    log(string.format("%s after %d ms: no follower on the component", label, ms))
                end
            end)
        end)
    end
end

-- P3a: the game's own follower route, exactly as BP_SMBG_SpawnKalphiteFollower does it:
-- Caster -> GetFollowerComponent -> ToggleFollower(DA_Kalphite_Friend). Passed 2026-12-16.
function M.nativeFollower()
    local comp = followerComponent("P3a")
    if not comp then return end
    local da = try("P3a load DA_Kalphite_Friend", function() return loadObject(KALPHITE_FRIEND_DA) end)
    if not valid(da) then return fail("P3a", "DA_Kalphite_Friend not loadable (Umbral Sands content)") end
    describeAsset("P3a", da)
    summon("P3a", comp, da)
end

-- ------------------------------------------------------------------ P3b: a goblin follower
-- What a soft pointer currently names, read three ways (UE4SS TSoftObjectPtr userdata: GetObjectID, GetWeakPtr).
local function describeSoft(v)
    if v == nil then return "nil" end
    local parts = { "type=" .. type(v) }
    local id = safe(function() return v:GetObjectID() end, nil)
    if id ~= nil then
        table.insert(parts, "path=" .. tostring(safe(function()
            return id.AssetPath.PackageName:ToString() .. "." .. id.AssetPath.AssetName:ToString()
        end, safe(function() return id:ToString() end, "?"))))
    end
    local weak = safe(function() return v:GetWeakPtr():Get() end, nil)
    if valid(weak) then table.insert(parts, "loaded=" .. full(weak)) end
    if #parts == 1 then table.insert(parts, "tostring=" .. tostring(v)) end
    return table.concat(parts, " ")
end

local GOBLIN_PACKAGE = "/Game/Gameplay/AI/GoblinFaction/MeleeGoblin/BP_AI_MeleeGoblin_Character"
local GOBLIN_ASSET = "BP_AI_MeleeGoblin_Character_C"
local function namesGoblin(v)
    return describeSoft(v):find("MeleeGoblin", 1, true) ~= nil
end

local goblinAsset = nil   -- built once per session
local function buildGoblinAsset()
    if valid(goblinAsset) then return goblinAsset end
    local cls = StaticFindObject("/Script/Dominion.FollowerDataAsset")
    local template = loadObject(KALPHITE_FRIEND_DA)
    -- Outer: the current world, so the asset goes away with it. (StaticFindObject on a bare package
    -- name such as /Engine/Transient throws "Name wasn't long": DCC spike, 2026-12-15.)
    local pawn = M.playerPawn()
    local outer = pawn and safe(function() return pawn:GetWorld() end, nil)
    if not (valid(cls) and valid(template) and valid(outer)) then
        return fail("P3b", string.format("class=%s template=%s world=%s", tostring(valid(cls)),
            tostring(valid(template)), tostring(valid(outer))))
    end
    -- StaticConstructObject(Class, Outer, Name, Flags, InternalFlags, bCopyTransients, bAssumeArchetype, Template)
    local da = try("P3b StaticConstructObject", function()
        return StaticConstructObject(cls, outer, 0, 0, 0, false, false, template)
    end)
    if not valid(da) then return fail("P3b", "StaticConstructObject returned nothing") end
    log("P3b made " .. full(da))
    log("P3b FollowerClass copied from the template: " .. describeSoft(safe(function() return da.FollowerClass end, nil)))
    try("P3b set numbers", function()
        da.FollowerLifetime = 90.0
        da.FollowerCooldown = 0.0
        da.FollowerPowerLevel = 2
    end)
    local goblin = loadObject(GOBLIN)
    -- Write attempts, each read back. The first that names the goblin wins.
    local attempts = {
        { "class object", function() da.FollowerClass = goblin end },
        { "path string", function() da.FollowerClass = GOBLIN end },
        { "soft path table", function()
            da.FollowerClass = { AssetPath = { PackageName = FName(GOBLIN_PACKAGE), AssetName = FName(GOBLIN_ASSET) }, SubPathString = "" }
        end },
    }
    for _, a in ipairs(attempts) do
        local ok, err = pcall(a[2])
        local now = safe(function() return da.FollowerClass end, nil)
        log(string.format("P3b write FollowerClass by %s: %s -> %s", a[1], ok and "no error" or ("error " .. tostring(err)),
            describeSoft(now)))
        if ok and namesGoblin(now) then
            goblinAsset = da
            describeAsset("P3b", da)
            return da
        end
    end
    return fail("P3b", "no write made FollowerClass name the goblin; not summoning. Send me this log")
end

-- Disabled 2026-12-16: writing FollowerClass (a soft-class field) from Lua crashed the game on
-- UE4SS 4.0.0 (UE4SS 4.1.0's changelog lists a Lua soft-property fix). Kept for reference only.
function M.goblinFollower()
    do return fail("P3b", "disabled: writing a soft-class field crashed the game (2026-12-16)") end
    local comp = followerComponent("P3b")
    if not comp then return end
    if valid(safe(function() return comp.Follower end, nil)) then
        return fail("P3b", "you already have a follower; say dismiss first")
    end
    local da = buildGoblinAsset()
    if not valid(da) then return end
    summon("P3b", comp, da)
end

-- ------------------------------------------------------------------ P3c: confuse a goblin we spawn
-- Signatures logged 2026-12-16 (reflect, DominionGameplayEffectsComponent):
--   InstantiateGameplayEffect(DataClass, InstigatingGE, bForceNewInstance) -> FDominionGameplayEffectHandle
--   ApplyGameplayEffect(Instigator, Source, Handle, bIgnoreChanceToApply) -> bool
-- Same chain as BP_ConfuseProjectile:ApplyConfuseGEToTarget. Only bool fields are written (no soft fields).
local GE_CONFUSE_CDO = "/Game/Gameplay/UtilityMagic/PerkSpells/Confuse/GE_Confuse.Default__GE_Confuse_C"
local confuseSaved = nil   -- original CDO flags while a P3c minion exists

local function signatureIs(path, expected)
    local fn = StaticFindObject(path)
    local ps = valid(fn) and M.params(fn) or nil
    local got = ps and table.concat(ps, ", ") or "unreadable"
    if got ~= expected then fail("P3c", path .. " changed: " .. got) return false end
    return true
end

local function confuseDefaults()
    loadObject(GE_CONFUSE)
    local cdo = StaticFindObject(GE_CONFUSE_CDO)
    if not valid(cdo) then fail("P3c", "GE_Confuse defaults not found") return nil end
    return cdo
end

local function describeConfuse(cdo)
    return string.format("bShouldFollowConfuser=%s bTakingDamageCanRemoveConfuse=%s Duration=%s",
        tostring(safe(function() return cdo.bShouldFollowConfuser end, "?")),
        tostring(safe(function() return cdo.bTakingDamageCanRemoveConfuse end, "?")),
        tostring(safe(function() return cdo.Data.Duration end, "?")))
end

function M.restoreConfuse()
    if not confuseSaved then return end
    local cdo = confuseDefaults()
    if cdo then
        try("P3c restore", function()
            cdo.bShouldFollowConfuser = confuseSaved.follow
            cdo.bTakingDamageCanRemoveConfuse = confuseSaved.damage
        end)
        log("P3c restored GE_Confuse defaults: " .. describeConfuse(cdo))
    end
    confuseSaved = nil
end

local function spawnGoblinDeferred(pawn, metres, powerLevel)
    local cls = loadObject(GOBLIN)
    if not valid(cls) then return nil end
    local where, yaw = ahead(pawn, metres)
    local half = math.rad(yaw) / 2
    local transform = { Rotation = { X = 0.0, Y = 0.0, Z = math.sin(half), W = math.cos(half) },
                        Translation = where, Scale3D = { X = 1.0, Y = 1.0, Z = 1.0 } }
    local gs = StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local actor = try("P3c deferred spawn", function() return gs:BeginDeferredActorSpawnFromClass(pawn, cls, transform, 2, nil, 1) end)
    if not valid(actor) then return nil end
    try("P3c set before finish", function() actor.PowerLevel = powerLevel; actor.bSkipSpudStore = true end)
    local done = try("P3c finish spawn", function() return gs:FinishSpawningActor(actor, transform, 1) end)
    if not valid(done) then return nil end
    try("P3c controller", function() if not valid(done.Controller) then done:SpawnDefaultController() end end)
    table.insert(spawned, done)
    return done
end

-- The AI's current gameplay tags (FGameplayTagContainer.GameplayTags[].TagName), or "?".
local function tagsOf(gec)
    local names = {}
    local ok = pcall(function()
        local container = gec:GetGameplayTags()
        container.GameplayTags:ForEach(function(_, e)
            table.insert(names, e:get().TagName:ToString())
        end)
    end)
    if not ok then return "?" end
    return #names > 0 and table.concat(names, ",") or "(none)"
end

local function hasEffect(gec, handle)
    return tostring(safe(function() return gec:HasGameplayEffect(handle) end, "?"))
end

-- P3c, attempt 2 (third try at a friendly goblin): confuse an AI that has been alive a while,
-- logging whether the effect can apply, whether it is held, and the tags before and after.
local function confuseTarget(ai)
    local pawn = M.playerPawn()
    if not (pawn and valid(ai)) then return fail("P3c", "no player or no target") end
    local base = "/Script/Dominion.DominionGameplayEffectsComponent:"
    if not signatureIs(base .. "InstantiateGameplayEffect",
            "DataClass:ClassProperty, InstigatingGE:ObjectProperty, bForceNewInstance:BoolProperty, ReturnValue:StructProperty")
        or not signatureIs(base .. "ApplyGameplayEffect",
            "Instigator:ObjectProperty, Source:ObjectProperty, Handle:StructProperty, bIgnoreChanceToApply:BoolProperty, ReturnValue:BoolProperty") then
        return
    end
    local geClass = loadObject(GE_CONFUSE)
    local cdo = confuseDefaults()
    if not (valid(geClass) and cdo) then return fail("P3c", "GE_Confuse class not loadable") end
    if not confuseSaved then
        confuseSaved = { follow = safe(function() return cdo.bShouldFollowConfuser end, false),
                         damage = safe(function() return cdo.bTakingDamageCanRemoveConfuse end, true) }
    end
    try("P3c set defaults", function()
        cdo.bShouldFollowConfuser = true
        cdo.bTakingDamageCanRemoveConfuse = false
    end)
    log("P3c GE_Confuse defaults now: " .. describeConfuse(cdo))

    local gec = safe(function() return ai.GameplayEffectsComponent end, nil)
    if not valid(gec) then return fail("P3c", "target has no GameplayEffectsComponent") end
    log("P3c target before: " .. M.describeAI(ai, pawn) .. " tags=" .. tagsOf(gec))
    local handle = try("P3c InstantiateGameplayEffect", function() return gec:InstantiateGameplayEffect(geClass, nil, false) end)
    if handle == nil then return fail("P3c", "InstantiateGameplayEffect returned nothing") end
    log(string.format("P3c instantiated: handleID=%s canApply=%s held=%s",
        tostring(safe(function() return handle.ID.Value end, safe(function() return handle.ID end, "?"))),
        tostring(safe(function() return gec:CanApplyGameplayEffect(handle) end, "?")), hasEffect(gec, handle)))
    local applied = try("P3c ApplyGameplayEffect", function() return gec:ApplyGameplayEffect(pawn, pawn, handle, true) end)
    log(string.format("P3c ApplyGameplayEffect returned %s held=%s tags=%s", tostring(applied), hasEffect(gec, handle), tagsOf(gec)))
    for _, ms in ipairs({ 1000, 5000, 15000 }) do
        ExecuteWithDelay(ms, function()
            ExecuteInGameThread(function()
                if valid(ai) then
                    log(string.format("P3c after %d ms: MINION %s held=%s tags=%s", ms, M.describeAI(ai, M.playerPawn()),
                        hasEffect(gec, handle), tagsOf(gec)))
                else
                    log(string.format("P3c after %d ms: the target is gone", ms))
                end
            end)
        end)
    end
end

local SETTLE_MS = 3000   -- let a fresh spawn finish setting up before confusing it

function M.confuseMinion()
    local pawn = M.playerPawn()
    if not pawn then return fail("P3c", "no player pawn") end
    local goblin = spawnGoblinDeferred(pawn, 8, 2)
    if not goblin then return fail("P3c", "goblin did not spawn") end
    log(string.format("P3c goblin spawned; confusing it in %d ms: %s", SETTLE_MS, M.describeAI(goblin, pawn)))
    ExecuteWithDelay(SETTLE_MS, function()
        ExecuteInGameThread(function() try("P3c confuse", function() confuseTarget(goblin) end) end)
    end)
end

-- Confuse the nearest living goblin within 25 m (natural or spawned).
function M.confuseNearest()
    local pawn = M.playerPawn()
    if not pawn then return fail("P3c", "no player pawn") end
    local here, best, bestM = location(pawn), nil, 1e9
    for _, ai in ipairs(M.nearbyAI(25)) do
        local dead = safe(function() return ai.HealthComponent:IsDead() end, true)
        if not dead and full(ai):find("Goblin", 1, true) then
            local d = safe(function() return distanceM(location(ai), here) end, 1e9)
            if d < bestM then best, bestM = ai, d end
        end
    end
    if not best then return fail("P3c", "no living goblin within 25 m (say hostile first)") end
    confuseTarget(best)
end

-- Remove everything this probe spawned. The native follower is dismissed by toggling it again.
-- ------------------------------------------------------------------ P4: three minions at once
-- FollowerComponent has one Follower slot (usmap: Follower: Object, Handle: Struct), so a
-- second ToggleFollower probably dismisses the first. P4a measures that; P4b tests a workaround.
local P4_GAP_MS = 2500

-- Living goblins within 60 m that are friendly to you (attitude 0).
local function friendlyGoblins(pawn)
    local list = {}
    for _, ai in ipairs(M.nearbyAI(60)) do
        local dead = safe(function() return ai.HealthComponent:IsDead() end, true)
        if not dead and full(ai):find("Goblin", 1, true) and attitude(ai, pawn) == "0" then
            table.insert(list, shortName(ai))
        end
    end
    return list
end

local function p4Report(label, comp)
    local pawn = M.playerPawn()
    local slot = safe(function() return comp.Follower end, nil)
    local friends = friendlyGoblins(pawn)
    log(string.format("%s: slot=%s friendlyGoblins=%d [%s] timeLeft=%s", label,
        valid(slot) and shortName(slot) or "<empty>", #friends, table.concat(friends, ", "),
        tostring(safe(function() return comp.FollowerRealTimeRemaining end, "?"))))
end

-- Run `step(i)` for i = 1..3, P4_GAP_MS apart, then report once more after the last.
local function threeTimes(label, comp, step)
    for i = 1, 3 do
        ExecuteWithDelay((i - 1) * P4_GAP_MS, function()
            ExecuteInGameThread(function()
                try(label .. " call " .. i, function() step(i) end)
                ExecuteWithDelay(1500, function()
                    ExecuteInGameThread(function() p4Report(string.format("%s after call %d", label, i), comp) end)
                end)
            end)
        end)
    end
end

local function followerAsset(label)
    local comp = followerComponent(label)
    if not comp then return nil end
    local da = loadObject(KALPHITE_FRIEND_DA)
    if not valid(da) then fail(label, "DA_Kalphite_Friend not loadable") return nil end
    describeAsset(label, da)
    p4Report(label .. " before", comp)
    return comp, da
end

-- P4a: call ToggleFollower three times. Does each call add, replace, or dismiss?
function M.threeToggles()
    local comp, da = followerAsset("P4a")
    if not comp then return end
    threeTimes("P4a", comp, function() comp:ToggleFollower(da) end)
end

-- P4b: summon, then empty the component's Follower slot (a hard object field, not a soft one)
-- so the next call sees no follower. Detached goblins go on the dismiss list: the component
-- no longer owns them, so its lifetime timer may not remove them.
function M.threeDetached()
    local comp, da = followerAsset("P4b")
    if not comp then return end
    threeTimes("P4b", comp, function(i)
        if i > 1 then
            local prev = safe(function() return comp.Follower end, nil)
            if valid(prev) then
                table.insert(spawned, prev)
                comp.Follower = nil
                log(string.format("P4b detached %s; slot now %s", shortName(prev),
                    valid(safe(function() return comp.Follower end, nil)) and "STILL SET" or "<empty>"))
            end
        end
        comp:ToggleFollower(da)
    end)
end

-- ------------------------------------------------------------------ P5: award skill XP
-- This build has no SkillComponent:AwardSkillXP. RuneSchema 1.0.2 (CharacterNativeData.cpp,
-- AwardSkillXP) instead raises Skills[i].CurrentXP for the record whose SkillData matches, then
-- calls SkillComponent:OnRep_Skills(PreviousSkills) with a copy of the array from before.
-- Fields from the usmap: SkillComponent.Skills: Array<Skill>; Skill = { CurrentXP: Int, SkillData: Object }.
-- The component is the controller's `SkillComponent` member (the same lookup RuneSchema uses).
local P5_SKILL = "SKILL_Magic"   -- a vanilla skill, until Necromancy exists (M2)
local P5_AMOUNT = 50             -- probe value only; real XP amounts live in data files

local function skillComponent(label)
    local pc = FindFirstOf("PlayerController")
    if not valid(pc) then return fail(label, "no player controller") end
    local auth = safe(function() return pc:HasAuthority() end, "?")
    local comp = safe(function() return pc.SkillComponent end, nil)
    if not valid(comp) then return fail(label, "controller has no SkillComponent") end
    return comp, pc, auth
end

-- Every skill record as { index, record, data, name, xp }.
local function skillRecords(comp)
    local list = {}
    comp.Skills:ForEach(function(i, elem)
        local rec = elem:get()
        local data = safe(function() return rec.SkillData end, nil)
        table.insert(list, { index = i, record = rec, data = data,
            name = valid(data) and shortName(data) or "<none>",
            xp = safe(function() return rec.CurrentXP end, "?") })
    end)
    return list
end

local function level(comp, data)
    return tostring(safe(function() return comp:GetSkillLevel(data) end, "?"))
end

-- P5a (read-only): where the skills live, what the component can do, and every skill's XP.
function M.skills()
    local comp, pc, auth = skillComponent("P5a")
    if not comp then return end
    log(string.format("P5a SkillComponent %s on %s (authority=%s)", full(comp), shortName(pc), tostring(auth)))
    M.listFunctions({ "/Script/Dominion.SkillComponent", "/Script/Dominion.SkillData" })
    local list = try("P5a read Skills", function() return skillRecords(comp) end) or {}
    log(string.format("P5a %d skill record(s)", #list))
    for _, s in ipairs(list) do
        log(string.format("  skill %d %s CurrentXP=%s level=%s", s.index, s.name, tostring(s.xp), level(comp, s.data)))
    end
end

-- P5b: add P5_AMOUNT XP to P5_SKILL the way RuneSchema does, then read it back.
function M.awardXP()
    local comp, _, auth = skillComponent("P5b")
    if not comp then return end
    if auth ~= true then return fail("P5b", "not the authority (host); XP is host-only") end
    local list = try("P5b read Skills", function() return skillRecords(comp) end)
    if not list then return end
    local target, previous = nil, {}
    for _, s in ipairs(list) do
        table.insert(previous, { CurrentXP = s.xp, SkillData = s.data })
        if s.name == P5_SKILL then
            if target then return fail("P5b", P5_SKILL .. " appears twice") end
            target = s
        end
    end
    if not target then return fail("P5b", P5_SKILL .. " not in Skills") end
    if type(target.xp) ~= "number" or target.xp < 0 then return fail("P5b", "bad CurrentXP " .. tostring(target.xp)) end
    local before, beforeLevel = target.xp, level(comp, target.data)
    try("P5b write CurrentXP", function() target.record.CurrentXP = before + P5_AMOUNT end)
    local notified = try("P5b OnRep_Skills(previous)", function() comp:OnRep_Skills(previous); return true end)
    local after = safe(function() return skillRecords(comp)[target.index].xp end, "?")
    log(string.format("P5b %s XP %d -> %s (wanted %d), level %s -> %s, OnRep_Skills %s",
        P5_SKILL, before, tostring(after), before + P5_AMOUNT, beforeLevel, level(comp, target.data),
        notified and "called" or "FAILED"))
end

-- ------------------------------------------------------------------ P6: which spell was cast, by whom
-- P6a (RuneSchema skillFunctionWatch, 2026-12-16): each cast calls
-- PlayerModularAbilityComponent:Multicast_SendPayloadForAbility(AbilityNetId, ActivationId) once.
-- usmap: PlayerModularAbilityComponent { PlayerCharacter, CurrentAbilityActor },
-- ModularAbilityActor { Data (the spell's ModularAbilityData), AbilityDataNetId }.
local CAST_FN = "/Script/Dominion.PlayerModularAbilityComponent:Multicast_SendPayloadForAbility"
local lastAbility = {}   -- component name -> ability actor name last seen

local function describeCast(comp)
    local actor = safe(function() return comp.CurrentAbilityActor end, nil)
    local data = valid(actor) and safe(function() return actor.Data end, nil) or nil
    return string.format("spell=%s caster=%s component=%s",
        valid(data) and full(data) or "<no current ability>",
        shortName(safe(function() return comp.PlayerCharacter end, nil)), shortName(comp))
end

-- Polled every tick: logs each new ability actor on any player's ability components.
function M.castWatch()
    for _, comp in ipairs(FindAllOf("PlayerModularAbilityComponent") or {}) do
        local key = full(comp)
        local actor = safe(function() return comp.CurrentAbilityActor end, nil)
        local now = valid(actor) and full(actor) or nil
        if now and now ~= lastAbility[key] then log("P6 CAST (poll) " .. describeCast(comp)) end
        lastAbility[key] = now
    end
end

function M.onCast(self, netId, activationId)
    local comp = safe(function() return self:get() end, nil)
    if not valid(comp) then return end
    log(string.format("P6 CAST (hook) activation=%s %s", tostring(safe(function() return activationId:get() end, "?")),
        describeCast(comp)))
end

function M.hookCasts()
    local ok, err = pcall(RegisterHook, CAST_FN, M.onCast)
    if ok then log("P6: hooked " .. CAST_FN) else fail("P6 hook", err) end
end

-- ------------------------------------------------------------------ P7: per-character saved data
-- RSSaves 1.4.0 (bundled with RuneSchema 1.0.2) registers these Lua globals (source/rssaves/MODDER-GUIDE.md):
--   status, revision, schema, payload = RSSavesReadV1(guid, owner, #guid, #owner)
--   status, newRevision = RSSavesWriteV1(guid, owner, revision, schema, payload, #guid, #owner, #payload)
--   status, listJson = RSSavesListV1(guid, #guid)
--   status, embeddedRevision, saveGeneration = RSSavesEmbeddedRevisionV1(guid, owner, #guid, #owner)
-- Character GUID (usmap): DominionPlayerState.OwnerGuid (DomOwnerGuid) .CharacterGuid (DomCharacterGuid)
-- .InnerGuid (Guid {A, B, C, D}); RSSaves takes it as 32 hex digits.
local SAVE_OWNER = "kneal.necromancy-probe"   -- probe-only section; the real mod gets its own ID
local SAVE_SCHEMA = 1

local function characterGuid()
    local pc = FindFirstOf("PlayerController")
    local ps = valid(pc) and safe(function() return pc.PlayerState end, nil) or nil
    if not valid(ps) then return nil, "no player state" end
    local g = safe(function() return ps.OwnerGuid.CharacterGuid.InnerGuid end, nil)
    if not g then return nil, "OwnerGuid.CharacterGuid.InnerGuid unreadable" end
    local parts = {}
    for _, k in ipairs({ "A", "B", "C", "D" }) do
        local v = safe(function() return g[k] end, nil)
        if type(v) ~= "number" then return nil, "Guid." .. k .. " unreadable" end
        table.insert(parts, string.format("%08X", math.tointeger(v) & 0xFFFFFFFF))
    end
    local guid = table.concat(parts)
    if guid == string.rep("0", 32) then return nil, "character GUID is all zeros (not loaded yet?)" end
    return guid
end

local function saveApi(label)
    for _, name in ipairs({ "RSSavesReadV1", "RSSavesWriteV1", "RSSavesListV1", "RSSavesEmbeddedRevisionV1" }) do
        if type(_G[name]) ~= "function" then fail(label, name .. " is not available in this Lua state") return false end
    end
    return true
end

local function readSection(guid)
    return RSSavesReadV1(guid, SAVE_OWNER, #guid, #SAVE_OWNER)
end

-- P7a: the GUID, the API, this character's sections, and our section.
function M.saveRead()
    local guid, why = characterGuid()
    if not guid then return fail("P7", why) end
    if not saveApi("P7") then return end
    log("P7 character GUID " .. guid)
    local ls, list = RSSavesListV1(guid, #guid)
    log(string.format("P7 sections of this character: %s %s", tostring(ls), tostring(list)))
    local status, revision, schema, payload = readSection(guid)
    log(string.format("P7 read %s: status=%s revision=%s schema=%s payload=%s",
        SAVE_OWNER, tostring(status), tostring(revision), tostring(schema), tostring(payload)))
    local es, embedded, generation = RSSavesEmbeddedRevisionV1(guid, SAVE_OWNER, #guid, #SAVE_OWNER)
    log(string.format("P7 embedded in the character save: status=%s revision=%s saveGeneration=%s",
        tostring(es), tostring(embedded), tostring(generation)))
end

-- P7b: write a counter (one more than last time) and this character's GUID.
function M.saveWrite()
    local guid, why = characterGuid()
    if not guid then return fail("P7", why) end
    if not saveApi("P7") then return end
    local status, revision, _, payload = readSection(guid)
    if status ~= "ok" and status ~= "missing" then return fail("P7", "read returned " .. tostring(status)) end
    local count = status == "ok" and tonumber(tostring(payload):match("count=(%d+)")) or 0
    local newPayload = string.format("count=%d guid=%s written=%s", count + 1, guid, (os and os.date) and os.date("!%Y-%m-%dT%H:%M:%SZ") or "?")
    local expected = status == "ok" and math.tointeger(revision) or 0
    local ws, newRevision = RSSavesWriteV1(guid, SAVE_OWNER, expected, SAVE_SCHEMA, newPayload,
        #guid, #SAVE_OWNER, #newPayload)
    log(string.format("P7 write %s: status=%s revision %s -> %s payload=%s",
        SAVE_OWNER, tostring(ws), tostring(expected), tostring(newRevision), newPayload))
end

-- ------------------------------------------------------------------ test helper: runes for P6
-- DominionRuntimeBlueprintLibrary:TryGiveItemToPlayer(PlayerController, ItemData, Count) -> bool
-- (signature logged 2026-12-16). Rune paths from `make find-asset Q=ITEM_Rune_`.
local RUNE_DIR = "/Game/Gameplay/Items/Resources/Magic/"
local RUNES = { "Air", "Water", "Earth", "Fire", "Astral", "Law", "Nature" }
local RUNE_COUNT = 100   -- test helper only

function M.giveRunes()
    local pc = FindFirstOf("PlayerController")
    if not valid(pc) then return fail("runes", "no player controller") end
    local lib = StaticFindObject("/Script/Dominion.Default__DominionRuntimeBlueprintLibrary")
    if not valid(lib) then return fail("runes", "DominionRuntimeBlueprintLibrary not found") end
    for _, name in ipairs(RUNES) do
        local item = loadObject(RUNE_DIR .. "ITEM_Rune_" .. name .. ".ITEM_Rune_" .. name)
        if valid(item) then
            local ok = try("runes give " .. name, function() return lib:TryGiveItemToPlayer(pc, item, RUNE_COUNT) end)
            log(string.format("runes: %d %s rune(s) -> %s", RUNE_COUNT, name, tostring(ok)))
        else
            fail("runes", name .. " rune not loadable")
        end
    end
end

function M.dismiss()
    local n = 0
    for _, a in ipairs(spawned) do
        if valid(a) and try("dismiss", function() a:K2_DestroyActor(); return true end) then n = n + 1 end
    end
    spawned = {}
    log(string.format("dismiss: destroyed %d probe actor(s)", n))
    M.restoreConfuse()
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
    goblinAsset = nil
    M.restoreConfuse()
end

return M
