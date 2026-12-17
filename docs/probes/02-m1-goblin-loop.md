# M1: the goblin loop, in-game runs

Game: RuneScape: Dragonwilds CL-269512 hotfix, UE4SS 4.0.0, RuneSchema 1.0.2, RSSaves 1.4.0.
Commands go through `command.txt` in the installed `Necromancy` package. Log tag `[Necromancy]` in `UE4SS.log`.
Throwaway character `FFC0A5AF45E17D86EDEB908CF1BB0137`.

## Run 1: 2026-12-16 (install fa82c84)

| # | Check | Result | Evidence |
|---|---|---|---|
| 1 | Load in | **Pass** | `souls loaded for FFC0…0137: 0 soul(s), revision 0` |
| 2 | Kill seen | **Pass** | `a goblin_warrior died nearby: its corpse can be raised or harvested` |
| 3 | Harvest | **Partial** | Soul bound: `harvested goblin_warrior: bound into soul slot 1`. Corpse **not** removed: `[FAIL] remove corpse: no AiDeathComponent on BP_AI_MeleeGoblin_Character_C_…` (`GetComponentByClass` returned nothing) |
| 4–5 | Walk away, release | **Pass** (Neal: "seems friendly not attacking") | `summoned released goblin_warrior for 120 s (friendly=true)` |
| 6 | Triple | **Pass** | Two lines `summoned copy goblin_warrior for 60 s (friendly=true)` |
| 7 | Fight | **Pass** (Neal: "they fought and killed it") | Hostile goblin died 14 s after it spawned; no minion attacked Neal |
| 8a | Despawn | **Pass** (Neal: two vanished, then "its gone") | Copies `time is up` at 60.9 s and 61.0 s; released `time is up` at 122 s |
| 8b | Reload | **Pass for saves**; leftovers not yet confirmed by Neal | `souls loaded … 0 soul(s), revision 2` (harvest and release both written and survived reload); `status`: 0 minions |

**After run 1.** 3b98a5f tried a corpse-removal fix. Then the 2026-12-17 redesign (SPEC sections 1–4)
dropped corpse removal altogether: bodies keep their loot and the game cleans them up. Harvest and raise
only claim the body so it can't be used twice.

## Run 2: 2026-12-17 (install 57a9f90, bodies left alone)

| Check | Result | Evidence |
|---|---|---|
| Load in | **Pass** | `souls loaded … 0 soul(s), revision 2` |
| Harvest | **Pass** | `harvested goblin_warrior: bound into soul slot 1`, no errors. Neal: the body disappears on its own, like normal |
| One use per body | **Pass** | `raise` then `harvest` 13 s after the death (inside the 60 s window): `harvest: no fresh corpse in range` |
| Raise | **Pass** (Neal: "it vanished" on time) | `summoned raised goblin_warrior for 60 s (friendly=true)`; `dismissed raised … time is up` at 61 s |
| Release, triple, fight | **Pass** | Released 120 s, two copies 60 s, all friendly; the hostile goblin died 20 s after it spawned |
| Despawn | **Pass** | Copies `time is up` at 08:54:18, released at 08:55:11 |
| Leash | **Not tested** | Neal ran away but the minions kept up, so they never got 80 m behind. Kept in the code, untested; Neal: fine for now |
| Reload | **Pass** (Neal: "everything is gone") | `souls loaded … 0 soul(s), revision 4`; `status`: 0 minions |

**Learned:** the game removes bodies itself soon after death, which supports the 2026-12-17 move to item
drops. The corpse window must follow the game's despawn time (SPEC section 2).
