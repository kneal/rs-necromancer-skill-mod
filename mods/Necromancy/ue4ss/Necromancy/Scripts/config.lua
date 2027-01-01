-- Every number marked (tune) in SPEC.md lives here. No game calls.
return {
    -- SPEC 2: Second Chance raises the nearest fresh corpse within 10 m (tune).
    claimRadiusM = 10,
    -- How long a corpse stays usable after its death is noticed (tune; not in the spec yet).
    corpseFreshSeconds = 60,

    -- SPEC 4: how long a monster summoned from a skull lasts, by power level (Lasts column).
    summonSeconds = { [1] = 120, [2] = 120, [3] = 180, [4] = 240, [5] = 300, [6] = 300, [7] = 300 },
    -- SPEC 4: raised corpses last half as long as the same monster summoned from a skull.
    raiseFactor = 0.5,

    -- SPEC 3, every level (tune): minions last this much longer (copies follow Triplicate's own rise instead), and
    -- Soul Recovery's chance to get a wisp back when a skull minion's time ends.
    longerPerLevel = 0.005,
    recoveryPerLevel = 0.0025,

    -- SPEC 2: Triplicate's copies last 30 s at level 45, rising evenly to 60 s at 99. Two copies, so three fight.
    triplicateSecondsAt45 = 30,
    triplicateSecondsAt99 = 60,
    copies = 2,

    -- SPEC 2 (decided 2026-12-17): Second Chance works 25% of the time at level 1, rising evenly to 60% at 99.
    raiseChanceAt1 = 0.25,
    raiseChanceAt99 = 0.60,

    -- SPEC 3: the level that lets you raise and summon each power level (1st entry: PL 1, 2nd: PL 2, ...).
    powerLevelLevels = { 1, 10, 20, 35, 50, 65, 80 },

    -- SPEC 3: XP per action, times the monster's power level.
    xpPerPowerLevel = { raise = 10, raiseMiss = 3, summon = 15, craft = 5, kill = 10 },

    -- SPEC 3: minion cap by level.
    minionCapLevels = { 1, 40, 65, 90 },               -- 1, 2, 3, 4 minions at once

    -- SPEC 5 rule 6: dismissed when more than 80 m away (tune).
    leashM = 80,

    -- How often app.lua runs its upkeep, and how long a summon may take to appear (P4: under 1.5 s).
    tickMs = 250,
    -- The test commands in command.txt (selftest, meal, skulls, enemies ...). On in the repo; tools/release.py turns
    -- this off in the release build (M6, Neal 2026-12-31), where they would be cheats. Keep it on one line like this.
    debugCommands = true,
    -- Scout (SPEC 2, P19): how far you can send a minion. Keep it well inside leashM.
    scoutRangeM = 40,
    -- Close enough to the spot to count as there.
    scoutArriveM = 3,
    -- SPEC 2: Last Rites blesses a minion for this long; each kill in that time adds this much life, up to
    -- this many times the time it started with (tune).
    blessSeconds = 30,
    blessKillSeconds = 15,
    blessMaxFactor = 2,
    -- How long a minion's countdown icon blinks when Last Rites adds time.
    countdownFlashSeconds = 2,
    -- SPEC 2: Soul Rupture. Damage is per power level for a minion from a skull; a raised corpse does half, and a
    -- copy the same as its original (Neal, 2027-01-01: copies are not weaker). Each blast reaches this far from its
    -- minion. All (tune).
    ruptureDamagePerPowerLevel = 50,
    ruptureRaisedFactor = 0.5,
    ruptureRadiusM = 6,
    -- Soul Rupture is aimed like Splinter: the dome is drawn this far from its middle, and a minion counts as inside
    -- within that plus ruptureBodyM for its body, since the game puts a goblin standing on the dome's edge further out
    -- (Neal's screenshot, 15:25). Both (tune).
    ruptureCircleM = 3.5, -- Neal, 2026-12-21: 5 m "waaaay to big", 4 m "much better", now 3.5
    ruptureBodyM = 0.5,
    -- A minion that glowed this recently before the cast still explodes.
    ruptureGraceSeconds = 0.5,
    -- When the blast goes off after the click, if Splinter's cast timing can't be read (tune).
    ruptureDelaySeconds = 0.7,
    -- The soul glow (Neal, 2026-12-23): every minion's ghostly body is this green, the soul wisp's own (art/items/
    -- soul_wisp.py), instead of the Dark Altar's purple; only the edge glow takes the soul's region colour.
    soulGlow = true,
    -- The friendly-fire guard (SPEC 5 rule 1, 2026-12-23): every minion is born carrying our damage modifier, which
    -- zeroes a hit from anything else carrying it, so minions can't hurt each other. Off: only health given back.
    friendlyFireGuard = true,
    soulBodyColour = { 0.18, 0.90, 0.24 },
    -- The edge glow of each region's souls, 1 Brynmoor to 5 Umbral Sands (rules.soulRegion). Picked by Neal on a
    -- glowing goblin, 2026-12-23 13:47. The wisp items use the same colours (SPEC 4).
    soulEdgeColours = {
        { 1.0, 0.7, 0.05 },   -- Brynmoor: gold
        { 0.1, 0.3, 1.0 },    -- Ghornfell: blue
        { 1.0, 0.4, 0.0 },    -- Fellhollow: orange
        { 0.6, 0.1, 1.0 },    -- Dowdun Reach: purple
        { 1.0, 0.05, 0.05 },  -- Umbral Sands: red
    },
    -- How often the outline on minions inside Rupture's circle is updated while aiming.
    outlineMs = 100,
    -- A creature that fought one of your minions this recently counts as an enemy for Rupture (tune).
    foeMemorySeconds = 10,
    -- Peaceful animals: minions are called off them unless one attacked you or a minion this recently (tune).
    leavePeacefulAlone = true,
    provokedSeconds = 30,
    -- Probe P22 Crowd (test tool): goblins added per "crowd", how long they stay, how often the frame rate is logged.
    crowdStep = 5,
    crowdSeconds = 240,
    crowdReportSeconds = 3,
    -- A crowd minion this far from you (metres) moving slower than this (cm/s) counts as frozen.
    crowdStuckM = 8,
    crowdStillSpeed = 20,
    -- A stuck minion with no target is ordered back to you after this long, and again this often while it stays stuck.
    unstickAfterSeconds = 3,
    unstickEverySeconds = 4,
    -- P22 battle test (test tool): hostile goblins per "enemies", and how far ahead the first row stands.
    enemiesStep = 10,
    enemiesAheadM = 20,
    -- A minion called off one has its AI stopped while it walks back: woken within this far of you, or after this long.
    brainWakeM = 4,
    brainPauseSeconds = 3,
    -- P25: seconds after entering a world before kept XP is compared with the skill (the character must have
    -- finished loading, or a skill still reading 0 would be topped up), and how often XP is kept after that.
    xpCheckDelaySeconds = 10,
    xpKeepSeconds = 10,
    summonWatchMs = 10,        -- how often to look for a summoned monster (P12)
    -- A minion lands 60-140 ms after the call or not at all (no room, 2026-12-21). Long enough for a slow computer:
    -- giving up too early would hand the skull back and leave a goblin behind. 2 s was too short once: a Triplicate
    -- copy landed after it, unglowing and unguarded, when Neal paused the game mid-summon (2026-12-23 14:59). One that
    -- lands even later is removed at once.
    summonTimeoutSeconds = 5,
    -- How long to keep looking for a summon that landed after the timeout.
    lateSummonWatchSeconds = 15,
    -- Selftest: how long after a dismiss to ask whether the body is gone. 1 s said "not gone" three ways while the
    -- screen showed none (2026-12-23 15:12-15:15); the game may destroy late. If 5 s fails too, a screenshot judges.
    selftestGoneSeconds = 5,
    selftestPlayerHealth = 1000,   -- "selftest player" raises your health this high first (the tough command)
    -- Each spell's rune cost, given back when it can't act (no minion, no corpse, no room; Neal 2026-12-31) or when
    -- Second Chance's minion never appears. Must equal RuneCost in spells/10-spells.jsonc (a test checks).
    spellCosts = {
        Raise = {
            { item = "/Game/Gameplay/Items/Resources/Magic/ITEM_Rune_Earth.ITEM_Rune_Earth", count = 2 },
            { item = "/Game/Gameplay/Items/Resources/Magic/ITEM_Rune_Nature.ITEM_Rune_Nature", count = 1 },
        },
        Scout = {
            { item = "/Game/Gameplay/Items/Resources/Magic/ITEM_Rune_Air.ITEM_Rune_Air", count = 2 },
            { item = "/Game/Gameplay/Items/Resources/Magic/ITEM_Rune_Nature.ITEM_Rune_Nature", count = 1 },
        },
        LastRites = {
            { item = "/Game/Gameplay/Items/Resources/Magic/ITEM_Rune_Nature.ITEM_Rune_Nature", count = 2 },
            { item = "/Game/Gameplay/Items/Resources/Magic/ITEM_Rune_Law.ITEM_Rune_Law", count = 1 },
        },
        Rupture = {
            { item = "/Game/Gameplay/Items/Resources/Magic/ITEM_Rune_Fire.ITEM_Rune_Fire", count = 3 },
            { item = "/Game/Gameplay/Items/Resources/Magic/ITEM_Rune_Astral.ITEM_Rune_Astral", count = 1 },
        },
        Triplicate = {
            { item = "/Game/Gameplay/Items/Resources/Magic/ITEM_Rune_Law.ITEM_Rune_Law", count = 2 },
            { item = "/Game/Gameplay/Items/Resources/Magic/ITEM_Rune_Astral.ITEM_Rune_Astral", count = 2 },
        },
        Horde = {
            { item = "/Game/Gameplay/Items/Resources/Magic/ITEM_Rune_Astral.ITEM_Rune_Astral", count = 3 },
            { item = "/Game/Gameplay/Items/Resources/Magic/ITEM_Rune_Law.ITEM_Rune_Law", count = 3 },
            { item = "/Game/Gameplay/Items/Resources/Magic/ITEM_Rune_Nature.ITEM_Rune_Nature", count = 3 },
        },
    },
    -- Night of the Living Dead (SPEC 2; Neal 2026-12-27): 10 skeletons for 3 minutes, an exception to the horde limit of 8.
    -- Kinds and how many of each (tune). Never the skeletal necromancer: it raises wild skeletons of its own.
    hordeLimit = 10,
    -- The recipe gate (M5): how often to check for skull recipes you've earned, in seconds.
    recipeCheckSeconds = 5,
    -- The Necromancy Skillcape (SPEC M5, Neal 2026-12-31): the recipe gate grants the plain cape's recipe at this level,
    -- as the game's level-99 skillcape perks do. Keys are recipes/20-skillcape.jsonc's. The trimmed one is step 2.
    -- Undying Bond (level 95, Neal 2026-12-31): when one of your minions makes a kill, each of your minions heals
    -- this share of its maximum health.
    undyingBond = { level = 95, healShare = 0.15 },
    -- longer: worn, either cape makes new raised and summoned minions last this share longer (P29 step 4; not copies,
    -- whose time is Triplicate's own). items: the capes' item paths (assets/20-items.jsonc).
    skillcape = { level = 99, recipe = "RECIPE_Necromancy_Skillcape", trimmedRecipe = "RECIPE_Necromancy_TrimmedSkillcape",
        longer = 0.25,
        items = { "/Game/RuneSchema/Necromancy/Items/necromancy_skillcape.necromancy_skillcape",
            "/Game/RuneSchema/Necromancy/Items/necromancy_skillcape_trimmed.necromancy_skillcape_trimmed" } },
    -- selftest roster: the 3 goblins appear this far ahead (metres), and the fight is cut off after this long (seconds).
    rosterFightM = 8,
    rosterFightSeconds = 40,
    -- ...or once your health falls below this share of your maximum (the enemies left are then killed).
    rosterStopAtHealth = 0.5,
    -- Hide the boss health bar on minions and give them the small one (game.hideBossBar). Off: it crashed the game.
    hideBossBar = false,
    hordeSeconds = 180,
    -- The badge on a countdown icon (M5, 2026-12-31): the game's own skill icons for a fighter's style, our Clockwork
    -- Triplicate icon on a copy; beasts and large monsters get none.
    countdownBadges = {
        melee = "/Game/Art/UI/Skills/Icons/T_Notification_Skill_Attack.T_Notification_Skill_Attack",
        ranged = "/Game/Art/UI/Skills/Icons/T_Notification_Skill_Ranged.T_Notification_Skill_Ranged",
        magic = "/Game/Art/UI/Skills/Icons/T_Notification_Skill_Magic.T_Notification_Skill_Magic",
        copy = "/Game/Mods/Necromancy/UI/Icons/T_Skill_Necromancy_ClockworkTriplicate.T_Skill_Necromancy_ClockworkTriplicate",
    },
    hordeMix = {
        { id = "skeleton_warrior", count = 4 },
        { id = "skeleton_marauder", count = 3 },
        { id = "skeleton_archer", count = 3 },
    },
    -- The "rise" test tool: sinks a minion this far under the ground and lifts it, this fast (tune by eye).
    riseDepthCm = 200,
    riseSeconds = 3,              -- 1.5 s wasn't noticed (2026-12-27); slowed to see it
    riseStepMs = 30,
    summonTrace = true,            -- log each step of starting a summon (a freeze, 2026-12-27); debugging, keep for now
    selftestBuildingM = 12,        -- "selftest building" watches building pieces this close to you
    selftestEnemyHitMax = 40,      -- the most one goblin warrior's hit takes from you (34 seen on minions; tune)
    selftestPlayerDrainAllowance = 10,   -- slack on top of the measured drain and the enemies' hits
    selftestMaxDrainPerS = 0.5,    -- faster than this (starving: 2.2 a second, 15:26) and the player check can't judge
    -- M3: how long after a Soulbearer skull's use starts to wait for it to leave the slot (the use
    -- animation plays first), before deciding the use was blocked.
    skullUseWaitSeconds = 5,
    -- Seconds from the start of the use animation (Wardstone touch) to the crush, when the monster
    -- appears. Neal tuned it in game with summondelay (2026-12-18): 1.6 s "was perfect".
    skullSummonDelaySeconds = 1.6,
    -- SPEC 4 (crafting redesign, 2026-12-23): chance a hostile kill drops a wisp of its region, and a family member its
    -- family's skull (runts at their share). From the effort estimate with Neal: about 6 grunt kills per summon (tune).
    wispDropChance = 0.6,
    skullDropChance = 0.3,
    -- Wisps a soulbearer recipe takes, by region (SPEC 4: power level 1-2 3, 3-4 5, 5 8, 6-7 10) (tune).
    -- recipes/10-soulbearer.jsonc must agree; a test checks it.
    wispCost = { 3, 5, 8, 10, 10 },
    -- An elite's recipe takes this many times its tier's wisps (the Garou thane; Neal 2026-12-31).
    eliteWispFactor = 2,
    -- Seconds after a monster is first seen before its drops are rolled (lets our own minions register).
    dropRollDelaySeconds = 2,

    -- The `tough` test command: what the test character is raised to. Not used in normal play.
    -- 1,000,000 XP is level 99 in the game's CT_XPByLevel.
    test = { maxHealth = 1000, combatXP = 1000000, combatSkills = { "Attack", "Ranged", "Magic", "Defence", "Constitution" } },
}
