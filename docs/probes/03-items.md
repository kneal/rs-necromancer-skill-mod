# M3 probes: the item loop

Game: Steam build 27443598 (usmap `...+++dominion+hotfix-30afe5ff`), UE4SS 4.0.0, RuneSchema 1.0.2.
Single player, throwaway character. Results confirmed by Neal unless marked otherwise.

## P8: items exist (2026-12-17)
- `items` gave the Wraith Ember x4, Goblin Skull x1 and Soulbearer Goblin Skull x1. RuneSchema: assets
  loaded=5, created=5, errors=0. Neal: "All of them were given".
- Still to confirm: icons and names in the bag, stacking.
- Dropping a Wraith Ember: it vanished much faster than most dropped items. Not investigated
  (probably the donor's despawn time).

## P11: using a Soulbearer skull summons its monster (2026-12-17/18, pass)
The skull is consumed on use (Neal: "It did disappear once used"). Detecting the use, as a solo host:

| Attempt | Hook | Result |
|---|---|---|
| 1 | `InventoryComponent:RemoveItemByData` (RuneSchema RegistryBridge observes it) | never fired on use |
| 2 | `OnConsumeSuccess`, found on `ConsumableItemInterface` | **crashed the game on use**. Never hook an interface function |
| 3 | `InventoryController:Server_UseItemFromInventory` (RuneSchema GameplayEventFeed) | registered, never fired: a solo host uses items without the server RPC |
| 4 | `LocalPlayerInventoryAudioManager:HandleOnItemUse` (exe strings, Dominion Audio/Inventory) | **fires on use** with one argument, a `DelayedItemAction` struct |

`DelayedItemAction` fields (usmap): SourceInventory, TargetInventory (weak objects), SourceSlotIndex,
TargetSlotIndex, ActionType (EItemActionType), Delay.

Run 2 (commit f9778a3) read the slot when HandleOnItemUse fired. It works for other items:
`ITEM_Consumable_GoblinPack x3`, then `x2`; `ITEM_Resources_AnimalBone x3` (bury bones). But for the
single Soulbearer skull the slot was already **empty**: the last of a stack is gone by then. Next:
also hook `HandleOnStartItemUseDelay` on the same manager (fires as the animation starts), remember
the slot there, and summon on HandleOnItemUse.

Run 3 (commit e00b377): **pass**. Neal: "omg it worked. the goblin appeared". Both audio events
fire in the same instant as the animation starts (start delay 0.01 s).

Timing: the summon waits for the crush. Neal tuned it with `summondelay` (2026-12-18): 1.0 s was
early, 1.6 s "was perfect" (the spawn itself adds about 0.26 s). Now the default in config.lua.
This hook belongs to the local player, so it can't see other players' uses: multiplayer (M7) needs
another route, probably RuneSchema's consumable bridge.

### Use animation
- Run 1, `DT_Consumable_Montages:Necromancy_Summon` pointing at the Firesprite spell cast: only the
  hand glow showed and the arm stayed still.
- Run 2, the Wardstone touch (`AM_PlayerM_Interact_Wardstone` / `_Crouch`): the arm raises and the hands
  crush the item. Neal: "all the animations to raise the hand and item were perfect".
- Neal: potions and better food show a buff icon with a countdown near the toolbar. Worth copying
  later, e.g. for a summon's remaining time.
- Neal's idea: show the skull, not the crystal, being crushed. Needs a cloned montage with our prop. Later.

## P9: goblin drops (2026-12-18, pass)
A `raw/` `$Patch` + `$Append` to `DT_LootDropTable:MeleeGoblin` failed at load: "Failed to resolve
object reference for property SpawnedItemData (necromancy_goblin_ember)". RuneSchema applies raw
patches at PostEngineInit (DragonWildsRawTableLoader::OnFinalizeLoad), before its assets loader
creates our clones (DragonWildsMainLoader.cpp registers raw at 1940, assets at 1944). So a loot row
can't name a `$Clone` item. Neal chose real ground drops (2026-12-18). Cooking ItemData would need the
game's C++ classes in our editor project, so instead: the game's own
`LootDropComponent:BP_AddAdditionalLootDrop` (exe strings), adding to `AdditionalLootDrops`
(Array<AdditionalLoot {PlayerToMagnetizeTo, AdditionalLootItem}>, usmap). Each monster's drops are rolled
once, 2 s after it is first seen (config.lua rates; not our minions), and added to its loot. The
function's parameters are logged at world entry: run 1 logged `(ItemData: ItemData, Amount: Int,
PlayerToMagnetizeTo: Controller)`; Amount was missing from the call (fixed in 0722751).

Run 2 (`dropall`, then `enemy`): "drop: goblin_warrior will drop its ember (additional loot now 1)",
then "... its skull (... now 2)". **Pass.** Neal killed it: it dropped a Goblin Wraith Ember and a Goblin
Skull on the ground, both named right, both picked up. Real rates (50% / 10%) still to be felt in play.

## P10: the Soulbearer recipe and craft XP (2026-12-18, pass)
- Run 1, Rune Altar (`RuneAltar` row, new "Necromancy" category): RuneSchema placed it (placed=1,
  errors=0), but the altar's screen has no way to switch to a new category. Neal: can't reach it.
- Run 2, the workbench (`CraftingTable` row, "Necromancy" category): **pass**. Neal crafted several
  Soulbearer skulls from ember + skull and used them in combat: "I think it worked perfectly".
- `station` read the workbench's cost from `BUILDPIECE_CraftingStation_Basic` (4 Ash Logs) and the
  altar's from its own data (12 Stone, 4 Rune Essence).
- Still open: Necromancy XP for crafting; a custom station of our own (Neal: "we'll just need a
  custom bench at some point").

### Craft XP
- Run 3: `SkillUsedToCraft` in the recipe file failed to resolve (our skill doesn't exist when recipes
  load) and RuneSchema dropped the whole recipe (placed=0, errors=1). Never put a reference to our own
  RuneSchema-made objects in a recipe file.
- Run 4: set at world entry from game.lua instead (it took: "SkillUsedToCraft now SKILL_Necromancy,
  XP 10"), plus `SkillXPAwardedOnCraft: 10`. Neal crafted several: no XP (still 61232), no popup.
  Vanilla capes crafted for comparison showed no XP popup either.
- Run 5: `InventoryController:Client_OnCraftingResultHandler` registered; params
  `(Result: EnumProperty, Recipe: RecipeData, Count: Int)`. The `proberecipes` probe
  (FindAllOf("RecipeData") plus field reads on each) **froze the game** (frame counter stopped); removed.
  Never scan every object of a big class on the game thread.
- Run 6: **pass**. "crafted: RSRecipe_RECIPE_Necromancy_Soulbearer_Goblin_... x1 (result 0) <- goblin_warrior
  soulbearer skull", "+10 Necromancy XP (craft), now 61242" (from 61232). A vanilla cape logged
  "crafted: RECIPE_Armour_T0_Cape_EarlyAdopter x1 (result 0)" and gave no Necromancy XP. Neal saw the XP
  popup right after crafting. Result 0 is a success.

## P13: kill credit (2026-12-18, pass)
The game records the killing blow on the victim: `DominionAICharacter.AiDamageComponent.FatalDamageInfo`
{KilledBy (weak object), KilledByText, KilledByPowerLevel, bIsSet} (usmap). On each nearby death the mod
reads KilledBy; if it is one of our minions, +10 x the victim's power level (SPEC 3). Every nearby
death logs "death: <class> killed by <who> (<text>)".

Run 1: **pass**. Neal's own kill: "killed by BP_PlayerCharacter_C_... (Tester)", no XP. His minion's kill:
"killed by BP_AI_MeleeGoblin_Character_C_... (Goblin Warrior) <- your minion", "+20 Necromancy XP
(kill)". Neal also checked a shared fight (he hit it, the minion finished it): credit
goes to the killing blow, as intended. "I think this works as expected." Note: one `enemy` spawn stood stuck and the minions ignored it; a fresh spawn was fine.

## P12: summon effect (2026-12-20, pass)
Neal's idea: the mounts' materialize effect. Asset list: `/Game/Art/VFX/Library/Spells/Mount/NS_Teleport_Mount_In`
and `_Out`. `_In` plays where every minion appears (summon, raise, triplicate); `_Out` where one is removed
(dismissed or expired). Spawned with NiagaraFunctionLibrary:SpawnSystemAtLocation, as DCC does. Unprobed.
Neal would love monsters rising from the ground, but doesn't expect it to be realistic.
- Run 1: effects show. Neal: the disappear "looks really good"; the appear started after the goblin existed.
- Run 2: take the follower at once, hide it (SetActorHiddenInGame), reveal after 0.5 s (`appeardelay`).
  Neal: it appears, disappears during the effect, then reappears; 0.5 s is fine if it only appeared once.
- Run 3 (2026-12-20): hide it as it is created (NotifyOnNewObject on roster classes, bHidden). Still appears,
  vanishes, reappears.
- Run 4 (2026-12-20): also look every 10 ms and log each step. Same result, and the log shows why:
  `spawn watch hits=1, hidden at birth=1`, then `hidden already=false` when we took the follower 136 ms and
  60 ms after ToggleFollower. The spawn undoes the hide before `FollowerComponent.Follower` is set.
- Neal chose effect first, no hiding (2026-12-20). The effect plays where the monster is expected and the
  monster is called 0.5 s later (`appearLeadSeconds`, `appeardelay`). We don't know how the game picks the
  spot, so each landing is measured relative to the player and used for the next effect. The first summon
  after a launch has no measurement yet, so its effect still plays when the monster lands.
  Log: `landing: ... from the character: ...; from the camera: ...; effect missed by N cm`.
- Run 5 (2026-12-20): the landing spot can't be predicted. From the character, in cm: forward 733 right 173,
  then forward -136 right -325; the second effect was logged 1001 cm off. Neal: only the first summon "did it
  properly", the one whose effect played on the goblin as it landed (105 ms after the call).
- Decision: do that every time. No hiding, no aiming; look every 10 ms so the effect isn't a tick late, as it
  could be in run 1.
- Run 6 (2026-12-20, pass): three summons, effect 105, 77 and 27 ms after the call. Neal: "super consistent now".
- A third summon at level 54 was refused by the minion cap (2), as designed.
- Bug found and fixed (1eeae32): a skull given during the 1.6 s wait (stack 12 -> 11 -> 12) cancelled the summon.

## P23: a skull's monster stands where you look (2026-12-20, works, not used)
Neal's idea. `ToggleFollower` takes no location, so the monster was moved right after it landed: a
`LineTraceSingle` from the camera (arguments from UE4SS's LineTraceMod), at most 15 m from the player, one
straight down for walkable ground, then `K2_TeleportTo` and the P12 effect.
- Log: three of three moved. Landed 5.4, 6.0 and 5.3 m from Neal; moved to 6.5, 15.0 and 12.2 m.
- **Neal: "I don't like it, we should use the first design."** Reverted: skulls use the game's own spot, with
  the effect on the monster as it lands (P12).
- He sees it as a template for a Scout-like spell (SPEC section 2, "Spell ideas we aren't using", and P20).
  The code is in commit `c0c2565`: `aim.lua` with its tests, `game.lookSpot` and `game.standAt`.
- Not checked: walls, slopes, water, roofs, and whether a moved minion stays and fights there.

## P24: on-screen warnings (2026-12-20, pass)
Refused summons (level too low, minion limit) now also show a message on screen, for skulls and Second Chance,
through `Client_DisplayTextNotification` with an empty tag, as RuneSchema calls it.
- **Pass when** `warn` shows "Goblin Warrior needs Necromancy level 10", and a third skull with two minions out
  shows "You can only have 2 minions at your level".
- **To match the game's own warning:** `axe` gives a stone axe; hit an oak with it. The game has a
  `PH_FirstHitOakTreeWithStoneAxe` hook, so that pair is a known case. Log: `notification: <function> tag=<tag>`.
  No line means the game shows that warning another way.
- Other candidate for the tree's symbol: the hit "floaties" (`EFloatiesType` Resisted; symbols in
  `/Game/Materials/DefaultTextures/T_Damage_Floaties_Types`). They belong to a hit on a target, so they may
  not suit a summon that never happens.
- Run 1 (2026-12-20): `warn` with an empty tag was sent without errors, but Neal saw nothing. Hitting an oak
  with the stone axe showed him "a warning and a hint"; none of the three watched functions fired.
- Unpacked from the game (retoc, name tables): `FTN_Generic` maps tags to texts, including
  `UI.Notification.DamageModifier.WeakWeapon.Hatchet` with `BetterAxeNeeded`. The hint is
  `PH_FirstHitOakTreeWithStoneAxe` -> `FTUE_NeedStrongerAxe` ("Acquiring better tools").
- Run 2 (next): `warn 1` to `warn 4` send our text with four tags from that table; `warn fixed` sends the
  game's own axe text as a control. If only `fixed` shows, our text is the problem; if nothing shows, the call is.
- Run 2 (2026-12-20): `warn fixed` showed the game's own axe warning (Neal: "you need a more powerful axe"), and
  `warn 1` showed our own text with the same tag. Kept as the default tag. 
- Run 3 (2026-12-20, pass): the minion limit warning in real play, a third skull with two minions out. Neal: "it
  worked". The level warning shares the code but needs a stronger monster to see in play (M5).

## P14: removing the mod (2026-12-20, removal passes; reinstalling loses progress)
Setup: Tester in Mod Testing, with our three items in a crate (`station crate`), embers and skulls in the bag, both spells
on the wheel, Necromancy at 62062 XP. `dw.py uninstall Necromancy` with RuneSchema and RSSaves left in, then a normal load.
- **Neal:** "the game had no reference to our skill but all my normal stuff still existed".
- **Character, compared with the backup.** Gone: the two item stacks in the bag, the skill, both selected spells and the
  Soulbearer's potion entry (184 s left; our cloned skull counts as a potion). Every other skill's XP and every other
  bag item is unchanged. Our ids stay in `ItemsPickedUp`, `RecipesUnlocked` and `SpellsUnlocked`; no visible effect.
- **World.** No trace of our items left (4 references before). Buildings: `unresolved=0`.
- RSSaves stored what it took from the character: `kept-skills` (62062 XP), `kept-items` (both stacks and their slots) and
  `kept-progress` (recipe, spells, wheel slots). RuneSchema's docs say lost items do not come back, so check on reinstall.
  Nothing similar was found for the crate's contents.
- Not tested: removing RSSaves or RuneSchema as well, saving with a minion out, or multiplayer.

### Reinstalling (one run, 2026-12-20): Necromancy progress and items are lost
- RuneSchema 1.0.2, RSSaves 1.4.0. Mod installed again, no backup restored, Tester loaded.
- **Neal:** "everything came back like a fresh install. No items, no levels".
- At world entry (21:26:14) `Tester.json` on disk had everything back: 62062 XP, both stacks in their slots, both spells
  on the wheel (`Save cleanup | ... saves updated=1`). At 21:27:38 the running game had level 1, 0 XP (`skill`).
- After a normal exit the file had 0 XP and no items, and the `kept-*` sections were gone, so nothing can retry.
- **Likely, not proven:** RSSaves restores the file after the game has read the character, and the game's next save
  overwrites it. That is RSSaves' code, not ours. Check on a second character before reporting it.
- Our own RSSaves section `kneal.necromancy` survived removal and reinstall. Storing the XP there and giving it back at
  world entry would protect the skill level without relying on RSSaves' restore. Items would still be lost.

## P25: Necromancy XP survives removing and reinstalling the mod (2026-12-20, pass)
The highest XP seen is kept in our RSSaves section (`xp=` line, checked every 10 s). 10 s after entering a world, if the skill
has less, the difference is given back once and a message shows. The wait keeps a character that is still loading from
being read as 0 XP. Up to 10 s of XP before an exit can be missed by our copy. Items are not covered.
- **Test:** `xp 62062`, wait 15 s, exit; uninstall, load, exit; reinstall, load, wait 15 s.
- **Pass when** Necromancy is back at level 54 with "Your Necromancy level 54 has been restored", and stays after a restart.
- **Log:** `souls loaded ... 62062 XP kept`, then `restored 62062 Necromancy XP: the skill had 0, now 62062`.
- **Result (pass).** With the mod out, the skill was gone from `Tester.json` and our `xp=62062` line survived. After the
  reinstall: `restored 62062 Necromancy XP: the skill had 0, now 62062`; Neal: "it said level 55 restored" (62062 XP is
  level 55). After another restart, Neal: "still level 55 and no message this time".
- This is the second character load after a reinstall where the skill started at 0 (P14 was the first), so the RSSaves
  restore problem repeats, though both were on Tester.

## P26: the Ossuary Altar, our own bench (2026-12-20, desk research only; nothing run in game)
**Looks possible.** Sources: RuneSchema 1.0.2 docs and source, the game's `.usmap`, and `BP_Crafting_Rune_Altar` unpacked
with retoc.
- A bench's recipes come from `CraftingStationComponent.CraftingDataRowHandle` (table + row) on the placed actor. It
  also has cached copies (`CraftingDataRowCached`, `CachedLabeledRecipes`, `ValidRecipes`).
- A RuneSchema `$Clone` of a `BuildingPieceData` gets its own name, icon, cost, menu entry and saved identity, but shares
  the source's actor class, so by itself it opens the source's recipes.
- **Route A, no new Unreal actor (try first):** `$Clone` the Rune Altar piece, add our own row to
  `DT_CraftingStationsDataTable` with `raw/`, and have `game.lua` point the row handle at it on placed actors whose
  `BuildingPieceData` is our clone. A different model would also be set from Lua, using a mesh the game ships.
  Unknown: whether the placed actor's `BuildingPieceData` is the clone (also after a reload), and whether the handle can
  be changed before the caches fill. RuneSchema refreshes shop caches with a native function found by fingerprint, for
  vendors on clients only; Lua can't call it. Never set the handle on the class default: that changes every Rune Altar.
- **Route B, a cooked actor (RuneSchema's documented way, used by the Coinage mod):** a child of the game's bench
  Blueprint with our row on its component. Our Unreal project needs stand-ins for `/Script/Dominion` classes (a C++
  module) and the parent Blueprints at the same paths. UE 5.6, MSVC 14.44 and the Windows SDK are installed here; a
  module build has not been tried. Stand-ins stay out of git and out of the pak.
- Either way: test removing the mod again with an altar placed (P14 had none).
- Game models that could fit: `SM_Dragons_Arena_Altar_01v1`, `SM_Altar_02v1` to `06v1`, `SM_Coffin_01v1`,
  `SM_Sarcophagus01`, with `SM_Skull_01` or `SM_BonePile_01` on top. Not looked at yet.

### P26 run 1: route A (built 2026-12-20, open)
`buildings/10-ossuary-altar.jsonc` clones the Rune Altar's entry, `raw/20-ossuary-altar.jsonc` adds the row
`NecromancyOssuaryAltar`, and the Soulbearer recipe is on both that row and the workbench. `game.lua` changes the row in
UE4SS's BeginPlay pre-hook, only when `BuildingPieceData.PersistenceID` is `RuneSchema:Necromancy:ossuary_altar`.
Passed outside the game against a mock altar only.
- **Test:** `station altar` twice, `items`; build one Ossuary Altar and one Rune Altar; open both; craft; restart; repeat.
- **Pass when** ours shows only the Soulbearer recipe and crafts it, the Rune Altar is unchanged, and both hold after a
  restart.
- **Log:** `altar at start, before/after`, `altar starting`, then `altars` for what each one points at.
- **Run 1 result (2026-12-20 21:56, RuneSchema 1.0.2): fail, before the bench itself could be tested.** RuneSchema made the copy
  (`buildings loaded=1 created=1 errors=0`, 21:56:05.701), then lost it 0.4 s later, before any world was loaded:
  `[BUILDING-ASSET][INVALID] ... key='ossuary_altar' clone lifetime was lost; registration refused`, 52 times by the time
  we looked, then `Building world recovery timed out`. It also skipped its save cleanup for that load
  (`enabled building identity is unresolved`).
- The other half loaded: `raw updated=2`, `recipes placed=2` (workbench and our row), `altar hook: registered`.
- The message means `GetValidBuilding` found neither its handle nor the rooted object in its slot. Why is unknown. Our Lua
  only reads altars. The building loader and `WeakObjectHandle.h` are the same in our source copy (`b225c34`) and 1.0.4
  (`02aee56`), so updating is not expected to help.
- **Next, one launch:** RuneSchema's `verbose = true`, plus a second copy made from the sawhorse its own docs use. If both
  are lost, building copies don't work on this setup, and route A stops there.

### P26 run 2: any building copy is lost (2026-12-20 22:02, main menu only). Route A stops.
- With `advancedLogging = true` (not `verbose`, which is another feature's setting), both the altar and a copy of the sawhorse
  RuneSchema's docs use were made and kept (`[RETAINED] ... root=true`, 22:02:43.02), then both reported
  `clone lifetime was lost` at 22:02:43.594, still at the main menu.
- So RuneSchema 1.0.2 building `$Clone`s don't survive on this setup. Cause unknown; worth reporting to its author, with
  Neal's OK. The row and recipe half worked (`Placed Recipe ... into DT_CraftingStationsDataTable.NecromancyOssuaryAltar`).
- The BeginPlay row switch never ran in game, so it is still unproven. Its code is in commit `79f7734`; the mod no longer has it.
- **Decision:** the workbench stays M3's bench. The Ossuary Altar moves after M3: route B (a cooked bench loaded with
  `Asset`, which doesn't use a clone), or route A again if RuneSchema fixes copies. The Summoning Skill mod ships a bench
  built this way: see `docs/reference/other-mods.md`.

### P26 run 3: copies are still lost on RuneSchema 1.0.7.3 (2026-12-29 19:20, Tester in Mod Testing). Route A ends.
- Only the Rune Altar `$Clone` (display name "Ossuary Altar"), no row, no Lua. `buildings loaded=1 created=1 errors=0`
  (19:20:56.377), then `[BUILDING-ASSET][INVALID] owner='Necromancy' key='ossuary_altar' clone lifetime was lost;
  registration refused` at 19:20:56.821, 48 times, with `RS-BLD-016 Building world assets not ready`, then
  `RS-BLD-022 Building world recovery timed out` (19:21:31.882). Save cleanup was skipped for 'Mod Testing'
  (`RS-WORLD-003 ... World preflight incomplete`); native loading went on.
- Everything else loaded: assets 52, recipes 35 placed, skills 1, spells 6, 0 errors.
- Third failed try at a building copy, so per the three-attempt rule we stop route A. The file was removed and the mod
  reinstalled (diff SAME). **Next: route B**, a cooked station registered with `Asset`.

## P27: route B, our own cooked piece (built 2026-12-29, step 1 of 3)
Sources: RuneSchema `STATIONS-AND-RECIPES.md`, `buildings.md` and `DragonWildsBuildingModLoader.cpp` @ `a53ff04`; the
usmap; the game's cooked `BUILDPIECE_CraftingStation_Rune_Altar` and `DA_BuildPieceCatalogue_Default`, read with
retoc. RuneSchema re-finds an `Asset` piece by path for each world (it doesn't keep a copy alive), so the P26 failure
shouldn't apply.
- `unreal/Source/Dominion/Public/BuildingPieceData.h` stubs the class (24 fields). `Scripts/make_buildings.py` makes
  `/Game/Mods/Necromancy/Buildings/BUILDPIECE_Necromancy_OssuaryAltar`: its own PersistenceID, the Rune Altar's actor,
  placement data and icon, and the Prop tag. The cooked file reads back with the game's layout (nothing left over).
- `buildings/10-ossuary-altar.jsonc` holds the names, cost (12 Stone, 5 Undead Bones), XP (35, the Rune Altar's
  event), stability `Prop`, `Unlock`, and the menu slot: "Tools, Weapons & Armour" on page 1, the Rune Altar's section.
- **Test:** load Tester, open the build menu's Crafting page, find the Ossuary Altar, place one, open it, restart, check
  it's still there.
- **Pass when** the log has no `[BUILDING-ASSET][INVALID]` and the buildings summary has `errors=0`, the piece shows
  with its name, cost and Rune Altar icon, places, opens the Rune Altar's recipes (expected for step 1), and survives
  a restart.
- **Run 1 (2026-12-29 19:36, Tester): fail, but the piece itself loaded and was kept.** RuneSchema refused it at the
  stability check: `[BUILDING-STABILITY][MISSING] 'BUILDPIECE_Necromancy_OssuaryAltar' references row 'None'`, then
  `override rejected: stability profile table is unavailable` (`buildings loaded=0 errors=2`). `Overrides.Stability`
  only edits a link the piece already has. The world load then warned `[SAVE-CLEANUP][BUILDINGS][BROKEN-MOD]`.
- **Fix:** the cooked piece now links `/Game/Gameplay/BaseBuilding/StabilityProfileDataTable`, row `Prop`, exactly as
  the Rune Altar's does (same import). The editor holds a stand-in table at that path (made by the script, git-excluded,
  not packed: checked in the pack index); the override is gone from the jsonc.
- **Run 2 (2026-12-29 19:47, Tester): step 1 passes (Neal).** `buildings loaded=1 created=1 errors=0`, no
  `[BUILDING-ASSET]` errors, save check `unresolved=0`. Neal: the build menu "looks correct" (name, cost), they built it
  twice, it "does take the right ingredients and outputs them when destroyed", and "the alter still exists" after
  reloading Tester. As expected for step 1, a placed one says "Rune Altar" and opens the Rune Altar's recipes: the
  world and interact names live on the actor (RuneSchema `buildings.md`), and it is still the game's actor.

## P28: our own altar actor, row and look (built 2026-12-29, P27 steps 2 and 3 together)
Neal (2026-12-29): go straight to our own altar, using the reference images, with the game's art as the guide so it
doesn't look out of place. Sources: the usmap; the game's `BP_Crafting_Rune_Altar` read with retoc; UE 5.6 engine
source (`UnversionedPropertySerialization.cpp`, `SavePackage2.cpp`, `PackageHarvester.cpp`, `ObjectResource.cpp`);
RuneSchema `blueprints.md`, `buildings.md`, `STATIONS-AND-RECIPES.md` and `DragonWildsBlueprintModLoader.cpp` @ `b225c34`.
- **The actor.** `unreal/Scripts/make_ossuary_altar.py` builds `BP_Necromancy_OssuaryAltar`, a child of the game's
  Rune Altar (stand-in at the game's path, not packed). Its base mesh is our own dais (`unreal/Art/OssuaryAltar/
  make_dais.py`, Blender): two stone tiers with a carved seal, star and runes at the front. On it, by path only, game
  props laid out in `layout.json`: two Heart Shrine bases as pillars, a gravestone as the altar slab, the Death Temple's
  necromantic seal podium behind, skulls, a bone pile, eight candles with 12 green candle flames (the game's
  `SM_VFX_XPlane` and `MI_VFX_Fire_Candle_Green`, placed like `BP_SM_Candle_01_v1_Lit`'s), and two green lights. Its
  inherited CraftingStation is overridden (matched by the Rune Altar's node guid) to point at our row. Collision box
  135 x 135 x 78 cm.
- **Cooked layouts differ from the game's, found and fixed.** Our editor's engine and the game's order some classes
  differently: of 9,735 classes and structs compared, 115 differ, among them StaticMeshComponent (the game adds
  `bPLAForceISMGrid`), StaticMesh (`StaticMeshMinLodOverride`) and the light components (`LightFunctionDetailMode`,
  `CastDynamicShadowsDetailMode`). Cooked data names fields by position, so without a fix every part's materials and
  transform would be read one slot off. `tools/cooked_layout.py` (run after `dw.py cook`, before `dw.py pack`)
  renumbers each export's property header to the game's order by class and name, using the editor's own dump
  (`unreal/Scripts/write_layouts.py`) and the usmap, and stops on a missing field, a change of order, or a value whose
  struct differs. 24 tests. It changed only the altar (31 exports) and the dais (1); every earlier asset matched.
- **Two editor bugs, fixed:** a default object's native part is only saved if a field points at it (the stand-in base
  class now has the game's `Collider` and `StaticMesh` fields), and the stand-in meshes at game paths must be saved, or
  the cook drops every part's mesh.
- **Checked outside the game:** decoded with the game's usmap, both from the cooked files and back out of the packed
  container: the dais, box size, every part's mesh, position, rotation and scale, the flames' material, the lights'
  radius and brightness, and our row on the CraftingStation. The pak holds only `Mods/Necromancy` (verified by retoc).
- **Data:** `raw/20-ossuary-altar.jsonc` adds the row `NecromancyOssuaryAltar` ("Ossuary Altar", linked to our piece);
  all 35 soulbearer recipes move to it from the workbench; `blueprints/10-ossuary-altar.jsonc` names the crafting part;
  `buildings` adds `Overrides.Names.World`. Perk and item text now say "Ossuary Altar". `station ossuary` gives its cost.
- **Unknowns for the run:** whether the Rune Altar's crafting screen shows our single Necromancy category (it couldn't
  switch to a new one on the Rune Altar's own row in P10); whether the look-at prompt reads the actor's or the crafting
  part's name; light brightness (untuned); and whether the game props collide (they don't, by design: only the dais and
  box do).
- **Run 1 (2026-12-30 20:51, Tester): fails (Neal).** Loaded clean: `buildings loaded=1 created=1 errors=0`,
  `recipes placed=35 errors=0`, `raw updated=2`, no errors. Built from the build menu and named "Ossuary Altar", but
  opening it shows the **Runecrafting** screen (a rune slot, "Rune type x99"; screenshot). The build-menu icon is
  still the Rune Altar's (expected: ours isn't made yet). Cause, from the game's cooked stations (retoc): every
  station opens its screen through `HUDUISubsystem:GetCraftingAPI` and `ToggleCraftingUIVisibility`, and the screen
  type is the station script's choice (RuneSchema `DragonWildsNpcLoader.cpp` reads `ShowCraftingUI`'s `Type`,
  `EWidgetType`). The Rune Altar's script picks Runecrafting whatever its row; our child inherits that script. Its
  InteractionComponent and CraftingStation hold nothing else that differs from the workbench's.
- **Run 2 (built 2026-12-30): the Cooking Bench as the base, a tab per region (Neal).** Stations compared:
  Workbench, Armour, Jewelry, Mystic Forge, Tools and Fletching V2 fire the first-workbench tutorial hooks; the Weapon
  Bench and the old Fletching Bench delete themselves as retired (only for that exact class); the Cauldron and Stone
  Range are timed processing stations. The Cooking Bench and the Pottery Wheel are children of the Weapon Bench, with
  the ordinary crafting screen and neither problem. Neal picked the Cooking Bench.
  - Our actor is now its child: its stove (`SK_Cooking_Range_01`) and three effects hidden (not visible, hidden in
    game, not started); its Mesh, which the Cooking Bench hides 100 cm aside, shown at the centre with our dais and
    QueryAndPhysics collision (as the Rune Altar and the workbench set it; the Weapon Bench's line leaves it at the
    base's); InteractionBox (the aim box, on the Weapon Bench) and the collider sized to the dais; our row on the
    CraftingStation override. Part ids from the cooked Weapon Bench and Cooking Bench; the stove's template keeps an
    old name in the game (`BuildingSkeletalMeshComponent_0`), so the stand-in's does too. Parts are added in reverse
    of the game's field order (the editor lists the newest first), or `cooked_layout.py` stops.
  - Checked outside the game: decoded with the game's usmap after the layout fix (all of the above), and all 19
    imports from game packages name real exports of the extracted game packages (the station table not extracted).
  - Recipes: one tab per region, named as its wisp, in region order: Brynmoor 6, Ghornfell 7, Fellhollow 13,
    Umbral Sands 9 (no Dowdun Reach monster is in the roster yet). A test checks both.
  - **Unknowns:** whether four new tabs all show (P10 showed one new tab on the workbench); whether the hidden stove
    still blocks (its collision is the class default, as the game's sets none); the Cooking Bench's buff event
    (delicious food) on our crafts, expected harmless; the look-at name.
- **Run 2 result (2026-12-31, Tester): crafting passes (Neal).** Loaded clean (`buildings loaded=1 created=1
  errors=0`, `recipes placed=35 errors=0`). Opening the altar shows the ordinary crafting screen, and crafting works:
  `crafted: RSRecipe_RECIPE_Necromancy_Soulbearer_Goblin_... x1 (result 0) <- goblin_warrior soulbearer skull`.
  Only the Brynmoor tab shows, as expected: Tester has picked up goblin skulls only, so the recipe gate unlocks the
  four goblin recipes and nothing else, and a tab with no unlocked recipe stays hidden. No stove or flames show, the
  dais blocks the player, and the look-at prompt reads "Ossuary Altar" (Neal). It persists after a reload and still
  crafts. With every skull given (the `skulls` test command; a given item counts for HasPickedUpItem, and all 31 other
  recipes logged UNLOCKED), all four region tabs show and "look good" (Neal). **Run 2 passes.**
- **Build-menu icon (2026-12-31, installed 11:56): shows (Neal).** Our own SpriteCook picture
  (`T_Icon_Building_OssuaryAltar`, art/icons/spritecook-assets.json) replaces the Rune Altar's in the B menu. Neal
  would like it to look more like the built altar.
- **Icon v2 (2026-12-31, installed 12:16): shows and "looks right" (Neal).** Described in words from a screenshot of
  the built altar (slab on two carved pillars, rubble between, pointed gravestone with a skull relief, a skull,
  white candles with green flames, round platform, green pentagram seal); only the text went to SpriteCook.
  **P28 passes: the Ossuary Altar is done.**

## P29: the Necromancy Skillcape, step 1 (built 2026-12-31)

Plain and trimmed capes as RuneSchema clones of the game's Runecrafting capes (their look, for now), our names and text,
the donor's worn effect and its Runecrafting-99 wear rule cleared (`GrantedEffects: []`, `SkillPerkRequiredToEquip:
null`), `$WearableBridge: true`. Free recipes at the Mystic Forge under "Enchanted Capes", `Unlock: false`; the recipe
gate grants the plain one at level 99 (`recipe gate: skillcape: ...`), `trimcape` grants the trimmed one for this test.
A level-99 perk "Necromancy Skillcape" on the skill page. Unknowns: whether `null` clears an object field; whether our
"Enchanted Capes" joins the game's tab or makes a second; whether the clone equips and shows on the character; whether
the craft logs our Necromancy XP (it shouldn't matter, the game gives capes 0).
- **Run 1 (2026-12-31, Tester): crafts and wears (Neal).** `recipe gate: skillcape: UNLOCKED` at entry; `assets errors=0`,
  `recipes placed=37 errors=0`. The forge built from `forge`'s materials and was in the B menu. The cape crafts, can be
  worn and looks like a cape, so `SkillPerkRequiredToEquip: null` cleared the Runecrafting wear rule. Two faults: it sits
  in a second "Enchanted Capes" tab, and it shows +0 melee, ranged and magic defence (the game's capes have Defense 2 in
  DT_WearableEquipment). The 99 perk's icon should be the shared T_Icon_Skills_Capes_Global (Neal).
- **Run 2 (installed 2026-12-31): plain cape only,** Category "Category.Enchanted.Capes" (the label's key) and its stats
  row named outright; the trimmed one unchanged, to compare. The perk takes the shared cape icon.
- **Run 2 result (Neal, screenshot): stats pass, tab fails.** The plain cape shows +2 melee, ranged and magic defence like
  the game's capes, so a clone loses its stats row until it is named. The key made a third tab labelled
  "CATEGORY.ENCHANTED.CAPES": RuneSchema's Category never matches the game's own label, by text or by key, and AddTo has
  no other way to name one (recipes.schema.json: Category or Array only). The trimmed cape now names its row too.
- **Run 3 (2026-12-31, Tester): step 1 passes (Neal: "all that works").** Both capes in one "Necromancy Capes" tab at
  the Mystic Forge, +2 melee, ranged and magic defence each, craft and wear; `trimcape: unlocked`; `assets errors=0`,
  `recipes placed=37 errors=0`. Left for step 3: the look (still Runecrafting's symbol); Neal: black, our symbol, white
  and green trim.
- **Step 3, our look (built 2026-12-31).** Our textures (art/capes/necromancy_cape.py: black cloth, our skill icon as the
  symbol with a green glow; plain: bone-white border, thin green line; trimmed: green border with bone-white chevrons;
  our own normal and ORM maps, since the game's carry the Runecrafting symbol's relief) in the layout measured from the
  Runecrafting cape's colour map. Cooked MI_Necromancy_Skillcape(_Trim)_01, parent the game's
  /Game/Materials/Character/Garment/M_Cape_TwoSided by path (texture parameters only, no shaders of its own: 162-byte
  export), and four WearableEquipmentMeshData (stubbed from the usmap) naming the game's cape models; the items name
  them. Decoded with the game's usmap; the parent and both models exist in the game's files. Unknowns: whether the
  parent accepts our parameters at runtime (our ExpressionGUIDs differ from the game's), and how well the measured
  layout lines up on the model. The bag icon is still Runecrafting's.
- **Step 3 result (2026-12-31, Tester): the capes pass (Neal: "I like the capes, they look good").** Worn, the plain
  cape shows black cloth, the bone-white border and our skull on the back (screenshot): the game's parent takes our
  instance's textures. Neal: the bag icons should look like our capes. Since: our own icons, drawn from each cape's
  colour map onto a cape shape in the game's icon framing (art/capes/cape_icons.py).
- **Bag icons (installed 2026-12-31): pass (Neal: "everything looks great").** Step 3 is done. Left: step 2 (when the
  trimmed cape unlocks; `trimcape` grants it for now) and step 4 (the worn bonus; the tooltip already promises it).
- **Step 4, the worn bonus (2026-12-31, Tester, level 99): passes by selftest.** game.wornItems reads the loadout as
  RuneSchema's skill loader does (LoadoutComponent, InventoryComponent:GetItemSlots, Item:BP_GetItemData). Found: the
  array comes back to Lua as a plain table, not a TArray (ForEach was nil). `cape` lists slot 0 head, 1 body, 2 legs,
  **3 the cape** (`/Game/RuneSchema/Necromancy/Items/necromancy_skillcape_trimmed...`), 6 fire runes: slots are
  ELoadoutSlot. `selftest cape` with the trimmed cape on: `PASS its time is 223.5 s (cape on: a quarter longer)`,
  i.e. 178.8 s (goblin, level 99) x 1.25, set through the same minionSeconds as play. An earlier run with the loadout
  unreadable fell back to 178.8 s and logged why: no bonus, no error. Not run in game: wearing no cape (unit tests).
- **Step 4 in play (2026-12-31): passes (Neal: summoning "gave me the longer timer with my cape equipped", and
  without it "worked as expected too").**
- **Step 2, the trimmed cape's rule (2026-12-31).** Read from the game's code (exe build 271820, disassembled; a research
  pass, not run): USkillPerkComponent, on a skill reaching its MaxLevel and on every spawn/load, counts the skills at
  SkillData.MaxLevel; with 2 or more it calls ProgressComponent.UnlockRecipes on each maxed skill's
  SkillData.TrimmedCapeRecipe. RuneSchema clears that field on our skill, so ours follows the rule in Lua:
  rules.trimmedCapeReady (Necromancy at max and 2+ skills at max), checked in the recipe gate with game.skillLevels
  (GetSkillLevel and SkillData.MaxLevel). `selftest trimcape` on Tester: `6 skill(s) at max (SKILL_Woodcutting,
  SKILL_Ranged, SKILL_Attack, SKILL_Magic, SKILL_Prayer, SKILL_Necromancy)`, recipe taken away, then
  `recipe gate: trimmed cape: UNLOCKED`, 3 passed. Not run in game: the locked case (only Necromancy at max; unit tests).

