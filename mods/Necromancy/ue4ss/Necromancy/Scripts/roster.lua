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
    -- M5 (2026-12-28): one family per kind of creature, wild classes only (asset list). Runts drop at half.
    rat = {
        id = "rat",
        skull = item("necromancy_rat_skull"),
        members = {
            ["/Game/Gameplay/AI/GiantRat/BP_AI_GiantRat_Character.BP_AI_GiantRat_Character_C"] = 1,
            ["/Game/Gameplay/AI/GiantRat/FungalRatVariant/BP_AI_FungalRat_Character.BP_AI_FungalRat_Character_C"] = 1,
            ["/FutureMajorVersion/Gameplay/AI/GiantRat/ZombieVariant/BP_AI_GiantRatZombie_Character.BP_AI_GiantRatZombie_Character_C"] = 1,
            ["/FutureMajorVersion/Gameplay/AI/GiantRat/WitheredVariant/BP_AI_GiantRatWithered_Character.BP_AI_GiantRatWithered_Character_C"] = 1,
        },
    },
    wolf = {
        id = "wolf",
        skull = item("necromancy_wolf_skull"),
        members = {
            ["/Game/Gameplay/AI/Wolf/BP_AI_Wolf_Character.BP_AI_Wolf_Character_C"] = 1,
            ["/Game/Gameplay/AI/Wolf/WolfEliteVariant/BP_AI_WolfElite_Character.BP_AI_WolfElite_Character_C"] = 1,
            ["/FutureMajorVersion/Gameplay/AI/Wolf/DragonWolf/BP_AI_DragonWolf_Character.BP_AI_DragonWolf_Character_C"] = 1,
        },
    },
    garou = {
        id = "garou",
        skull = item("necromancy_garou_skull"),
        members = {
            ["/Game/Gameplay/AI/BeastFaction/MediumBeast/BP_AI_MediumBeast_Character.BP_AI_MediumBeast_Character_C"] = 1,
            ["/Game/Gameplay/AI/BeastFaction/MediumBeast/RuntVariant/BP_AI_MediumBeast_Runt_Character.BP_AI_MediumBeast_Runt_Character_C"] = 0.5,
            ["/Game/Gameplay/AI/BeastFaction/RangedBeast/BP_AI_RangedBeast_Character.BP_AI_RangedBeast_Character_C"] = 1,
            ["/Game/Gameplay/AI/BeastFaction/MagicBeast/BP_AI_MagicBeast_Character.BP_AI_MagicBeast_Character_C"] = 1,
            -- the thane (2026-12-31): the normal Garou skull chance; it is harder to get by its recipe's wisps instead
            ["/Game/Gameplay/AI/BeastFaction/ThaneBeast/BP_AI_ThaneBeast_Character.BP_AI_ThaneBeast_Character_C"] = 1,
        },
    },
    terrorbird = {
        id = "terrorbird",
        skull = item("necromancy_terrorbird_skull"),
        members = {
            ["/Game/Gameplay/AI/Terrorbird/BP_AI_Terrorbird_Character.BP_AI_Terrorbird_Character_C"] = 1,
        },
    },
    zombie = {
        id = "zombie",
        skull = item("necromancy_zombie_skull"),
        members = {
            ["/FutureMajorVersion/Gameplay/AI/ZombieFaction/Zombie/BP_AI_Zombie_Character.BP_AI_Zombie_Character_C"] = 1,
            ["/FutureMajorVersion/Gameplay/AI/ZombieFaction/RotswornZombie/BP_AI_RotswornZombie_Character.BP_AI_RotswornZombie_Character_C"] = 1,
            ["/FutureMajorVersion/Gameplay/AI/Cow/ZombieVariant/BP_AI_CowZombie_Character.BP_AI_CowZombie_Character_C"] = 1,
        },
    },
    skeleton = {
        id = "skeleton",
        skull = item("necromancy_skeleton_skull"),
        members = {
            ["/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MeleeSkeleton/OneHandSwordVariant/WitheredVariant/"
                .. "BP_AI_RotswornWarrior_Character.BP_AI_RotswornWarrior_Character_C"] = 1,
            ["/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MeleeSkeleton/TwoHandSwordVariant/WitheredVariant/"
                .. "BP_AI_RotswornMarauder_Character.BP_AI_RotswornMarauder_Character_C"] = 1,
            ["/FutureMajorVersion/Gameplay/AI/SkeletonFaction/ShieldSkeleton/BP_AI_SkeletalHoplite_Character.BP_AI_SkeletalHoplite_Character_C"] = 1,
            ["/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MeleeSkeleton/OneHandSwordVariant/FireVariant/"
                .. "BP_AI_SkeletonMeleeFire_Character.BP_AI_SkeletonMeleeFire_Character_C"] = 1,
            ["/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MeleeSkeleton/OneHandSwordVariant/ShockVariant/"
                .. "BP_AI_SkeletonMeleeShock_Character.BP_AI_SkeletonMeleeShock_Character_C"] = 1,
            ["/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MeleeSkeleton/OneHandSwordVariant/"
                .. "BP_AI_SkeletalWarrior_Character.BP_AI_SkeletalWarrior_Character_C"] = 1,
            ["/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MeleeSkeleton/TwoHandSwordVariant/"
                .. "BP_AI_SkeletalMarauder_Character.BP_AI_SkeletalMarauder_Character_C"] = 1,
            ["/FutureMajorVersion/Gameplay/AI/SkeletonFaction/RangedSkeleton/BP_AI_SkeletalArcher_Character.BP_AI_SkeletalArcher_Character_C"] = 1,
        },
    },
    kalphite = {
        id = "kalphite",
        skull = item("necromancy_kalphite_skull"),
        members = {
            ["/UmbralSands/Gameplay/AI/Kalphite_Faction/Kalphite_Worker/BP_AI_KalphiteWorker_Character.BP_AI_KalphiteWorker_Character_C"] = 1,
            ["/UmbralSands/Gameplay/AI/Kalphite_Faction/Kalphite_Soldier/BP_AI_KalphiteSoldier_Character.BP_AI_KalphiteSoldier_Character_C"] = 1,
            ["/UmbralSands/Gameplay/AI/Kalphite_Faction/Kalphite_Guardian/BP_AI_KalphiteGuardian_Character.BP_AI_KalphiteGuardian_Character_C"] = 1,
        },
    },
    kothaar = {
        id = "kothaar",
        skull = item("necromancy_kothaar_skull"),
        members = {
            ["/UmbralSands/Gameplay/AI/KotHaar/KotHaar_Hur/BP_AI_KotHaar_Hur_Character.BP_AI_KotHaar_Hur_Character_C"] = 1,
            ["/UmbralSands/Gameplay/AI/KotHaar/KotHaar_Ket/BP_AI_KotHaar_Ket_Character.BP_AI_KotHaar_Ket_Character_C"] = 1,
            ["/UmbralSands/Gameplay/AI/KotHaar/KotHaar_Xil/BP_AI_KotHaar_Xil_Character.BP_AI_KotHaar_Xil_Character_C"] = 1,
            ["/UmbralSands/Gameplay/AI/KotHaar/KotHaar_Xil_Ranged/BP_AI_KotHaar_Xil_Ranged_Character.BP_AI_KotHaar_Xil_Ranged_Character_C"] = 1,
        },
    },
    dragon = {
        id = "dragon",
        skull = item("necromancy_dragon_skull"),
        alwaysSkull = true,   -- Neal, 2027-01-01: "dragons always drop for now"
        members = {
            ["/ScornedWilderness/Gameplay/AI/DragonHatchlings/GreenDragonHatchling/"
                .. "BP_AI_DragonHatchlingGreen_Character.BP_AI_DragonHatchlingGreen_Character_C"] = 1,
            ["/ScornedWilderness/Gameplay/AI/DragonHatchlings/BlueDragonHatchling/"
                .. "BP_AI_DragonHatchlingBlue_Character.BP_AI_DragonHatchlingBlue_Character_C"] = 1,
            ["/ScornedWilderness/Gameplay/AI/DragonHatchlings/RedDragonHatchling/BP_AI_DragonHatchlingRed_Character.BP_AI_DragonHatchlingRed_Character_C"] = 1,
            ["/ScornedWilderness/Gameplay/AI/DragonHatchlings/BlackDragonHatchling/"
                .. "BP_AI_DragonHatchlingBlack_Character.BP_AI_DragonHatchlingBlack_Character_C"] = 1,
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
        -- Our own follower asset since M6 (2027-01-01; before, the game's Pharaoh's Sceptre asset, re-pointed). The
        -- minion is the goblin's Ensouled version (2026-12-23); `class` stays the wild goblin, which corpses and the
        -- test enemies go by.
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_Goblin.DA_Necromancy_Follower_Goblin",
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
        id = "dragon_green", name = "Green Dragon Hatchling", powerLevel = 5, role = "large", enabled = true,
        family = "dragon",
        items = { soulbearer = item("necromancy_dragon_green_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_DragonGreen" },
        class = "/ScornedWilderness/Gameplay/AI/DragonHatchlings/GreenDragonHatchling/"
            .. "BP_AI_DragonHatchlingGreen_Character.BP_AI_DragonHatchlingGreen_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_HatchlingGreen.DA_Necromancy_Follower_HatchlingGreen",
    },
    -- Night of the Living Dead's horde (Neal, 2026-12-27): the skeleton warrior, not summonable from a skull. Its own
    -- follower asset (make_followers.py). Test: `big skeleton_warrior`: does it rise by itself, does it act as a minion?
    -- Power level 6 (Neal, 2026-12-27: "a lvl 99 skill earned wiping out anything"); the probe showed it sets health and
    -- damage (260 and 70 at 3, 560 and 108 at 6). The follower asset holds the same number.
    {
        id = "skeleton_warrior", name = "Skeleton Warrior", powerLevel = 6, role = "melee", enabled = false,
        class = "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MeleeSkeleton/OneHandSwordVariant/"
            .. "BP_AI_SkeletalWarrior_Character.BP_AI_SkeletalWarrior_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_SkeletonWarrior.DA_Necromancy_Follower_SkeletonWarrior",
    },
    -- The rest of the horde's mix (Neal, 2026-12-27). Tests: big skeleton_marauder / skeleton_archer / skeleton_necromancer.
    {
        id = "skeleton_marauder", name = "Skeleton Marauder", powerLevel = 6, role = "melee", enabled = false,
        class = "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MeleeSkeleton/TwoHandSwordVariant/"
            .. "BP_AI_SkeletalMarauder_Character.BP_AI_SkeletalMarauder_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_SkeletonMarauder.DA_Necromancy_Follower_SkeletonMarauder",
    },
    {
        id = "skeleton_archer", name = "Skeleton Archer", powerLevel = 6, role = "ranged", enabled = false,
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
    -- The Garou thane, Ghornfell's elite (Neal 2026-12-31, after `selftest roster garou_thane` passed 10 of 10: "people
    -- can use as minion but it should be harder to get for that region"). The Garou skull, but more wisps (elite).
    -- Power 4 from its spawn rows (1 Rare, 4 Legendary); the world class (the only Ensouled thane is the King, a boss).
    {
        id = "garou_thane", name = "Garou Thane", powerLevel = 4, role = "melee", enabled = true, candidate = true,
        family = "garou", elite = true,
        items = { soulbearer = item("necromancy_garou_thane_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_GarouThane" },
        class = "/Game/Gameplay/AI/BeastFaction/ThaneBeast/BP_AI_ThaneBeast_Character.BP_AI_ThaneBeast_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_GarouThane.DA_Necromancy_Follower_GarouThane",
    },
    -- M5 roster batch (2026-12-28): candidates for `selftest roster`, off until they pass and get items. The wild class is
    -- what corpses and drops go by; the follower may be the Ensouled version. Power levels: the most common in the
    -- game's spawn tables (hatchlings: tune). Names are the game's own where selftest roster logged them (2026-12-28). Raven and vulture
    -- dropped (Neal, 2026-12-28: "they don't work well": no hits, died in 10 s), and the shock skeleton mage
    -- (its body doesn't draw: status said 4 m away, screenshots showed only sparkles).
    -- Abyssal demon and Tok-Xil dropped (Neal, 2026-12-28): the boss health bar across the screen. The hatchlings carry it
    -- too and are kept.
    {
        id = "goblin_archer", name = "Goblin Archer", powerLevel = 2, role = "ranged", enabled = true, candidate = true,
        family = "goblin",
        items = { soulbearer = item("necromancy_goblin_archer_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_GoblinArcher" },
        class = "/Game/Gameplay/AI/GoblinFaction/RangedGoblin/BP_AI_RangedGoblin_Character.BP_AI_RangedGoblin_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_GoblinArcher.DA_Necromancy_Follower_GoblinArcher",
    },
    {
        id = "goblin_shield", name = "Shield Goblin", powerLevel = 2, role = "melee", enabled = true, candidate = true,
        family = "goblin",
        items = { soulbearer = item("necromancy_goblin_shield_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_GoblinShield" },
        class = "/Game/Gameplay/AI/GoblinFaction/ShieldGoblin/BP_AI_ShieldGoblin_Character.BP_AI_ShieldGoblin_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_GoblinShield.DA_Necromancy_Follower_GoblinShield",
    },
    {
        id = "goblin_runt", name = "Goblin Runt", powerLevel = 1, role = "melee", enabled = true, candidate = true,
        family = "goblin",
        items = { soulbearer = item("necromancy_goblin_runt_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_GoblinRunt" },
        class = "/Game/Gameplay/AI/GoblinFaction/MeleeGoblin/RuntGoblinVariant/BP_AI_RuntGoblin_Character.BP_AI_RuntGoblin_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_GoblinRunt.DA_Necromancy_Follower_GoblinRunt",
    },
    {
        id = "giant_rat", name = "Giant Rat", powerLevel = 2, role = "beast", enabled = true, candidate = true,
        family = "rat",
        items = { soulbearer = item("necromancy_giant_rat_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_GiantRat" },
        class = "/Game/Gameplay/AI/GiantRat/BP_AI_GiantRat_Character.BP_AI_GiantRat_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_GiantRat.DA_Necromancy_Follower_GiantRat",
    },
    {
        id = "wolf", name = "Wolf", powerLevel = 1, role = "beast", enabled = true, candidate = true,
        family = "wolf",
        items = { soulbearer = item("necromancy_wolf_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_Wolf" },
        class = "/Game/Gameplay/AI/Wolf/BP_AI_Wolf_Character.BP_AI_Wolf_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_Wolf.DA_Necromancy_Follower_Wolf",
    },
    {
        id = "dire_wolf", name = "Dire Wolf", powerLevel = 4, role = "beast", enabled = true, candidate = true,
        family = "wolf",
        items = { soulbearer = item("necromancy_dire_wolf_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_DireWolf" },
        class = "/Game/Gameplay/AI/Wolf/WolfEliteVariant/BP_AI_WolfElite_Character.BP_AI_WolfElite_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_WolfElite.DA_Necromancy_Follower_WolfElite",
    },
    {
        id = "garou_berserker", name = "Garou Berserker", powerLevel = 3, role = "melee", enabled = true, candidate = true,
        family = "garou",
        items = { soulbearer = item("necromancy_garou_berserker_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_GarouBerserker" },
        class = "/Game/Gameplay/AI/BeastFaction/MediumBeast/BP_AI_MediumBeast_Character.BP_AI_MediumBeast_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_GarouBerserker.DA_Necromancy_Follower_GarouBerserker",
    },
    {
        id = "garou_runt", name = "Garou Runt", powerLevel = 3, role = "melee", enabled = true, candidate = true,
        family = "garou",
        items = { soulbearer = item("necromancy_garou_runt_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_GarouRunt" },
        class = "/Game/Gameplay/AI/BeastFaction/MediumBeast/RuntVariant/BP_AI_MediumBeast_Runt_Character.BP_AI_MediumBeast_Runt_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_GarouRunt.DA_Necromancy_Follower_GarouRunt",
    },
    {
        id = "garou_ranger", name = "Garou Ranger", powerLevel = 3, role = "ranged", enabled = true, candidate = true,
        family = "garou",
        items = { soulbearer = item("necromancy_garou_ranger_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_GarouRanger" },
        class = "/Game/Gameplay/AI/BeastFaction/RangedBeast/BP_AI_RangedBeast_Character.BP_AI_RangedBeast_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_GarouRanger.DA_Necromancy_Follower_GarouRanger",
    },
    {
        id = "garou_druid", name = "Garou Druid", powerLevel = 3, role = "magic", enabled = true, candidate = true,
        family = "garou",
        items = { soulbearer = item("necromancy_garou_druid_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_GarouDruid" },
        class = "/Game/Gameplay/AI/BeastFaction/MagicBeast/BP_AI_MagicBeast_Character.BP_AI_MagicBeast_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_GarouShaman.DA_Necromancy_Follower_GarouShaman",
    },
    {
        id = "fungal_rat", name = "Fungal Rat", powerLevel = 3, role = "beast", enabled = true, candidate = true,
        family = "rat",
        items = { soulbearer = item("necromancy_fungal_rat_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_FungalRat" },
        class = "/Game/Gameplay/AI/GiantRat/FungalRatVariant/BP_AI_FungalRat_Character.BP_AI_FungalRat_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_FungalRat.DA_Necromancy_Follower_FungalRat",
    },
    {
        id = "terrorbird", name = "Terrorbird", powerLevel = 3, role = "beast", enabled = true, candidate = true,
        family = "terrorbird",
        items = { soulbearer = item("necromancy_terrorbird_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_Terrorbird" },
        class = "/Game/Gameplay/AI/Terrorbird/BP_AI_Terrorbird_Character.BP_AI_Terrorbird_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_Terrorbird.DA_Necromancy_Follower_Terrorbird",
    },
    {
        id = "zombie", name = "Zombie", powerLevel = 5, role = "melee", enabled = true, candidate = true,
        family = "zombie",
        items = { soulbearer = item("necromancy_zombie_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_Zombie" },
        class = "/FutureMajorVersion/Gameplay/AI/ZombieFaction/Zombie/BP_AI_Zombie_Character.BP_AI_Zombie_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_Zombie.DA_Necromancy_Follower_Zombie",
    },
    {
        id = "zombie_rat", name = "Zombie Rat", powerLevel = 5, role = "beast", enabled = true, candidate = true,
        family = "rat",
        items = { soulbearer = item("necromancy_zombie_rat_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_ZombieRat" },
        class = "/FutureMajorVersion/Gameplay/AI/GiantRat/ZombieVariant/BP_AI_GiantRatZombie_Character.BP_AI_GiantRatZombie_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_ZombieRat.DA_Necromancy_Follower_ZombieRat",
    },
    {
        id = "rotridden_rat", name = "Rotridden Rat", powerLevel = 5, role = "beast", enabled = true, candidate = true,
        family = "rat",
        items = { soulbearer = item("necromancy_rotridden_rat_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_RotriddenRat" },
        class = "/FutureMajorVersion/Gameplay/AI/GiantRat/WitheredVariant/BP_AI_GiantRatWithered_Character.BP_AI_GiantRatWithered_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_WitheredRat.DA_Necromancy_Follower_WitheredRat",
    },
    {
        id = "rotsworn_warrior", name = "Rotsworn Warrior", powerLevel = 5, role = "melee", enabled = true, candidate = true,
        family = "skeleton",
        items = { soulbearer = item("necromancy_rotsworn_warrior_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_RotswornWarrior" },
        class = "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MeleeSkeleton/OneHandSwordVariant/WitheredVariant/"
            .. "BP_AI_RotswornWarrior_Character.BP_AI_RotswornWarrior_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_RotswornWarrior.DA_Necromancy_Follower_RotswornWarrior",
    },
    {
        id = "rotsworn_marauder", name = "Rotsworn Marauder", powerLevel = 5, role = "melee", enabled = true, candidate = true,
        family = "skeleton",
        items = { soulbearer = item("necromancy_rotsworn_marauder_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_RotswornMarauder" },
        class = "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MeleeSkeleton/TwoHandSwordVariant/WitheredVariant/"
            .. "BP_AI_RotswornMarauder_Character.BP_AI_RotswornMarauder_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_RotswornMarauder.DA_Necromancy_Follower_RotswornMarauder",
    },
    {
        id = "rotsworn_zombie", name = "Rotsworn Zombie", powerLevel = 5, role = "melee", enabled = true, candidate = true,
        family = "zombie",
        items = { soulbearer = item("necromancy_rotsworn_zombie_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_RotswornZombie" },
        class = "/FutureMajorVersion/Gameplay/AI/ZombieFaction/RotswornZombie/BP_AI_RotswornZombie_Character.BP_AI_RotswornZombie_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_RotswornZombie.DA_Necromancy_Follower_RotswornZombie",
    },
    {
        id = "skeleton_hoplite", name = "Skeletal Hoplite", powerLevel = 5, role = "melee", enabled = true, candidate = true,
        family = "skeleton",
        items = { soulbearer = item("necromancy_skeleton_hoplite_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_SkeletonHoplite" },
        class = "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/ShieldSkeleton/BP_AI_SkeletalHoplite_Character.BP_AI_SkeletalHoplite_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_SkeletonHoplite.DA_Necromancy_Follower_SkeletonHoplite",
    },
    {
        id = "skeleton_fire", name = "Fire Skeleton Warrior", powerLevel = 5, role = "melee", enabled = true, candidate = true,
        family = "skeleton",
        items = { soulbearer = item("necromancy_skeleton_fire_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_SkeletonFire" },
        class = "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MeleeSkeleton/OneHandSwordVariant/FireVariant/"
            .. "BP_AI_SkeletonMeleeFire_Character.BP_AI_SkeletonMeleeFire_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_SkeletonFire.DA_Necromancy_Follower_SkeletonFire",
    },
    {
        id = "skeleton_shock", name = "Shock Skeleton Warrior", powerLevel = 5, role = "melee", enabled = true, candidate = true,
        family = "skeleton",
        items = { soulbearer = item("necromancy_skeleton_shock_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_SkeletonShock" },
        class = "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MeleeSkeleton/OneHandSwordVariant/ShockVariant/"
            .. "BP_AI_SkeletonMeleeShock_Character.BP_AI_SkeletonMeleeShock_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_SkeletonShock.DA_Necromancy_Follower_SkeletonShock",
    },
    {
        id = "dragon_wolf", name = "Dragon Wolf", powerLevel = 5, role = "beast", enabled = true, candidate = true,
        family = "wolf",
        items = { soulbearer = item("necromancy_dragon_wolf_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_DragonWolf" },
        class = "/FutureMajorVersion/Gameplay/AI/Wolf/DragonWolf/BP_AI_DragonWolf_Character.BP_AI_DragonWolf_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_DragonWolf.DA_Necromancy_Follower_DragonWolf",
    },
    {
        id = "zombie_cow", name = "Zombie Cow", powerLevel = 5, role = "beast", enabled = true, candidate = true,
        family = "zombie",
        items = { soulbearer = item("necromancy_zombie_cow_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_ZombieCow" },
        class = "/FutureMajorVersion/Gameplay/AI/Cow/ZombieVariant/BP_AI_CowZombie_Character.BP_AI_CowZombie_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_ZombieCow.DA_Necromancy_Follower_ZombieCow",
    },
    {
        id = "kalphite_worker", name = "Kalphite Worker", powerLevel = 7, role = "melee", enabled = true, candidate = true,
        family = "kalphite",
        items = { soulbearer = item("necromancy_kalphite_worker_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_KalphiteWorker" },
        class = "/UmbralSands/Gameplay/AI/Kalphite_Faction/Kalphite_Worker/BP_AI_KalphiteWorker_Character.BP_AI_KalphiteWorker_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_KalphiteWorker.DA_Necromancy_Follower_KalphiteWorker",
    },
    {
        id = "kalphite_soldier", name = "Kalphite Soldier", powerLevel = 7, role = "melee", enabled = true, candidate = true,
        family = "kalphite",
        items = { soulbearer = item("necromancy_kalphite_soldier_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_KalphiteSoldier" },
        class = "/UmbralSands/Gameplay/AI/Kalphite_Faction/Kalphite_Soldier/BP_AI_KalphiteSoldier_Character.BP_AI_KalphiteSoldier_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_KalphiteSoldier.DA_Necromancy_Follower_KalphiteSoldier",
    },
    {
        id = "kalphite_guardian", name = "Kalphite Guardian", powerLevel = 7, role = "large", enabled = true, candidate = true,
        family = "kalphite",
        items = { soulbearer = item("necromancy_kalphite_guardian_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_KalphiteGuardian" },
        class = "/UmbralSands/Gameplay/AI/Kalphite_Faction/Kalphite_Guardian/BP_AI_KalphiteGuardian_Character.BP_AI_KalphiteGuardian_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_KalphiteGuardian.DA_Necromancy_Follower_KalphiteGuardian",
    },
    {
        id = "kothaar_hur", name = "KotHaar-Hur", powerLevel = 7, role = "melee", enabled = true, candidate = true,
        family = "kothaar",
        items = { soulbearer = item("necromancy_kothaar_hur_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_KothaarHur" },
        class = "/UmbralSands/Gameplay/AI/KotHaar/KotHaar_Hur/BP_AI_KotHaar_Hur_Character.BP_AI_KotHaar_Hur_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_KotHaarHur.DA_Necromancy_Follower_KotHaarHur",
    },
    {
        id = "kothaar_ket", name = "KotHaar-Ket", powerLevel = 7, role = "melee", enabled = true, candidate = true,
        family = "kothaar",
        items = { soulbearer = item("necromancy_kothaar_ket_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_KothaarKet" },
        class = "/UmbralSands/Gameplay/AI/KotHaar/KotHaar_Ket/BP_AI_KotHaar_Ket_Character.BP_AI_KotHaar_Ket_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_KotHaarKet.DA_Necromancy_Follower_KotHaarKet",
    },
    {
        id = "kothaar_xil", name = "KotHaar-Kal", powerLevel = 7, role = "melee", enabled = true, candidate = true,
        family = "kothaar",
        items = { soulbearer = item("necromancy_kothaar_xil_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_KothaarXil" },
        class = "/UmbralSands/Gameplay/AI/KotHaar/KotHaar_Xil/BP_AI_KotHaar_Xil_Character.BP_AI_KotHaar_Xil_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_KotHaarXil.DA_Necromancy_Follower_KotHaarXil",
    },
    {
        id = "kothaar_xil_ranged", name = "KotHaar-Xil", powerLevel = 7, role = "ranged", enabled = true, candidate = true,
        family = "kothaar",
        items = { soulbearer = item("necromancy_kothaar_xil_ranged_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_KothaarXilRanged" },
        class = "/UmbralSands/Gameplay/AI/KotHaar/KotHaar_Xil_Ranged/BP_AI_KotHaar_Xil_Ranged_Character.BP_AI_KotHaar_Xil_Ranged_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_KotHaarXilRanged.DA_Necromancy_Follower_KotHaarXilRanged",
    },
    {
        id = "dragon_blue", name = "Blue Dragon Hatchling", powerLevel = 5, role = "large", enabled = true, candidate = true,
        family = "dragon",
        items = { soulbearer = item("necromancy_dragon_blue_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_DragonBlue" },
        class = "/ScornedWilderness/Gameplay/AI/DragonHatchlings/BlueDragonHatchling/BP_AI_DragonHatchlingBlue_Character.BP_AI_DragonHatchlingBlue_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_HatchlingBlue.DA_Necromancy_Follower_HatchlingBlue",
    },
    {
        id = "dragon_red", name = "Red Dragon Hatchling", powerLevel = 7, role = "large", enabled = true, candidate = true,
        family = "dragon",
        items = { soulbearer = item("necromancy_dragon_red_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_DragonRed" },
        class = "/ScornedWilderness/Gameplay/AI/DragonHatchlings/RedDragonHatchling/BP_AI_DragonHatchlingRed_Character.BP_AI_DragonHatchlingRed_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_HatchlingRed.DA_Necromancy_Follower_HatchlingRed",
    },
    {
        id = "dragon_black", name = "Black Dragon Hatchling", powerLevel = 7, role = "large", enabled = true, candidate = true,
        family = "dragon",
        items = { soulbearer = item("necromancy_dragon_black_soulbound"), recipe = "RECIPE_Necromancy_Soulbearer_DragonBlack" },
        class = "/ScornedWilderness/Gameplay/AI/DragonHatchlings/BlackDragonHatchling/"
            .. "BP_AI_DragonHatchlingBlack_Character.BP_AI_DragonHatchlingBlack_Character_C",
        follower = "/Game/Mods/Necromancy/Followers/DA_Necromancy_Follower_HatchlingBlack.DA_Necromancy_Follower_HatchlingBlack",
    },
}

-- Each minion's picture on its countdown icon (M5, Neal 2026-12-31: "existing icons ... natural to the player"): the
-- game's own journal portrait of that monster, by path only (the asset list; decoded locally once to match uncertain
-- ones, never copied). No portrait of their own: the Garou runt shows the berserker, the fire and shock skeletons the
-- skeletal warrior. Garou ranger = the journal's Garou Hunter (crossbow), shield goblin = Goblin Bruiser, fungal rat =
-- Putrid Rat.
local SW, BASE = "/ScornedWilderness/UI/Icons/Journal/", "/Game/Art/UI/Icons/Journal/"
local PORTRAITS = {
    goblin_warrior = SW .. "Goblin_Warrior", goblin_archer = SW .. "Goblin_Archer", goblin_shield = SW .. "Goblin_Bruiser",
    goblin_runt = SW .. "Goblin_Runt", giant_rat = SW .. "Gaint_Rat", wolf = SW .. "Wolf", dire_wolf = SW .. "Dire_Wolf",
    garou_berserker = SW .. "Garou_Berserker", garou_runt = SW .. "Garou_Berserker", garou_ranger = SW .. "Garou_Hunter",
    garou_druid = SW .. "Garou_Druid", garou_thane = SW .. "Garou_Thane", fungal_rat = SW .. "Putrid_Rat",
    terrorbird = SW .. "Terrorbird", zombie = SW .. "Zombie", zombie_rat = SW .. "Zombie_Rat",
    rotridden_rat = SW .. "Rotridden_Rat", rotsworn_warrior = SW .. "Rotsword_Warrior",
    rotsworn_marauder = SW .. "Rotsword_Marauder", rotsworn_zombie = SW .. "Rotsword_Zombie",
    skeleton_hoplite = SW .. "Skeletal_Hoplite", skeleton_fire = SW .. "Skeletal_Warrior",
    skeleton_shock = SW .. "Skeletal_Warrior", skeleton_warrior = SW .. "Skeletal_Warrior",
    skeleton_marauder = SW .. "Skeletal_Marauder", skeleton_archer = SW .. "Skeletal_Archer",
    dragon_wolf = SW .. "Dragon_Wolf", zombie_cow = SW .. "Zombie_Cow",
    dragon_green = SW .. "Green_Dragon_Hatchling", dragon_blue = SW .. "Blue_Dragon_Hatchling",
    dragon_red = SW .. "Red_Dragon_Hatchling", dragon_black = SW .. "Black_Dragon_Hatchling",
    kalphite_worker = BASE .. "Kalphite_Worker", kalphite_soldier = BASE .. "Kalphite_Soldier",
    kalphite_guardian = BASE .. "Kalphite_Guardian", kothaar_hur = BASE .. "Kothaar_Hurr", kothaar_ket = BASE .. "Kothaar_Ket",
    kothaar_xil = BASE .. "Kothaar_Kal", kothaar_xil_ranged = BASE .. "Kothaar_Xil",
}

local M = { rows = rows, wisps = wisps, families = families }
local byId, byClass, familyOf = {}, {}, {}
for _, row in ipairs(rows) do
    byId[row.id] = row
    byClass[row.class] = row
    local p = PORTRAITS[row.id]
    if p then
        local name = "T_Icon_Journal_" .. p:match("([^/]+)$")
        row.portrait = p:gsub("[^/]+$", name) .. "." .. name
    end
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
