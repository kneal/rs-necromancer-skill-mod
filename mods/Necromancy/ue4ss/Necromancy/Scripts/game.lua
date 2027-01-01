-- The ONLY file that touches Unreal objects or function paths (SPEC 7).
-- Every call is from an M0 probe (docs/probes/01-minions.md) unless marked UNPROBED.
local host = require("host")
local aim = require("aim")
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

-- For files in OUR pak. LoadAsset only finds what is on the game's asset list, and mod files aren't (the white square,
-- 2026-12-21). GetAsset loads by name; same call as UE4SS's own BPModLoaderMod.
local function loadModAsset(path)
    local obj = StaticFindObject(path)
    if valid(obj) then return obj end
    local package, name = path:match("^(.+)%.([^.]+)$")
    StaticFindObject("/Script/AssetRegistry.Default__AssetRegistryHelpers"):GetAsset({
        PackageName = FName(package, EFindName.FNAME_Add), AssetName = FName(name, EFindName.FNAME_Add) })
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

-- ------------------------------------------------------------------ Rupture's aim circle and outline
-- While aiming Rupture the game shows Cabbage Rain's circle (spells/10-spells.jsonc), an actor of this class
-- (BP_SpellPlacementVisualizer_CabbageRain, game files). Nobody else uses that spell here yet; UNPROBED.
local CIRCLE_CLASS = "BP_SpellPlacementVisualizer_CabbageRain_C"
local OUTLINE = "/Game/Materials/Overlay/MI_ValidSpellTargetOverlay.MI_ValidSpellTargetOverlay"   -- game files
local circle = nil
local circleLookAt = 0

-- Where the aim circle is now, as { x, y, z }, or nil when you aren't aiming. The game keeps spare circles around,
-- one at 0, 0, 0 (15:18), so only a shown circle within 30 m of you counts. Looks for a new one at most every half
-- second, since that walks every object.
-- The dome drawn is the circle's BodySphere, an engine Sphere mesh 100 units across (game files:
-- BP_SpellPlacementVisualizer_CabbageRain has BodySphere and /Engine/BasicShapes/Sphere), so its own position and
-- scale give the circle you see; radiusM is nil if the sphere can't be read. UNPROBED.
-- Cabbage Rain's dome is 0.9 m across from its middle (15:24), too small to aim with in a fight, so ours is drawn at
-- radiusM (SceneComponent:SetWorldScale3D; the mesh is 100 units across, so scale = diameter in metres). UNPROBED.
-- complexity: each Unreal read (hidden, sphere, scale, position) is guarded with its own fallback. Risk: a wrong
-- fallback hides or misplaces the Rupture circle. No selftest scenario aims Rupture; only play shows it.
local function usable(c, radiusM)
    if not valid(c) or safe(function() return c.bHidden end, true) then return nil end
    local sphere = safe(function() return c.BodySphere end, nil)
    if radiusM and valid(sphere) then
        local want = radiusM * 2
        local have = safe(function() return sphere:K2_GetComponentScale().X end, nil)
        if type(have) == "number" and math.abs(have - want) > 0.05 then
            try("size the circle", function() sphere:SetWorldScale3D({ X = want, Y = want, Z = want }) end)
        end
    end
    local p = valid(sphere) and safe(function() return sphere:K2_GetComponentLocation() end, nil)
        or safe(function() return c:K2_GetActorLocation() end, nil)
    local here = M.playerPosition()
    if not (p and here) then return nil end
    p = { X = p.X, Y = p.Y, Z = p.Z }
    if distanceM(p, here) > 30 then return nil end
    local scale = valid(sphere) and safe(function() return sphere:K2_GetComponentScale().X end, nil) or nil
    return { x = p.X, y = p.Y, z = p.Z, radiusM = type(scale) == "number" and scale * 0.5 or nil,
        fromSphere = valid(sphere) }
end
function M.aimCircle(now, radiusM)
    local spot = usable(circle, radiusM)
    if spot then return spot end
    circle = nil
    if now < circleLookAt then return nil end
    circleLookAt = now + 0.5
    for _, c in ipairs(safe(function() return FindAllOf(CIRCLE_CLASS) end, nil) or {}) do
        spot = usable(c, radiusM)
        if spot then circle = c return spot end
    end
    return nil
end

-- Puts the game's green "valid target" outline on a creature, or takes it off: MeshComponent's SetOverlayMaterial
-- (UE 5.6 engine; usmap MeshComponent.OverlayMaterial). Putting it on works (2026-12-21 15:17). Taking it off with nil
-- did nothing (UE4SS drops nil, as with class fields), so the outline it had before is kept and put back.
local overlayBefore = {}     -- actor name -> its overlay before ours (an empty object)
function M.outline(actor, on)
    if not valid(actor) then return false end
    local key = full(actor)
    if on then
        local material = loadObject(OUTLINE)
        if not valid(material) then return fail("outline", "material not found: " .. OUTLINE) end
        if overlayBefore[key] == nil then overlayBefore[key] = actor.Mesh.OverlayMaterial end
        return try("outline", function() actor.Mesh:SetOverlayMaterial(material) return true end) == true
    end
    local old = overlayBefore[key]
    overlayBefore[key] = nil
    if old == nil then return false end
    local ok = try("outline off", function() actor.Mesh:SetOverlayMaterial(old) return true end) == true
    local still = safe(function() return M.shortName(actor.Mesh.OverlayMaterial) end, "?")
    if still == "MI_ValidSpellTargetOverlay" then fail("outline off", "still outlined") end
    return ok
end

-- Probe: the Dark Altar's soul glow on a minion, in a colour we pick (Neal, 2026-12-23: every minion glows its wisp's
-- colour). The game's Ensouled monsters wear MI_VFX_Soul_Overlay_01 (read from BP_AI_DragonHatchlingGreen_Ensouled_
-- Character's cooked file); its strings name the settings "Color 1", "Color 2" and "Emmissive Mult". This copies it
-- with the engine's KismetMaterialLibrary.CreateDynamicMaterialInstance(WorldContext, Parent, OptionalName,
-- CreationFlags), sets the colours (MaterialInstanceDynamic.SetVectorParameterValue) and puts the copy in the overlay
-- slot (SetOverlayMaterial, proven by the outline). An Ensouled monster's own copy (MeshOverlayMaterialManager.
-- CurrentDynamicMaterial, usmap) is recoloured too. UNPROBED; returns a line for the log.
M.SOUL_OVERLAY = "/Game/Art/VFX/Library/Prayer/Materials/MI_VFX_Soul_Overlay_01.MI_VFX_Soul_Overlay_01"
-- A material's own colour and number settings (MaterialInstance.VectorParameterValues / ScalarParameterValues, usmap):
-- a line for the log, the colour names and the numbers by name.
local function materialParams(mi)
    local out, colours, numbers = {}, {}, {}
    safe(function()
        mi.VectorParameterValues:ForEach(function(_, e)
            local v = e:get()
            local c, name = v.ParameterValue, v.ParameterInfo.Name:ToString()
            table.insert(colours, name)
            table.insert(out, string.format("%s=(%.2f,%.2f,%.2f)", name, c.R, c.G, c.B))
        end)
    end)
    safe(function()
        mi.ScalarParameterValues:ForEach(function(_, e)
            local v = e:get()
            local name = v.ParameterInfo.Name:ToString()
            numbers[name] = v.ParameterValue
            table.insert(out, string.format("%s=%.2f", name, v.ParameterValue))
        end)
    end)
    return table.concat(out, " "), colours, numbers
end
local function vectorParams(mi) return (materialParams(mi)) end
function M.soulOverlayParams()
    local mi = loadObject(M.SOUL_OVERLAY)
    if not valid(mi) then return "overlay not found" end
    return "overlay settings: " .. vectorParams(mi)
end
-- rgb colours the edge (the overlay); bodyRgb, if given, the soul body (else rgb too).
-- complexity: paints the edge overlay, then walks every material slot and five colour settings, each guarded. Risk:
-- wrong or missing colours. selftest summon (and others via checkSummoned) checks only "overlay put true".
function M.glow(actor, rgb, brightness, bodyRgb)
    brightness = brightness or 1
    if not valid(actor) then return "gone" end
    local colour = { R = rgb[1], G = rgb[2], B = rgb[3], A = 1.0 }
    local function paint(mid)
        for _, name in ipairs({ "Color 1", "Color 2" }) do
            mid:SetVectorParameterValue(FName(name), colour)
        end
    end
    local notes = {}
    local manager = safe(function() return actor:GetComponentByClass(StaticFindObject("/Script/Dominion.MeshOverlayMaterialManager")) end, nil)
    local theirs = valid(manager) and safe(function() return manager.CurrentDynamicMaterial end, nil) or nil
    if valid(theirs) then
        local ok, err = pcall(paint, theirs)
        table.insert(notes, ok and ("recoloured its own " .. M.shortName(theirs)) or ("own copy error " .. tostring(err):sub(1, 60)))
    end
    local parent = loadObject(M.SOUL_OVERLAY)
    if not valid(parent) then table.insert(notes, "overlay not found") return table.concat(notes, "; ") end
    local lib = StaticFindObject("/Script/Engine.Default__KismetMaterialLibrary")
    local ok, mid = pcall(function() return lib:CreateDynamicMaterialInstance(actor, parent, FName("None"), 0) end)
    if not ok or not valid(mid) then
        table.insert(notes, "copy failed " .. tostring(mid):sub(1, 60))
        return table.concat(notes, "; ")
    end
    local painted, perr = pcall(paint, mid)
    local _, _, numbers = materialParams(parent)
    if numbers["Emmissive Mult"] and brightness ~= 1 then
        pcall(function() mid:SetScalarParameterValue(FName("Emmissive Mult"), numbers["Emmissive Mult"] * brightness) end)
    end
    local put = try("glow", function() actor.Mesh:SetOverlayMaterial(mid) return true end) == true
    local now = safe(function() return M.shortName(actor.Mesh.OverlayMaterial) end, "?")
    local back = safe(function()
        return string.format("(%.2f,%.2f,%.2f)", table.unpack((function()
            local c = mid:K2_GetVectorParameterValue(FName("Color 1"))
            return { c.R, c.G, c.B }
        end)()))
    end, "unread")
    table.insert(notes, string.format("copy %s, painted %s, overlay put %s, overlay now %s, Color 1 reads %s",
        M.shortName(mid), painted and "yes" or ("no " .. tostring(perr):sub(1, 60)), tostring(put), now, back))
    -- The body: an Ensouled monster's mesh wears ghostly materials (MI_VFX_Soul_<Monster>_<Part>, parent
    -- MI_VFX_Soul_Master; strings name "ColorD" and "Emissive"). Each slot whose material is a soul material gets its
    -- own copy (PrimitiveComponent.CreateDynamicMaterialInstance(ElementIndex, SourceMaterial, OptionalName)), and
    -- every colour setting it lists is set. The settings found are logged, to learn which ones are colours.
    local slots = safe(function() return actor.Mesh:GetNumMaterials() end, 0) or 0
    for i = 0, slots - 1 do
        local mat = safe(function() return actor.Mesh:GetMaterial(i) end, nil)
        local name = valid(mat) and M.shortName(mat) or "none"
        -- A slot already wearing our copy (MID_...) is copied again from the game's original, its Parent
        -- (MaterialInstance.Parent, engine), so brightness doesn't pile up over repeated glows (11:39).
        if name:find("^MID_") then
            local original = safe(function() return mat.Parent end, nil)
            if valid(original) then mat, name = original, M.shortName(original) end
        end
        if name:find("Soul") then
            local params = materialParams(mat)
            local okCopy, copy = pcall(function() return actor.Mesh:CreateDynamicMaterialInstance(i, mat, FName("None")) end)
            local set = {}
            if okCopy and valid(copy) then
                -- ColorD alone (the copy's own, (4, 8, 50)) left it purple (11:35); with all five set the whole
                -- hatchling turned gold (11:36, Neal: "You got it!"). The parent MI_VFX_Soul_Master / M_VFX_Soul_01 also name EmissiveTint,
                -- TintEmisive, IridiscentColor and GlowColor (cooked strings). Each is read from the copy (it inherits
                -- the parent's), and set to our colour at the same strength, if it has one.
                local bc = bodyRgb and { R = bodyRgb[1], G = bodyRgb[2], B = bodyRgb[3] } or colour
                local top = math.max(bc.R, bc.G, bc.B, 0.001)
                for _, pname in ipairs({ "ColorD", "EmissiveTint", "TintEmisive", "IridiscentColor", "GlowColor" }) do
                    local okRead, c = pcall(function() return copy:K2_GetVectorParameterValue(FName(pname)) end)
                    if okRead and c then
                        local strength = math.max(c.R, c.G, c.B)
                        local note = string.format("%s was (%.2f,%.2f,%.2f)", pname, c.R, c.G, c.B)
                        if strength > 0 then
                            -- The body always at the original strength: brighter washes it out (Neal, 11:41).
                            local k = strength / top
                            local v = { R = bc.R * k, G = bc.G * k, B = bc.B * k, A = c.A or 1.0 }
                            if pcall(function() copy:SetVectorParameterValue(FName(pname), v) end) then
                                note = note .. string.format(" now (%.1f,%.1f,%.1f)", v.R, v.G, v.B)
                            end
                        end
                        table.insert(set, note)
                    end
                end
            end
            table.insert(notes, string.format("slot %d %s [%s] set [%s]%s", i, name, params, table.concat(set, ","),
                (okCopy and valid(copy)) and "" or (" copy failed " .. tostring(copy):sub(1, 50))))
        elseif i < 6 then
            table.insert(notes, string.format("slot %d %s", i, name))
        end
    end
    return table.concat(notes, "; ")
end

-- Metres along the ground from an actor to a spot { x, y } in Unreal units, or nil.
function M.metresTo(actor, spot)
    if not valid(actor) or not spot or not spot.x then return nil end
    return safe(function()
        local p = location(actor)
        return math.sqrt((p.X - spot.x) ^ 2 + (p.Y - spot.y) ^ 2) / 100
    end, nil)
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

local newlyAlive = {}
function M.forgetDeaths() aliveSeen, deadSeen, newlyAlive = {}, {}, {} end

-- Monsters first seen alive by scanDeaths since the last call: { actor, key, class }.
function M.takeNewlyAlive() local out = newlyAlive; newlyAlive = {}; return out end

-- complexity: one pass sorts each nearby creature into newly alive, newly dead (with its killer) or neither. Risk: a
-- missed death means no soul or Last Rites time. selftest guard and rites rely on it through onDeaths' counts.
function M.scanDeaths(radiusM)
    local here = M.playerPosition()
    if not here then return {} end
    local out = {}
    for _, ai in ipairs(safe(function() return FindAllOf("DominionAICharacter") end, nil) or {}) do
        local key = full(ai)
        if key and safe(function() return distanceM(location(ai), here) <= radiusM end, false) then
            local dead = safe(function() return ai.HealthComponent:IsDead() end, nil)
            if dead == false then
                if not aliveSeen[key] then
                    local class = full(safe(function() return ai:GetClass() end, nil)) or ""
                    table.insert(newlyAlive, { actor = ai, key = key, class = class:match("%s(/.+)$") or class })
                end
                aliveSeen[key] = true
            elseif dead == true and aliveSeen[key] and not deadSeen[key] then
                deadSeen[key] = true
                local p = safe(function() return location(ai) end, here)
                local class = full(safe(function() return ai:GetClass() end, nil)) or ""
                -- M3 P13: who landed the killing blow. AiDamageComponent.FatalDamageInfo {KilledBy (weak
                -- object), KilledByText, bIsSet} (usmap: DominionAICharacter, DamageComponent).
                local fatal = safe(function() return ai.AiDamageComponent.FatalDamageInfo end, nil)
                local killer = fatal and safe(function() return fatal.KilledBy:Get() end, nil) or nil
                table.insert(out, { actor = ai, key = key, class = class:match("%s(/.+)$") or class,
                    powerLevel = safe(function() return ai.PowerLevel end, nil), x = p.X, y = p.Y, z = p.Z,
                    killer = valid(killer) and full(killer) or nil,
                    killerText = fatal and safe(function() return fatal.KilledByText:ToString() end, nil) or nil })
            end
        end
    end
    return out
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
    -- Our own follower assets (unreal/Scripts/make_followers.py, 2026-12-23) are in our pak, not the game's list.
    local da = row.follower:find("^/Game/Mods/Necromancy/") and loadModAsset(row.follower) or loadObject(row.follower)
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

-- Probe (making minions friends): the game asks BP_CanDamageEachOther(OtherActor) -> bool before one creature hurts
-- another; the friendly kalphite answers no for its own kind (its cooked class, 2026-12-21). `friendAsked` counts the
-- questions the hook sees; goblins have no version of their own, so it may see none. Read-only.
local FRIEND_FN = "/Script/Dominion.DominionAICharacter:BP_CanDamageEachOther"
local friendAsked = 0
function M.watchFriendQuestions()
    if not valid(StaticFindObject(FRIEND_FN)) then return nil, "function not found" end
    local ok, err = host.hook(FRIEND_FN, function() friendAsked = friendAsked + 1 end)
    return ok, err
end
function M.friendQuestions() local n = friendAsked; friendAsked = 0; return n end
function M.canDamage(actor, other)
    if not (valid(actor) and valid(other)) then return "gone" end
    return tostring(safe(function() return actor:BP_CanDamageEachOther(other) end, "call failed"))
end

-- Keeps the player's aim off a minion: DominionAICharacter.bIsTargetable (usmap). Returns "before -> after" for the log.
-- UNPROBED: it may also change whom monsters attack.
function M.untargetable(actor)
    return safe(function()
        local before = actor.bIsTargetable
        actor.bIsTargetable = false
        return tostring(before) .. " -> " .. tostring(actor.bIsTargetable)
    end, "failed")
end

-- Probe (peaceful animals): sets bIsTargetable (usmap DominionAICharacter; hiding our minions this way stopped your
-- aim locking on, 2026-12-21). Whether the AI's own target choice respects it is what the probe tests.
function M.setTargetable(actor, on)
    return safe(function() actor.bIsTargetable = on return actor.bIsTargetable == on end, false)
end

-- Probe (peaceful animals): the effects on a creature, with the confuse settings where an effect has them
-- (usmap ConfuseGameplayEffectData: bShouldFollowConfuser, bTakingDamageCanRemoveConfuse, bShouldAgroPulse,
-- AgroPulseRange). An effect's Data is its class, so the settings are read off the class's default object. Read-only.
function M.effectsOn(actor)
    local out = {}
    local comp = valid(actor) and safe(function() return actor.GameplayEffectsComponent end, nil) or nil
    if not valid(comp) then return { "no effects component" } end
    for _, list in ipairs({ "ReplicatedInstances", "NonReplicatedInstances" }) do
        safe(function()
            comp[list]:ForEach(function(_, elem)
                local e = elem:get()
                if not valid(e) then return end
                local class = (full(e.Data) or "?"):match("(%S+)$") or "?"
                local data = StaticFindObject((class:gsub("%.([^.]+)$", ".Default__%1")))
                local pulse = safe(function() return data.bShouldAgroPulse end, nil)
                table.insert(out, string.format("%s%s", M.shortName(e.Data), pulse == nil and "" or string.format(
                    " (follow %s, damage removes %s, aggro pulse %s, range %s)",
                    tostring(safe(function() return data.bShouldFollowConfuser end, "?")),
                    tostring(safe(function() return data.bTakingDamageCanRemoveConfuse end, "?")), tostring(pulse),
                    tostring(safe(function() return data.AgroPulseRange end, "?")))))
            end)
        end)
    end
    return out
end

-- Stops or restarts a minion's AI (UE 5.6 source: AIController.BrainComponent, a BlueprintReadWrite property;
-- BrainComponent:StopLogic(Reason), RestartLogic() and IsRunning() are BlueprintCallable). Returns whether it is
-- running afterwards, or nil if it can't be reached. UNPROBED in this game.
-- The controller's BrainComponent field was empty on a goblin (15:53), so any component that is a BrainComponent
-- (StateTree and BehaviorTree components both are) is looked for with Actor:K2_GetComponentsByClass (UE 5.6 Actor.h).
local function brainOf(actor)
    local ctrl = valid(actor) and safe(function() return actor.Controller end, nil) or nil
    if not valid(ctrl) then return nil end
    local brain = safe(function() return ctrl.BrainComponent end, nil)
    if valid(brain) then return brain end
    local cls = StaticFindObject("/Script/AIModule.BrainComponent")
    local found = valid(cls) and safe(function() return ctrl:K2_GetComponentsByClass(cls) end, nil) or nil
    local first = nil
    safe(function() found:ForEach(function(_, e) if not first and valid(e:get()) then first = e:get() end end) end)
    return first
end

-- Probe: the class of every component on a minion's controller, and which one is its brain.
function M.controllerParts(actor)
    local ctrl = valid(actor) and safe(function() return actor.Controller end, nil) or nil
    if not valid(ctrl) then return "no controller" end
    local names = {}
    local cls = StaticFindObject("/Script/Engine.ActorComponent")
    local all = valid(cls) and safe(function() return ctrl:K2_GetComponentsByClass(cls) end, nil) or nil
    safe(function() all:ForEach(function(_, e) table.insert(names, M.shortName(safe(function() return e:get():GetClass() end, nil))) end) end)
    return string.format("%s: [%s]; brain %s", M.shortName(ctrl), table.concat(names, ", "), M.shortName(brainOf(actor)))
end

function M.setThinking(actor, on)
    local brain = brainOf(actor)
    if not valid(brain) then return nil end
    try(on and "restart AI" or "stop AI", function()
        if on then brain:RestartLogic() else brain:StopLogic("Necromancy: leave the animal alone") end
    end)
    return safe(function() return brain:IsRunning() end, nil)
end

-- What a minion is going for: DominionAiFunctionLibrary:GetAiCurrentTargetActor(actor) (found in the game and read
-- correctly, peaceful-animals probe 2, 15:44). Returns the actor or nil.
function M.currentTarget(actor)
    local lib = StaticFindObject("/Script/Dominion.Default__DominionAiFunctionLibrary")
    if not (valid(lib) and valid(actor)) then return nil end
    local target = safe(function() return lib:GetAiCurrentTargetActor(actor) end, nil)
    return valid(target) and target or nil
end

-- Living creatures within radiusM of you that are neutral to you (attitude "1"), as { actor, key }.
function M.neutralsNear(radiusM)
    local out, here = {}, M.playerPosition()
    for _, ai in ipairs(here and safe(function() return FindAllOf("DominionAICharacter") end, nil) or {}) do
        if safe(function() return distanceM(location(ai), here) <= radiusM and not ai.HealthComponent:IsDead() end, false)
            and M.attitudeToPlayer(ai) == "1" then
            table.insert(out, { actor = ai, key = full(ai) })
        end
    end
    return out
end

-- ------------------------------------------------------------------ summon effects (M3 P12)
-- The mounts' teleport effects (asset list: /Game/Art/VFX/Library/Spells/Mount/), played where a minion
-- appears and where it vanishes. Spawned like DCC's working beacon effect
-- (NiagaraFunctionLibrary:SpawnSystemAtLocation from Lua); here with bAutoDestroy = true.
local FX_IN = "/Game/Art/VFX/Library/Spells/Mount/NS_Teleport_Mount_In.NS_Teleport_Mount_In"
local FX_OUT = "/Game/Art/VFX/Library/Spells/Mount/NS_Teleport_Mount_Out.NS_Teleport_Mount_Out"

-- p = { x, y, z } in the world; ctx = any actor in it.
local function playEffectAt(path, ctx, p)
    if not valid(ctx) then return false end
    return try("effect " .. path, function()
        local lib = StaticFindObject("/Script/Niagara.Default__NiagaraFunctionLibrary")
        local fx = loadObject(path)
        if not (valid(lib) and valid(fx)) then error("Niagara library or " .. path .. " unavailable") end
        lib:SpawnSystemAtLocation(ctx, fx, { X = p.x, Y = p.y, Z = p.z }, { Pitch = 0, Yaw = 0, Roll = 0 },
            { X = 1, Y = 1, Z = 1 }, true, true, 0, false)
        return true
    end) == true
end

-- An actor's position as { x, y, z }, or nil.
local function positionOf(actor)
    if not valid(actor) then return nil end
    local p = safe(function() return location(actor) end, nil)
    return p and { x = p.X, y = p.Y, z = p.Z } or nil
end

-- The appear effect, on a monster that has just landed.
function M.appearEffect(actor)
    local p = positionOf(actor)
    return p ~= nil and playEffectAt(FX_IN, actor, p)
end

-- ------------------------------------------------------------------ Scout: aiming and walking orders (M4 P19)
-- One line trace against what blocks sight (TraceTypeQuery1 = 0), arguments as in UE4SS's own LineTraceMod;
-- worked in game in P23. The pawn is the context and is ignored. Returns { x, y, z, normalZ } or nil.
local function trace(pawn, from, to)
    local ksl = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    if not valid(ksl) then error("KismetSystemLibrary unavailable") end
    local none, hit = { R = 0, G = 0, B = 0, A = 0 }, {}
    local wasHit = ksl:LineTraceSingle(pawn, { X = from.x, Y = from.y, Z = from.z }, { X = to.x, Y = to.y, Z = to.z },
        0, false, {}, 0, hit, true, none, none, 0.0)
    if not wasHit then return nil end
    return { x = hit.ImpactPoint.X, y = hit.ImpactPoint.Y, z = hit.ImpactPoint.Z, normalZ = hit.ImpactNormal.Z }
end

-- The ground where the player is looking, within rangeMetres: { x, y, z }, or nil and why not.
function M.lookSpot(rangeMetres)
    local pawn, pc = M.playerPawn(), M.playerController()
    local player = positionOf(pawn)
    if not (player and pc) then return nil, "no player" end
    local spot, why = nil, "the trace failed"
    try("look spot", function()
        local cam = pc.PlayerCameraManager
        local from, rot = cam:GetCameraLocation(), cam:GetCameraRotation()
        from = { x = from.X, y = from.Y, z = from.Z }
        local f, far = aim.forward(rot.Pitch, rot.Yaw), 10000
        local hit = trace(pawn, from, { x = from.x + f.x * far, y = from.y + f.y * far, z = from.z + f.z * far })
        local t = aim.target(player, rot.Yaw, hit, rangeMetres)
        local ground = trace(pawn, { x = t.x, y = t.y, z = t.top }, { x = t.x, y = t.y, z = t.bottom })
        if not ground then why = "no ground there"
        elseif not aim.walkable(ground.normalZ) then why = "too steep there"
        else spot = { x = ground.x, y = ground.y, z = ground.z } end
    end)
    return spot, why
end

-- UNPROBED. Last Rites: one of the game's own prayer effects (asset list), on the minion, when it is blessed and
-- each time a kill gives it more time.
-- Neal's pick (2026-12-27, blessfx 3): the skill level-up burst (asset list). The prayer reanimate effect never showed.
local FX_BLESS = "/Game/Art/VFX/Library/Character/NS_SkillLevelUp_v02.NS_SkillLevelUp_v02"
-- Neal saw nothing over a hatchling with NS_VFX_PrayerActivate_Reanimate, though it was sent (2026-12-27 22:29). Other
-- effects played the same way do show (P12 summon, Rupture). Candidates from the asset list, tried with "blessfx <n>".
M.BLESS_FX_CANDIDATES = {
    "/Game/Art/VFX/Library/Prayer/NS_VFX_DarkAltar_Reanimate_01.NS_VFX_DarkAltar_Reanimate_01",
    "/Game/Art/VFX/Library/Character/Beast_Druid/GarouPride/NS_Beast_Druid_GarouPride_Heal_Flash.NS_Beast_Druid_GarouPride_Heal_Flash",
    "/Game/Art/VFX/Library/Character/NS_SkillLevelUp_v02.NS_SkillLevelUp_v02",
    "/Game/Art/VFX/Library/Character/StatusEffect/Prayer/NS_VFX_PrayerActivate_Zamorak.NS_VFX_PrayerActivate_Zamorak",
}
function M.tryEffect(actor, path)
    local p = positionOf(actor)
    return p ~= nil and playEffectAt(path, actor, p)
end

-- ------------------------------------------------------------- rising from the ground (Night of the Living Dead, UNPROBED)
-- The whole body is moved, so it works the same on any model (Neal's worry, 2026-12-27). UE 5.6 source:
-- Actor.h:1575 K2_SetActorLocation(NewLocation, bSweep, SweepHitResult, bTeleport); Character.h:259 CharacterMovement;
-- CharacterMovementComponent.h:1331 DisableMovement() (MOVE_None), :1243 SetMovementMode(NewMovementMode, NewCustomMode),
-- EngineTypes.h EMovementMode MOVE_Walking = 1. The effect is the Dark Altar's reanimate, seen working (blessfx 1).
local FX_RISE = "/Game/Art/VFX/Library/Prayer/NS_VFX_DarkAltar_Reanimate_01.NS_VFX_DarkAltar_Reanimate_01"
-- Run 2 (22:46): moving the actor 2 m down read back right, but screenshots showed the body on the grass the whole time:
-- the visible mesh didn't follow. So now the mesh itself is moved, relative to its capsule, which leaves the AI and
-- movement alone (Character.h:255 Mesh; SceneComponent.h:415 K2_SetRelativeLocation, :131 RelativeLocation).
local function meshOf(actor) return safe(function() return actor.Mesh end, nil) end
local function setMeshZ(mesh, base, z)
    return try("mesh location", function()
        local hit = {}
        mesh:K2_SetRelativeLocation({ X = base.X, Y = base.Y, Z = z }, false, hit, true)
        return true
    end)
end
-- Sinks a minion's body depthCm into the ground as it lands. Returns { mesh, base = its usual relative place }, or nil.
function M.riseStart(actor, depthCm)
    local mesh = meshOf(actor)
    if not valid(mesh) then return nil, "no Mesh" end
    local rel = safe(function() return mesh.RelativeLocation end, nil)
    if not rel then return nil, "can't read the mesh's place" end
    local r = { mesh = mesh, base = { X = rel.X, Y = rel.Y, Z = rel.Z } }
    setMeshZ(mesh, r.base, r.base.Z - depthCm)
    local p = positionOf(actor)
    if p then playEffectAt(FX_RISE, actor, p) end
    r.z = r.base.Z
    return r
end
-- frac 0..1 of the way up. Returns the mesh's relative height read back.
function M.riseStep(_actor, r, depthCm, frac)
    setMeshZ(r.mesh, r.base, r.base.Z - depthCm * (1 - frac))
    return safe(function() return r.mesh.RelativeLocation.Z end, nil)
end
function M.riseEnd(_actor, r)
    setMeshZ(r.mesh, r.base, r.base.Z)
    return safe(function() return r.mesh.RelativeLocation.Z end, nil)
end

function M.blessEffect(actor)
    local p = positionOf(actor)
    return p ~= nil and playEffectAt(FX_BLESS, actor, p)
end

-- UNPROBED. Soul Rupture: the chinchompa's own explosion (asset list). A picture only: it does no damage.
local FX_RUPTURE = "/Game/Art/VFX/Library/Character/Chinchompa/Explosion/NS_Chinchompa_Explosion.NS_Chinchompa_Explosion"
function M.ruptureEffect(actor)
    local p = positionOf(actor)
    return p ~= nil and playEffectAt(FX_RUPTURE, actor, p)
end

function M.markSpot(spot) return playEffectAt(FX_IN, M.playerPawn(), spot) end

-- Unreal's own walking order; works on a minion (P19 run 2). Inputs are from the installed 5.6 engine source (AIController.h): Dest,
-- AcceptanceRadius, bStopOnOverlap, bUsePathfinding, bProjectDestinationToNavigation, bCanStrafe, FilterClass,
-- bAllowPartialPath. Don't list them with paramsOf: that crashed the game inside UE4SS (P19 run 1).
-- Returns 0 failed, 1 already there, 2 accepted; or nil and why.
function M.walkTo(actor, spot)
    if not valid(StaticFindObject("/Script/AIModule.AIController:MoveToLocation")) then return nil, "MoveToLocation not found" end
    local ctrl = safe(function() return actor.Controller end, nil)
    if not valid(ctrl) then return nil, "the minion has no controller" end
    return try("MoveToLocation", function()
        return ctrl:MoveToLocation({ X = spot.x, Y = spot.y, Z = spot.z }, 100.0, true, true, true, true, nil, true)
    end), "the call failed"
end

-- Where a minion is and what it is doing, for the probe log. status: 0 idle, 1 waiting, 2 paused, 3 moving.
function M.walkReport(actor, spot)
    local p = positionOf(actor)
    if not p then return nil end
    local ctrl = safe(function() return actor.Controller end, nil)
    return {
        toSpotM = math.sqrt((p.x - spot.x) ^ 2 + (p.y - spot.y) ^ 2) / 100,
        toPlayerM = M.distanceToPlayer(actor) or -1,
        status = tostring(safe(function() return ctrl:GetMoveStatus() end, "?")),
        confused = tostring(safe(function() return actor:IsConfused() end, "?")),
        follows = tostring(safe(function() return actor:ShouldFollowConfuser() end, "?")),
    }
end

-- ------------------------------------------------------------------ how the game shows timed effects (M4 probe)
-- Read-only. Field names from the 269512 usmap. Only plain fields (objects, numbers, text, flags): soft references
-- and function parameters have crashed the game before (P3b, P19 run 1).
-- Returns { [key] = { what = text that marks a change, live = text that ticks, or nil } }.
local function textOf(widget) return safe(function() return widget:GetText():ToString() end, "?") end
local function imageOf(widget) return M.shortName(safe(function() return widget.Brush.ResourceObject end, nil)) end

function M.timedEffects()
    local out, pawn = {}, M.playerPawn()
    if not pawn then return out end
    local comp = safe(function() return pawn.GameplayEffectsComponent end, nil)
    for _, list in ipairs({ "ReplicatedInstances", "NonReplicatedInstances" }) do
        safe(function()
            comp[list]:ForEach(function(_, elem)
                local e = elem:get()
                if not valid(e) then return end
                -- Data is the effect's class; its settings are on the class's default object.
                local class = (full(e.Data) or "?"):match("(%S+)$")
                local data = StaticFindObject((class:gsub("%.([^.]+)$", ".Default__%1")))
                out["effect " .. (full(e) or "?")] = { what = string.format(
                    "%s <- %s name='%s' type=%s showInHUD=%s icon=%s durationType=%s duration=%s", M.shortName(e), class,
                    safe(function() return data.Name:ToString() end, "?"), tostring(safe(function() return data.StatusEffectType end, "?")),
                    tostring(safe(function() return data.bShowInHUD end, "?")), M.shortName(safe(function() return data.Icon end, nil)),
                    tostring(safe(function() return e.InstancedData.DurationType end, "?")),
                    tostring(safe(function() return e.InstancedData.Duration end, "?"))) }
            end)
        end)
    end
    for _, slot in ipairs({ { "PotionComponent", "ActivePotionSlots", "Potion" }, { "FoodComponent", "ActiveFoodSlots", "Food" } }) do
        safe(function()
            pawn[slot[1]][slot[2]]:ForEach(function(i, elem)
                out[slot[1] .. " slot " .. i] = { what = M.shortName(elem:get()[slot[3]]) }
            end)
        end)
    end
    for _, buff in ipairs({ { "SustenanceComponent", "ActiveFoodBuff", "Food" }, { "HydrationComponent", "ActiveDrinkBuff", "Drink" } }) do
        safe(function() out[buff[1] .. " buff"] = { what = M.shortName(pawn[buff[1]][buff[2]][buff[3]]) } end)
    end
    for _, class in ipairs({ "BuffHUDWidgetBase", "StatusEffectHUDWidget", "SpellTimerEntryWidget", "SpellTimerListWidget", "EffectsHUDWidget" }) do
        for _, w in ipairs(safe(function() return FindAllOf(class) end, nil) or {}) do
            local name = full(w)
            if name and not name:find("Default__", 1, true) then
                local parent = safe(function() return w:GetParent() end, nil)
                local line = { what = string.format("%s visible=%s inside=%s", name:match("^(%S+)") or "?",
                    tostring(safe(function() return w:IsVisible() end, "?")), full(parent) or "none") }
                if class == "BuffHUDWidgetBase" then
                    line.what = line.what .. " image=" .. imageOf(w.ItemImage)
                    line.live = "text='" .. textOf(w.DurationText) .. "'"
                    safe(function()
                        w.ProgressBarDynamicMaterial.ScalarParameterValues:ForEach(function(_, p)
                            line.live = line.live .. string.format(" %s=%.3f", p:get().ParameterInfo.Name:ToString(), p:get().ParameterValue)
                        end)
                    end)
                elseif class == "StatusEffectHUDWidget" then
                    line.what = line.what .. " image=" .. imageOf(w.ItemImage) .. " title='" .. textOf(w.TitleText)
                        .. "' data=" .. M.shortName(w.StatusEffectData) .. " logic=" .. M.shortName(w.HUDStatusEffect)
                elseif class == "SpellTimerEntryWidget" then
                    line.live = "text='" .. textOf(w.SpellNameTextBlock) .. "'"
                end
                out["widget " .. name] = line
            end
        end
    end
    return out
end

-- ------------------------------------------------------------------ the minion countdown icons (M4)
-- One round icon per minion, added to the game's own row of food, drink and potion icons (bottom left), so they line
-- up with it. Built from plain widgets, because the game's icon expects a real potion behind it. Names: the row from
-- the usmap (SurvivalCoreUpkeep.PotionBuffListView), the art and text style from the cooked WBP_HUD_PotionBuffListEntry,
-- the ring's Percent and Color from its material (M_CurvedProgressBar_OLD).
local BUFF_ART = "/Game/Art/UI/HUD/Survival_Core/Buffs/"
local RING = "/Game/Materials/UI/ProgressBars/MI_CurvedProgressBar_BuffIcons.MI_CurvedProgressBar_BuffIcons"
local MINION_PICTURE = "/Game/Mods/Necromancy/UI/Icons/T_Icon_Tag_Skill_Necromancy.T_Icon_Tag_Skill_Necromancy"
local RING_COLOUR = { R = 0.10, G = 0.85, B = 0.25, A = 1 }          -- necromancy green
local CIRCLE, PICTURE, DROP = 64, 44, 1                              -- measured against the game's icons (2026-12-21)
-- M5 (2026-12-31): a journal portrait is 967 x 1338, so its slot keeps that shape; the badge sits bottom right.
local PORTRAIT_W, PORTRAIT_H, BADGE = 34, 48, 26
local HIDDEN, SHOWN = 1, 3                                           -- ESlateVisibility: Collapsed, HitTestInvisible
local CENTRE = 2                                                     -- EHorizontalAlignment / EVerticalAlignment
local upkeep, cells, countdownBroken = nil, {}, false

local function findUpkeep()
    if valid(upkeep) then return upkeep end
    upkeep, cells = nil, {}
    for _, w in ipairs(FindAllOf("SurvivalCoreUpkeep") or {}) do
        -- The live one, not the class's template.
        if (full(w) or ""):find("/Engine/Transient", 1, true) and valid(w.PotionBuffListView)
            and valid(w.PotionBuffListView:GetParent()) then upkeep = w end
    end
    return upkeep
end

local function buildCell(home)
    local tree, row = home.WidgetTree, home.PotionBuffListView:GetParent()
    if not (full(row) or ""):find("^HorizontalBox ") then error("the icon row is not a HorizontalBox: " .. tostring(full(row))) end
    local function make(class) return StaticConstructObject(StaticFindObject("/Script/UMG." .. class), tree) end
    local function layer(overlay, size, corner)
        local box, image = make("SizeBox"), make("Image")
        box:SetWidthOverride(size); box:SetHeightOverride(size)
        box:AddChild(image)
        local slot = overlay:AddChildToOverlay(box)
        slot:SetHorizontalAlignment(corner and 3 or CENTRE); slot:SetVerticalAlignment(corner and 3 or CENTRE)   -- 3 = Right/Bottom
        return image, box
    end
    local cell = { root = make("VerticalBox") }
    local overlay = make("Overlay")
    cell.root:AddChildToVerticalBox(overlay):SetHorizontalAlignment(CENTRE)
    layer(overlay, CIRCLE):SetBrushFromTexture(loadObject(BUFF_ART .. "T_Icon_Buffs_Bg.T_Icon_Buffs_Bg"), false)
    layer(overlay, CIRCLE):SetBrushFromTexture(loadObject(BUFF_ART .. "T_Icon_Buffs_FillBar_Bg.T_Icon_Buffs_FillBar_Bg"), false)
    local ring = layer(overlay, CIRCLE)
    ring:SetBrushFromMaterial(loadObject(RING))
    cell.ring = ring:GetDynamicMaterial()
    cell.ring:SetVectorParameterValue(FName("Color"), RING_COLOUR)
    cell.picture, cell.pictureBox = layer(overlay, PICTURE)
    cell.badge = layer(overlay, BADGE, true)
    cell.badge:SetVisibility(HIDDEN)
    cell.text = StaticConstructObject(loadObject("/Game/UI/Common/WBP_DomTextBlock.WBP_DomTextBlock_C"), tree)
    cell.text:SetStyle(loadObject("/Game/UI/Styles/Texts/CUIS_Upkeep_CurrentValue.CUIS_Upkeep_CurrentValue_C"))
    cell.root:AddChildToVerticalBox(cell.text):SetHorizontalAlignment(CENTRE)
    local slot = row:AddChildToHorizontalBox(cell.root)
    slot:SetPadding({ Left = 0, Top = DROP, Right = 0, Bottom = 0 })
    slot:SetVerticalAlignment(CENTRE)
    log("countdown: icon added to " .. full(row))
    return cell
end

-- A texture for the icons: the game's by path, else one in our pak. Cached; false when it can't be loaded.
local iconTextures = {}
local function iconTexture(path)
    if iconTextures[path] == nil then
        local t = safe(function() return loadObject(path) end, nil)
        if not valid(t) then t = safe(function() return loadModAsset(path) end, nil) end
        iconTextures[path] = valid(t) and t or false
        if not iconTextures[path] then log("countdown: picture not loadable: " .. path) end
    end
    return iconTextures[path] or nil
end

-- The cell's picture (a journal portrait, else our skill skull) and badge, only when they change.
local function dress(cell, picture, badge)
    if cell.picturePath ~= picture then
        cell.picturePath = picture
        local tex = picture and iconTexture(picture)
        local portrait = tex ~= nil
        tex = tex or iconTexture(MINION_PICTURE)
        cell.pictureBox:SetWidthOverride(portrait and PORTRAIT_W or PICTURE)
        cell.pictureBox:SetHeightOverride(portrait and PORTRAIT_H or PICTURE)
        if tex then cell.picture:SetBrushFromTexture(tex, false); cell.picture:SetVisibility(SHOWN)
        else cell.picture:SetVisibility(HIDDEN) end
    end
    if cell.badgePath ~= badge then
        cell.badgePath = badge
        local tex = badge and iconTexture(badge)
        if tex then cell.badge:SetBrushFromTexture(tex, false); cell.badge:SetVisibility(SHOWN)
        else cell.badge:SetVisibility(HIDDEN) end
    end
end

-- rows = minions.countdowns(), each with picture and badge paths; dim = the off half of a blink. An error turns the
-- icons off until the next reload.
function M.showCountdowns(rows, dim)
    if countdownBroken or (#rows == 0 and #cells == 0) then return end
    local ok, err = pcall(function()
        local home = findUpkeep()
        if not home then return end
        for i = 1, math.max(#rows, #cells) do
            local row, cell = rows[i], cells[i]
            if row and not (cell and valid(cell.root)) then cell = buildCell(home); cells[i] = cell end
            if row then
                if cell.shown ~= true then cell.root:SetVisibility(SHOWN); cell.shown = true end
                dress(cell, row.picture, row.badge)
                if cell.left ~= row.left then
                    cell.text:SetText(FText(tostring(row.left))); cell.left = row.left
                    cell.ring:SetScalarParameterValue(FName("Percent"), row.percent)
                end
                local opacity = row.flash and dim and 0.25 or 1
                if cell.opacity ~= opacity then cell.root:SetRenderOpacity(opacity); cell.opacity = opacity end
            elseif cell.shown and valid(cell.root) then
                cell.root:SetVisibility(HIDDEN); cell.shown = false
            end
        end
    end)
    if not ok then countdownBroken = true; fail("countdown icons (off until reload)", err) end
end

-- A reload builds its own, so this copy's must go.
function M.removeCountdowns()
    for _, cell in ipairs(cells) do
        if valid(cell.root) then safe(function() cell.root:RemoveFromParent() end) end
    end
    cells = {}
end

-- Wall-clock seconds, for timing finer than a tick (os.clock is elapsed time on Windows).
function M.clock() return os.clock() end

-- P22 Crowd: the last frame's length in seconds, GameplayStatics::GetWorldDeltaSeconds(WorldContextObject)
-- (UE 5.6 source, Kismet/GameplayStatics.h:1236; BlueprintPure, so callable here). nil if it can't be read.
function M.frameSeconds()
    local lib, pawn = StaticFindObject("/Script/Engine.Default__GameplayStatics"), M.playerPawn()
    if not (valid(lib) and pawn) then return nil end
    local d = safe(function() return lib:GetWorldDeltaSeconds(pawn) end, nil)
    return type(d) == "number" and d > 0 and d or nil
end

-- Removes a minion without a death (P4b: K2_DestroyActor; toggling the follower off counts as a death).
function M.destroy(actor)
    if not valid(actor) then return false end
    local p = positionOf(actor)
    if p then playEffectAt(FX_OUT, actor, p) end
    return try("destroy minion", function() actor:K2_DestroyActor(); return true end) == true
end

function M.exists(actor) return valid(actor) end
-- True once an actor is destroyed. UE4SS's IsValid stays true for a destroyed actor until garbage collection, and so
-- does KismetSystemLibrary.IsValid (selftest, 15:12 and 15:14: bodies gone on screen). AActor:IsActorBeingDestroyed
-- is a BlueprintCallable UFUNCTION (UE 5.6 Engine/Classes/GameFramework/Actor.h:2141), set when destruction starts
-- and never cleared. Returns nil if it can't be read.
function M.gone(actor)
    if not valid(actor) then return true end
    return safe(function() return actor:IsActorBeingDestroyed() end, nil)
end

-- True only when the game says so; an unreadable state is never treated as dead. Health 0 counts as dead too:
-- selftest guard (2027-01-01 09:22, Tester) read IsDead false on two spawned goblins with health 0.0 whose deaths
-- the death scan had logged (FindAllOf wrappers read IsDead true). Why the two reads differ is not known.
function M.isDead(actor)
    if not valid(actor) then return false end
    if safe(function() return actor.HealthComponent:IsDead() end, nil) == true then return true end
    local health = safe(function() return actor.HealthComponent:GetAuthoritativeHealth() end, nil)
    return type(health) == "number" and health <= 0
end

-- For the log: what the game says about an actor's death, raw (selftest guard, 2027-01-01: all 3 goblins logged a
-- death, but the test still found them alive).
function M.deathInfo(actor)
    if not valid(actor) then return "not valid" end
    local raw = safe(function() return actor.HealthComponent:IsDead() end, "unreadable")
    local health = M.healthOf(actor)
    return string.format("%s: IsDead %s, health %s, being destroyed %s", tostring(full(actor)), tostring(raw),
        tostring(health), tostring(M.gone(actor)))
end

-- P3: 0 friendly, 1 neutral, 2 hostile.
function M.attitudeToPlayer(actor)
    local lib = StaticFindObject("/Script/Dominion.Default__DominionAiFunctionLibrary")
    local pawn = M.playerPawn()
    if not (valid(lib) and pawn and valid(actor)) then return "?" end
    return tostring(safe(function() return lib:GetAttitude(actor, pawn) end, "?"))
end

function M.keyOf(actor) return full(actor) end

-- Probe (peaceful animals): which of the game's targeting functions exist, and where. The names come from the game's
-- exe and the usmap (AiThreatSystem, DominionAIController); the class each belongs to is not known, so every pair is
-- only looked up, never called. Read-only.
local TARGET_CLASSES = { "DominionAiFunctionLibrary", "AiThreatSystem", "DominionAIController", "DominionAICharacter",
    "AICombatStrategyComponent", "AiAttackComponent", "AIController" }
local TARGET_FNS = { "GetAiCurrentTarget", "GetAiCurrentTargetActor", "GetHighestThreatActor", "GetAllThreatTargets",
    "IgnoreActor", "IgnoreActors", "SetTarget", "SetTargetActor", "ClearTarget", "HandleOnCurrentTargetDied",
    "OnNewThreatData", "CalculateCurrentAIThreatLevels", "GetThreatSystem", "GetFocusActor", "ClearFocus", "SetFocus" }
function M.targetFunctions()
    local found = {}
    for _, cls in ipairs(TARGET_CLASSES) do
        for _, fn in ipairs(TARGET_FNS) do
            local path = (cls == "AIController" and "/Script/AIModule." or "/Script/Dominion.") .. cls .. ":" .. fn
            if valid(StaticFindObject(path)) then table.insert(found, cls .. ":" .. fn) end
        end
    end
    return found
end

-- Probe P22 (crowd froze at 25): the game's AI lists, read-only. usmap 271820: DominionAISubsystem
-- { AllActiveAi: Set, AllAiCharacters: Set, TickableAis: Array, CharactersToPrioritize: Set, PriorityManager:
-- AIPriorityManager { PriorityBuckets: Array<PriorityBucket { Characters: Array }> } }.
-- Returns { lists = { name = count or error text }, member = { key = "in AllActiveAi, TickableAis, bucket 2" } }.
function M.aiLoad(keys)
    local sub = FindFirstOf("DominionAISubsystem")
    if not valid(sub) then return nil, "DominionAISubsystem not found" end
    local out, sets = { lists = {}, member = {} }, {}
    local function read(label, get)
        local names, n = {}, 0
        local ok, err = pcall(function()
            get():ForEach(function(a, b)
                local obj = (b or a):get()        -- a TSet passes the element first, a TArray second (aiload run 1)
                n = n + 1
                if valid(obj) then names[full(obj)] = true end
            end)
        end)
        out.lists[label] = ok and n or ("unreadable: " .. tostring(err):match("[^\n]*"):sub(-90))
        sets[label] = names
    end
    read("AllAiCharacters", function() return sub.AllAiCharacters end)
    read("AllActiveAi", function() return sub.AllActiveAi end)
    read("TickableAis", function() return sub.TickableAis end)
    read("CharactersToPrioritize", function() return sub.CharactersToPrioritize end)
    local buckets = {}
    pcall(function()
        sub.PriorityManager.PriorityBuckets:ForEach(function(i, b)
            table.insert(buckets, i)
            read("bucket " .. i, function() return b:get().Characters end)
        end)
    end)
    for _, key in ipairs(keys) do
        local inside = {}
        for _, label in ipairs({ "AllAiCharacters", "AllActiveAi", "TickableAis", "CharactersToPrioritize" }) do
            if sets[label] and sets[label][key] then table.insert(inside, label) end
        end
        for _, i in ipairs(buckets) do
            if sets["bucket " .. i][key] then table.insert(inside, "bucket " .. i) end
        end
        out.member[key] = #inside > 0 and table.concat(inside, ", ") or "in none"
    end
    -- The movement managers (usmap: AIMovementManagerBase { RegisteredProxies, ProxiesToProcess: Array };
    -- the melee, ranged, fleeing and unreachable ones add BudgetMicroseconds: Int).
    out.managers = {}
    for _, field in ipairs({ "MeleeMovementManager", "RangedMovementManager", "FleeingMovementManager",
                             "UnreachableTargetMovementManager" }) do
        local mgr = safe(function() return sub[field] end, nil)
        if valid(mgr) then
            local function count(list) return safe(function() return mgr[list]:GetArrayNum() end, "?") end
            table.insert(out.managers, string.format("%s registered %s, waiting %s, budget %s us", field:gsub("MovementManager", ""),
                tostring(count("RegisteredProxies")), tostring(count("ProxiesToProcess")),
                tostring(safe(function() return mgr.BudgetMicroseconds end, "?"))))
        else
            table.insert(out.managers, field .. " missing")
        end
    end
    return out
end

-- Probe P22: why a minion stands still. AIController::GetMoveStatus (UE 5.6 AIController.h:244; 0 Idle, 1 Waiting,
-- 2 Paused, 3 Moving) and NavigationSystemV1::K2_ProjectPointToNavigation (NavigationSystem.h:491) for whether it
-- stands on walkable ground. Read-only; each call is guarded and its error reported.
function M.stuckInfo(actor)
    if not valid(actor) then return "gone" end
    local ctrl = safe(function() return actor:GetController() end, nil)
    local status = "no controller"
    if valid(ctrl) then
        local ok, s = pcall(function() return ctrl:GetMoveStatus() end)
        status = ok and ({ [0] = "Idle", "Waiting", "Paused", "Moving" })[s] or ("? " .. tostring(s):sub(-80))
    end
    local nav = "?"
    local ok, err = pcall(function()
        local lib = StaticFindObject("/Script/NavigationSystem.Default__NavigationSystemV1")
        local p = location(actor)
        local out = {}
        local found = lib:K2_ProjectPointToNavigation(actor, { X = p.X, Y = p.Y, Z = p.Z }, out, nil, nil,
            { X = 50, Y = 50, Z = 250 })
        local q = out.ProjectedLocation or out
        nav = found and string.format("on walkable ground (%.1f m off)", q.X and math.sqrt((q.X - p.X) ^ 2 + (q.Y - p.Y) ^ 2 + (q.Z - p.Z) ^ 2) / 100 or -1)
            or "NOT on walkable ground"
    end)
    if not ok then nav = "unreadable: " .. tostring(err):match("[^\n]*"):sub(-90) end
    return "move status " .. tostring(status) .. ", " .. nav
end

-- Probe P22: how fast an actor moves (AActor::GetVelocity, UE 5.6 Actor.h:1608, cm/s) and how far it is from you
-- (metres), or nil.
function M.motion(actor)
    if not valid(actor) then return nil end
    local v = safe(function() return actor:GetVelocity() end, nil)
    local here, there = M.playerPosition(), safe(function() return location(actor) end, nil)
    if not (v and here and there) then return nil end
    return math.sqrt(v.X * v.X + v.Y * v.Y), distanceM(here, there)
end

-- Probe: what a minion's AI holds about its target (usmap: DominionAIController.ThreatSystem: AiThreatSystem
-- { LastSelectedActorTimestamp, DamageInstigators }; AIController:GetFocusActor is engine AIModule). Read-only.
function M.targetInfo(actor)
    local ctrl = valid(actor) and safe(function() return actor:GetController() end, nil) or nil
    if not valid(ctrl) then return "no controller" end
    local threat = safe(function() return ctrl.ThreatSystem end, nil)
    -- The focus actor is read (as the probe always did) but not logged; the call is kept so the probe is unchanged.
    safe(function() return ctrl:GetFocusActor() end, nil)
    local hurtBy = {}
    if valid(threat) then
        safe(function() threat.DamageInstigators:ForEach(function(_, e) table.insert(hurtBy, M.shortName(e:get())) end) end)
    end
    -- Found in the game by the first run (15:42): DominionAiFunctionLibrary:GetAiCurrentTargetActor and
    -- AiThreatSystem:GetHighestThreatActor. Their parameters aren't known; calls are guarded, and the error is logged.
    local lib = StaticFindObject("/Script/Dominion.Default__DominionAiFunctionLibrary")
    local function describe(label, call)
        local ok, target = pcall(call)
        if not ok then return label .. " error: " .. tostring(target):sub(1, 80) end
        if not valid(target) then return label .. " none" end
        return string.format("%s %s (to you %s; it sees ours %s, ours sees it %s)", label, M.shortName(target),
            M.attitudeToPlayer(target), tostring(safe(function() return lib:GetAttitude(target, actor) end, "?")),
            tostring(safe(function() return lib:GetAttitude(actor, target) end, "?")))
    end
    local current = describe("target", function() return lib:GetAiCurrentTargetActor(actor) end)
    local highest = valid(threat) and describe("top threat", function() return threat:GetHighestThreatActor() end) or "no threat system"
    return string.format("%s; %s; hurt by [%s]", current, highest, table.concat(hurtBy, ", "))
end

-- Probe: start a fight a minion is waiting on (the Zogre locks on but stands idle until someone hits first). The
-- minion deals 1 damage to its current target through the engine's GameplayStatics.ApplyDamage (UE source,
-- Kismet/GameplayStatics.h: ApplyDamage(DamagedActor, BaseDamage, EventInstigator, DamageCauser, DamageTypeClass)).
-- Whether Dragonwilds' threat system hears engine damage is UNPROBED. Returns the target, or nil and why.
function M.provoke(actor)
    local lib = StaticFindObject("/Script/Dominion.Default__DominionAiFunctionLibrary")
    local target = safe(function() return lib:GetAiCurrentTargetActor(actor) end, nil)
    if not valid(target) then return nil, "no target" end
    local statics = StaticFindObject("/Script/Engine.Default__GameplayStatics")
    if not valid(statics) then return nil, "GameplayStatics not found" end
    local ctrl = safe(function() return actor:GetController() end, nil)
    local ok, err = pcall(function() return statics:ApplyDamage(target, 1.0, ctrl, actor, nil) end)
    if not ok then return nil, "ApplyDamage error: " .. tostring(err):sub(1, 80) end
    return target
end

-- Probe (minions hurting each other): the hits each creature within radiusM has on record since the last call, as
-- { by, amount, victim, metres }. AiAttackComponent.CurrentAttack.DamagedActors and .CachedDamageInfo[].DamagedActors
-- hold a PointDamageEvent { Amount, VictimLocation, AttackId, ID } (usmap); the victim is whoever stands nearest to
-- VictimLocation, since its own handle can't be read. Read-only.
local hitsSeen = {}
function M.newHits(radiusM)
    local out, here, all = {}, M.playerPosition(), {}
    for _, ai in ipairs(here and safe(function() return FindAllOf("DominionAICharacter") end, nil) or {}) do
        local at = safe(function() return location(ai) end, nil)
        local key = full(ai)
        if key and at and distanceM(at, here) <= radiusM then table.insert(all, { actor = ai, key = key, at = at }) end
    end
    -- Building pieces that are actors can be hit too (selftest building, 15:38: bench 635 -> 403); count them as victims,
    -- labelled "BUILDING <name>", so the log says who hit them.
    local pieces = {}
    for _, b in ipairs(safe(function() return FindAllOf("BaseBuildingActor") end, nil) or {}) do
        local at = safe(function() return location(b) end, nil)
        if at and distanceM(at, here) <= radiusM then table.insert(pieces, { key = "BUILDING " .. M.shortName(b), at = at }) end
    end
    local seen = {}
    for _, a in ipairs(all) do
        local function read(list)
            list:ForEach(function(_, elem)
                local e = elem:get().PointDamageEvent
                local spot = { X = e.VictimLocation.X, Y = e.VictimLocation.Y, Z = e.VictimLocation.Z }
                local id = string.format("%s|%s|%s|%.0f|%.0f", a.key, tostring(e.AttackId), tostring(e.ID), spot.X, spot.Y)
                if not hitsSeen[id] and not seen[id] then
                    local victim, best = "nobody seen", distanceM(here, spot)
                    if best <= 3 then victim = "YOU" else best = 3 end
                    for _, b in ipairs(all) do
                        local d = distanceM(b.at, spot)
                        if b.key ~= a.key and d < best then victim, best = b.key, d end
                    end
                    for _, b in ipairs(pieces) do
                        local d = distanceM(b.at, spot)
                        if d < best then victim, best = b.key, d end
                    end
                    table.insert(out, { by = a.key, amount = e.Amount, victim = victim, metres = best })
                end
                seen[id] = true
            end)
        end
        safe(function() read(a.actor.AiAttackComponent.CurrentAttack.DamagedActors) end, nil)
        safe(function()
            a.actor.AiAttackComponent.CachedDamageInfo:ForEach(function(_, outcome) read(outcome:get().DamagedActors) end)
        end, nil)
    end
    hitsSeen = seen
    return out
end

-- Probe (minions hurting each other): every living creature within radiusM of `actor`, and how each sees the other
-- (0 friendly, 1 neutral, 2 hostile). Read-only.
function M.around(actor, radiusM)
    local out, here = {}, safe(function() return location(actor) end, nil)
    local lib, me = StaticFindObject("/Script/Dominion.Default__DominionAiFunctionLibrary"), full(actor)
    for _, ai in ipairs(here and valid(lib) and safe(function() return FindAllOf("DominionAICharacter") end, nil) or {}) do
        local key = full(ai)
        local metres = safe(function() return distanceM(location(ai), here) end, nil)
        if key and key ~= me and metres and metres <= radiusM and safe(function() return ai.HealthComponent:IsDead() end, true) == false then
            table.insert(out, { key = key, metres = metres,
                seesMe = tostring(safe(function() return lib:GetAttitude(ai, actor) end, "?")),
                iSee = tostring(safe(function() return lib:GetAttitude(actor, ai) end, "?")) })
        end
    end
    return out
end

-- ------------------------------------------------------------------ test helper: a hostile monster (P2)
-- Deferred spawn with bSkipSpudStore and PowerLevel set before it finishes, so it is never saved.
-- sideM (optional): metres to the right of that line, so a group can stand in rows (P22 battle test).
function M.spawnHostile(row, metres, sideM)
    local pawn, pc = M.playerPawn(), M.playerController()
    local cls = loadObject(row.class)
    if not (pawn and pc and valid(cls)) then return nil, "no player or monster class" end
    local yaw = math.rad(safe(function() return pc:GetControlRotation().Yaw end, 0))
    local p = location(pawn)
    local side = (sideM or 0) * 100
    local where = { X = p.X + math.cos(yaw) * metres * 100 - math.sin(yaw) * side,
                    Y = p.Y + math.sin(yaw) * metres * 100 + math.cos(yaw) * side, Z = p.Z }
    local transform = { Rotation = { X = 0.0, Y = 0.0, Z = math.sin(yaw / 2), W = math.cos(yaw / 2) },
                        Translation = where, Scale3D = { X = 1.0, Y = 1.0, Z = 1.0 } }
    local gs = StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local actor = try("spawn", function() return gs:BeginDeferredActorSpawnFromClass(pawn, cls, transform, 2, nil, 1) end)
    if not valid(actor) then return nil, "spawn failed" end
    try("spawn settings", function()
        actor.bSkipSpudStore = true
        if row.powerLevel then actor.PowerLevel = row.powerLevel end      -- none given: the game's own (bosses)
    end)
    local done = try("finish spawn", function() return gs:FinishSpawningActor(actor, transform, 1) end)
    if not valid(done) then return nil, "finish spawn failed" end
    try("controller", function() if not valid(done.Controller) then done:SpawnDefaultController() end end)
    return done, nil
end

-- ------------------------------------------------------------------ test helper: the game's Dark Altar (Prayer)
-- BP_Reanimation_Altar is the Prayer skill's Dark Altar (asset list; its cooked Blueprint calls
-- GetMaxUnlockedEnsouledPowerLevel, GetOverlappingItemsWithFilterTag and AsyncDomSpawnAIAtLocation, read from its
-- name table 2026-12-23). Spawned like spawnHostile, a few metres ahead, facing you. Unprobed.
M.TEST_ALTAR = "/Game/Gameplay/World/Prayer/BP_Reanimation_Altar.BP_Reanimation_Altar_C"
function M.spawnAhead(classPath, metres)
    local pawn, pc = M.playerPawn(), M.playerController()
    local cls = loadObject(classPath)
    if not (pawn and pc and valid(cls)) then return nil, "no player or class" end
    local yaw = math.rad(safe(function() return pc:GetControlRotation().Yaw end, 0))
    local p = location(pawn)
    local where = { X = p.X + math.cos(yaw) * metres * 100, Y = p.Y + math.sin(yaw) * metres * 100, Z = p.Z - 90 }
    local face = yaw + math.pi
    local transform = { Rotation = { X = 0.0, Y = 0.0, Z = math.sin(face / 2), W = math.cos(face / 2) },
                        Translation = where, Scale3D = { X = 1.0, Y = 1.0, Z = 1.0 } }
    local gs = StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local actor = try("spawn", function() return gs:BeginDeferredActorSpawnFromClass(pawn, cls, transform, 1, nil, 1) end)
    if not valid(actor) then return nil, "spawn failed" end
    safe(function() actor.bSkipSpudStore = true end, nil)
    local done = try("finish spawn", function() return gs:FinishSpawningActor(actor, transform, 1) end)
    if not valid(done) then return nil, "finish spawn failed" end
    return done, nil
end
function M.remove(actor)
    if not valid(actor) then return false end
    return try("remove", function() actor:K2_DestroyActor(); return true end) == true
end

-- ------------------------------------------------------------------ the Necromancy skill (M2: P15, P16)
-- Built by RuneSchema from skills/10-necromancy.jsonc at /Game/RuneSchema/<Mod>/Skills/SKILL_<Name>
-- (RuneSchema docs/reference/loaders/skills.md, "New skills from JSON"). UNPROBED until P15 passes.
M.SKILL_PATH = "/Game/RuneSchema/Necromancy/Skills/SKILL_Necromancy.SKILL_Necromancy"

-- P5: the skill records live on the controller's SkillComponent.Skills (usmap: Array<Skill>,
-- Skill = { CurrentXP: Int, SkillData: Object }); GetSkillLevel(SkillData) gives the level.
local function skillComponent()
    local pc = M.playerController()
    local comp = pc and safe(function() return pc.SkillComponent end, nil)
    return valid(comp) and comp or nil
end

local function skillRecords(comp)
    local list = {}
    comp.Skills:ForEach(function(i, elem)
        local rec = elem:get()
        local data = safe(function() return rec.SkillData end, nil)
        table.insert(list, { index = i, record = rec, data = data, path = full(data) or "",
            xp = safe(function() return rec.CurrentXP end, nil) })
    end)
    return list
end

-- Our record, or nil plus a reason. `all` lists every skill's short name, for the probe log.
function M.necromancy()
    local comp = skillComponent()
    if not comp then return nil, "no SkillComponent" end
    local list = safe(function() return skillRecords(comp) end, nil)
    if not list then return nil, "can't read Skills" end
    local names = {}
    for _, s in ipairs(list) do
        table.insert(names, (s.path:match("([^/.]+)$")) or "?")
        if s.path:find(M.SKILL_PATH, 1, true) then
            s.level = safe(function() return comp:GetSkillLevel(s.data) end, nil)
            return s, nil, names
        end
    end
    return nil, "no record for " .. M.SKILL_PATH, names
end

-- Every skill's level and max (P29 step 2, for the trimmed cape): SkillComponent:GetSkillLevel(SkillData) as above and
-- SkillData.MaxLevel (usmap: SkillData [1] MaxLevel Int). Returns { { name, level, max, mine } } or nil and why.
function M.skillLevels()
    local comp = skillComponent()
    if not comp then return nil, "no SkillComponent" end
    local list = safe(function() return skillRecords(comp) end, nil)
    if not list then return nil, "can't read Skills" end
    local out = {}
    for _, s in ipairs(list) do
        table.insert(out, { name = (s.path:match("([^/.]+)$")) or "?", mine = s.path:find(M.SKILL_PATH, 1, true) ~= nil,
            level = tonumber(safe(function() return comp:GetSkillLevel(s.data) end, nil)),
            max = tonumber(safe(function() return s.data.MaxLevel end, nil)) })
    end
    return out
end

-- P5b: raise CurrentXP on our record, then OnRep_Skills with the array as it was before.
-- Host only (the caller checks). Returns the new XP or nil plus a reason.
function M.awardXP(amount) return M.awardSkillXP(M.SKILL_PATH, amount) end

function M.awardSkillXP(skillPath, amount)
    local comp = skillComponent()
    if not comp then return nil, "no SkillComponent" end
    local list = safe(function() return skillRecords(comp) end, nil)
    if not list then return nil, "can't read Skills" end
    local target, previous = nil, {}
    for _, s in ipairs(list) do
        table.insert(previous, { CurrentXP = s.xp, SkillData = s.data })
        if s.path:find(skillPath, 1, true) then target = s end
    end
    if not target then return nil, "no record for " .. skillPath end
    if type(target.xp) ~= "number" then return nil, "unreadable CurrentXP" end
    local after = target.xp + amount
    if not try("award XP", function() target.record.CurrentXP = after; return true end) then return nil, "write failed" end
    try("OnRep_Skills", function() comp:OnRep_Skills(previous) end)
    return after, nil
end

-- Every skill the character has: { name = "Attack", path, xp, level }.
function M.skills()
    local comp = skillComponent()
    local out = {}
    for _, s in ipairs(comp and safe(function() return skillRecords(comp) end, nil) or {}) do
        local path = s.path:match("%s(/.+)$") or s.path
        table.insert(out, { name = path:match("%.SKILL_(.+)$") or path, path = path, xp = s.xp,
            level = safe(function() return comp:GetSkillLevel(s.data) end, nil) })
    end
    return out
end

-- ------------------------------------------------------------------ spell casts (P6; M2: P17)
-- Built by RuneSchema from spells/10-spells.jsonc at /Game/RuneSchema/<Mod>/Spells/USD_<Id>
-- (docs/reference/loaders/spells.md). UNPROBED until P17 passes.
M.SPELLS = {
    raise = "/Game/RuneSchema/Necromancy/Spells/USD_Raise.USD_Raise",
    scout = "/Game/RuneSchema/Necromancy/Spells/USD_Scout.USD_Scout",
    lastRites = "/Game/RuneSchema/Necromancy/Spells/USD_LastRites.USD_LastRites",
    horde = "/Game/RuneSchema/Necromancy/Spells/USD_Horde.USD_Horde",
    rupture = "/Game/RuneSchema/Necromancy/Spells/USD_Rupture.USD_Rupture",
    triplicate = "/Game/RuneSchema/Necromancy/Spells/USD_Triplicate.USD_Triplicate",
}

-- M2 run 2: our spells are whole clones of USD_Surge so they keep its cast animation, rune cost and
-- cooldown (a stripped spell took no runes). Surge's effect is its AbilityModule_Blueprint, whose
-- BlueprintGraphClass BP_SMBG_Surge_C (parent AbilityModuleBlueprintGraph; its Init calls
-- PlayerEvadeComponent EnableSurge, read from the cooked asset 2026-12-17) turns on the dash. On OUR
-- copies only, point it at the empty native base class instead. RuneSchema duplicates every module into
-- the clone when it patches RuneCost (UtilitySpellRuntime.h PatchSpellModules), so the real Surge is
-- untouched; we still refuse any module whose outer isn't our spell. Field names from the 269512 usmap:
-- ModularAbilityData.Modules (AbilityModulesContainer).Modules[] (AbilityModuleWrapper).Module.
-- UNPROBED (P17b): if the empty base class can't be created, the game may log an error or crash on cast.
local GRAPH_BASE = "/Script/Dominion.AbilityModuleBlueprintGraph"
local quieted = {}

-- Returns the number of spells changed, plus one log line per spell.
-- The Skills panel's rows for every level each apply a real game effect to the player. Ours borrows Prayer's for its
-- percent text; clear the attribute it changes, on our own copy only, so it does nothing (skills/10-necromancy.jsonc).
-- Must run before the character loads. Fields: SkillData.MinorPerkConfigs[].GameplayEffectDataPerLevel (object)
-- .AttributeToModify (object), usmap. Returns true when done. UNPROBED.
function M.quietRows(rowText)
    local skill = StaticFindObject(M.SKILL_PATH)
    if not valid(skill) then return false end
    local cleared = 0
    try("quiet rows", function()
        skill.MinorPerkConfigs:ForEach(function(_, elem)
            local effect = elem:get().GameplayEffectDataPerLevel
            if not (valid(effect) and (full(effect) or ""):find(M.SKILL_PATH, 1, true)) then
                return fail("quiet rows", "not our own copy; left alone: " .. tostring(full(effect)))
            end
            local before = M.shortName(effect.AttributeToModify)
            -- A class field: UE4SS ignores nil for those (LuaUObject.cpp, push_classproperty), so copy an empty one.
            local empty = effect.ActivationCurrentValueAttribute
            if not valid(effect.AttributeToModify) then log("quiet rows: already clear")
            elseif valid(empty) then fail("quiet rows", "no empty field to copy")
            else effect.AttributeToModify = empty end
            effect.Data.OverrideTooltipStatName = FText(rowText)      -- the panel shows this, not the band's Text
            if valid(effect.AttributeToModify) then return fail("quiet rows", before .. " is still set") end
            cleared = cleared + 1
            log(string.format("quiet rows: %s -> nothing, text '%s'", before, effect.Data.OverrideTooltipStatName:ToString()))
        end)
    end)
    log("quiet rows: " .. cleared .. " cleared")
    -- Prayer's own copy must be untouched.
    local prayer = StaticFindObject("/Prayer/Gameplay/GameplayEffects/GE_Skills_Prayer_MinorPerk.Default__GE_Skills_Prayer_MinorPerk_C")
    if valid(prayer) then
        log(string.format("quiet rows: Prayer itself changes %s, text '%s'", M.shortName(prayer.AttributeToModify),
            safe(function() return prayer.Data.OverrideTooltipStatName:ToString() end, "?")))
    end
    return true
end

-- Probe: which picture each row of the open Skills page uses (SkillDetailsViewItem, usmap). Read-only.
function M.skillRows()
    local out = {}
    for _, row in ipairs(safe(function() return FindAllOf("SkillDetailsViewItem") end, nil) or {}) do
        if safe(function() return row:IsVisible() end, false) then
            table.insert(out, string.format("%s | %s | %s", safe(function() return row.SkillItemLevel:GetText():ToString() end, "?"),
                safe(function() return row.SkillItemDescription:GetText():ToString() end, "?"),
                full(safe(function() return row.SkillItemIcon.Brush.ResourceObject end, nil)) or "no picture"))
        end
    end
    return out
end

-- Soul Rupture is aimed like Splinter (Neal, 2026-12-21), but it is cloned from Surge, which has no aiming pose, so
-- most casts never went through (14:56). Copies Splinter's aiming fields onto it (usmap: UtilitySpellData), and logs
-- both spells' modules. UNPROBED.
local SPLINTER = "/Game/Gameplay/UtilityMagic/PerkSpells/Splinter/USD_Splinter.USD_Splinter"
M.RUPTURE_REACH = 2700           -- matches MaxPlacementDistance in spells/10-spells.jsonc
M.ruptureBlastAt = nil           -- seconds into the cast when the blast goes off, read from Splinter
local AIM_FIELDS = { "SpellPlacementMontage", "PlacementAnimationEquipmentRequirements", "CameraTraceDistance",
    "CameraTraceIgnoreDistance", "bUseCustomLineTraceForPlacement" }
function M.aimLikeSplinter()
    local from, to = loadObject(SPLINTER), StaticFindObject(M.SPELLS.rupture)
    if not valid(from) or not valid(to) then return fail("aim like Splinter", "spell not found") end
    local function show(v) return type(v) == "userdata" and valid(v) and M.shortName(v) or tostring(v) end
    -- Reach: Neal wanted 2 m more (15:33). From the camera, in Unreal units (usmap UtilitySpellData).
    try("aim reach", function()
        local before = to.MaxPlacementDistanceFromCamera
        to.bOverrideMaxPlacementDistanceFromCamera = true
        to.MaxPlacementDistanceFromCamera = M.RUPTURE_REACH
        log(string.format("aim like Splinter: reach %s -> %s", tostring(before), tostring(to.MaxPlacementDistanceFromCamera)))
    end)
    for _, field in ipairs(AIM_FIELDS) do
        try("aim field " .. field, function()
            local before = show(to[field])
            to[field] = from[field]
            log(string.format("aim like Splinter: %s %s -> %s", field, before, show(to[field])))
        end)
    end
    -- The cast itself: Splinter's release animation instead of Surge's, on our own copy of the module only.
    local castMontage
    try("read Splinter's cast", function()
        from.Modules.Modules:ForEach(function(_, elem)
            local mod = elem:get().Module
            if valid(mod) and M.shortName(mod:GetClass()) == "AbilityModule_PlayMontage" then castMontage = mod.Montage end
        end)
    end)
    try("set Rupture's cast", function()
        to.Modules.Modules:ForEach(function(_, elem)
            local mod = elem:get().Module
            if not (valid(mod) and M.shortName(mod:GetClass()) == "AbilityModule_PlayMontage") then return end
            local outer = full(safe(function() return mod:GetOuter() end, nil)) or ""
            if outer ~= full(to) then return fail("set Rupture's cast", "module belongs to " .. outer .. "; left alone") end
            if not valid(castMontage) then return fail("set Rupture's cast", "Splinter's cast not found") end
            local before = show(mod.Montage)
            mod.Montage = castMontage
            log(string.format("aim like Splinter: cast %s -> %s", before, show(mod.Montage)))
            -- When Splinter's logs pop: its cast's damage notify (usmap AnimSequenceBase.Notifies: AnimNotifyEvent,
            -- AnimLinkableElement.LinkValue = the notify's time in the montage). UNPROBED.
            local length = safe(function() return castMontage.SequenceLength end, nil)
            local notes = {}
            safe(function()
                castMontage.Notifies:ForEach(function(_, e)
                    local n = e:get()
                    local name = safe(function() return M.shortName(n.Notify) end, "?")
                    local at = safe(function() return n.LinkValue end, nil)
                    table.insert(notes, string.format("%s at %s", name, tostring(at)))
                    if M.ruptureBlastAt == nil and name:find("AttackDamagePoint") and type(at) == "number" then M.ruptureBlastAt = at end
                end)
            end)
            log(string.format("aim like Splinter: cast lasts %s s; notifies: %s; blast at %s s", tostring(length),
                #notes > 0 and table.concat(notes, ", ") or "none read", tostring(M.ruptureBlastAt)))
        end)
    end)
    for _, spell in ipairs({ from, to }) do
        local names = {}
        try("list modules", function()
            spell.Modules.Modules:ForEach(function(_, elem)
                local mod = elem:get().Module
                local extra = ""
                if valid(mod) and M.shortName(mod:GetClass()):find("PlayMontage") then
                    extra = " " .. show(safe(function() return mod.Montage end, nil))
                end
                table.insert(names, (valid(mod) and M.shortName(mod:GetClass()) or "?") .. extra)
            end)
        end)
        log("aim like Splinter: " .. M.shortName(spell) .. " modules: " .. table.concat(names, ", "))
    end
    return true
end

function M.quietSpells()
    local base = StaticFindObject(GRAPH_BASE)
    if not valid(base) then fail("quiet spells", "class not found: " .. GRAPH_BASE) return 0 end
    local flags = safe(function() return base:GetClassFlags() end, nil)   -- probe; may not exist in UE4SS
    log("quiet spells: " .. GRAPH_BASE .. " class flags " .. tostring(flags))
    if type(flags) == "number" and flags % 2 == 1 then                 -- CLASS_Abstract = 0x1
        fail("quiet spells", "the base graph class is abstract; our spells will still dash")
        return 0
    end
    local changed = 0
    for id, path in pairs(M.SPELLS) do
        local spell = StaticFindObject(path)
        if not quieted[id] and not valid(spell) then
            fail("quiet spells", id .. ": spell not built yet: " .. path)
        elseif not quieted[id] then
            local spellName = full(spell) or ""
            try("quiet " .. id, function()
                spell.Modules.Modules:ForEach(function(_, elem)
                    local mod = elem:get().Module
                    if not valid(mod) or M.shortName(mod:GetClass()) ~= "AbilityModule_Blueprint" then return end
                    local outer = full(safe(function() return mod:GetOuter() end, nil)) or ""
                    if outer ~= spellName then
                        fail("quiet " .. id, "Blueprint module belongs to " .. outer .. ", not our spell; left alone")
                        return
                    end
                    local before = M.shortName(mod.BlueprintGraphClass)
                    mod.BlueprintGraphClass = base
                    log(string.format("quiet %s: effect %s -> %s", id, before, M.shortName(mod.BlueprintGraphClass)))
                    quieted[id] = true
                    changed = changed + 1
                end)
            end)
            if not quieted[id] then fail("quiet spells", id .. ": no Blueprint module found") end
        end
    end
    return changed
end

-- P6b: the hook fires on every cast but CurrentAbilityActor isn't set yet, so it only notes the
-- component; the next tick reads CurrentAbilityActor.Data (set 50-110 ms later).
local CAST_FN = "/Script/Dominion.PlayerModularAbilityComponent:Multicast_SendPayloadForAbility"
local pendingCasts = {}

function M.hookCasts()
    local ok, err = host.hook(CAST_FN, function(self)
        local comp = safe(function() return self:get() end, nil)
        if valid(comp) then table.insert(pendingCasts, comp) end
    end)
    if not ok then fail("hook casts", err) end
    return ok
end

-- Casts since the last call, as { spell = full path of the spell data, mine = cast by this player }.
function M.takeCasts()
    local out = {}
    local pawn = M.playerPawn()
    for _, comp in ipairs(pendingCasts) do
        if valid(comp) then
            local actor = safe(function() return comp.CurrentAbilityActor end, nil)
            local data = valid(actor) and safe(function() return actor.Data end, nil) or nil
            local caster = safe(function() return comp.PlayerCharacter end, nil)
            local name = full(data) or ""
            -- Where a placed spell was aimed (usmap: ModularAbilityActor.TargetInfo: AbilityTargetInfo
            -- { Location: Vector_NetQuantize, Rotation, Scale: Float }). UNPROBED.
            local spot = valid(actor) and safe(function()
                local info = actor.TargetInfo
                local l = info.Location
                return { x = l.X, y = l.Y, z = l.Z, scale = info.Scale }
            end, nil) or nil
            table.insert(out, { spell = name:match("%s(/.+)$") or name, spot = spot,
                mine = pawn ~= nil and valid(caster) and full(caster) == full(pawn) })
        end
    end
    pendingCasts = {}
    return out
end

-- How long the game keeps a body before removing it: AiDeathComponent.DespawnTime (usmap:
-- DominionAICharacter.AiDeathComponent: Object; AiDeathComponent.DespawnTime: Float). UNPROBED (M2 log only).
function M.despawnSeconds(actor)
    local comp = valid(actor) and safe(function() return actor.AiDeathComponent end, nil) or nil
    return valid(comp) and safe(function() return comp.DespawnTime end, nil) or nil
end

-- ------------------------------------------------------------------ item use (M3: P11)
-- On the host the game calls InventoryComponent:RemoveItemByData(ItemData, Count) -> bool when a
-- consumable is used up. RuneSchema's summoning bridge watches the same function
-- (source/raw/src/Runtime/RegistryBridge.cpp, ObserveInventoryRemoval; the component's outer is the
-- player controller). Our hook runs before the removal, so it notes the call and the tick handles it.
-- UNPROBED: whether drops and crafting also call it (we log every call while probing).
local REMOVE_FN = "/Script/Dominion.InventoryComponent:RemoveItemByData"
local pendingRemovals = {}

function M.hookRemovals()
    local ok, err = host.hook(REMOVE_FN, function(self, itemData, count)
        local comp = safe(function() return self:get() end, nil)
        local item = safe(function() return itemData:get() end, nil)
        local n = safe(function() return count:get() end, nil)
        if valid(comp) then table.insert(pendingRemovals, { comp = comp, item = item, count = n }) end
    end)
    if not ok then fail("hook removals", err) end
    return ok
end

-- M3 run 1: using a consumable in single player did NOT reach the RemoveItemByData hook. The other
-- signal RuneSchema uses is OnConsumeSuccess(PlayerController), fired on the ItemData itself: our skull
-- is an instance of BP_Consumables_Potion_C, a PotionItemData Blueprint (read from the cooked asset).
-- The exe has OnConsumeSuccess_Implementation, so it's a native event; which class declares it isn't
-- known, so look each candidate up at load and hook the one that exists (logged).
-- M3 run 2: the lookup found it on ConsumableItemInterface, and hooking that interface function
-- CRASHED the game on use. hookConsumes is no longer called; see probeUse.
local CONSUME_FNS = {
    "/Script/Dominion.ConsumableItemData:OnConsumeSuccess",
    "/Script/Dominion.PotionItemData:OnConsumeSuccess",
    "/Script/Dominion.ItemData:OnConsumeSuccess",
    "/Script/Dominion.ConsumableItemInterface:OnConsumeSuccess",
}
local pendingConsumes = {}

function M.hookConsumes()
    local hooked = 0
    for _, path in ipairs(CONSUME_FNS) do
        if valid(StaticFindObject(path)) then
            local ok, err = host.hook(path, function(self, controller)
                local item = safe(function() return self:get() end, nil)
                local pc = safe(function() return controller:get() end, nil)
                table.insert(pendingConsumes, { item = item, pc = pc, fn = path })
            end)
            log(string.format("consume hook %s: %s", path, ok and "registered" or ("failed: " .. tostring(err))))
            if ok then hooked = hooked + 1 end
        end
    end
    if hooked == 0 then fail("hook consumes", "no OnConsumeSuccess function found") end
    return hooked > 0
end

-- Consumes since the last call, as { item = full path, mine = by this player, fn = hooked function }.
function M.takeConsumes()
    local out = {}
    local pc = M.playerController()
    for _, c in ipairs(pendingConsumes) do
        local name = full(c.item) or ""
        table.insert(out, { item = name:match("%s(/.+)$") or name, fn = c.fn,
            mine = pc ~= nil and valid(c.pc) and full(c.pc) == full(pc) })
    end
    pendingConsumes = {}
    return out
end

-- M3 attempt 3: InventoryController:Server_UseItemFromInventory(Inventory, SlotIndex), a server RPC like
-- our cast hook. RuneSchema's event feed watches it as "item-used" for every player
-- (source/raw/include/Core/GameplayEventFeed.h), and its quest scrolls read the slot with
-- InventoryComponent:GetItemFromSlot(SlotIndex) -> Item, then Item.ItemData and Item.Count
-- (source/raw/src/Loader/NpcQuestScroll.inl). The InventoryController's outer is the player controller.
-- The hook only notes what is in the slot; main.lua waits for the count to drop before summoning.
local USE_FN = "/Script/Dominion.InventoryController:Server_UseItemFromInventory"
local pendingUses = {}

local function slotContents(inventory, slot)
    local item = safe(function() return inventory:GetItemFromSlot(slot) end, nil)
    if not valid(item) then return nil, 0 end
    local data = safe(function() return item.ItemData end, nil)
    local name = full(data) or ""
    return name:match("%s(/.+)$") or name, tonumber(safe(function() return item.Count end, 0)) or 0
end

function M.hookItemUse()
    local ok, err = host.hook(USE_FN, function(self, inventory, slotIndex)
        local controller = safe(function() return self:get() end, nil)
        local inv = safe(function() return inventory:get() end, nil)
        local slot = safe(function() return slotIndex:get() end, nil)
        if valid(inv) and slot then
            local path, count = slotContents(inv, slot)
            table.insert(pendingUses, { controller = controller, inventory = inv, slot = slot, item = path, count = count })
        end
    end)
    log("item-use hook " .. USE_FN .. ": " .. (ok and "registered" or ("failed: " .. tostring(err))))
    return ok
end

-- Uses since the last call, as { inventory, slot, item = path, count = before the use, mine }.
function M.takeItemUses()
    local out = {}
    local pc = M.playerController()
    for _, u in ipairs(pendingUses) do
        local owner = safe(function() return u.controller:GetOuter() end, nil)
        u.mine = pc ~= nil and valid(owner) and full(owner) == full(pc)
        table.insert(out, u)
    end
    pendingUses = {}
    return out
end

-- M3 attempt 3 result: registered, but a solo host's use never reached it (the host uses items
-- internally). Kept registered only as a probe log.
--
-- Attempt 4 (Neal chose option A): the game's item-use sound listens to every use through a dynamic
-- delegate, and delegate listeners run through ProcessEvent, so they can be hooked.
-- LocalPlayerInventoryAudioManager:HandleOnItemUse, module Dominion (the exe's source path
-- Dominion/Source/Dominion/Private/Audio/Inventory/LocalPlayerInventoryAudioManager.cpp).
-- Run 1 (attempt 4): it fired on use with one argument, a DelayedItemAction struct. Its fields, from the
-- game's usmap: SourceInventory, TargetInventory (weak objects), SourceSlotIndex, TargetSlotIndex,
-- ActionType (EItemActionType), Delay. The slot is read like attempt 3 (GetItemFromSlot).
-- Local player only by construction (it is the local player's audio manager): see SPEC M7.
local AUDIO_USE_FN = "/Script/Dominion.LocalPlayerInventoryAudioManager:HandleOnItemUse"
local pendingAudioUses = {}

local function itemPathOf(obj)
    if not valid(obj) then return nil end
    local name = full(obj) or ""
    local data = safe(function() return obj.ItemData end, nil)       -- an Item holds its ItemData
    if valid(data) then name = full(data) or name end
    return name:match("%s(/.+)$") or name
end

-- Run 2: by HandleOnItemUse the last item of a stack is already gone (slot empty). The same manager's
-- HandleOnStartItemUseDelay fires when the use animation starts, while the item is still there
-- (exe strings: ULocalPlayerInventoryAudioManager / HandleOnStartItemUseDelay). Each event is tagged
-- with `phase` = "start" or "use".
local AUDIO_START_FN = "/Script/Dominion.LocalPlayerInventoryAudioManager:HandleOnStartItemUseDelay"

local function hookAudio(fnPath, phase)
    if not valid(StaticFindObject(fnPath)) then
        fail("hook item use (audio)", "not found: " .. fnPath)
        return false
    end
    local ok, err = host.hook(fnPath, function(self, ...)
        local args = {}
        for i, p in ipairs({ ... }) do
            local v = safe(function() return p:get() end, nil)
            local desc
            if type(v) == "userdata" then desc = itemPathOf(v) or "?" else desc = tostring(v) end
            local a = { desc = desc }
            -- A DelayedItemAction: read the used slot now, before the game empties it.
            local inv = type(v) == "userdata" and safe(function() return v.SourceInventory:Get() end, nil) or nil
            local slot = inv and safe(function() return v.SourceSlotIndex end, nil) or nil
            if valid(inv) and type(slot) == "number" then
                a.inventory, a.slot = inv, slot
                a.item, a.count = slotContents(inv, slot)
                a.action = tostring(safe(function() return v.ActionType end, "?"))
            end
            a.phase = phase
            args[i] = a
        end
        table.insert(pendingAudioUses, args)
    end)
    log("item-use hook " .. fnPath .. ": " .. (ok and "registered" or ("failed: " .. tostring(err))))
    return ok
end

function M.hookAudioItemUse()
    local started = hookAudio(AUDIO_START_FN, "start")
    return hookAudio(AUDIO_USE_FN, "use") and started
end

-- Uses since the last call: a list of argument lists, each { desc = text or item path }.
function M.takeAudioItemUses()
    local out = pendingAudioUses
    pendingAudioUses = {}
    return out
end

-- ------------------------------------------------------------------ drops (M3 P9)
-- A raw loot-row patch can't name our $Clone items: RuneSchema applies raw patches at PostEngineInit,
-- before its assets loader creates the clones (docs/probes/03-items.md). Instead each monster gets
-- its extra loot added at runtime through the game's own LootDropComponent:BP_AddAdditionalLootDrop
-- (exe strings; the component's AdditionalLootDrops: Array<AdditionalLoot {PlayerToMagnetizeTo,
-- AdditionalLootItem}> from the usmap). When it dies, the game drops the item on the ground.
-- The function's parameters are not in the usmap: lootDropSignature() reads them at runtime, and
-- addLootDrop fills each one by its type. Run 1 logged: (ItemData: ItemData, Amount: Int,
-- PlayerToMagnetizeTo: Controller).
local LOOT_COMPONENT = "/Script/Dominion.LootDropComponent"
local LOOT_ADD_FN = LOOT_COMPONENT .. ":BP_AddAdditionalLootDrop"
local lootParams = nil

-- WARNING: crashed the game on AIController:MoveToLocation (P19 run 1). Use only on the functions already listed here.
local function paramsOf(fnPath)
    local fn = StaticFindObject(fnPath)
    if not valid(fn) then return nil end
    local params = {}
    safe(function()
        fn:ForEachProperty(function(prop)
            local p = {
                name = safe(function() return prop:GetFName():ToString() end, "?"),
                kind = safe(function() return prop:GetClass():GetFName():ToString() end, "?"),
            }
            p.class = safe(function() return prop:GetPropertyClass():GetFName():ToString() end, nil)
            table.insert(params, p)
        end)
    end)
    return params
end

-- One line describing the function's parameters, or nil if it does not exist.
function M.lootDropSignature()
    lootParams = lootParams or paramsOf(LOOT_ADD_FN)
    if not lootParams then return nil end
    local parts = {}
    for _, p in ipairs(lootParams) do
        table.insert(parts, p.name .. ": " .. p.kind .. (p.class and ("<" .. p.class .. ">") or ""))
    end
    return LOOT_ADD_FN .. "(" .. table.concat(parts, ", ") .. ")"
end

-- Test tool, UNPROBED on the player: raise the player's maximum health and fill it. RuneSchema scales monsters
-- with the same HealthComponent functions (DragonWildsSpawnLoader.cpp). Their parameters aren't in the usmap; read
-- in the game 2026-12-20: ModifyMaxHealth(NewMaxHealth: Float), SetHealth(Value: Float, Context: Str). If a game
-- update changes them, they are not called.
local HEALTH = "/Script/Dominion.HealthComponent:"
local function takes(name, wanted)
    local parts = {}
    for _, p in ipairs(paramsOf(HEALTH .. name) or {}) do
        if p.name ~= "ReturnValue" then table.insert(parts, p.name .. ": " .. p.kind) end
    end
    local found = table.concat(parts, ", ")
    if found ~= wanted then log("health function " .. name .. "(" .. found .. ")") end
    return found == wanted
end

-- Returns the health and maximum read back, or nil plus a reason.
function M.boostHealth(maximum)
    local pawn = M.playerPawn()
    local health = pawn and safe(function() return pawn.HealthComponent end, nil)
    if not valid(health) then return nil, "no HealthComponent on the player" end
    if not (takes("ModifyMaxHealth", "NewMaxHealth: FloatProperty")
        and takes("SetHealth", "Value: FloatProperty, Context: StrProperty")) then return nil, "the functions need other inputs" end
    local before = safe(function() return health:GetMaxHealth() end, nil)
    if type(before) ~= "number" then return nil, "can't read maximum health" end
    if before < maximum then
        try("ModifyMaxHealth", function() health:ModifyMaxHealth(maximum) end)
    end
    local after = safe(function() return health:GetMaxHealth() end, before)
    try("SetHealth", function() health:SetHealth(after, "Necromancy test") end)
    return safe(function() return health:GetAuthoritativeHealth() end, nil), after, before
end

-- ------------------------------------------------------------------ hurting one monster (M4 P21)
-- Living monsters hostile to the player within radiusM of `from` (an actor; nil = the player), nearest first: { actor, key, metres }. Players and buildings
-- are never in this list. Attitude 2 = hostile (seen in P3c); an unreadable attitude is left out.
-- `isFoe(attitude, key)`, if given, decides instead of "hostile to you".
function M.hostilesNear(radiusM, from, isFoe)
    local out, here = {}, M.playerPosition()
    if from then here = safe(function() return location(from) end, nil) end
    for _, ai in ipairs(here and safe(function() return FindAllOf("DominionAICharacter") end, nil) or {}) do
        local metres = safe(function() return distanceM(location(ai), here) end, nil)
        if metres and metres <= radiusM and safe(function() return ai.HealthComponent:IsDead() end, nil) == false
            and (isFoe and isFoe(M.attitudeToPlayer(ai), full(ai)) or (not isFoe and M.attitudeToPlayer(ai) == "2")) then
            table.insert(out, { actor = ai, key = full(ai), metres = metres })
        end
    end
    table.sort(out, function(a, b) return a.metres < b.metres end)
    return out
end

-- P21 safety check, for the probe log: the health of the player and of every living creature nearby.
function M.healthSnapshot(radiusM)
    local out, here = {}, M.playerPosition()
    local pawn = M.playerPawn()
    if not (here and pawn) then return out end
    out[full(pawn)] = { actor = pawn, name = "YOU", health = M.healthOf(pawn), attitude = "you" }
    for _, ai in ipairs(safe(function() return FindAllOf("DominionAICharacter") end, nil) or {}) do
        if safe(function() return distanceM(location(ai), here) <= radiusM and not ai.HealthComponent:IsDead() end, false) then
            out[full(ai)] = { actor = ai, name = full(ai):match("([^.]+)$"), health = M.healthOf(ai), attitude = M.attitudeToPlayer(ai) }
        end
    end
    return out
end

function M.healthOf(actor)
    return safe(function() return actor.HealthComponent:GetAuthoritativeHealth() end, nil),
        safe(function() return actor.HealthComponent:GetMaxHealth() end, nil)
end

-- Gives a living creature back `amount` health, up to its maximum. Returns its health after, or nil.
function M.heal(actor, amount)
    local health, most = M.healthOf(actor)
    if type(health) ~= "number" or type(most) ~= "number" or health <= 0 or M.isDead(actor) then return nil end
    if not takes("SetHealth", "Value: FloatProperty, Context: StrProperty") then return nil end
    try("give back health", function() actor.HealthComponent:SetHealth(math.min(most, health + amount), "Necromancy") end)
    return M.healthOf(actor)
end

-- way "damage": Unreal's GameplayStatics:ApplyDamage (inputs from GameplayStatics.h, 5.6), credited to the player.
-- way "health": the health component's SetHealth, which worked on the player.
function M.hurt(actor, amount, way)
    if way == "health" then
        if not takes("SetHealth", "Value: FloatProperty, Context: StrProperty") then return nil, "SetHealth needs other inputs" end
        return try("SetHealth", function()
            actor.HealthComponent:SetHealth(math.max(0, M.healthOf(actor) - amount), "Necromancy")
            return true
        end), "the call failed"
    end
    return try("ApplyDamage", function()
        local kind = StaticFindObject("/Script/Engine.DamageType")
        local lib = StaticFindObject("/Script/Engine.Default__GameplayStatics")
        return "returned " .. tostring(lib:ApplyDamage(actor, amount, M.playerController(), M.playerPawn(), kind))
    end), "the call failed"
end

local function lootComponent(actor)
    local cls = StaticFindObject(LOOT_COMPONENT)
    local comp = valid(cls) and safe(function() return actor:GetComponentByClass(cls) end, nil) or nil
    if valid(comp) then return comp end
    for _, c in ipairs(safe(function() return FindAllOf("LootDropComponent") end, nil) or {}) do
        local owner = safe(function() return c:GetOwner() end, nil)
        if valid(owner) and full(owner) == full(actor) then return c end
    end
    return nil
end

-- Adds one item to a living monster's loot. Returns true, or nil and why.
-- complexity: matches BP_AddAdditionalLootDrop's parameters by type at run time, since their order isn't known.
-- Risk: a game update reorders them and drops fail (logged as FAILED). Runs in fights but no selftest checks drops.
function M.addLootDrop(actor, itemPath)
    if not valid(actor) then return nil, "monster gone" end
    lootParams = lootParams or paramsOf(LOOT_ADD_FN)
    if not lootParams then return nil, "not found: " .. LOOT_ADD_FN end
    local comp = lootComponent(actor)
    if not comp then return nil, "no LootDropComponent on " .. tostring(full(actor)) end
    local item = loadObject(itemPath)
    if not valid(item) then return nil, "item not loadable: " .. itemPath end
    local args = {}
    for _, p in ipairs(lootParams) do
        if p.name ~= "ReturnValue" then
            local c = p.class or ""
            if p.kind == "IntProperty" then table.insert(args, 1)                -- Amount
            elseif c:find("Item", 1, true) then table.insert(args, item)
            elseif c:find("Controller", 1, true) then table.insert(args, M.playerController())
            elseif c:find("Player", 1, true) or c:find("Character", 1, true) or c:find("Pawn", 1, true) then
                table.insert(args, M.playerPawn())
            else
                return nil, "unexpected parameter " .. p.name .. " (" .. p.kind .. " " .. c .. ")"
            end
        end
    end
    local ok = try("BP_AddAdditionalLootDrop", function() comp:BP_AddAdditionalLootDrop(table.unpack(args)); return true end)
    if ok ~= true then return nil, "BP_AddAdditionalLootDrop failed" end
    local n = safe(function() return comp.AdditionalLootDrops:GetArrayNum() end, nil)
    return true, n
end

-- What a slot holds now: item path (or nil) and count.
function M.slotNow(inventory, slot)
    if not valid(inventory) then return nil, 0 end
    return slotContents(inventory, slot)
end

-- Every function (with its inputs) on obj's class and its parents, stopping after `stopAt` or UObject.
local function functionsUp(obj, stopAt)
    local out = {}
    local cls = safe(function() return obj:GetClass() end, nil)
    while valid(cls) do
        local cname, fns = safe(function() return cls:GetFName():ToString() end, "?"), {}
        safe(function()
            cls:ForEachFunction(function(fn)
                local params = {}
                safe(function() fn:ForEachProperty(function(prop) table.insert(params, safe(function() return prop:GetFName():ToString() end, "?")) end) end)
                table.insert(fns, safe(function() return fn:GetFName():ToString() end, "?") .. "(" .. table.concat(params, ", ") .. ")")
            end)
        end)
        table.insert(out, string.format("functions on %s (%d): %s", cname, #fns, table.concat(fns, "; ")))
        if cname == stopAt or cname == "Object" then break end
        cls = safe(function() return cls:GetSuperStruct() end, nil)
    end
    return out
end

-- Read-only probe (M5, 2026-12-28): the boss health bar. Neal: the abyssal demon and Tok-Xil show the big bar across
-- the screen, "more like a boss and less a minion". From the game's files: these monsters (and every dragon hatchling)
-- carry BP_BossAiHealthBarComponent, a child of Dominion's AiHealthBarComponent (usmap: AICharacter, HealthComponent,
-- TargetableComponent, HUDBarUIAPI) whose graph calls HUDBarsUIAPI RequestBossHealthBar / CancelBossHealthBarRequest
-- (usmap: HUDBarsUIAPI.BossHealthBarWidget, BossHealthBarWidgetOwner). Lists what each side offers. Changes nothing.
function M.healthBarProbe(actor)
    local cls = StaticFindObject("/Script/Dominion.AiHealthBarComponent")
    if not valid(cls) then return { "AiHealthBarComponent class not found" } end
    local comp = safe(function() return actor:GetComponentByClass(cls) end, nil)
    if not valid(comp) then return { "no AiHealthBarComponent on " .. M.shortName(actor) } end
    local out = { "bar component: " .. (full(comp) or "?") }
    for _, name in ipairs({ "bShouldRegisterToImmunityDelegates", "DisplayHealthBarDistance", "HideHealthBarDistance", "WidgetInstance" }) do
        local v = safe(function() local x = comp[name]; return valid(x) and full(x) or tostring(x) end, "unreadable")
        table.insert(out, "  " .. name .. " = " .. tostring(v))
    end
    for _, line in ipairs(functionsUp(comp, "ActorComponent")) do table.insert(out, "  " .. line) end
    local api = safe(function() return comp.HUDBarUIAPI end, nil)
    if valid(api) then
        table.insert(out, "HUDBarUIAPI: " .. (full(api) or "?"))
        table.insert(out, "  BossHealthBarWidget = " .. tostring(safe(function()
            local x = api.BossHealthBarWidget; return valid(x) and full(x) or "none" end, "unreadable")))
        table.insert(out, "  BossHealthBarWidgetOwner = " .. tostring(safe(function()
            local x = api.BossHealthBarWidgetOwner; return valid(x) and full(x) or "none" end, "unreadable")))
        for _, line in ipairs(functionsUp(api, "Object")) do table.insert(out, "  " .. line) end
    else
        table.insert(out, "HUDBarUIAPI: none on the component")
    end
    return out
end

-- Keeps the boss health bar off the screen for a minion that has one (hbar probe 2026-12-28: the abyssal demon's
-- BP_BossAiHealthBarComponent_C inherits DominionWidgetComponent:AllowShowWidget(bAllow), and HUDBarsUIAPI has
-- CancelBossHealthBarRequest(RequestingActor) and BossHealthBarWidgetOwner). Monsters with the normal bar are left
-- alone. Returns what it did, as text.
function M.hideBossBar(actor, addSmall)
    local cls = StaticFindObject("/Script/Dominion.AiHealthBarComponent")
    local comp = valid(cls) and safe(function() return actor:GetComponentByClass(cls) end, nil) or nil
    if not valid(comp) then return "no bar component" end
    local cname = safe(function() return comp:GetClass():GetFName():ToString() end, "?")
    if not cname:find("Boss", 1, true) then return "normal bar (" .. cname .. "), left alone" end
    local allowed = try("AllowShowWidget", function() comp:AllowShowWidget(false); return true end) == true
    local api = safe(function() return comp.HUDBarUIAPI end, nil)
    local owner = valid(api) and safe(function() return api.BossHealthBarWidgetOwner end, nil) or nil
    local cancelled = valid(api) and try("CancelBossHealthBarRequest", function() api:CancelBossHealthBarRequest(actor); return true end) == true
    local small = "not added"
    if addSmall ~= false then local _, why = M.addSmallBar(actor); small = tostring(why) end
    return string.format("%s: AllowShowWidget(false) %s, CancelBossHealthBarRequest %s, owner before %s; small bar: %s", cname,
        allowed and "called" or "FAILED", cancelled and "called" or "FAILED", valid(owner) and M.shortName(owner) or "none", small)
end
function M.hideBossBarOnly(actor) return M.hideBossBar(actor, false) end

-- Gives a boss-bar minion the small bar every other monster has (Neal, 2026-12-28, option 1: "how will the player
-- ever know the health of the minion?"). Engine Actor:AddComponentByClass (UE 5.6 Actor.h: Class, bManualAttachment,
-- RelativeTransform, bDeferredFinish); its inputs are read in the game first and it is only called if they match.
-- The class is the game's own /Game/Gameplay/AI/Components/BP_AiHealthBarComponent (asset list; loaded whenever a
-- normal monster is). UNPROBED: whether the new bar finds its owner's health by itself, and where it sits.
local SMALL_BAR = "/Game/Gameplay/AI/Components/BP_AiHealthBarComponent.BP_AiHealthBarComponent_C"
function M.addSmallBar(actor)
    local cls = StaticFindObject(SMALL_BAR)
    if not valid(cls) then return nil, "small bar class not loaded" end
    local parts = {}
    for _, p in ipairs(paramsOf("/Script/Engine.Actor:AddComponentByClass") or {}) do table.insert(parts, p.name .. ": " .. p.kind) end
    local found = table.concat(parts, ", ")
    if not (found:find("^Class: ") and found:find("bManualAttachment: Bool") and found:find("RelativeTransform: Struct")
        and found:find("bDeferredFinish: Bool")) then
        return nil, "AddComponentByClass takes (" .. found .. ")"
    end
    local comp = try("AddComponentByClass", function()
        return actor:AddComponentByClass(cls, false,
            { Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Translation = { X = 0, Y = 0, Z = 0 }, Scale3D = { X = 1, Y = 1, Z = 1 } }, false)
    end)
    if not valid(comp) then return nil, "AddComponentByClass gave nothing (" .. found .. ")" end
    local function read(name) return tostring(safe(function() local x = comp[name]; return valid(x) and M.shortName(x) or tostring(x) end, "unreadable")) end
    return comp, string.format("added %s; AICharacter %s, HealthComponent %s, showing %s", M.shortName(comp), read("AICharacter"),
        read("HealthComponent"), tostring(safe(function() return comp:IsShowingWidget() end, "?")))
end

-- Attempt 2 (2026-12-28): the same work as addSmallBar, split into named steps for "bossbar", which runs one per tick
-- and logs each name before it runs, so a crash shows which step did it. The component is added deferred
-- (bDeferredFinish true) and finished with Actor:FinishAddComponent (UE 5.6 Actor.h: Component, bManualAttachment,
-- RelativeTransform), whose inputs are also read first. Each step returns text, or nil and why (the run stops).
function M.smallBarSteps(actor)
    local s = {}
    local IDENTITY = { Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Translation = { X = 0, Y = 0, Z = 0 }, Scale3D = { X = 1, Y = 1, Z = 1 } }
    local function inputs(fn)
        local parts = {}
        for _, p in ipairs(paramsOf("/Script/Engine.Actor:" .. fn) or {}) do table.insert(parts, p.name .. ": " .. p.kind) end
        return table.concat(parts, ", ")
    end
    return {
        { "find the small bar class", function()
            s.cls = StaticFindObject(SMALL_BAR)
            return valid(s.cls) and full(s.cls) or nil, "not loaded"
        end },
        { "read AddComponentByClass and FinishAddComponent inputs", function()
            local a, f = inputs("AddComponentByClass"), inputs("FinishAddComponent")
            local ok = a:find("^Class: ") and a:find("bManualAttachment: Bool") and a:find("RelativeTransform: Struct")
                and a:find("bDeferredFinish: Bool") and f:find("^Component: ") and f:find("RelativeTransform: Struct")
            return ok and ("add (" .. a .. "); finish (" .. f .. ")") or nil, "add (" .. a .. "); finish (" .. f .. ")"
        end },
        { "call AddComponentByClass, deferred", function()
            s.comp = actor:AddComponentByClass(s.cls, false, IDENTITY, true)
            return valid(s.comp) and full(s.comp) or nil, "gave nothing"
        end },
        { "call FinishAddComponent", function()
            actor:FinishAddComponent(s.comp, false, IDENTITY)
            return "returned"
        end },
        { "read the new bar's AICharacter", function() return tostring(safe(function() return M.shortName(s.comp.AICharacter) end, "unreadable")) end },
        { "read the new bar's HealthComponent", function() return tostring(safe(function() return M.shortName(s.comp.HealthComponent) end, "unreadable")) end },
        { "ask IsShowingWidget", function() return tostring(s.comp:IsShowingWidget()) end },
    }
end

-- Read-only probe (M5 recipe gate, 2026-12-28): the player's learned recipes. RuneSchema's Unlock adds the recipe to
-- DominionPlayerController.ProgressComponent.RecipesUnlocked and removes it from RecipesUnlockedThatShouldNotPersist
-- (RuneSchema source, DragonWildsRecipeModLoader.cpp AddRecipeUnlocks). Reports both sets' sizes, which of our
-- recipes (names matching `word`) are in each, and which methods Lua sees on the set. Changes nothing.
-- Probe (P28 run 1, 2026-12-30): what each live crafting station reads. CraftingStationComponent fields from the
-- usmap: [2] CraftingDataRowHandle (DataTableRowHandle), [4] CachedLabeledRecipes (Array<LabeledCraftableCategory>:
-- Label Text, Collection Array<SoftObject>), [5] DisplayName (Text), [13] ValidRecipes (Array<Object>). Reading only.
function M.stationProbe()
    local out = {}
    for _, c in ipairs(safe(function() return FindAllOf("CraftingStationComponent") end, nil) or {}) do
        local owner = safe(function() return c:GetOwner() end, nil)
        local row = safe(function() return c.CraftingDataRowHandle.RowName:ToString() end, "?")
        local tbl = safe(function() return M.shortName(c.CraftingDataRowHandle.DataTable) end, "?")
        local name = safe(function() return c.DisplayName:ToString() end, "?")
        local cats = {}
        safe(function()
            c.CachedLabeledRecipes:ForEach(function(_, e)
                local v = e:get()
                local n = safe(function() return v.Collection:GetArrayNum() end, "?")
                table.insert(cats, safe(function() return v.Label:ToString() end, "?") .. "(" .. tostring(n) .. ")")
            end)
        end)
        local recipeCount = safe(function() return c.ValidRecipes:GetArrayNum() end, "?")
        table.insert(out, string.format("%s [%s]: row %s in %s, name '%s', categories %s, valid recipes %s",
            valid(owner) and M.shortName(owner) or "?", valid(owner) and safe(function() return owner:GetClass():GetFName():ToString() end, "?") or "?",
            row, tbl, name, #cats > 0 and table.concat(cats, ", ") or "none", tostring(recipeCount)))
    end
    if #out == 0 then out[1] = "no CraftingStationComponent found" end
    return out
end

-- complexity: a read-only probe that lists sets, methods, recipe objects and class functions, each guarded.
-- Risk: only a wrong or partial log; it changes nothing. Run by the "recipes" command only; no selftest.
function M.recipeProbe(word)
    local pc = FindFirstOf("DominionPlayerController")
    if not valid(pc) then return { "no DominionPlayerController" } end
    local prog = safe(function() return pc.ProgressComponent end, nil)
    if not valid(prog) then return { "no ProgressComponent on the controller" } end
    local out = { "ProgressComponent: " .. (full(prog) or "?") }
    for _, setName in ipairs({ "RecipesUnlocked", "RecipesUnlockedThatShouldNotPersist" }) do
        local set = safe(function() return prog[setName] end, nil)
        local n, ours = 0, {}
        local ok, err = pcall(function()
            set:ForEach(function(a, b)
                local obj = (b or a):get()
                n = n + 1
                local name = valid(obj) and (full(obj) or "") or ""
                if name:find(word, 1, true) then table.insert(ours, name:match("([^%.]+)$") or name) end
            end)
        end)
        local methods = {}
        for _, m in ipairs({ "Add", "Remove", "Contains", "Num", "Empty", "ForEach" }) do
            if safe(function() return set[m] ~= nil end, false) then table.insert(methods, m) end
        end
        table.insert(out, string.format("%s: %s, %d entries; ours: %s; Lua sees: %s", setName, ok and "read" or ("NOT READ: " .. tostring(err)),
            n, #ours > 0 and table.concat(ours, ", ") or "none", #methods > 0 and table.concat(methods, " ") or "nothing"))
    end
    local recipes = {}
    for _, r in ipairs(FindAllOf("RecipeData") or {}) do
        local name = full(r) or ""
        if name:find(word, 1, true) then table.insert(recipes, name) end
    end
    table.insert(out, "recipe objects matching: " .. (#recipes > 0 and table.concat(recipes, " | ") or "none"))
    -- Every function on the class and its parents up to UObject (probefns found none, 2026-12-28 11:53).
    local cls = safe(function() return prog:GetClass() end, nil)
    while valid(cls) do
        local cname, fns = safe(function() return cls:GetFName():ToString() end, "?"), {}
        safe(function()
            cls:ForEachFunction(function(fn)
                local params = {}
                safe(function() fn:ForEachProperty(function(prop) table.insert(params, safe(function() return prop:GetFName():ToString() end, "?")) end) end)
                table.insert(fns, safe(function() return fn:GetFName():ToString() end, "?") .. "(" .. table.concat(params, ", ") .. ")")
            end)
        end)
        table.insert(out, string.format("functions on %s (%d): %s", cname, #fns, table.concat(fns, "; ")))
        if cname == "ActorComponent" then break end
        cls = safe(function() return cls:GetSuperStruct() end, nil)
    end
    return out
end

-- Read-only probe (no hooks): every function on a /Script/Dominion class whose name matches one of
-- `words`, with its parameters, so we can pick a non-interface function to hook. Returns lines.
function M.probeFunctions(words)
    local out = {}
    local classes = FindAllOf("Class") or {}
    for _, cls in ipairs(classes) do
        local cname = full(cls) or ""
        local path = cname:match("%s(/Script/Dominion%.[%w_]+)$")
        if path then
            safe(function()
                cls:ForEachFunction(function(fn)
                    local fname = safe(function() return fn:GetFName():ToString() end, "?")
                    for _, w in ipairs(words) do
                        if fname:find(w, 1, true) then
                            local params = {}
                            safe(function()
                                fn:ForEachProperty(function(prop)
                                    table.insert(params, safe(function() return prop:GetFName():ToString() end, "?"))
                                end)
                            end)
                            table.insert(out, string.format("%s:%s(%s)%s", path, fname, table.concat(params, ", "),
                                path:find("Interface", 1, true) and "  [interface]" or ""))
                            break
                        end
                    end
                end)
            end)
        end
    end
    table.sort(out)
    return out
end

-- Probe (friendly fire, 2026-12-23): candidate functions a hit passes through, by class and name from the game's exe
-- strings and the usmap (DamageComponent { OnWillReceiveDamageDynamic, DamageModifiers }, DominionDamageEvent,
-- HealthComponentIncomingDamageInfo). The class each belongs to isn't known, so every pair is tried and the ones
-- that exist are kept, with their parameters. Read-only.
local DAMAGE_CLASSES = { "DominionAICharacter", "DominionCharacterBase", "DamageComponent", "AiDamageComponent",
    "DamageNativeComponent", "HealthComponent", "DamageModifier", "DamageFunctionLibrary", "DominionAiFunctionLibrary",
    "AiAttackComponent", "DamageInflictionComponent", "AiHitReactionsComponent", "Damageable", "DamageSourceInterface",
    "DominionRuntimeBlueprintLibrary" }
local DAMAGE_FNS = { "BP_OnWillReceiveDamage", "BP_OnWillReceivePointDamage", "BP_OnDamageReceived",
    "BP_OnPointDamageReceived", "BP_OnAnyDamageReceived", "HandleWillReceiveDamage", "HandleIncomingDamage",
    "HandleDamageReceivedOnServer", "CanBeDamagedBy", "ModifyDamage", "CanDamageEachOther", "BP_CanDamageEachOther",
    "ApplyDamage", "OnDamageReceived", "OnDamageReceived_ServerOnly", "OnTargetDamaged", "OnDealtDamageToTarget",
    "Multicast_ApplyDamage", "GetDamageAmountForTarget", "CalculateHealthReductionForDamage",
    "TryApplyDamageFromCollisionEvent", "ApplyDamageFromGameplayEffect" }
function M.damageFunctions()
    local out = {}
    for _, cls in ipairs(DAMAGE_CLASSES) do
        for _, fn in ipairs(DAMAGE_FNS) do
            local path = "/Script/Dominion." .. cls .. ":" .. fn
            local f = StaticFindObject(path)
            if valid(f) then
                local params = {}
                safe(function()
                    f:ForEachProperty(function(prop)
                        table.insert(params, safe(function() return prop:GetFName():ToString() .. ": " ..
                            prop:GetClass():GetFName():ToString():gsub("Property$", "") end, "?"))
                    end)
                end)
                table.insert(out, { path = path, params = table.concat(params, ", ") })
            end
        end
    end
    return out
end

-- Describes a hooked call's arguments for the log: objects by short name, numbers, and a struct's Amount/Instigator.
function M.describeArgs(...)
    local parts = {}
    for i = 1, select("#", ...) do
        local p = select(i, ...)
        local v = safe(function() return p:get() end, p)
        local text = safe(function()
            if type(v) == "number" or type(v) == "boolean" or type(v) == "string" then return tostring(v) end
            if valid(v) then return M.shortName(v) end
            local amount = safe(function() return v.Amount end, nil)
            if amount then
                return string.format("{Amount=%s, Instigator=%s, Source=%s}", tostring(amount),
                    safe(function() return M.shortName(v.Instigator) end, "?"), safe(function() return M.shortName(v.Source) end, "?"))
            end
            return type(v)
        end, "?")
        table.insert(parts, text)
    end
    return table.concat(parts, " | ")
end

-- Probe (friendly fire, 2026-12-23): the damage modifiers on a creature's damage component (DamageComponent
-- [3] DamageModifiers: Array<Object>, usmap). The game's own BP_DamageModifier_ExcludeAIDamage (read from the cooked
-- asset) overrides ModifyDamage and returns 0 when DamageInfo.Instigator is a DominionAICharacter; DA_ExcludeAIDamage
-- is an instance of it.
M.EXCLUDE_AI_DAMAGE = "/Game/Gameplay/DamageModifiers/DA_ExcludeAIDamage.DA_ExcludeAIDamage"
-- Takes a creature, or a damage component itself (a template).
local function damageComponentOf(actor)
    if (M.shortName(safe(function() return actor:GetClass() end, nil)) or ""):find("DamageComponent", 1, true) then return actor end
    return safe(function() return actor.AiDamageComponent end, nil) or safe(function() return actor.DamageComponent end, nil)
end
function M.damageModifiers(actor)
    local comp = damageComponentOf(actor)
    if not valid(comp) then return nil, "no damage component" end
    local names = {}
    local ok, err = pcall(function()
        comp.DamageModifiers:ForEach(function(_, e) table.insert(names, M.shortName(e:get())) end)
    end)
    if not ok then return nil, "can't read DamageModifiers: " .. tostring(err) end
    return names, M.shortName(comp)
end
-- Appends one modifier to the actor's list (UE4SS grows a TArray when writing one past the end). Returns the new list.
function M.addDamageModifier(actor, path)
    local comp = damageComponentOf(actor)
    if not valid(comp) then return nil, "no damage component" end
    local mod = loadObject(path)
    if not valid(mod) then return nil, "modifier not loadable: " .. path end
    local ok, err = pcall(function()
        local list = comp.DamageModifiers
        list[list:GetArrayNum() + 1] = mod
    end)
    if not ok then return nil, "can't add: " .. tostring(err) end
    return M.damageModifiers(actor)
end

-- Probe (friendly fire, 2026-12-23): a modifier added to a live minion is never used (probe 01, 14:40), maybe because
-- it's copied when the creature spawns. So add it to the class's default object instead, before summoning one.
-- Lasts until the game restarts, and every creature of that class spawned after gets it.
-- The CDO has no AiDamageComponent (14:43): it's a Blueprint component, whose template is "<class>:<name>_GEN_VARIABLE"
-- on the class that added it (FindAllOf skips templates, 14:43). So: take a live actor's component name, walk up its
-- classes, and look the template up on each. Adds the modifier to the first one found. Returns log lines.
function M.addTemplateDamageModifier(actor, path)
    local out = {}
    local comp = damageComponentOf(actor)
    if not valid(comp) then return { "no damage component on the live actor" } end
    local compName = safe(function() return comp:GetFName():ToString() end, "?")
    table.insert(out, "live component " .. (full(comp) or "?"))
    local cls = safe(function() return actor:GetClass() end, nil)
    while valid(cls) do
        local clsPath = (full(cls) or ""):match("%s(%S+)$") or "?"
        local tpl = StaticFindObject(clsPath .. ":" .. compName .. "_GEN_VARIABLE")
        table.insert(out, clsPath .. ": " .. (valid(tpl) and "template found" or "none"))
        if valid(tpl) then
            local list, err = M.addDamageModifier(tpl, path)
            table.insert(out, "  template now " .. (list and (#list .. " [" .. table.concat(list, ", ") .. "]") or err))
            return out
        end
        cls = safe(function() return cls:GetSuperStruct() end, nil)
    end
    return out
end

-- The friendly-fire guard (2026-12-23). Our DA_Necromancy_NoFriendlyFire (unreal/Scripts/make_modifiers.py) zeroes a
-- hit whose attacker also carries it. A modifier works only if the creature spawns with it (probe 01, 14:40 and 14:45),
-- so it goes on the class's damage-component template just while one of ours is summoned, then comes off again; wild
-- creatures of the same family spawning meanwhile would get it, which only stops their hits on each other.
M.FRIENDLY_FIRE_GUARD = "/Game/Mods/Necromancy/DamageModifiers/DA_Necromancy_NoFriendlyFire.DA_Necromancy_NoFriendlyFire"
local DAMAGE_TEMPLATE = "BP_AiDamageComponent_GEN_VARIABLE"   -- found on BP_AI_Biped_Base_C (probe 01, 14:45)
local templates = {}       -- class path -> template, or false when it has none
local function templateFor(classPath)
    if templates[classPath] ~= nil then return templates[classPath] or nil end
    local cls = loadObject(classPath)
    if not valid(cls) then return nil end           -- not cached: may load later
    while valid(cls) do
        local clsPath = (full(cls) or ""):match("%s(%S+)$") or "?"
        local tpl = StaticFindObject(clsPath .. ":" .. DAMAGE_TEMPLATE)
        if valid(tpl) then templates[classPath] = tpl; return tpl end
        cls = safe(function() return cls:GetSuperStruct() end, nil)
    end
    templates[classPath] = false
    return nil
end
local function guardModifier() return loadModAsset(M.FRIENDLY_FIRE_GUARD) end
-- Two Lua handles to one object aren't == (2026-12-23 14:58), so objects are compared by full name.
local function same(a, b) return full(a) ~= nil and full(a) == full(b) end
local function listHas(comp, obj)
    local found = false
    safe(function() comp.DamageModifiers:ForEach(function(_, e) if same(e:get(), obj) then found = true end end) end)
    return found
end
-- Puts the guard on the class's template. Returns a short status for the log.
function M.guardOn(classPath)
    local tpl, mod = templateFor(classPath), guardModifier()
    if not valid(mod) then return "guard asset not loadable" end
    if not tpl then return "no damage template found for the class" end
    if listHas(tpl, mod) then return "already on" end
    local ok, err = pcall(function() local l = tpl.DamageModifiers; l[l:GetArrayNum() + 1] = mod end)
    return ok and "on" or ("can't add: " .. tostring(err))
end
-- Takes it off again, keeping anything else the template lists.
function M.guardOff(classPath)
    local tpl, mod = templates[classPath], guardModifier()
    if not (tpl and valid(mod)) then return "nothing to take off" end
    local keep = {}
    safe(function() tpl.DamageModifiers:ForEach(function(_, e) if not same(e:get(), mod) then table.insert(keep, e:get()) end end) end)
    local ok, err = pcall(function()
        local l = tpl.DamageModifiers
        l:Empty()
        for i, m in ipairs(keep) do l[i] = m end
    end)
    if not ok then return "can't take off: " .. tostring(err) end
    return listHas(tpl, mod) and "STILL ON" or "off"
end
-- The guard on the player (SPEC 5 rule 1, 2026-12-23): hatchling splash hit Neal for 66 and 58 (selftest player,
-- 15:22). DominionPlayerCharacter [139] PlayerDamageComponent : DamageComponent (usmap), so it has DamageModifiers.
-- Our modifier only zeroes a hit whose attacker is a DominionAICharacter carrying it, so enemies still hurt the player
-- and the player's own hits are unchanged. Added to the live component (a creature's ignores a late add, 14:40) and to
-- the template, which the next spawn copies. UNPROBED. Returns a status for the log.
-- complexity: adds the guard to the live component and to a template found by trying two names up the class chain.
-- Risk: the guard is missing and splash hurts you. Only the "guardme" command calls it; no selftest runs it.
function M.guardPlayer()
    local mod, pawn = guardModifier(), M.playerPawn()
    if not valid(mod) then return "guard asset not loadable" end
    if not pawn then return "no player" end
    local parts = {}
    local live = safe(function() return pawn.PlayerDamageComponent end, nil)
    if valid(live) then
        if listHas(live, mod) then table.insert(parts, "live: already on")
        else
            local ok = pcall(function() local l = live.DamageModifiers; l[l:GetArrayNum() + 1] = mod end)
            table.insert(parts, "live: " .. (ok and listHas(live, mod) and "on" or "can't add"))
        end
    else table.insert(parts, "live: no PlayerDamageComponent") end
    -- The template: a native component is a default subobject on each class's default object; a Blueprint one is
    -- "<class>:<name>_GEN_VARIABLE". Try both up the class chain.
    local liveName = valid(live) and safe(function() return live:GetFName():ToString() end, nil) or "PlayerDamageComponent"
    local cls, found = safe(function() return pawn:GetClass() end, nil), nil
    while valid(cls) and not found do
        local clsPath = (full(cls) or ""):match("%s(%S+)$") or "?"
        local cdoPath = clsPath:gsub("%.([^.]+)$", ".Default__%1")
        for _, path in ipairs({ clsPath .. ":" .. liveName .. "_GEN_VARIABLE", cdoPath .. "." .. liveName }) do
            local tpl = StaticFindObject(path)
            if valid(tpl) and not found then found = tpl; table.insert(parts, "template " .. path:match("([^/]+)$")) end
        end
        cls = safe(function() return cls:GetSuperStruct() end, nil)
    end
    if found then
        if listHas(found, mod) then table.insert(parts, "already on")
        else
            local ok = pcall(function() local l = found.DamageModifiers; l[l:GetArrayNum() + 1] = mod end)
            table.insert(parts, ok and listHas(found, mod) and "on" or "can't add")
        end
    else table.insert(parts, "template: not found") end
    return table.concat(parts, "; ")
end
-- The guard on buildings (SPEC 5 rule 1): hatchlings' splash hit the starting bench twice for 58 (selftest building,
-- 15:41) and destroyed the rune altar (15:38). BaseBuildingActor [19] BaseBuildingDamageComponent; BuildingDamageComponent
-- : WorldActorDamageComponent : DamageComponent (usmap), so it has DamageModifiers. Hits from anything not carrying
-- the guard (enemies, raids, the player's tools) are unchanged. Each piece's live component and its class's template
-- get it, since a creature ignored a late add (14:40). Lightweight pieces (walls) aren't actors and aren't covered.
-- UNPROBED. Returns a summary for the log.
local function addTo(comp, mod)
    if not valid(comp) then return "none" end
    if listHas(comp, mod) then return "already" end
    local ok = pcall(function() local l = comp.DamageModifiers; l[l:GetArrayNum() + 1] = mod end)
    return ok and listHas(comp, mod) and "added" or "failed"
end
-- Not done (2026-12-27): guarding Default__BaseBuildingActor's BaseBuildingDamageComponent at the menu didn't reach the
-- world's pieces ("3 added, 0 already" on entering), and the game crashed twice after it (21:43:40, 21:48:44; none
-- before in dozens of runs). Editing a native class default's array is the suspect. Don't touch native class defaults.
local buildingClassesDone = {}
-- complexity: per building piece, adds the guard to its live component, then once per class to its template.
-- Risk: an unguarded piece takes our splash. selftest guardedbuilding calls it and building checks the damage.
function M.guardBuildings()
    local mod = guardModifier()
    if not valid(mod) then return "guard asset not loadable" end
    local counts = { added = 0, already = 0, failed = 0, none = 0 }
    local tplCounts = { added = 0, already = 0, failed = 0, none = 0 }
    local bornWith = {}
    for _, b in ipairs(safe(function() return FindAllOf("BaseBuildingActor") end, nil) or {}) do
        local comp = safe(function() return b.BaseBuildingDamageComponent end, nil)
        local r = addTo(comp, mod)
        counts[r] = counts[r] + 1
        if r == "already" then table.insert(bornWith, M.shortName(b)) end
        local cls = safe(function() return b:GetClass() end, nil)
        local clsPath = valid(cls) and ((full(cls) or ""):match("%s(%S+)$")) or nil
        if clsPath and not buildingClassesDone[clsPath] and valid(comp) then
            buildingClassesDone[clsPath] = true
            local name = safe(function() return comp:GetFName():ToString() end, "BaseBuildingDamageComponent")
            local c = cls
            local tpl = nil
            while valid(c) and not tpl do
                local p = (full(c) or ""):match("%s(%S+)$") or "?"
                for _, path in ipairs({ p .. ":" .. name .. "_GEN_VARIABLE", (p:gsub("%.([^.]+)$", ".Default__%1")) .. "." .. name }) do
                    local t = StaticFindObject(path)
                    if valid(t) and not tpl then tpl = t end
                end
                c = safe(function() return c:GetSuperStruct() end, nil)
            end
            local tr = addTo(tpl, mod)
            tplCounts[tr] = tplCounts[tr] + 1
        end
    end
    return string.format("pieces: %d added, %d already, %d failed, %d without a damage component; templates: %d added, %d already, %d failed, %d not found",
        counts.added, counts.already, counts.failed, counts.none, tplCounts.added, tplCounts.already, tplCounts.failed, tplCounts.none)
        .. "; already had it: " .. (#bornWith > 0 and table.concat(bornWith, ", ") or "none")
end

function M.playerGuarded()
    local mod, pawn = guardModifier(), M.playerPawn()
    local live = pawn and safe(function() return pawn.PlayerDamageComponent end, nil)
    return valid(mod) and valid(live) and listHas(live, mod)
end

-- Whether a live creature carries the guard.
function M.guarded(actor)
    local comp, mod = damageComponentOf(actor), guardModifier()
    return valid(comp) and valid(mod) and listHas(comp, mod)
end

-- Selftest (SPEC 5 rule 1, 2026-12-23): building pieces near you that have health. BaseBuildingActor [18]
-- HealthComponent (usmap). Pieces drawn as lightweight or instanced meshes aren't actors and aren't found. UNPROBED.
-- Also returns how many building actors exist at all and the nearest one, for the log when none is close.
function M.buildingsNear(radiusM)
    local out, here = {}, M.playerPosition()
    if not here then return out, "no player" end
    local all, nearest, nearestName, noHealth = safe(function() return FindAllOf("BaseBuildingActor") end, nil) or {}, nil, nil, 0
    for _, b in ipairs(all) do
        local at = safe(function() return location(b) end, nil)
        local metres = at and distanceM(at, here)
        if metres and (not nearest or metres < nearest) then nearest, nearestName = metres, M.shortName(b) end
        if metres and metres <= radiusM then
            local hc = safe(function() return b.HealthComponent end, nil)
            local health = valid(hc) and safe(function() return hc:GetAuthoritativeHealth() end, nil) or nil
            if type(health) == "number" then
                table.insert(out, { actor = b, key = full(b), name = M.shortName(b), health = health, metres = metres })
            else noHealth = noHealth + 1 end
        end
    end
    return out, string.format("%d building actor(s) in the world; nearest %s at %s m; %d close one(s) without readable health",
        #all, tostring(nearestName), nearest and string.format("%.1f", nearest) or "?", noHealth)
end
function M.buildingHealth(actor)
    return safe(function() return actor.HealthComponent:GetAuthoritativeHealth() end, nil)
end
function M.playerHealth()
    local pawn = M.playerPawn()
    return pawn and safe(function() return pawn.HealthComponent:GetAuthoritativeHealth() end, nil)
end

-- Removals since the last call, as { item = full path, count = n, mine = this player's inventory }.
function M.takeRemovals()
    local out = {}
    local pc = M.playerController()
    for _, r in ipairs(pendingRemovals) do
        local owner = safe(function() return r.comp:GetOuter() end, nil)
        local name = full(r.item) or ""
        table.insert(out, { item = name:match("%s(/.+)$") or name, count = tonumber(r.count) or 0,
            mine = pc ~= nil and valid(owner) and full(owner) == full(pc) })
    end
    pendingRemovals = {}
    return out
end

-- ------------------------------------------------------------------ test tools: items
-- DominionRuntimeBlueprintLibrary:TryGiveItemToPlayer(PlayerController, ItemData, Count) -> bool
-- (M0 runes helper, 2026-12-16). Paths from the game's asset list (make find-asset).
-- Test boss (M4): the Garou King. Path from the game files (all-assets, 2026-12-21); its Prayer soul is
-- /Game/Gameplay/AI/Ensouled/GarouKing/BP_AI_ThaneBeast_MiniBoss_Ensouled_Character, built on this class.
M.TEST_BOSS = { class = "/Game/Gameplay/AI/BeastFaction/ThaneBeast/MiniBossVariant/BP_AI_ThaneBeast_MiniBoss_Character.BP_AI_ThaneBeast_MiniBoss_Character_C" }
function M.powerLevelOf(actor) return safe(function() return actor.PowerLevel end, nil) end

M.TEST_ITEMS = {
    -- The dragon pieces of the game's own best gear preset, /Game/Gameplay/GearPresets/DT_GearPreset_Tier8.
    dragon = {
        "/ScornedWilderness/Gameplay/Character/Player/Equipment/Head/ITEM_Armour_T8_Head_DragonArmour.ITEM_Armour_T8_Head_DragonArmour",
        "/ScornedWilderness/Gameplay/Character/Player/Equipment/Body/ITEM_Armour_T8_Body_DragonArmour.ITEM_Armour_T8_Body_DragonArmour",
        "/ScornedWilderness/Gameplay/Character/Player/Equipment/Legs/ITEM_Armour_T8_Legs_DragonArmour.ITEM_Armour_T8_Legs_DragonArmour",
        "/ScornedWilderness/Gameplay/Character/Player/Equipment/Held/Scimitar/ITEM_Scimitar_Dragon.ITEM_Scimitar_Dragon",
        "/ScornedWilderness/Gameplay/Character/Player/Equipment/Held/Shield/ITEM_Shield_Dragon.ITEM_Shield_Dragon",
        "/ScornedWilderness/Gameplay/Character/Player/Equipment/Cape/ITEM_Cape_Dragonslayer.ITEM_Cape_Dragonslayer",
    },
    food = { "/Game/Gameplay/Items/Consumables/Food/Items/v3/ITEM_Consumable_RoastDinner.ITEM_Consumable_RoastDinner" },
    -- From the game's asset list (2026-12-23).
    water = { "/Game/Gameplay/Items/Consumables/Food/Items/v3/ITEM_Consumable_Water_Clean.ITEM_Consumable_Water_Clean" },
    -- Things that put a timer on screen, to trace for the minion countdown: a potion, a drink and a meal.
    buffs = {
        "/Game/Gameplay/Items/Consumables/Magic/ITEM_Consumable_Potion_Focused_T3_Attack.ITEM_Consumable_Potion_Focused_T3_Attack",
        "/Game/Gameplay/Items/Consumables/Food/Items/v3/ITEM_Consumable_Tea_Redberry.ITEM_Consumable_Tea_Redberry",
        "/Game/Gameplay/Items/Consumables/Food/Items/v3/ITEM_Consumable_RoastDinner.ITEM_Consumable_RoastDinner",
    },
    -- The staff and runes of the same Tier 8 preset.
    staff = { "/ScornedWilderness/Gameplay/Character/Player/Equipment/Held/Staff/ITEM_Staff_Ancestral.ITEM_Staff_Ancestral" },
    staffRunes = {
        "/Game/Gameplay/Items/Resources/Magic/ITEM_Rune_Fire.ITEM_Rune_Fire",
        "/Game/Gameplay/Items/Resources/Magic/ITEM_Rune_Air.ITEM_Rune_Air",
        "/Game/Gameplay/Items/Resources/Magic/ITEM_Rune_Earth.ITEM_Rune_Earth",
        "/Game/Gameplay/Items/Resources/Magic/ITEM_Rune_Water.ITEM_Rune_Water",
    },
    logs = { "/Game/Gameplay/Items/Resources/Wood/ITEM_Resources_Wood_Ash.ITEM_Resources_Wood_Ash" },
    -- What the Mystic Forge costs, beside ash logs (the game's cooked BUILDPIECE_CraftingStation_MysticForge: 6 bronze
    -- bars, 20 ash logs, 8 coarse thread, 1 vault core), for the Skillcape test (P29). Counts are in app.lua's "forge".
    forgeBronze = { "/Game/Gameplay/Items/Resources/Metal/ITEM_Resources_BronzeBar.ITEM_Resources_BronzeBar" },
    forgeThread = { "/Game/Gameplay/Items/Resources/Textiles/ITEM_Resources_Thread_Coarse.ITEM_Resources_Thread_Coarse" },
    forgeCore = { "/Game/Gameplay/Items/Resources/Magic/ITEM_Resources_VaultCore.ITEM_Resources_VaultCore" },
    -- What the Ossuary Altar costs (buildings/10-ossuary-altar.jsonc; paths from the game's asset list), P27.
    altarCost = {
        "/Game/Gameplay/Items/Resources/Mineral/ITEM_Resources_Stone.ITEM_Resources_Stone",
        "/Game/Gameplay/Items/Resources/Animal/ITEM_Resources_Bone_Undead.ITEM_Resources_Bone_Undead",
    },
    -- Prayer's ensouled remains, one family each (asset list and DT_EnemyLootDropTable, 2026-12-23), for the Dark Altar.
    ensouled = {
        "/Game/Gameplay/Items/Resources/Animal/ITEM_Resources_Ensouled_Bones_Goblin.ITEM_Resources_Ensouled_Bones_Goblin",
        "/Game/Gameplay/Items/Resources/Animal/ITEM_Resources_Ensouled_Bones_Garou.ITEM_Resources_Ensouled_Bones_Garou",
        "/Game/Gameplay/Items/Resources/Animal/ITEM_Resources_Ensouled_Bones_Thane.ITEM_Resources_Ensouled_Bones_Thane",
        "/Game/Gameplay/Items/Resources/Animal/ITEM_Resources_Ensouled_Bones_Skeleton.ITEM_Resources_Ensouled_Bones_Skeleton",
        "/Game/Gameplay/Items/Resources/Animal/ITEM_Resources_Ensouled_Bones_Zombie.ITEM_Resources_Ensouled_Bones_Zombie",
        "/Game/Gameplay/Items/Resources/Animal/ITEM_Resources_Ensouled_Bones_Zogre.ITEM_Resources_Ensouled_Bones_Zogre",
        "/Game/Gameplay/Items/Resources/Animal/ITEM_Resources_Ensouled_Bones_Dragon_Green.ITEM_Resources_Ensouled_Bones_Dragon_Green",
        "/Game/Gameplay/Items/Resources/Animal/ITEM_Resources_Ensouled_Bones_Dragon_Blue.ITEM_Resources_Ensouled_Bones_Dragon_Blue",
        "/Game/Gameplay/Items/Resources/Animal/ITEM_Resources_Ensouled_Bones_Dragon_Red.ITEM_Resources_Ensouled_Bones_Dragon_Red",
        "/Game/Gameplay/Items/Resources/Animal/ITEM_Resources_Ensouled_Ashes_Kalphite.ITEM_Resources_Ensouled_Ashes_Kalphite",
        "/Game/Gameplay/Items/Resources/Animal/ITEM_Resources_Ensouled_Ashes_Demon.ITEM_Resources_Ensouled_Ashes_Demon",
    },
    axe = { "/Game/Gameplay/Character/Player/Equipment/Held/Hatchet/ITEM_Logging_Axe_Stone.ITEM_Logging_Axe_Stone" },
    weapon = { "/ScornedWilderness/Gameplay/Character/Player/Equipment/Held/Scimitar/ITEM_Scimitar_Rune.ITEM_Scimitar_Rune" },
    runes = {
        "/Game/Gameplay/Items/Resources/Magic/ITEM_Rune_Air.ITEM_Rune_Air",
        "/Game/Gameplay/Items/Resources/Magic/ITEM_Rune_Earth.ITEM_Rune_Earth",
        "/Game/Gameplay/Items/Resources/Magic/ITEM_Rune_Fire.ITEM_Rune_Fire",
        "/Game/Gameplay/Items/Resources/Magic/ITEM_Rune_Nature.ITEM_Rune_Nature",
        "/Game/Gameplay/Items/Resources/Magic/ITEM_Rune_Law.ITEM_Rune_Law",
        "/Game/Gameplay/Items/Resources/Magic/ITEM_Rune_Astral.ITEM_Rune_Astral",
    },
}

-- Test tool: a building's own cost, read from its BuildingPieceData.Requirements
-- (Array<ResourceRequirement {Amount, ItemData}>, usmap). Returns { {path, amount}, ... } or nil, why.
M.TEST_BUILDINGS = {
    -- P14: storage a new character already has unlocked (Tester's save, 2026-12-20); the chests are not.
    crate = "/Game/Gameplay/BaseBuilding/Data/BuildingPieces/Furniture/Storage/BUILDPIECE_Interior_Crate.BUILDPIECE_Interior_Crate",
    altar = "/Game/Gameplay/BaseBuilding/Data/BuildingPieces/Structures/Crafting/BUILDPIECE_CraftingStation_Rune_Altar.BUILDPIECE_CraftingStation_Rune_Altar",
    -- The basic workbench, taken to be the CraftingTable station by its name (asset list). Unprobed.
    workbench = "/Game/Gameplay/BaseBuilding/Data/BuildingPieces/Structures/Crafting/BUILDPIECE_CraftingStation_Basic.BUILDPIECE_CraftingStation_Basic",
    -- Our cooked Ossuary Altar piece (P27); RuneSchema sets its Requirements from buildings/10-ossuary-altar.jsonc.
    ossuary = "/Game/Mods/Necromancy/Buildings/BUILDPIECE_Necromancy_OssuaryAltar.BUILDPIECE_Necromancy_OssuaryAltar",
}
function M.buildingCost(path)
    local piece = loadObject(path)
    if not valid(piece) then return nil, "not loadable: " .. path end
    local out = {}
    local ok = try("read Requirements", function()
        piece.Requirements:ForEach(function(_, elem)
            local r = elem:get()
            local name = full(r.ItemData) or ""
            table.insert(out, { path = name:match("%s(/.+)$") or name, amount = r.Amount })
        end)
        return true
    end)
    if ok ~= true then return nil, "could not read Requirements" end
    return out
end

-- ------------------------------------------------------------------ crafting (M3 P10)
-- RecipeData.SkillUsedToCraft / SkillXPAwardedOnCraft gave no XP for a workbench craft (run 4), so the
-- mod gives it. InventoryController:Client_OnCraftingResultHandler is the game telling the crafting
-- player the result (exe strings: listed with InventoryController's Client_ item-delay functions). In
-- single player it runs on our own controller, like the item-use events. Run 5 logged its parameters:
-- (Result: EnumProperty, Recipe: RecipeData, Count: Int). Our recipe's object is named
-- "RSRecipe_<key>_<hash>" (RuneSchema's load log).
local CRAFT_FN = "/Script/Dominion.InventoryController:Client_OnCraftingResultHandler"
local pendingCrafts = {}

local function describe(v)
    if type(v) ~= "userdata" then return tostring(v) end
    local name = safe(function() return v:GetFName():ToString() end, nil)
    if name then return name end
    return tostring(full(v) or "?")
end

function M.hookCrafts()
    local params = paramsOf(CRAFT_FN)
    if not params then fail("hook crafts", "not found: " .. CRAFT_FN); return false end
    local parts = {}
    for _, p in ipairs(params) do table.insert(parts, p.name .. ": " .. p.kind .. (p.class and ("<" .. p.class .. ">") or "")) end
    log("craft hook params: (" .. table.concat(parts, ", ") .. ")")
    local ok, err = host.hook(CRAFT_FN, function(self, result, recipe, count)
        table.insert(pendingCrafts, {
            result = tostring(safe(function() return result:get() end, "?")),
            recipe = describe(safe(function() return recipe:get() end, nil)),
            count = tonumber(safe(function() return count:get() end, 0)) or 0,
        })
    end)
    log("craft hook " .. CRAFT_FN .. ": " .. (ok and "registered" or ("failed: " .. tostring(err))))
    return ok
end

-- Crafts since the last call: { result = enum value as text, recipe = object name, count }.
function M.takeCrafts() local out = pendingCrafts; pendingCrafts = {}; return out end

-- Returns true, or nil plus a reason.
function M.giveItem(path, count)
    local pc = M.playerController()
    local lib = StaticFindObject("/Script/Dominion.Default__DominionRuntimeBlueprintLibrary")
    local item = loadObject(path)
    if not (pc and valid(lib)) then return nil, "no player or item library" end
    if not valid(item) then return nil, "item not loadable: " .. path end
    local ok = try("give item", function() return lib:TryGiveItemToPlayer(pc, item, count) end)
    if ok ~= true then return nil, "the game refused it (bag full?)" end
    return true, nil
end

-- ------------------------------------------------------------------ recipe gate (M5, 2026-12-28)
-- DominionPlayerController.ProgressComponent has UnlockRecipes(RecipeDatas), IsRecipeUnlocked(RecipeData) and
-- HasPickedUpItem(ItemData) (probes/08-recipe-unlocks.md, `recipes` 11:55). RuneSchema builds a recipe as
-- /Game/RuneSchema/<mod>/Recipes/RSRecipe_<key>_<hash>, so ours is found by name (the goblin's, seen in game:
-- RSRecipe_RECIPE_Necromancy_Soulbearer_Goblin_d643b4596726cb78).
local recipeObjects = {}
local function progress()
    local pc = FindFirstOf("DominionPlayerController")
    local prog = valid(pc) and safe(function() return pc.ProgressComponent end, nil) or nil
    return valid(prog) and prog or nil
end
function M.recipeObject(key)
    if valid(recipeObjects[key]) then return recipeObjects[key] end
    local want = "/RSRecipe_" .. key .. "_"
    for _, r in ipairs(FindAllOf("RecipeData") or {}) do
        if (full(r) or ""):find(want, 1, true) then recipeObjects[key] = r; return r end
    end
    return nil
end
-- Returns pickedUp, unlocked (booleans), or nil and why.
function M.recipeState(key, skullPath)
    local prog, recipe, skull = progress(), M.recipeObject(key), loadObject(skullPath)
    if not prog then return nil, "no ProgressComponent" end
    if not recipe then return nil, "recipe " .. key .. " not found" end
    if not valid(skull) then return nil, "skull not loadable: " .. skullPath end
    local picked = safe(function() return prog:HasPickedUpItem(skull) end, nil)
    local unlocked = safe(function() return prog:IsRecipeUnlocked(recipe) end, nil)
    if type(picked) ~= "boolean" or type(unlocked) ~= "boolean" then
        return nil, string.format("unreadable (picked up %s, unlocked %s)", tostring(picked), tostring(unlocked))
    end
    return picked, unlocked
end
-- Whether a recipe of ours is learned (the Skillcape's, which needs no skull). Returns a boolean, or nil and why.
-- The worn items' paths (P29 step 4), read as RuneSchema's skill loader reads them (source/raw/src/Loader/
-- DragonWildsSkillLoader.cpp, "Worn item paths"; helpers in include/SDK/Helper/EquipmentDelivery.h): the controller's
-- LoadoutComponent, InventoryComponent:GetItemSlots, then Item:BP_GetItemData per slot. Slot i is ELoadoutSlot i
-- (usmap: 3 = Cape). Returns { [slot] = path } or nil and why.
function M.wornItems()
    local pc = M.playerController()
    local loadout = pc and safe(function() return pc.LoadoutComponent end, nil)
    if not valid(loadout) then return nil, "no LoadoutComponent" end
    local slots = safe(function() return loadout:GetItemSlots() end, nil)
    if not slots then return nil, "GetItemSlots failed" end
    local out = {}
    local function read(i, item)    -- i counts from 1
        if type(item) == "userdata" and item.get then item = safe(function() return item:get() end, item) end
        if valid(item) then
            local name = full(safe(function() return item:BP_GetItemData() end, nil)) or ""
            out[i - 1] = name:match("%s(/.+)$") or name
        end
    end
    -- A UFunction's array return reaches Lua as a plain table here (P29 step 4, 2026-12-31: ForEach was nil on it).
    local ok, err = pcall(function()
        if type(slots) == "table" then for i, item in ipairs(slots) do read(i, item) end
        elseif slots.ForEach then slots:ForEach(read)
        else error("GetItemSlots returned a " .. type(slots)) end
    end)
    if not ok then return nil, "reading the slots failed: " .. tostring(err) end
    return out
end

-- How many of an item the player carries in the bag (refund checks, 2026-12-31): the controller's InventoryComponent
-- the same way as the loadout above (RuneSchema EquipmentDelivery::Capture reads it so), each slot's Item.Count
-- (as slotContents). Returns the count or nil and why.
function M.countItem(path)
    local pc = M.playerController()
    local bag = pc and safe(function() return pc.InventoryComponent end, nil)
    if not valid(bag) then return nil, "no InventoryComponent" end
    local slots = safe(function() return bag:GetItemSlots() end, nil)
    if type(slots) ~= "table" then return nil, "GetItemSlots gave " .. type(slots) end
    local n = 0
    for _, item in ipairs(slots) do
        if type(item) == "userdata" and item.get then item = safe(function() return item:get() end, item) end
        if valid(item) then
            local name = full(safe(function() return item:BP_GetItemData() end, nil)) or ""
            if (name:match("%s(/.+)$") or name) == path then n = n + (tonumber(safe(function() return item.Count end, 0)) or 0) end
        end
    end
    return n
end

function M.recipeUnlocked(key)
    local prog, recipe = progress(), M.recipeObject(key)
    if not prog then return nil, "no ProgressComponent" end
    if not recipe then return nil, "recipe " .. key .. " not found" end
    local unlocked = safe(function() return prog:IsRecipeUnlocked(recipe) end, nil)
    if type(unlocked) ~= "boolean" then return nil, "unreadable" end
    return unlocked
end
-- Grants the recipe the game's own way. Returns true once IsRecipeUnlocked says so, or nil and why.
function M.unlockRecipe(key)
    local prog, recipe = progress(), M.recipeObject(key)
    if not (prog and recipe) then return nil, "no ProgressComponent or recipe" end
    local ok, err = pcall(function() prog:UnlockRecipes({ recipe }) end)
    if not ok then return nil, "UnlockRecipes failed: " .. tostring(err) end
    if safe(function() return prog:IsRecipeUnlocked(recipe) end, false) ~= true then return nil, "called, but still not unlocked" end
    return true
end
-- Test tool: takes the recipe out of the learned set again (RuneSchema's own way in, reversed), on a throwaway character.
function M.forgetRecipe(key)
    local prog, recipe = progress(), M.recipeObject(key)
    if not (prog and recipe) then return nil, "no ProgressComponent or recipe" end
    local ok, err = pcall(function() prog.RecipesUnlocked:Remove(recipe) end)
    if not ok then return nil, tostring(err) end
    if safe(function() return prog:IsRecipeUnlocked(recipe) end, nil) ~= false then return nil, "still unlocked after Remove" end
    return true
end

-- ------------------------------------------------------------------ on-screen warnings (M3 P24, UNPROBED)
-- Client_DisplayTextNotification(NotificationTag: GameplayTag, Text: FText) on the player controller. With an
-- empty tag, as RuneSchema calls it, Neal saw nothing (run 1). These tags are from the game's own tag-to-text
-- table, /Game/UI/Notifications/FTN_Generic; the first is the "better axe needed" warning on a tree.
M.WARN_TAGS = {
    "UI.Notification.DamageModifier.WeakWeapon.Hatchet",
    "UI.Notification.Spell.Follower.OnCooldown",
    "UI.Notification.SpellPlacement.InvalidTarget.InsufficientPowerLevelToConfuse",
    "UI.Notification.Inventory.Full",
}
local NOTIFY = "/Script/Dominion.DominionPlayerController:Client_Display"

-- tag defaults to the first of WARN_TAGS.
function M.warn(text, tag)
    local pc = M.playerController()
    if not pc then return false end
    return try("warn", function()
        pc:Client_DisplayTextNotification({ TagName = FName(tag or M.WARN_TAGS[1]) }, FText(text))
        return true
    end) == true
end

-- Probe control: the game's own text for a tag, through its own fixed-text call.
function M.warnFixed(tag)
    local pc = M.playerController()
    return pc ~= nil and try("warn fixed", function()
        pc:Client_DisplayFixedTextNotification({ TagName = FName(tag) })
        return true
    end) == true
end

-- Probe: logs each notification sent through these functions, tag only; the text is never read. The tree
-- warning did not come through them (run 1), so the game must also have an internal route.
function M.watchNotifications()
    for _, name in ipairs({ "TextNotification", "FixedTextNotification", "FixedTextNotificationAnd2DSound" }) do
        local path = NOTIFY .. name
        if not valid(StaticFindObject(path)) then log("notification watch: not found: " .. path)
        else
            local ok, err = host.hook(path, function(self, tag)
                log("notification: " .. name .. " tag="
                    .. tostring(safe(function() return tag:get().TagName:ToString() end, "?")))
            end)
            log("notification watch " .. name .. ": " .. (ok and "registered" or ("failed: " .. tostring(err))))
        end
    end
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
