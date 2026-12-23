-- One row per monster. Data only. `id` is permanent: saves use it.
local rows = {
    {
        id = "goblin_warrior",
        name = "Goblin Warrior",
        class = "/Game/Gameplay/AI/GoblinFaction/MeleeGoblin/BP_AI_MeleeGoblin_Character.BP_AI_MeleeGoblin_Character_C",
        powerLevel = 2,
        role = "melee",
        enabled = true,
        -- M1: summoned through the game's follower data asset, re-pointed by assets/90-probe-goblin-follower.jsonc
        -- (probe P3d). The minion is the goblin's Ensouled version (2026-12-23); `class` stays the wild goblin, which
        -- drops, corpses and the test enemies go by.
        follower = "/UmbralSands/Gameplay/AI/Kalphite_Faction/Kalphite_Friend/DA_Kalphite_Friend.DA_Kalphite_Friend",
        -- M3: its items, cloned in assets/20-items.jsonc (path = /Game/RuneSchema/Necromancy/Items/<InternalName>).
        items = {
            ember = "/Game/RuneSchema/Necromancy/Items/necromancy_goblin_ember.necromancy_goblin_ember",
            skull = "/Game/RuneSchema/Necromancy/Items/necromancy_goblin_skull.necromancy_goblin_skull",
            soulbound = "/Game/RuneSchema/Necromancy/Items/necromancy_goblin_soulbound.necromancy_goblin_soulbound",
            recipe = "RECIPE_Necromancy_Soulbearer_Goblin",   -- key in recipes/10-soulbearer.jsonc
        },
        -- Other monsters that drop these items: class -> how much of the normal chances (Neal, 2026-12-20: every
        -- goblin drops the same, runts at half). Paths from the game's asset list. Drops only: Second Chance still
        -- needs this row's own class. The Ensouled goblin (Prayer) is left out.
        dropsFrom = {
            ["/Game/Gameplay/AI/GoblinFaction/RangedGoblin/BP_AI_RangedGoblin_Character.BP_AI_RangedGoblin_Character_C"] = 1,
            ["/Game/Gameplay/AI/GoblinFaction/ShieldGoblin/BP_AI_ShieldGoblin_Character.BP_AI_ShieldGoblin_Character_C"] = 1,
            ["/Game/Gameplay/AI/GoblinFaction/RangedGoblin/PoisonRangerVariant/BP_AI_RangedGoblin_Poison_Character.BP_AI_RangedGoblin_Poison_Character_C"] = 1,
            ["/Game/Gameplay/AI/GoblinFaction/RangedGoblin/SentryGoblin/BP_AI_SentryGoblin_Character.BP_AI_SentryGoblin_Character_C"] = 1,
            ["/Game/Gameplay/AI/GoblinFaction/MeleeGoblin/RuntGoblinVariant/BP_AI_RuntGoblin_Character.BP_AI_RuntGoblin_Character_C"] = 0.5,
            ["/ScornedWilderness/Gameplay/AI/Goblin/BP_AI_ScornedWilderness_MeleeGoblin_Character.BP_AI_ScornedWilderness_MeleeGoblin_Character_C"] = 1,
            ["/ScornedWilderness/Gameplay/AI/Goblin/BP_AI_ScornedWilderness_RangedGoblin_Character.BP_AI_ScornedWilderness_RangedGoblin_Character_C"] = 1,
            ["/ScornedWilderness/Gameplay/AI/Goblin/BP_AI_ScornedWilderness_ShieldGoblin_Character.BP_AI_ScornedWilderness_ShieldGoblin_Character_C"] = 1,
        },
    },
    -- Big minion test (2026-12-23), not playable: no items. Class paths from the game's asset list and spawn points.
    -- The summon uses the one follower data asset, so assets/90-probe-goblin-follower.jsonc must point at the
    -- same class for the test (one install each). It points at the goblin now. Neal: no Zogre minions; dragon
    -- hatchlings yes (SPEC 2).
    {
        id = "zogre", name = "Zogre", powerLevel = 5, role = "melee", enabled = false,
        class = "/FutureMajorVersion/Gameplay/AI/ZombieFaction/Zogre/BP_AI_Zogre_Character.BP_AI_Zogre_Character_C",
        follower = "/UmbralSands/Gameplay/AI/Kalphite_Faction/Kalphite_Friend/DA_Kalphite_Friend.DA_Kalphite_Friend",
    },
    {
        id = "dragon_green", name = "Green Dragon Hatchling", powerLevel = 5, role = "large", enabled = false,
        class = "/Game/Gameplay/AI/Ensouled/DragonGreen/BP_AI_DragonHatchlingGreen_Ensouled_Character.BP_AI_DragonHatchlingGreen_Ensouled_Character_C",
        follower = "/UmbralSands/Gameplay/AI/Kalphite_Faction/Kalphite_Friend/DA_Kalphite_Friend.DA_Kalphite_Friend",
    },
}

local M = { rows = rows }
local byId, byClass, drops = {}, {}, {}
for _, row in ipairs(rows) do
    byId[row.id] = row
    byClass[row.class] = row
    drops[row.class] = { row = row, factor = 1 }
    for class, factor in pairs(row.dropsFrom or {}) do drops[class] = { row = row, factor = factor } end
end

function M.byId(id) return byId[id] end
function M.byClass(class) return byClass[class] end

-- Whose items a monster of this class drops, and the share of the normal chances. nil if none.
function M.dropsFor(class)
    local d = drops[class]
    if d then return d.row, d.factor end
end

return M
