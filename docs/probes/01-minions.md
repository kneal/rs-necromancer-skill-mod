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

This proves the native follower route works from Lua.

### P3b Friendly goblin, through the same follower route

`goblin` builds our own `FollowerDataAsset` (`StaticConstructObject` with `DA_Kalphite_Friend` as
template, outer = the current world), sets lifetime 90 s, cooldown 0 and power level 2, then tries to
point the soft-class `FollowerClass` at the melee goblin. Writing a soft field from Lua is
undocumented, so it tries a class object, a path string, then a soft-path table, reading back after
each. It summons only if the read-back names the goblin.

1. Have no follower out (`dismiss` first if one is). `goblin`.
2. **Look for:** `P3b FollowerClass copied from the template: ... KalphiteFriend` (the read-back works),
   then one `P3b write FollowerClass by ...: no error -> ... MeleeGoblin` line.
3. Then as P3a: `P3b after 1000 ms: FOLLOWER BP_AI_MeleeGoblin_Character_C ... confused=true followsConfuser=true attitudeToYou=0`.
   `hostile`: does it fight the other goblin and never hit you? Does it vanish at 90 s?
- **Pass:** all of that. It proves friendliness comes from the follower system, for any class.
- **Fail, no write sticks:** send the log. Fallback is the Confuse effect with `bShouldFollowConfuser`.
- **Fail, it spawns but attacks you** (`attitudeToYou=2`): friendliness comes from the `KalphiteFriend` class, not the component. Fallback is the same.

## Results

| Date | Game version | Probe | Result | Notes and log lines |
| --- | --- | --- | --- | --- |
| 2026-12-16 | CL-269512 hotfix, UE4SS 4.0.0, RuneSchema 1.0.2 | P1 Kill (hook) | **Fail** | `RegisterHook` on `ProgressComponent:OnAIKilled` registered (`Registered native hook (25, 26)`) but never fired, for a goblin we spawned and for a natural Kebbit. The game doesn't call it through a path UE4SS can hook |
| 2026-12-16 | same | P1 Kill (polling) | **Pass** | Polling `HealthComponent:IsDead()` on AI within 60 m twice a second, logging alive-to-dead once: `P1 DEATH class=.../GiantRat/BP_AI_GiantRat_Character.BP_AI_GiantRat_Character_C PL=1 at (16864, 174910, -1027)`. Gives no killer. Candidate event for later: `HealthComponent:OnDeathEvent()` |
| 2026-12-16 | same | P2 Spawn | **Pass** | Deferred spawn: `P2 before finish: set=true PL=5 skipSave=true`, then `P2 SPAWNED ... PL=5 skipSave=true` with a controller, twice. Instigator came out as the player (`BP_PlayerCharacter_C`). After save, quit and reload: `P2 leftover check: 0 marked goblin(s)` and none seen. Caveat: Neal reloaded at the church after the goblins attacked, so the exact save moment is unconfirmed; M1 rechecks |
| 2026-12-16 | same | Notes | Info | Attitude values seen: Kebbit 1, Magpie and hostile goblin 2. A goblin from plain `SpawnActor` gets PL 1, not 2. `SkillComponent:AwardSkillXP` does not exist in this build (P5 must find the real XP call). `GE_Confuse` defaults: `bShouldFollowConfuser=false`. UE4SS keys are awkward for Neal: probes run from the command file |
| 2026-12-16 | same | P3a Friendly (native follower) | **Pass** | `ToggleFollower(DA_Kalphite_Friend)` from Lua, no freeze. Data asset: `FollowerLifetime=180.0 FollowerCooldown=300.0 FollowerPowerLevel=7 Effect=GE_BlockStaminaRegenPenalty_C`. After 1 s: `FOLLOWER BP_AI_KalphiteFriend_Character_C PL=7 skipSave=true confused=true followsConfuser=true attitudeToYou=0`, 6.6 m away, then 3.0 m (following). Neal: it followed, attacked and killed a hostile goblin (`P1 DEATH ... MeleeGoblin`), **never hit him**, and vanished on its own at 180 s (15:18:29: `Follower=<none> timeLeft=0.0`). The game set `skipSave=true` itself. Notes: `FollowerRealTimeRemaining` read 180.0 the whole time, so it is not a live countdown; the follower's Owner and Instigator are its own controller and itself, not the player |
| 2026-12-16 | same | P3b Goblin follower (soft write) | **Fail: crash** | `StaticConstructObject(FollowerDataAsset, world, 0, 0, 0, false, false, DA_Kalphite_Friend)` worked (`P3b made FollowerDataAsset /Game/Maps/World/L_World.L_World:FollowerDataAsset_2147462494`). Reading `FollowerClass` gave `type=userdata path=?` (the read-back could not name even the copied Kalphite path). Writing it with a UClass reported no error; the next write (a path string) **crashed the game** with no crash report; engine log ends 21:27:07. UE4SS 4.1.0's changelog lists a Lua soft-property fix, so soft fields are off limits on 4.0.0. `goblin` is disabled. Next: P3c, the Confuse effect with `bShouldFollowConfuser` on a goblin we spawn |
| 2026-12-16 | same | P3c Confuse a goblin we spawn | **Fail** | Set `Default__GE_Confuse_C` `bShouldFollowConfuser=true bTakingDamageCanRemoveConfuse=false` (bool writes, no crash; real `Data.Duration=45.0`). Deferred-spawned a goblin (PL 2, skipSave, instigator = player), then at once `GameplayEffectsComponent:InstantiateGameplayEffect(GE_Confuse_C, nil, false)` and `ApplyGameplayEffect(player, player, handle, true)` → `true`. At 1 s and 5 s still `confused=false followsConfuser=false attitudeToYou=2`; it attacked Neal. Suspect: applied in the same frame the goblin finished spawning. Second failed attempt at a friendly goblin (P3b, P3c) |
| 2026-12-16 | same | P3d Goblin through the native follower system (JSON) | **Pass** | `assets/90-probe-goblin-follower.jsonc` patches `DA_Kalphite_Friend`: `FollowerClass` = melee goblin, lifetime 90, cooldown 0, PL 2. RuneSchema summary `assets loaded=2 errors=0`. `follower` → `BP_AI_MeleeGoblin_Character … PL=2 skipSave=true confused=true followsConfuser=true attitudeToYou=0`. Neal: it never attacked him, followed when he ran, attacked the `hostile` goblin as soon as it spawned, then kept running around killing other things. So friendliness comes from the follower system, not the Kalphite class. The JSON lifetime is honoured: Neal saw it vanish after about 90 s. Open: it roams to hunt, so M1 needs a leash or a "stay close" check |

**P3 conclusion (2026-12-16).** A friendly minion of any class comes from `FollowerComponent:ToggleFollower(FollowerDataAsset)`. Runtime Lua can't make the data asset (P3b crashed on the soft-class write), and applying Confuse directly didn't take (P3c). The M1 route is one `FollowerDataAsset` per roster monster: authored in JSON while it can only patch the one existing asset, then cooked in the Unreal editor (or cloned by RuneSchema if it gains non-item clones). `assets/90-probe-goblin-follower.jsonc` is a dev-only probe file and must not ship: it turns the Pharaoh's Sceptre summon into a goblin.
| 2026-12-16 | same | P4a `ToggleFollower` three times, 2.5 s apart | **One at a time** | Call 1 summons a goblin; call 2 dismisses it, and the game treats that as a death (`P1 DEATH … PL=2`; Neal saw it die); call 3 summons a new one. One `FollowerComponent` holds one follower, so three minions need another route (P4b). For M1: a dismissal looks like a death, so it must not count as a kill or a lost minion. `FollowerRealTimeRemaining` read 87.6 after the dismissal, so it does count down, contrary to the P3a note |
| 2026-12-16 | same | P4b Three followers: empty `comp.Follower` (hard object field, `= nil`) before each `ToggleFollower` | **Pass** | No crash. Log: 1, 2, then 3 friendly goblins (`confused=true attitudeToYou=0`); Neal saw three, none attacked him. Only the goblin left in the slot is removed by the component's timer, and that timer is per component, not per summon: it kept 9 s left over from P4a, so goblin C died after about 9 s. Detached goblins A and B stayed friendly for 2 min 20 s (past the 90 s lifetime), never attacked, and `dismiss` (`K2_DestroyActor`) removed both: status then showed only two Kebbits |

**P4 conclusion (2026-12-16).** Three minions at once works: summon with `ToggleFollower`, then empty the component's `Follower` slot. The mod then owns each minion: its own lifetime timer and its own despawn (`K2_DestroyActor`), and never the component's timer. Despawning the one in the slot through `ToggleFollower` counts as a death in the game, so that is not the way to dismiss.
| 2026-12-16 | same | P5a List skills (read-only) | **Pass** | `SkillComponent` is `BP_Components_Skill` on the player controller (`pc.SkillComponent`). 13 records `{SkillData, CurrentXP}`; `GetSkillLevel(SkillData)` works. Function list includes `AddXpFromEvent(XPEventRowHandle, ContextString, Multiplier, bIgnoreModifier)` and `BP_OnSkillXPChanged`; there is no `AwardSkillXP` |
| 2026-12-16 | same | P5b Add 50 XP to Magic (RuneSchema's method: raise `Skills[i].CurrentXP`, then `OnRep_Skills(previous copy)`) | **Pass** | Log `SKILL_Magic XP 0 -> 50, level 1 -> 2, OnRep_Skills called`. Neal: XP and level-up shown in game and on the Skills page. After quitting to the main menu, character select showed Magic level 2 with its XP, and so did the Skills panel after reloading. Saved by the game's normal save, with no explicit save call |

**P5 conclusion (2026-12-16).** A chosen amount of XP lands on a skill and is saved. Still to try before M2: `AddXpFromEvent` with a `Multiplier`, the game's own XP route, which may apply XP bonuses and popups the direct write skips.
| 2026-12-16 | same | P6a RuneSchema `skillFunctionWatch` while casting Surge | **Found** | With words "Spell,Cast", only menu events were logged. With "Ability,Sorcery,Utility", each cast logged exactly one `/Script/Dominion.PlayerModularAbilityComponent:Multicast_SendPayloadForAbility` on `BP_PlayerCharacter_C_….BP_Components_PlayerUtilityMagic`, params `{"AbilityNetId":{"NetId":30},"ActivationId":1}` (then `2`). That is the same function RuneSchema's SpellXP uses (`DragonWildsSkillLoader.cpp`: "each spell cast passes through here on the host"). Then Surge's own graph `BP_SMBG_Surge_C` ran, and `HandleOnAbilityAnimationFinished` fired when it ended. usmap: the component has `PlayerCharacter` and `CurrentAbilityActor`; `ModularAbilityActor.Data` is the spell's data asset (`UtilitySpellData : ModularAbilityData`). Test setup: Magic raised to 23 with 50 `xp` calls, and 100 of each rune from the `runes` helper (`TryGiveItemToPlayer`) |
| 2026-12-16 | same | P6b Our Lua detects a cast: `RegisterHook` on `Multicast_SendPayloadForAbility`, plus a 250 ms check of `CurrentAbilityActor` | **Pass** | Two Surge casts, two pairs of lines. Hook: `P6 CAST (hook) activation=1 … caster=BP_PlayerCharacter_C_2147477649`, so this hook fires (unlike P1's OnAIKilled), but `CurrentAbilityActor` is not set yet at that moment. Check, 50 to 110 ms later: `spell=UtilitySpellData /Game/Gameplay/UtilityMagic/PerkSpells/Surge/USD_Surge.USD_Surge caster=BP_PlayerCharacter_C_2147477649`. For M2: use the hook for timing and the caster, and read `CurrentAbilityActor.Data` on the next tick to learn which spell |

**P6 conclusion (2026-12-16).** We can tell which spell was cast, and by whom. The spell is `PlayerModularAbilityComponent.CurrentAbilityActor.Data`; the caster is the component's `PlayerCharacter`. RuneSchema's `settings.ini` is restored from `.backups/settings.ini.before-p6-watch`.
| 2026-12-16 | same | P7 Per-character data with RSSaves 1.4.0 Lua (`RSSavesReadV1`/`WriteV1`/`ListV1`/`EmbeddedRevisionV1`), owner `kneal.necromancy-probe`; GUID from `PlayerState.OwnerGuid.CharacterGuid.InnerGuid` as 32 hex digits | **Pass** | Character A (`FFC0A5AF…0137`): read `missing`, write `ok` revision 0 → 1 (`count=1 …`), read back `ok`, `embedded missing` (saveGeneration 33). After quitting to the menu and fully restarting: read `ok revision=1 count=1`, **`embedded ok revision=1 saveGeneration=35`**, so the section is in A's own save file. Character B (`59903784…0070`): no sections, read `missing`, so A's data does not leak to B. The API functions are visible in our packaged Lua state |

**P7 conclusion (2026-12-16).** A value written for one character survives a restart, is embedded in that character's save by the game's next save, and does not leak to another character. For M1: read when the character is ready, write with the revision from the last read, and treat `conflict` as "re-read and reconcile". The real mod needs its own owner ID, not the probe's.

## A second follower data asset: where it can come from (2026-12-23, research, no game run)

Every summon goes through `DA_Kalphite_Friend`, re-pointed by `assets/90-probe-goblin-follower.jsonc`, so only one
monster can be summoned per install. Routes checked:

- **RuneSchema `$Clone`: no.** It copies items only (`DragonWildsAssetModLoader.cpp:3398`, "$Clone source must
  derive from ItemData"; the clone path is always `/Game/RuneSchema/<Mod>/Items/`). RuneSchema's Lua helpers have
  nothing that writes an object's soft field.
- **Lua writing `FollowerClass` at summon time: not on this UE4SS.** P3b crashed the game on a soft-field write
  (UE4SS 4.0.0); 4.1.0 lists a fix. The install is still `UE4SS - v4.0.0 - Git SHA #30afe5ff` (UE4SS.log). The
  UE4SS install is shared with the DCC mod, so upgrading it isn't ours alone to decide.
- **Our own cooked `FollowerDataAsset`: possible.** The cooking project can't make one because the class is native
  game code, but a C++ stub module named `Dominion` in `unreal/` can declare it. Unversioned cooking writes fields
  by position, so the stub must match the usmap exactly: `DataAsset { NativeClass }`, `DominionDataAsset
  { PersistenceID: Str, InternalName: Str, bSoftDeleted: Bool, MigrationDataAsset: Object }`, `FollowerDataAsset
  { FollowerClass: SoftObject, FollowerLifetime: Float, FollowerCooldown: Float, FollowerPowerLevel: Int,
  EffectToApplyDuringSummon: Object }` (CL-271820). Tools found: UE 5.6, MSVC Build Tools 14.44, Windows SDK
  10.0.26100. The stub module stays in the cooking project; only `Content/Mods/Necromancy` is packed. Follower data
  isn't one of RuneSchema's native registry lanes, which suggests the game uses it by reference only (unprobed).

## Our own follower data asset in game (2026-12-23 14:13, Tester, Mod Testing): PASS

`big goblin_warrior` (the game's asset, re-pointed), then `big dragon_green` (ours,
`DA_Necromancy_Follower_HatchlingGreen`, cooked from the stub): both came out together, friendly, untargetable,
each glowing its region colour (goblin gold, hatchling orange). Triplicate copied the hatchling. They fought
`enemies 3` together and killed the goblins. **Neal: "everything worked for the most part".** So several kinds of
minion can be out at once, one follower data asset per monster.

Found on the way: **the hatchlings' area attacks hit our other minions.** A hatchling copy's swing took 95 from our
goblin (given back), and a later 78 hit killed it before anything could be given back (`your skull goblin_warrior
died`, killed by a hatchling copy). Hatchlings also hit each other for 110 a swing. Giving health back afterwards
can't undo a killing blow, so splash between minions needs preventing, not repairing (SPEC 5 rule 1).

## Friendly fire: where a hit passes (2026-12-23 14:34, Tester, Mod Testing)

`probedamage` found 11 of the candidates (by class and name from the exe strings and usmap):
`DominionAICharacter:BP_CanDamageEachOther`; `DamageComponent:` `BP_OnWillReceiveDamage`, `BP_OnWillReceivePointDamage`,
`BP_OnDamageReceived`, `BP_OnPointDamageReceived`, `BP_OnAnyDamageReceived`, `CanBeDamagedBy(Instigator) -> bool`,
`ApplyDamageFromGameplayEffect`; `DamageModifier:ModifyDamage`; `DamageFunctionLibrary:ApplyDamage`;
`DamageInflictionComponent:Multicast_ApplyDamage`. All 11 hooked.

**Run 2 (goblin, hatchling and two copies vs 3 goblins): none of the 11 were called,** while the log recorded 7
`OUR OWN` hits and many others during the 30 s watch. (Run 1 was empty because the fight began after the watch ended.)
So a creature's hit goes through native code only, and no Lua hook can stop it before it lands. Wild goblins never
hit each other, so the game does filter its own kind somewhere native.

**Damage modifiers (14:39).** The game's `BP_DamageModifier_ExcludeAIDamage` (read from the cooked asset) overrides
`ModifyDamage(InModifiedAmount, DamageInfo: HealthComponentIncomingDamageInfo, AllTypeDamages, OutOptionalMessageTag)`
and returns 0 when `DamageInfo.Instigator` casts to `DominionAICharacter`. Our minions' `BP_AiDamageComponent`
`DamageModifiers` lists are empty. **Added to a live goblin minion (attempt 1): no effect.** The list read back
`1 [DA_ExcludeAIDamage]`, but a hatchling still hit it for 95 and its `ModifyDamage` was called 0 times in 90 s. Maybe
the list is copied into the native half at spawn. Attempt 2: add it to the class default before summoning.

**Attempt 2 (14:45): PASS, the modifier works when it is on the template.** The damage component is a Blueprint
component; its template is `BP_AI_Biped_Base_C:BP_AiDamageComponent_GEN_VARIABLE` (found from a live goblin's class
chain; shared by every goblin-type creature). With `DA_ExcludeAIDamage` added to it, a goblin summoned after was born
with `1 [DA_ExcludeAIDamage]`, `ModifyDamage` ran 5 times in the fight (amounts 95, 95, 56, 95, 95), and the hatchling
hit that goblin **for 0, twice** (`<- OUR OWN ... for 0`). Wild goblins spawned after got it too, so ours hit them for 0.
So: a modifier must be in place when the creature spawns; one added later is never used. `ModifyDamage` sees only the
attacker (`DamageInfo.Instigator`), not the victim, because one modifier object is shared by every creature that lists it.

## The friendly-fire guard in game (2026-12-23 14:58, Tester, Mod Testing): PASS

`DA_Necromancy_NoFriendlyFire` (ours, `unreal/Scripts/make_modifiers.py`) goes on the class's damage template while
each minion is summoned. The goblin, the hatchling and its copy were all born carrying it (`guard: minion carries it:
true; template off`); the hatchling's template was found too. In `enemies 3`: a copy hit the hatchling **for 0**, no
health had to be given back, our hatchling still killed all three goblins (110, 95), and they still hit it (34).
(First run: Lua's `==` is false for two handles to one object, so the check said false and the guard never came off
the template; fixed by comparing full names.)

A Triplicate copy landed after the 2 s summon timeout while Neal had paused the game: it came out purple (no glow),
unguarded and untracked. Now: 5 s timeout, the guard stays on the template that long, and anything landing later is
removed at once (`summon: a ... landed after we gave up on it`). **Unprobed.**

## Selftest (2026-12-23 15:12, Tester, Mod Testing)

`selftest` runs guard (summon, Triplicate, fight), cleanup, late and expiry by itself. First full run: **35 passed**,
including the guard fight (6 hits on enemies, 0 own damage, all 3 dead, nothing hit Neal) and late-summon removal.
A coroutine runner failed at once: UE4SS refuses game calls from a coroutine's Lua state, so it runs as a step list.
**Dismissed bodies can't be checked from the log:** UE4SS `IsValid`, `KismetSystemLibrary.IsValid` and
`IsActorBeingDestroyed` all still say "there" 1 s and 5 s after `K2_DestroyActor`, while screenshots show no body.
So that check logs `LOOK`, and a screenshot judges it (two screenshots, 15:12 and 15:16: no bodies).

**Selftest player (15:22-15:27):** a hatchling and two copies fought 3 goblins 3 m from Neal. Neal's health fell
95 -> 1, and 90 -> 0.5, with no hit put down to them. `selftest drain`, no fight: **100 -> 1 in 45 s**. Neal was starving,
thirsty and tired, and agrees that's the cause ("very unlikely its the dragons or i'd die": a hatchling hit is 95-110).
So nothing shows splash on players, but drain that fast hides it: the check now measures drain first and says LOOK
"eat and drink first" when it is too fast. `guardme` (guard on the player) is built, not automatic, not needed so far.

**Selftest player, fed (15:32): PASS.** No hunger drain (0.0 a second), no guard on Neal. A hatchling and two copies
fought 3 goblins 3 m ahead (13 hits on enemies): Neal's health stayed **100 -> 100**. One run; the splash didn't reach
the player. `guardme` stays built but off.

**Selftest building (15:38): FAIL.** Beside the starting bench: a hatchling and two copies fought 3 goblins 4 m ahead.
`BP_Crafting_StartingBench` 635 -> 403, `BP_Crafting_Rune_Altar` 38 -> 0. Who hit them isn't known yet: wild goblins
hitting buildings is the game's own behaviour, ours isn't (rule 1). The hit tracker now counts building actors as victims
("BUILDING <name>"). Walls Neal built aren't actors (lightweight pieces): only 3 building actors in the world.

**Building guard (15:41-15:50): FAIL so far.** Putting the guard on standing pieces' `BaseBuildingDamageComponent`: no
effect (bench hit 3 more times, destroyed). Template guard for the bench and altar kinds, then Neal built more: 5 pieces
already had the guard when the selftest looked, yet two hatchlings hit the new rune altar (750 -> 626). Not yet proven
that the altar was one of the 5; `guardBuildings` now names them. If a piece born with the guard still takes damage,
building damage doesn't go through DamageModifiers and this route is closed.

**Building guard (20:50): PASS once.** Neal faced the bench; a hatchling hit `BP_Crafting_StartingBench` **for 0** and
its health held. The guard came from the kind's template (pieces built after 15:4x were born with it) or the live add.
The wooden wall next to Neal looks unharmed in before/after screenshots, but the fight may not have reached it.
Now automatic: `guardBuildings` runs on entering a world and before each summon. Not yet proven: pieces loaded with a
world, before any template carried the guard (reload the world, then `selftest building`).

**Tamed creatures (2026-12-23): not applicable.** Neal: the game has nothing tamed or kept as a pet for this mod to
protect, so rule 1 covers players and their buildings.

**Base-class building guard (2026-12-27): FAIL, and removed.** Added the guard to
`/Script/Dominion.Default__BaseBuildingActor:BaseBuildingDamageComponent` at the main menu (it took: "on"). On entering
the world all 3 pieces still lacked it. The game then crashed twice (UE4SS dumps 21:43:40 during a selftest summon, and
21:48:44 just after a reload); it hadn't crashed before this change. So after a fresh launch, the first world's
standing pieces are unguarded: the case for the skill-menu warning Neal asked for.

**Building warning on the skill page (2026-12-27): PASS.** The page shows `HowToLevel` under the level (not
`Description`). Screenshot: "Raise and summon the dead, and let them fight for you, to level this skill. Careful: their
area attacks can damage nearby buildings." in five lines, not cut off.

## Second Chance refund (built 2026-12-27)
When Second Chance's minion never appears, `refundRaise` gives back the spell's runes (`config.raiseRefund`, which a
test keeps equal to `RuneCost` in spells/10-spells.jsonc), frees the corpse if its body is still there, and shows
"<Monster> couldn't rise here. Your runes were given back" with the P24 pop-up. A failed roll still spends the corpse
(SPEC 2). A failed skull summon's pop-up now says "You keep its skull". `selftest refund` kills a goblin, casts Second
Chance on it from code with the summon forced to fail, and checks the refund line. The game takes no runes for a cast
from code, so the test leaves you 3 runes richer.
- **selftest refund (2026-12-27): 5 passed.** Goblin killed by SetHealth (death seen, "killed by nobody known"; the hurt
  call itself reported "the call failed" yet the goblin died). Second Chance's summon forced to fail: "refund: Earth x2
  back, Nature x1 back; corpse usable again", pop-up sent with the P24 tag. The goblin then landed late and was removed
  ("removed: true"). **Neal: saw the pop-up and got the runes. PASS.**

**selftest longlife, run 1 (2026-12-27): friendly past 90 s.** A goblin summoned for 240 s: friendly at 60 s (7 m away)
and **100 s (12 m)**, past the follower asset's FollowerLifetime 90 s (longest seen before: 98 s). Neal then died
(starving, and a giant rat), and the goblin was dismissed as it should be ("you died"). 150, 200 and 235 s not reached.
- **Run 2 (2026-12-27): PASS, 6 of 6.** Friendly and 4 m away at 60, 100, 150, 200 and **235 s**, then dismissed by
  the test. A minion lasts the 240 s Last Rites can give it, well past FollowerLifetime 90 s. Loose end closed.

## The Garou thane (2026-12-31)

`selftest roster garou_thane` (world class BP_AI_ThaneBeast_Character, follower power 4, the highest of its spawn rows:
1 Rare, 4 Legendary): appears, friendly, glows, carries the guard, template clean, stays 3 m away, 4 hits and 3 kills
in 40 s, never hits you, leaves the list on time: 10 passed; no body left (screenshot). It has 810 health (a goblin
warrior 180). Neal: "garou worked fine people can use as minion but it should be harder to get for that region": on,
as an elite at twice the Ghornfell wisps (10), the Garou skull. After install, the altar recipe and summon: **pass** (Neal: "this all looks good").

## Spawned goblins read IsDead false when dead (2027-01-01 09:19-09:22, Tester, Mod Testing)

`selftest guard` failed "some still alive after 45 s" twice while the log showed the goblins' deaths. A log line
for each goblin still counted alive read, on the wrappers `spawnHostile` returned: `IsDead false, health 0.0, being
destroyed false` (two goblins), while the death scan's `FindAllOf` wrappers had read `IsDead` true. Why the two
reads differ is not known. `game.isDead` now also counts health 0 as dead. The next run: **29 passed, 0 failed**,
all 3 dead in 10 s, nothing left to remove. On 2026-12-23 the same check passed with `IsDead` alone.

## The crash during selftest guard (2026-12-31 17:37:31): the game's own code

UE4SS wrote `ue4ss/crash_2026_12_31_17_37_31.0499310.dmp`; read with the Python `minidump` package (2027-01-01).
An access violation **reading 0x1fffe** (a near-null pointer) at `RSDragonwilds-Win64-Shipping.exe+0x14f064c`, on
the game thread. A scan of that thread's stack below the crash finds only the game's own code (120 return
addresses): no UE4SS, Lua or RuneSchema frames, so the crash was not inside a call our Lua made. There are no
symbols, so the function isn't known. It came with about 10,000 `ProjectPointOnNavmesh() : invalid call` errors
from goblins a failed selftest left behind; the cause is still unproven. Since the cleanup fix, `selftest guard`
(29 passed) and `selftest rites` (5 passed, 2027-01-01 09:22-09:24) ran without a crash.

## The goblin's own follower asset (M6, 2027-01-01 09:50, Tester, Mod Testing): passes

`DA_Necromancy_Follower_Goblin` (commit 5f380be) replaces the M0 probe patch that re-pointed the game's
`DA_Kalphite_Friend` (the Pharaoh's Sceptre's) at the goblin. `selftest summon`: **11 passed, 0 failed**: the goblin
appears as `BP_AI_MeleeGoblin_Ensouled_Character_C`, friendly, glowing, carrying the guard, out together with a
hatchling. Not seen on screen: the Sceptre summoning its Kalphite again (no character has it). The patch is gone from the
install, and a test now fails if any asset file rewrites one of the game's assets.
