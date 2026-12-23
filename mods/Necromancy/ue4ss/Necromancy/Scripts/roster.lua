-- One row per monster, plus the drops they share (SPEC 4, crafting redesign 2026-12-23). Data only.
-- `id` is permanent: saves use it.
local ITEMS = "/Game/RuneSchema/Necromancy/Items/"
local function item(name) return ITEMS .. name .. "." .. name end

-- Soul wisps, one per region (rules.soulRegion: 1 Brynmoor, 2 Ghornfell, 3 Fellhollow, 4 Dowdun Reach,
-- 5 Umbral Sands). Cloned in assets/20-items.jsonc.
local wisps = {
    item("necromancy_wisp_brynmoor"), item("necromancy_wisp_ghornfell"), item("necromancy_wisp_fellhollow"),
    item("necromancy_wisp_dowdun"), item("necromancy_wisp_umbral"),
}

-- Families: one skull each, dropped by every member (class -> share of the normal chance; Neal, 2026-12-20:
-- every goblin drops the same, runts at half). alwaysSkull: an elite that drops its skull on every kill.
-- Paths from the game's asset list. The Ensouled goblin (the Dark Altar's) is left out.
local families = {
    goblin = {
        id = "goblin",
        skull = item("necromancy_goblin_skull"),
        members = {
            ["/Game/Gameplay/AI/GoblinFaction/MeleeGoblin/BP_AI_MeleeGoblin_Character.BP_AI_MeleeGoblin_Character_C"] = 1,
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
}

local rows = {
    {
        id = "goblin_warrior",
        name = "Goblin Warrior",
        class = "/Game/Gameplay/AI/GoblinFaction/MeleeGoblin/BP_AI_MeleeGoblin_Character.BP_AI_MeleeGoblin_Character_C",
        powerLevel = 2,
        role = "melee",
        enabled = true,
        family = "goblin",
        -- M1: summoned through the game's follower data asset, re-pointed by assets/90-probe-goblin-follower.jsonc
        -- (probe P3d). The minion is the goblin's Ensouled version (2026-12-23); `class` stays the wild goblin, which
        -- corpses and the test enemies go by.
        follower = "/UmbralSands/Gameplay/AI/Kalphite_Faction/Kalphite_Friend/DA_Kalphite_Friend.DA_Kalphite_Friend",
        -- Its soulbearer skull (assets/20-items.jsonc) and recipe (key in recipes/10-soulbearer.jsonc). The recipe
        -- takes its tier's wisps and its family's skull (rules.wispCost; a test checks the file agrees).
        items = {
            soulbearer = item("necromancy_goblin_soulbound"),
            recipe = "RECIPE_Necromancy_Soulbearer_Goblin",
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

local M = { rows = rows, wisps = wisps, families = families }
local byId, byClass, familyOf = {}, {}, {}
for _, row in ipairs(rows) do
    byId[row.id] = row
    byClass[row.class] = row
end
for _, family in pairs(families) do
    for class, factor in pairs(family.members) do familyOf[class] = { family = family, factor = factor } end
end

function M.byId(id) return byId[id] end
function M.byClass(class) return byClass[class] end

-- The family a monster of this class belongs to, and its share of the normal skull chance. nil if none.
function M.familyOf(class)
    local f = familyOf[class]
    if f then return f.family, f.factor end
end

return M
