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
    -- Not playable yet (no items): the green dragon hatchling, the Dark Altar's Ensouled class. Its own follower data
    -- asset, cooked from the stub Dominion module (unreal/Scripts/make_followers.py, 2026-12-23), so it can be out
    -- alongside goblins. Test: `big dragon_green`. Neal: no Zogre minions (SPEC 2), so the Zogre row is gone.
    {
        id = "dragon_green", name = "Green Dragon Hatchling", powerLevel = 5, role = "large", enabled = false,
        class = "/Game/Gameplay/AI/Ensouled/DragonGreen/BP_AI_DragonHatchlingGreen_Ensouled_Character.BP_AI_DragonHatchlingGreen_Ensouled_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_HatchlingGreen.DA_Necromancy_Follower_HatchlingGreen",
    },
    -- Night of the Living Dead's horde (Neal, 2026-12-27): the skeleton warrior, not summonable from a skull. Its own
    -- follower asset (make_followers.py). Test: `big skeleton_warrior`: does it rise by itself, does it act as a minion?
    -- Power level 3 is a guess (tune).
    {
        id = "skeleton_warrior", name = "Skeleton Warrior", powerLevel = 3, role = "melee", enabled = false,
        class = "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MeleeSkeleton/OneHandSwordVariant/BP_AI_SkeletalWarrior_Character.BP_AI_SkeletalWarrior_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_SkeletonWarrior.DA_Necromancy_Follower_SkeletonWarrior",
    },
    -- The rest of the horde's mix (Neal, 2026-12-27). Tests: big skeleton_marauder / skeleton_archer / skeleton_necromancer.
    {
        id = "skeleton_marauder", name = "Skeleton Marauder", powerLevel = 3, role = "melee", enabled = false,
        class = "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MeleeSkeleton/TwoHandSwordVariant/BP_AI_SkeletalMarauder_Character.BP_AI_SkeletalMarauder_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_SkeletonMarauder.DA_Necromancy_Follower_SkeletonMarauder",
    },
    {
        id = "skeleton_archer", name = "Skeleton Archer", powerLevel = 3, role = "ranged", enabled = false,
        class = "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/RangedSkeleton/BP_AI_SkeletalArcher_Character.BP_AI_SkeletalArcher_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_SkeletonArcher.DA_Necromancy_Follower_SkeletonArcher",
    },
    {
        -- NEVER in the horde (2026-12-27): it raises wild skeletons of its own (DAA_SkeletalNecromancer_RaiseSpawn), and one
        -- hit Neal, fought our marauder and killed Neal. Kept only as a test tool.
        id = "skeleton_necromancer", name = "Skeletal Necromancer", powerLevel = 3, role = "magic", enabled = false, neverHorde = true,
        class = "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MagicSkeleton/BP_AI_SkeletalNecromancer_Character.BP_AI_SkeletalNecromancer_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_SkeletonNecromancer.DA_Necromancy_Follower_SkeletonNecromancer",
    },
    -- Probe only: the warrior's follower asset at power level 6 (big skeleton_p6). Same class as skeleton_warrior, so a
    -- death is named after skeleton_warrior.
    {
        id = "skeleton_p6", name = "Skeleton Warrior (power 6)", powerLevel = 3, role = "melee", enabled = false,
        class = "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MeleeSkeleton/OneHandSwordVariant/BP_AI_SkeletalWarrior_Character.BP_AI_SkeletalWarrior_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_SkeletonWarrior_P6.DA_Necromancy_Follower_SkeletonWarrior_P6",
    },
}

local M = { rows = rows, wisps = wisps, families = families }
local byId, byClass, familyOf = {}, {}, {}
for _, row in ipairs(rows) do
    byId[row.id] = row
    if not byClass[row.class] then byClass[row.class] = row end   -- the first row wins (skeleton_p6 shares a class)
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
