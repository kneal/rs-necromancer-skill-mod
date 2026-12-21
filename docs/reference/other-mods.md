# What three other mods taught us (2026-12-20)

Neal downloaded these from CurseForge. We read them and never ran them. **Everything here is unproven for us** until a
probe passes in Neal's game. These are facts about the game in our own words. Don't copy their code, art or text:
Summoning is "All rights reserved", and no licence was found in the other two downloads.

| Mod | What we read |
|---|---|
| Summoning Skill 1.4.0 (Josh Long) | Its Lua, readme, package file list, and the names its bench and dragon packages refer to. **Not seen:** its RuneSchema build-menu file, a separate download |
| Slayer Reimagined 1.1.2 | Parts of its Lua: kill credit, XP, retirement, messages |
| Dragon Mounts 0.8.5 | Package file names only. It has no Lua, so there was little to learn |

Summoning was built and tested on game build CL-248854 and ours is CL-269512, so check names against our `.usmap` first.

## 1. Our own bench is possible (P26, route B)
Summoning ships a working custom bench, the Summoning Obelisk. How it is put together:
1. A packaged actor that is a child of the game's basic bench, `/Game/Gameplay/World/Stations/BP_Crafting_StartingBench`,
   with its own model.
2. A packaged build piece (`BuildingPieceData`) that points at that actor and reuses the Rune Altar's derived data.
3. A RuneSchema `buildings/` file that puts the piece in the build menu (30 Stone). **It is a real packaged piece, not
   a `$Clone`**, so it should avoid the "clone lifetime was lost" failure that stopped route A.
4. The recipes. Summoning waits for the game to fill the bench's cached list, then swaps in its own from Lua.

**Do differently:** for step 4, RuneSchema's docs give the bench its own row in `DT_CraftingStationsDataTable`, set on the
packaged actor. That needs no Lua, and our row and recipe already loaded in P26. Summoning's author notes that writing a
plain object into the cached recipe sections crashed the game, because they hold soft references.

**What we need:** stand-ins for the game's classes in our `unreal/` project. UE 5.6 is installed; the build is untried.

## 2. Monsters rising from the ground
- An AI's data has `SpawnActionClass` (`AIDataAsset`, in our `.usmap`): an action played when it spawns.
- The game has `/Game/Gameplay/AI/Generic/DAA_Humanoid_RaiseSpawn`, which plays a "Spawn Montage". Skeletons have
  ready-made children, such as `DAA_Skeleton1H_RaiseSpawn` with `AM_NPC_1H_Skeleton_Spawn_Outofground`.
- Summoning's notes say the game's own follower Buddy rises from the sand this way, so it works on followers.
- Goblin data names no spawn action, and a skeleton's animation may not fit a goblin. **Try a skeleton minion first.**

## 3. Protecting players from minions (SPEC rule 1)
Making a minion friendly may not be enough. Summoning found attacks that skip the usual check:
- **Delayed area attacks** (`DelayedDamage`, `DelayedDamageInflictionComponent`): it calls `IgnoreActor` for each player.
- **Beams** (`Laser`): it adds the player class to `ActorClassesToExclude`.
- **Everything else:** a damage modifier on each player's `DamageComponent.DamageModifiers` cancels hits from followers.
- Never replace the AI argument of `GetClosestPlayer`; its author reports a crash.

Goblin melee is unlikely to need this. **Test it before any monster with area attacks becomes summonable.**

## 4. Minion behaviour
- `ThreatSystemConfig.RadiusWithinSightCanCauseEnterCombat` sets how far away a minion picks fights. Summoning uses 20 m
  in place of 100 m. A smaller radius could stop minions running off; a larger one could help Scout (P19).
- When a follower's time runs out, the game only stops it following. The body stays as a friendly wild creature, so
  orphans must be removed (rule 2). Wait for several checks: a new minion can briefly read as not following.
- `FollowerDataAsset.FollowerLifetime` can be set from skill level just before the summon.
- **Scout warning:** Summoning found that a teleported fighting dragon was put straight back by its combat AI, and one
  teleport left it 1.6 km away. This is a real risk for P20.

## 5. Kills and XP
- Slayer credits a kill if the player is in the victim's `Controller.ThreatSystem.DamageInstigators`, so it counts
  anyone who did damage. Ours reads the killing blow (P13). This is a possible fallback, and useful for co-op (M6).
- It hooks `BP_DominionAICharacter_C:BP_OnDeath`. Our `OnAIKilled` hook never fired, so this could replace our death poll.
- Items have `ConsumeXpEvent` and recipes `OnCraftXpEvent`, which let the game give the XP and show its own pop-up.
  Ours works from Lua now, so this is only worth trying if it breaks.

## 6. Interface
- **Countdown icon:** none of the three has one as a toolbar icon. Slayer builds its own on-screen panel from the game's
  `/Game/UI/Panels/WBP_Panel`, a possible fallback. The game's food and potion icon is still ours to find.
- **Skills menu:** a modded skill's level list can be empty, because the game indexes only its own perks. Summoning fills
  it when the skill is selected. Worth checking for Necromancy.
- **Messages:** `NotificationsSubsystem:DispatchTextNotification`. Ours already work (P24).
- **Level-up:** Slayer plays the game's beam, `/Game/Art/VFX/Library/Character/NS_SkillLevelUp_v02`.

## 7. Removing the mod
- Both skill mods take care here. Summoning has an uninstall mode that strips its items, recipes and skill, and refunds
  benches with `DestroyDueToDeprecation`. RuneSchema's cleanup already did this job for us in P14.
- If RuneSchema is removed too, nothing cleans up. An uninstall mode is the likely answer if that test fails.
- Slayer retires itself if the game's `ESkill` list ever gains "Slayer". We could do the same for Necromancy.

## 8. Faster, safer testing
- **Timers:** Summoning reports that a fast `LoopAsync` crashed the game's Lua, because its callback runs on another thread
  that shares our Lua state. **Correction (same day): we were never exposed to this.** RuneSchema's own loader
  (`scripts/packages-loader.lua`) already runs `LoopAsync` on the game thread for the scripts it starts. We now call
  `LoopInGameThreadWithDelay` directly anyway, so a reload can stop its timers.
- **Hot reload:** Summoning reloads its Lua without a restart during development, after cancelling its old timers
  (`CancelDelayedAction`). UE4SS's own restart can't be used
  for a script RuneSchema loads, so ours swaps its own files. See P32 in `docs/probes/06-test-loop.md`.
- **None of them automates launching or input,** so they don't answer the test loop question. Quick Launch (P30) covers the
  launch.
- **Clash:** Dragon Mounts ships its own copies of the game's main loot table (`DT_LootDropTable`), which our drops are
  added to, and of `WBP_SpellBookScreen`. Test with it before release.

## Probes to run, in order
| Probe | Question | Pass when |
|---|---|---|
| P30 | Quick Launch: **passed 2026-12-20** | The game opens Tester in Mod Testing by itself |
| P31 | Replace both `LoopAsync` timers | Summoning, dismissing and XP work as before |
| P32 | Hot reload | A changed Lua message appears without a restart, and each command still runs once |
| P33 | Packaged bench | It is in the build menu, shows only our recipe, crafts it, and holds after a restart |
| P34 | Rising from the ground | A skeleton minion rises, then follows and fights |
| P35 | Area attacks | A minion's area attack does no damage to the player |

P31 and P32 speed up or steady the test loop. P33 and P34 come after M3. P35 comes before the first monster with area attacks.
