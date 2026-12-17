# M1: the goblin loop, in-game runs

Game: RuneScape: Dragonwilds CL-269512 hotfix, UE4SS 4.0.0, RuneSchema 1.0.2, RSSaves 1.4.0.
Commands go through `command.txt` in the installed `Necromancy` package. Log tag `[Necromancy]` in `UE4SS.log`.
Throwaway character `FFC0A5AF45E17D86EDEB908CF1BB0137`.

## Run 1: 2026-12-16 (install fa82c84)

| # | Check | Result | Evidence |
|---|---|---|---|
| 1 | Load in | **Pass** | `souls loaded for FFC0â€¦0137: 0 soul(s), revision 0` |
| 2 | Kill seen | **Pass** | `a goblin_warrior died nearby: its corpse can be raised or harvested` |
| 3 | Harvest | **Partial** | Soul bound: `harvested goblin_warrior: bound into soul slot 1`. Corpse **not** removed: `[FAIL] remove corpse: no AiDeathComponent on BP_AI_MeleeGoblin_Character_C_â€¦` (`GetComponentByClass` returned nothing) |
| 4â€“5 | Walk away, release | **Pass** (Neal: "seems friendly not attacking") | `summoned released goblin_warrior for 120 s (friendly=true)` |
| 6 | Triple | **Pass** | Two lines `summoned copy goblin_warrior for 60 s (friendly=true)` |
| 7 | Fight | **Pass** (Neal: "they fought and killed it") | Hostile goblin died 14 s after it spawned; no minion attacked Neal |
| 8a | Despawn | **Pass** (Neal: two vanished, then "its gone") | Copies `time is up` at 60.9 s and 61.0 s; released `time is up` at 122 s |
| 8b | Reload | **Pass for saves**; leftovers not yet confirmed by Neal | `souls loaded â€¦ 0 soul(s), revision 2` (harvest and release both written and survived reload); `status`: 0 minions |

**Fix after run 1 (3b98a5f).** `removeCorpse` now reads the actor's own `AiDeathComponent` property
(`DominionAICharacter.AiDeathComponent: Object` in the game's usmap; RuneSchema `EventRuntime.h:270` reads
it the same way) and calls `Despawn`. If that fails it falls back to `K2_DestroyActor` (P4; RuneSchema
`EventRuntime.h:440` treats both as an AI's removal). Still unprobed.

## Run 2: to do

1. `enemy`, kill it, `harvest` within 10 m. **The body vanishes.** Log: `corpse removed with AiDeathComponent:Despawn`
   (or `â€¦with K2_DestroyActor`). Note which.
2. `harvest` again on the same spot: expect `harvest: no fresh corpse in range` (one use per corpse).
3. `enemy`, kill it, `raise`: a friendly goblin for 60 s (raised = half of 120 s). Body gone after the raise.
4. Full loop again (release, triple, fight, despawn), then reload: **no goblins or bodies left behind.**
5. Leash: `release`, then run more than 80 m from the minion: expect `dismissed â€¦ too far from you`.
