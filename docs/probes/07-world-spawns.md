# World spawns: what the game spawns, how rarely, and how often it comes back

Read 2026-12-22, build 271820. Source: the game's own files (retoc `to-legacy` of every `DT_AISpawnData_*` table,
`/Game/Gameplay/AI/AiDirector/*` and `BP_SpawnPoint_*`), decoded against the game's `.usmap`. Not a probe in game.

## Two ways monsters appear

1. **Zone spawn tables** (`AISpawnDataTableRow`, 109 tables). Around the player, the AI director picks rows by
   `Rarity` (`Always, Plentiful, Common, Uncommon, Rare, Legendary, Never`). Each row is a group
   (`MinQuantity`–`MaxQuantity`) at a `PowerLevel`, with optional modifiers (`DayOnly, NightOnly, LessAtNight,
   MoreAtNight, After_1Day/2Days/3Days, PowerLevel_N, AtLeast_PowerLevel_N`). How often each rarity spawns lives in
   `DominionAISettings.DynamicSpawnRaritySettings` (per rarity: `QuantityPerSquareMeter`, `SpawnIntervalSeconds`,
   `CreatureLimitPerPlayer`). Those numbers are in config, not read yet.
2. **Fixed spawn points** (`AISpawnPoint`: `bShouldRespawn`, `RespawnDuration` {Days, Hours, Minutes, Seconds},
   `PowerLevel`). Used for dragons, zogres, Garou thanes, vault minibosses, named enemies and bosses.

## What the tables hold (counts are rows across all tables)

| Tier | Monsters | Rarity | Group size |
| --- | --- | --- | --- |
| Wildlife | deer, kebbits, chickens, cows, sheep, magpies, giant rats, wolves | mostly Plentiful/Common | up to 3–8 |
| Fodder | zombies (26 tables), zombie rats (22), skeleton warriors/marauders, Rotsworn, Kalphite workers/soldiers | Plentiful to Uncommon | 1–3, at most 6 |
| Goblins | melee (10 tables), ranged (6), runts (2) | mostly Uncommon; more at night; many only after day 2–3 | 1–4 |
| Elites | Garou thane (ThaneBeast), skeletal hoplite, skeletal necromancer, abyssal demon, Kalphite guardian, Tok-Xil | Rare/Legendary | 0–1 |
| Big | Zogre (3 tables), lesser green dragon (1), lesser red dragon (1) | Legendary only | 0–1 |
| Bosses | Velgar, Imaru, Fuzan, Kuldra | own spawn points, not in tables | 1 |

The lesser blue dragon is in no table, only on its own spawn point.

## Respawn of the big ones (spawn point defaults, partly decoded)

The `AISpawnPoint` defaults were read by hand from the bytes; the header decode isn't certain. The values below match
outside guides where shown.

- Zogre: respawns after **8 in-game days** (NoobFeed guide also says 8).
- Lesser red dragon: **5 days** (gamever: 4–5).
- Lesser green dragon: 2 days by our read (gamever: "up to 4"). Unsure.
- Lesser blue dragon, Garou thane: not decoded.

An in-game day is about 20–30 real minutes (Game8's own testing; no official number), so a Zogre spawn point comes
back roughly every 3–4 hours of play. Placed spawn points in the world can override these defaults per instance.

## To confirm in game later

Read `bShouldRespawn`, `RespawnDuration` and `PowerLevel` on loaded `BP_SpawnPoint_*` actors, and
`DominionAISettings.DynamicSpawnRaritySettings`, with a probe command.

## What monsters drop (loot tables, read 2026-12-23)

Source: `DT_EnemyLootDropTable`, `DT_LootDropTable` and their Dowdun Reach copies (`LootDropEnemyTableRow` →
`TablesByPowerLevel` → `LootDropTableRow.Resources`: item, min–max, `DropChance` in percent). 143 monster rows.
`DT_CompositeEnemyLootDropTable*` merge these and weren't decoded.

- **Every family already has its own soul item:** `ITEM_Resources_Ensouled_Bones_<Goblin|Garou|Thane|Skeleton|Zombie|Zogre|
  Rat_King|Cow|Zamorakian|Dragon_Green|Dragon_Blue|Dragon_Red|Dragon_Black>` and `Ensouled_Ashes_<Demon|Kalphite|KotHaar>`,
  **3%** per kill. They are Prayer items (`EnsouledItemData`: `AIClass`, `bUseItemPowerLevelForAISpawn`, `AIPowerLevel`):
  offered at the hidden Dark Altar, they bring the monster back to fight for Prayer XP (guides on the Luminance update).
- **Every fighting family drops a loot pack 100% of the time:** `GoblinPack`, `GarouPack` (Garou and thanes),
  `SkeletonPack` (skeletons and Rotsworn), `ZombiePack`, `ZogrePack`, `KutPack` (KotHaar), `Pack_Zamorak_Mage/Warrior`,
  `Pack_Ashes_Demonic_Small/Lesser`.
- **Signature materials at 100%:** `Bone_Undead` (all undead), `Shell_Kalphite_Fragments` and `Wing_Kalphite*`,
  `Corpse_Fur` (Zogres only), `Skin_Dragon_<Green|Blue|Red>_Lesser` and `Bones_Dragon` (every dragon),
  `Alpha_Wolf_Skin` (elite wolf), `Abyssal_Ashes`. Goblins and Garou have nothing unique besides their pack.
- `Currency_SoulFragment` (the game's own currency) drops 100% from undead, 20 from a Zogre, 40–50 from a green dragon.

## The game's Dark Altar, seen in game (2026-12-23, Tester, Mod Testing)

Test tools `prayer` (Prayer to 99), `bones` (5 of each family's ensouled remains) and `altar` (spawns
`BP_Reanimation_Altar` 4 m ahead) let Neal use the Dark Altar without the quest or the trip.

- The spawned altar sits on the ground and works: "The Dark Altar — E Reanimate". The summoning area is a purple ring
  about 4 m in front of it; remains must lie in it (`UI.Notification.Prayer.ReanimationAltar.MissingEnsouledItem` until
  they do).
- Neal: the monster's arrival looks about the same as our summon. The reanimated monster **glows the colour of the
  circle**, which Neal loved.
- **A dragon can be spawned and fights on open ground at power level 6**, outside its own arena. So a dragon as a
  minion is worth a real test (still unknown: following, flying, breath near players).
- **A Zogre can be reanimated too** (Neal, same session), so the big ground tier works outside its spawn points.

## Big minion test: the Zogre (2026-12-23, Tester, Mod Testing)

Follower asset pointed at `BP_AI_Zogre_Character_C` (power 5), summoned with `big zogre`.

- Friendly every time (`friendly=true`), untargetable, follows, and it times out on schedule.
- Triplicate copies it, and Last Rites and Scout work on it.
- **It doesn't start fights.** Sent at goblins with Scout, it stopped 11 m away and idled. `targets` showed it locked on to
  a hostile goblin (`ours sees it 2`) with an empty threat list (`top threat none`); the goblin saw it as neutral
  (`it sees ours 1`), so neither moved. **Once Neal started combat it fought**: one hit killed a goblin (158 damage), the
  kill credited Neal (+20 XP), and **its attacks never hurt Neal**.
- Next: give it threat on its target when it has one but stands idle (the `AiThreatSystem` functions are in the game;
  which one adds threat is not known yet).
- Neal died twice in this run (low health, no water). Dying dismisses every minion.

## Big minion test: the green dragon (2026-12-23, Tester, Mod Testing)

Follower asset pointed at the wild `BP_AI_DragonLesserGreen_Character_C` (power 5), summoned with `big dragon_green`.

- Summons friendly and untargetable; Triplicate copies it. Its target was never Neal.
- **It behaves like the wild dragon, not a pet:** it goes after nearby animals (Kebbits; it sees them as hostile, 2) and
  ignored the goblins. Our peaceful-animal recall (24 calls) and Scout couldn't steer it. Neal: "on a rampage".
- **Its attacks hurt Neal**, most likely area damage while it fought Kebbits next to him (its own target stayed a Kebbit).
- Our attack log doesn't see its hits (no `attack: OURS` lines), so it attacks through something else.
- **It's full size with the boss health bar across the screen**, as if Neal were fighting it (Neal).

**The Dark Altar doesn't spawn this dragon.** `ITEM_Resources_Ensouled_Bones_Dragon_Green` names
`/Game/Gameplay/AI/Ensouled/DragonGreen/BP_AI_DragonHatchlingGreen_Ensouled_Character` (read from the item's cooked
file, retoc). Neal: the altar's dragon was smaller and looked like a normal enemy. The game has a built-for-reanimation
class for 14 monsters under `/Game/Gameplay/AI/Ensouled/`: Cow, DragonBlack/Blue/Green/Red (hatchlings),
GarouBerserker (`MediumBeast`), GarouKing (`ThaneBeast_MiniBoss`), Goblin (`MeleeGoblin`), KalphiteGuardian,
KotHaar_Ket, RatKing (`ColossalRat`), Zamorakian (`Melee2HBlackKnight`), Zogre, Zombie. They are the better base for
big minions; next test: the green hatchling as the follower class.

## The soul glow, recoloured (2026-12-23, Tester, Mod Testing, test command `glow`)

The Dark Altar's glow is two layers of materials on the Ensouled class (read from its cooked file), no code:

- **The edge:** the overlay `MI_VFX_Soul_Overlay_01` (parent `M_Surge_Overlay_Decoy`), put in the mesh's overlay slot.
  Settings read in game: `Color 1` (1, 0, 0), `Color 2` (1, 0.16, 0), `Emmissive Mult` 3. A copy
  (`KismetMaterialLibrary.CreateDynamicMaterialInstance`) with our colours, put on with `SetOverlayMaterial`: **works**
  (gold rim, screenshot 11:30); `Emmissive Mult` × 3 makes it brighter (11:32).
- **The body:** ghostly materials per part (`MI_VFX_Soul_GreenDragon_Body/Head/Wings`, parent `MI_VFX_Soul_Master`,
  base `M_VFX_Soul_01`). A per-slot copy (`PrimitiveComponent.CreateDynamicMaterialInstance`) is on the mesh (read back
  11:35). The purple is **all of** `ColorD` (4, 8, 50), `EmissiveTint` (0.5, 0, 3), `IridiscentColor` (0.18, 0.06, 1)
  and `GlowColor` (1.6, 0.34, 1.05); `ColorD` alone changed nothing visible. Setting all four, each at its own
  strength, turned the whole hatchling gold (11:36). **Neal: "You got it!", "definitely better".**
- Only the 14 Ensouled classes have the soul body. The overlay works on any mesh.

**Decided (Neal, 2026-12-23):** every minion's body is the soul wisp's green (`config.soulBodyColour`, from
`art/items/soul_wisp.py`) instead of the altar's purple; the edge glow takes the soul's region colour.
- **Brightness (Neal, 11:41): the body stays at the original strength.** At ×2 the green washes out ("the more we add
  the more washed out the design looks"). Brightness only ever applies to the edge.

## The Ensouled goblin as the minion, glowing on its own (2026-12-23 13:40, Tester, Mod Testing)

Follower asset pointed at `BP_AI_MeleeGoblin_Ensouled_Character_C` (power 2); the glow runs on every summon.

- The glow applied by itself: gold edge (Brynmoor placeholder) and every soul part (`MI_VFX_Soul_GoblinMelee_Helmet`,
  `_Outfit`, ...) turned from the altar's purple to the wisp green. **Neal: "all of that worked as expected".**
- Friendly, follows, Triplicate copies it (4 minions), Scout sends them (one ARRIVED in 5.2 s), Last Rites blesses
  and extends it (+15 s on a kill). They fight on their own: hits of 57 and 93, three goblins killed, each kill
  credited (+20 XP). A copy's stray hit on another minion was given back as before.
- Not yet seen: one of our Ensouled goblins dying (does the player get the altar's Prayer XP or loot?).

## The crafting redesign in game (2026-12-23 13:54, Tester, Mod Testing)

- `items` gave 4 of each region wisp, a goblin skull and a soulbearer skull.
- `enemies 3`: each goblin's drops were rolled 2 s after it appeared, by region and family (`drop: ... (power 2) will
  drop a region 1 wisp` twice, `... a goblin skull` once; the third rolled nothing).
- **Neal: "everything worked as expected"** (the drops, the wisp items).
- Neal also crafted a soulbearer at the workbench from 3 Brynmoor wisps + a goblin skull and summoned with it: "it
  worked". The whole loop (kill, drop, craft, summon, glow) works.
