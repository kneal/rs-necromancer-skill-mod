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
