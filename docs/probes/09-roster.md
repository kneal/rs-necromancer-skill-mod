# The M5 roster: `selftest roster`

Run 2026-12-28, build 271820, character Tester (level 99), world Mod Testing, by Claude through the command file
(Neal logged in and watching). Each candidate is summoned from its own follower asset (`make_followers.py`), then:
appears, friendly, glows, carries the guard, template clean; stays within `leashM`; fights 3 goblin warriors; never
hits you; its time is cut and it must leave the list with no body.

"Fights" first counted only melee hits (`AiAttackComponent` attack records), which miss arrows and spells. Since
commit after 9177304 a kill credited to the minion (death log `<- your minion`) also counts.

## Results

| Power | Pass | Fails or doubts |
|---|---|---|
| 1 | goblin_runt, wolf | |
| 2 | goblin_shield, giant_rat | **goblin_archer**: no melee hits and no kills in two runs (40 s alive, then died in 14 s) |
| 3 | garou_berserker (Ensouled), garou_runt, garou_ranger, garou_druid, fungal_rat, terrorbird | |
| 4 | dire_wolf, abyssal_demon | |
| 5 | zombie (Ensouled), zombie_rat, rotridden_rat, rotsworn_warrior, rotsworn_marauder, rotsworn_zombie, skeleton_hoplite, skeleton_fire, skeleton_shock, dragon_wolf, zombie_cow, dragon_blue (Ensouled) | **skeleton_shock_mage**: 3 kills, but Neal: "doesn't appear correctly", "just a floating ball" (log: Rotsworn skeleton materials, 4 m away). **raven**: no hits or kills, 8-10 s |
| 7 | kalphite_worker, kalphite_soldier, kalphite_guardian (Ensouled), kothaar_hur, kothaar_ket, kothaar_xil, kothaar_xil_ranged (2 kills), tok_xil (1 kill), dragon_red, dragon_black (both Ensouled) | **vulture**: no hits or kills, died in 10-13 s |

- Bodies: many logged "not marked destroyed after 5 s" (LOOK); screenshots after each group showed none on the ground.
- Neal died during the first power-7 run (about 40 goblin hits over it); the later results of that run were thrown
  out. Since then each monster starts with Neal healed, the fight stops below half his health, and the run stops if
  he is dead. The re-run had 25 goblin hits on him and he lived.
- Game names seen in the log, now used: Garou Druid (MagicBeast), Dire Wolf (WolfElite), Rotridden Rat
  (GiantRatWithered), Fire / Shock Skeleton Warrior, KotHaar-Kal (KotHaar_Xil), KotHaar-Xil (KotHaar_Xil_Ranged).

34 of 38 pass. Raven and vulture dropped (Neal, 2026-12-28: "they don't work well"); rows, follower entries and
assets removed (unreleased). Shock skeleton mage dropped too (Neal): `big` put it 4 m away and friendly, but full-size screenshots showed only
sparkles. Goblin archer kept: "it's just bad" (Neal).

## The boss health bar (read 2026-12-28 from the game's files)

Neal: the abyssal demon and Tok-Xil show the big health bar across the screen, like the Zogre, which "makes it feel
more like a boss and less a minion". retoc `to-legacy -f _Character` (213 character blueprints), searched for the
component names: these carry `BP_BossAiHealthBarComponent` instead of `BP_AiHealthBarComponent`:
AbyssalDemon, TokXil, Zogre, and **every dragon hatchling** (green, blue, red, black; wild and Ensouled). The
Kalphite guardian and everything else has the normal bar. No smaller version of the demon or Tok-Xil exists (only
the Fight Caves Tok-Xil, `BP_AI_FC_TokXil_Character`, and a Scorned Wilderness demon).

## Hiding the boss bar: two crashes, set aside

- `AllowShowWidget(false)` on the boss bar component and `HUDBarsUIAPI:CancelBossHealthBarRequest(actor)` both ran
  without trouble (20:33, 20:40).
- Giving the minion the small bar crashed the game twice (Fatal Error; UE4SS dumps crash_2026_12_28_20_36_40 and
  _20_40_48). The `bossbar` step log shows the second crash in step 2, which only reads the inputs of
  `Actor:AddComponentByClass` / `FinishAddComponent` through `paramsOf` (it asks each input for GetPropertyClass,
  never asked of a class or struct input before). Nothing was added. Attempt 3 would read the names only, as `hbar`
  does safely. Hiding without a small bar leaves no bar at all, so it stays off (`config.hideBossBar = false`).
- Neal, 2026-12-28: drop the abyssal demon and Tok-Xil; keep the hatchlings, boss bar and all. 33 new minions to
  enable, 35 with the goblin warrior and green hatchling.

## Switched on (2026-12-28 20:47, after install)

RuneSchema summary: assets loaded 52 / errors 0; recipes 35 placed / errors 0. Recipe gate on Tester (level 99, has
picked up goblin skulls before): goblin_archer, goblin_shield, goblin_runt "UNLOCKED" within the first check; the
other 31 wait for their family skull ("skull picked up false"). `selftest roster` after the install: dragon_green,
wolf, garou_druid, zombie, kalphite_guardian all 10 of 10 (bodies: none on screen).

## Skill page (2026-12-28, after install)

Six Souls perks (levels 1, 10, 20, 35, 50, 80) in level order among the spells; Neal: "that skill page looks good".

## Full run on RuneSchema 1.0.7.3 (2026-12-28 22:40)

RuneSchema updated 1.0.2 -> 1.0.7.3 (backup in `C:\Users\nac19\RuneSchema-backups\1.0.2-2026-12-28`). Its load summary
now goes to `Mods/RuneSchema/RuneSchema.log`, not UE4SS.log: assets 52, recipes 35 placed, skills 1, spells 6, errors 0.
`selftest roster` (all 33): 3 fails, all accepted by Neal, who watched them ("I'd call this run a success"):
goblin_archer (no hits, "just bad"), rotsworn_zombie and skeleton_fire (fight stopped after 5 s at 45 of 100 health).
