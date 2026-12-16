# Probe 01: can we make our own minions?

Probes P1–P7 are defined in `docs/SPEC.md`, milestone 0. Only Neal's in-game results count.

Harness: `mods/Necromancy/ue4ss/NecromancyProbes/` (dev-only; delete before release). Log tag
`[Necromancy:probe]`, so `make logs MOD=Necromancy` shows it. **Throwaway character and world only.**

## How the game makes a friendly monster (found 2026-12-16, before any probe)

The game already has two native ways to turn a monster into a follower. Both were read from the
game's own cooked Blueprints (retoc `to-legacy`, name tables) and the game's `.usmap` for build
CL-269512, not guessed.

**Route A: the follower component (the Pharaoh's Sceptre summon).**
`/Game/Gameplay/UtilityMagic/PerkSpells/Confuse/BP_SMBG_SpawnKalphiteFollower` does
`Caster (DominionPlayerCharacter) -> GetFollowerComponent -> ToggleFollower(DA_Kalphite_Friend)`.
`DA_Kalphite_Friend` is a `/Script/Dominion.FollowerDataAsset` that points at
`/UmbralSands/.../Kalphite_Friend/BP_AI_KalphiteFriend_Character`. From the `.usmap`:

| Class | Fields |
| --- | --- |
| `FollowerDataAsset` | `FollowerClass` (soft class), `FollowerLifetime`, `FollowerCooldown`, `FollowerPowerLevel`, `EffectToApplyDuringSummon` |
| `FollowerComponent` | `FollowerRealTimeRemaining`, `LastDismissTime`, `FollowerDataAsset`, `Follower`, `Handle` |
| `ModularAbilityRequirement_Follower` | `FollowerDataAsset`, `bRequiresFollowerOnCooldown`, `RequirementsTag` |

That is almost our whole minion: class, lifetime, power level, cooldown. Open questions: whether the
friendliness comes from the follower component or from the special `KalphiteFriend` class, and
whether we can make a `FollowerDataAsset` for a goblin at runtime (writing a soft-class field from
Lua is undocumented). RuneSchema notes that calling `FollowerComponent::SpawnFollower` directly
froze two standalone runs (`source/raw/src/Runtime/RegistryBridge.cpp`), so P3a uses `ToggleFollower`,
the call the game's own Blueprint makes.

**Route B: the Confuse spell's effect.** `BP_ConfuseProjectile` (`ApplyConfuseGEToTarget`) does
`target.GetGameplayEffectsComponent -> InstantiateGameplayEffect(GE_Confuse_C) -> ApplyGameplayEffect`.
`GE_Confuse` is a Blueprint subclass of `/Script/Dominion.ConfuseGameplayEffectData`, whose fields
are `bShouldFollowConfuser`, `bTakingDamageCanRemoveConfuse`, `bShouldAgroPulse` and
`AgroPulseRange`. `bShouldFollowConfuser` is the switch behind `DominionAICharacter:ShouldFollowConfuser`.
Exact parameter lists for those calls are logged by the reflect step before we call them.

Also confirmed in the `.usmap`: `DominionAICharacter` has `PowerLevel` (int) and `bSkipSpudStore`
(bool). RuneSchema's own enemy duplicator sets both, plus `RF_Transient`, inside a deferred spawn
(`source/raw/include/Runtime/BuildingPolicy/EnemySpawns.h`).

## Where each name comes from

| Name | Source |
| --- | --- |
| `ProgressComponent:OnAIKilled` (`KilledCharacter`, `Instigator`, `DamageEvent`) | RuneSchema `NativeSummonKillCredit.h` @ `b225c34` |
| `GameplayStatics:BeginDeferredActorSpawnFromClass` / `FinishSpawningActor`, parameter order | RuneSchema `RegionBridgeRuntime.cpp` @ `b225c34`; Unreal 5.6 engine |
| `GetFollowerComponent`, `ToggleFollower`, `DA_Kalphite_Friend` | `BP_SMBG_SpawnKalphiteFollower` name table |
| `GE_Confuse_C`, `InstantiateGameplayEffect`, `ApplyGameplayEffect` | `GE_Confuse` and `BP_ConfuseProjectile` name tables |
| `FollowerDataAsset`, `FollowerComponent`, `ConfuseGameplayEffectData` fields, `PowerLevel`, `bSkipSpudStore` | `RSDragonwilds-5.6.1-269512+++dominion+hotfix-30afe5ff.usmap` |
| `IsConfused`, `ShouldFollowConfuser`, `DominionAiFunctionLibrary:GetAttitude`, `HealthComponent:IsDead` | RuneSchema `SummonAttribution.h` @ `b225c34` |
| `SpawnActor` + `SpawnDefaultController`, finding the player, `K2_GetActorLocation` | DCC spike, proven in game 2026-12-09 |
| Melee goblin class | `make find-asset Q=MeleeGoblin` |

## Running the probes

**Runtime:** UE4SS 4.0.0 and RuneSchema 1.0.2 (updated 2026-12-16; `RuneSchema.log` shows
`[RuneSchema] v1.0.2 loaded` and every plugin at 1.0.2, `RSSaves 1.4.0` on). The 0.9.0.1 folder is
backed up in `.backups/`. DCC is uninstalled from the game for now, so only this mod runs.

1. Game closed: `make install`. Then `make play`, and run `make logs MOD=Necromancy` in another terminal.
2. Make a **new throwaway character and world**. Find an open, flat spot with no enemies.
3. On load you should see `probe harness loaded`, then `entered a world`, then a `status` block and,
   about 15 s later, a long `reflect` block. **Send me the whole reflect block**: it holds the real
   signatures for the next round of probes.

**Triggers.** Each probe has a Ctrl+F key. UE4SS keys didn't fire in the DCC spike, so first press
**Ctrl+F3**. If no `--- status (key)` line appears, use the command file instead. Paste this once into
PowerShell:

```powershell
$p = "C:\Program Files (x86)\Steam\steamapps\common\RSDragonwilds\RSDragonwilds\Binaries\Win64\ue4ss\Mods\RuneSchema\mods\Necromancy\ue4ss\NecromancyProbes\probe-command.txt"
function probe($c) { Set-Content -Encoding ascii $p "$([DateTimeOffset]::Now.ToUnixTimeMilliseconds()) $c" }
```

Then `probe status`, `probe spawn` and so on. Each one runs once, within a quarter of a second.

| Key | Command | Does |
| --- | --- | --- |
| Ctrl+F3 | `status` | Your position, every AI within 50 m (power level, save flag, confused, attitude), your follower component |
| Ctrl+F5 | `reflect` | Logs the signatures again |
| Ctrl+F6 | `spawn` | P2: a goblin 6 m ahead, power level 5, `bSkipSpudStore`, by deferred spawn |
| Ctrl+F8 | `hostile` | A normal hostile goblin 12 m ahead (P3's opponent) |
| Ctrl+F9 | `follower` | P3a: the game's follower route with the Kalphite friend |
| Ctrl+F10 | `dismiss` | Removes everything the probe spawned and toggles the follower off |
| | `leftovers` | P2: lists any power-level-5 goblins in the world |

### P1 Kill

Kill any goblin (`hostile` gives you one).
- **Pass:** exactly one `P1 KILL class=... PL=... at (...) instigator=... fatal=true` per kill.
  `P1 kill repeat` lines are fine; they show the event fired again for the same victim.
- **Fail:** no `P1 KILL` line, `[FAIL] P1 hook`, or `PL=?` / `at nil`.

### P2 Spawn and leave no trace

1. `spawn`. **Pass so far:** `P2 before finish: set=true PL=5 skipSave=true`, then `P2 SPAWNED ... PL=5 skipSave=true`
   with a controller. The goblin should walk and attack you (it is hostile: that's expected here).
2. `spawn` again, so two are alive. Then save via the game menu, quit to the menu, and reload the world.
3. **Pass:** about 5 s after loading, `P2 leftover check: 0 marked goblin(s)`, and no goblins where they stood.
- **Fail:** `[FAIL] P2 BeginDeferredActorSpawnFromClass` (send me the line), `set=false`, or any
  `P2 LEFTOVER` line after reload.

### P3a Friendly, the game's own way

1. `follower`. First line: `P3a ToggleFollower signature: ...`. If it says `not calling it`, stop and send the log.
2. **Look for:** `P3a after 1000 ms: FOLLOWER BP_AI_KalphiteFriend_Character_C ... confused=... followsConfuser=... attitudeToYou=...`.
3. Walk around: does it follow? Then `hostile`: does the Kalphite attack the goblin, and does it ever hit you?
4. `status` while it's out, wait for it to time out (note `timeLeft`), then `dismiss` if it's still there.
- **Pass:** a follower spawns, follows, fights the goblin, never attacks you, `attitudeToYou=0`.
- **If the game freezes** after `P3a calling ToggleFollower`, that is the result. Kill the game and tell me.
- If `DA_Kalphite_Friend not loadable`, your copy may lack the Umbral Sands content. Tell me.

This proves the native follower route works from Lua. The next round (P3b) points the follower at a
goblin, or applies the Confuse effect with `bShouldFollowConfuser`, using the signatures from the reflect block.

## Results

| Date | Game version | Probe | Result | Notes and log lines |
| --- | --- | --- | --- | --- |
| 2026-12-16 | CL-269512 hotfix, UE4SS 4.0.0, RuneSchema 1.0.2 | P1 Kill (hook) | **Fail** | `RegisterHook` on `ProgressComponent:OnAIKilled` registered (`Registered native hook (25, 26)`) but never fired, for a goblin we spawned and for a natural Kebbit. The game doesn't call it through a path UE4SS can hook |
| 2026-12-16 | same | P1 Kill (polling) | **Pass** | Polling `HealthComponent:IsDead()` on AI within 60 m twice a second, logging alive-to-dead once: `P1 DEATH class=.../GiantRat/BP_AI_GiantRat_Character.BP_AI_GiantRat_Character_C PL=1 at (16864, 174910, -1027)`. Gives no killer. Candidate event for later: `HealthComponent:OnDeathEvent()` |
| 2026-12-16 | same | P2 Spawn | **Pass** | Deferred spawn: `P2 before finish: set=true PL=5 skipSave=true`, then `P2 SPAWNED ... PL=5 skipSave=true` with a controller, twice. Instigator came out as the player (`BP_PlayerCharacter_C`). After save, quit and reload: `P2 leftover check: 0 marked goblin(s)` and none seen. Caveat: Neal reloaded at the church after the goblins attacked, so the exact save moment is unconfirmed; M1 rechecks |
| 2026-12-16 | same | Notes | Info | Attitude values seen: Kebbit 1, Magpie and hostile goblin 2. A goblin from plain `SpawnActor` gets PL 1, not 2. `SkillComponent:AwardSkillXP` does not exist in this build (P5 must find the real XP call). `GE_Confuse` defaults: `bShouldFollowConfuser=false`. UE4SS keys are awkward for Neal: probes run from the command file |
| 2026-12-16 | same | P3a Friendly (native follower) | **Pass** | `ToggleFollower(DA_Kalphite_Friend)` from Lua, no freeze. Data asset: `FollowerLifetime=180.0 FollowerCooldown=300.0 FollowerPowerLevel=7 Effect=GE_BlockStaminaRegenPenalty_C`. After 1 s: `FOLLOWER BP_AI_KalphiteFriend_Character_C PL=7 skipSave=true confused=true followsConfuser=true attitudeToYou=0`, 6.6 m away, then 3.0 m (following). Neal: it followed, attacked and killed a hostile goblin (`P1 DEATH ... MeleeGoblin`), **never hit him**, and vanished on its own at 180 s (15:18:29: `Follower=<none> timeLeft=0.0`). The game set `skipSave=true` itself. Notes: `FollowerRealTimeRemaining` read 180.0 the whole time, so it is not a live countdown; the follower's Owner and Instigator are its own controller and itself, not the player |
