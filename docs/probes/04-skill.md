# M2: a real skill, in-game runs

Game: RuneScape: Dragonwilds CL-269512 hotfix (run 1), then Steam build 27443598 (the 2026-12-17 10:06
update; new exe and main pak, global.utoc unchanged). UE4SS 4.0.0 (engine 5.6), RuneSchema 1.0.2,
RSSaves 1.4.0. Commands go through `command.txt`; log tag `[Necromancy]` in `UE4SS.log`.
Throwaway character `FFC0A5AF45E17D86EDEB908CF1BB0137`. Neal confirmed every in-game result below.

## Run 1: 2026-12-17 09:26 (install 5da11aa / aff3fff)

| Probe | Result | Evidence |
|---|---|---|
| P15 Skill | **Pass** | Neal: "I see the new skill under magic", stand-in skull icon. `skill`: `Necromancy found: level 1, 0 XP (SkillData /Game/RuneSchema/Necromancy/Skills/SKILL_Necromancy…)`, 14th record. RuneSchema `skills loaded=1 created=1 errors=0` |
| P16 XP | **Pass** | `xp 1000` gave level 15 (the game's curve is faster than our guess). Neal: "the level up worked and pops up and the lvl in the skill menu shows the XP and new levels" |
| P17 Spell, unlock and hook | **Pass** | Second Chance shows in the Spellbook and can be equipped. The P6 hook sees our path: `Second Chance: no fresh corpse in range`; other spells log `cast seen: …USD_Windstep` |
| P17 Spell, cost | **Fail** | With `ReplaceModules: true` + `RuneCost` only: no animation, **no runes taken, no cooldown** (Neal) |
| Second Chance miss | **Pass** | `Second Chance failed on the goblin_warrior (21% chance); the corpse is spent`, `+6 Necromancy XP (raiseMiss)`; later casts `no fresh corpse in range` (one try per body) |

The game reports `AiDeathComponent.DespawnTime` 3.0 s, yet bodies were raisable 4–8 s after death: it is
likely the fade start, not the removal. Our `exists` check covers it.

## Run 2: 2026-12-17 09:48 (install 3970dea: `CastXPEvent` added, so an Activate module)

| Probe | Result | Evidence |
|---|---|---|
| P17 cost | **Fail** | Still no runes taken (Neal). RuneSchema `spells … errors=0` |

**Why.** All 46 of the game's `USD_*` spells (read from the cooked assets) carry
`Activate + CostItems + PlayMontage`; ours lacked a montage. RuneSchema can't add one.

## Run 3: 2026-12-17 10:10 (install 3441b22, after the game update)

Spells are now whole clones of `USD_Surge` (no `ReplaceModules`), and `game.quietSpells` points our
copies' `AbilityModule_Blueprint.BlueprintGraphClass` at `/Script/Dominion.AbilityModuleBlueprintGraph`
instead of `BP_SMBG_Surge_C` (which enables the dash).

| Probe | Result | Evidence |
|---|---|---|
| Game update | **Pass** | UE4SS, RuneSchema (`skills … created=1`, `spells … created=2`, 0 errors) and the mod load on build 27443598 |
| P17b quiet | **Pass** | `quiet raise: effect BP_SMBG_Surge_C -> AbilityModuleBlueprintGraph` (same for triplicate), no crash. `GetClassFlags` isn't in UE4SS (`class flags nil`). Neal: hand raises and a cast effect shows, no dash |
| P17 cost | **Pass** | Neal: "runes are being used. I see the animation and the timer shows on the spell" |
| Second Chance hit | **Pass** | `luck`, then `summoned raised goblin_warrior for 60 s (friendly=true)`, `+20 Necromancy XP (raise)` (PL 2 × 10). Neal saw the goblin |
| Clockwork Triplicate | **Pass** | Level 54 via `xp 60000`. Two `summoned copy goblin_warrior for 30 s (friendly=true)`; Neal: took 2 Law + 2 Astral and shows the 5-minute timer |
| Level persists | **Pass** | After quit to menu and reload, `status`: `Necromancy 54, raise chance 43%, up to power level 5` |

**Notes for polish.** The minion appears when the cast *starts* (the hook fires then); spawn it after
the cast animation instead (Neal). Misses and "no body" give no on-screen message yet. Runes are spent
even when there's no body or minion.

## Run 4: 2026-12-17 10:27 and 10:31 (installs bf1afdf, 23e2850)

| Probe | Result | Evidence |
|---|---|---|
| P18 Icon | **Pass** | Our cooked `/Game/Mods/Necromancy/UI/Icons/T_Skill_Necromancy` and `T_Icon_Tag_Skill_Necromancy` (the `unreal/` project, then `dw.py cook` and `pack`). Neal sees the skull on the Skills page, in the Spellbook, and on the main menu's character select. The first tag filled 91% x 97% of its square and looked too big in the Spellbook; with the game's margins (74% x 78%) Neal: "skills and spell book look good now" |

All M2 probes (P15 to P18) pass.

## Undying Bond, level 95 (2026-12-31)

Neal picked it for level 95 (boss skulls were dropped 2026-12-28). On a kill credited to one of our minions (the same
death scan as kill XP and Last Rites), each of our minions heals config.undyingBond.healShare (15%) of its maximum
health, through game.heal (HealthComponent:SetHealth, as the friendly-fire give-back). `selftest bond` on Tester
(level 99): a summoned goblin hurt to 90 of 180, then the bond: `Undying Bond: goblin_warrior made a kill; healed
goblin_warrior 90->117 of 180`, 3 passed. Found on the way: `local a, b = x and f()` keeps only f's first value.
In play after install (Neal: "looks like it worked"): real kills by our goblin among `enemies 3`: `healed
goblin_warrior 112->139 of 180`, then `139->166 of 180` (27 = 15% each); unhurt, it logs `no minion was hurt`; kills by
the player don't count. **Passes.**

## Telling minions apart on the countdown icons (M5, 2026-12-31): passes

Neal: use images "natural to the player". Each icon now shows that monster's own journal portrait (the game's
T_Icon_Journal_<Monster>, by path; roster.lua PORTRAITS) and a badge: the game's Attack, Ranged or Magic skill icon
(T_Notification_Skill_*) for its role, none for beasts and large ones, our Clockwork Triplicate icon on a copy.
`selftest icons` (sword goblin, goblin archer, Garou druid, green hatchling and Triplicate's 2 copies): 6 icons, each
logged with its portrait and badge, all textures loaded; screenshot: sword, bow and magic badges, none on the
hatchling, the Triplicate mark on both copies. The full-body portraits are small at 34 x 48. Neal: "I can see
different pictures and what they do. I'd call it good." Possible later: crop the portraits to head and shoulders.

## The release build ignores test commands (M6, 2027-01-01 09:28-09:31): passes

`python tools/release.py --stage`, then `dw.py install Necromancy --src dist/release/Necromancy` (game closed;
the installed copy matched the staged one). Tester in Mod Testing.
- The log said `loaded (release build: test commands off)`.
- `status` was written to command.txt at the menu and again in the world. The mod's tick was running (recipe gate
  lines at 09:30:50), and nothing answered: no `status` line in UE4SS.log.
