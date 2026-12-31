# How the game's own skills unlock recipes

Read 2026-12-28, build 271820. Source: the game's own files, not a probe in game. retoc `to-legacy` of every
`DT_Progression_*` table (32), every `PerksV2` perk (249) and `ST_Skills_Perks`, read against the game's `.usmap`
(`ProgressionBundleRow`: `UnlockQueryString`, `UnlockQuery`, `UnlockedRecipes`; `SkillPerkData.PerkUnlockInfo`:
`AssociatedSkill`, `RequiredSkillLevel`; `SkillPerkModule_Recipes.RecipesToUnlock`). Perk levels were read from the
bytes after `AssociatedSkill`; Runecrafting's Astral Runes at level 3 looks odd, so treat single levels as unsure.

## Two ways, often side by side

1. **Discovery (progression tables).** Almost every everyday recipe appears when you **pick up its ingredient AND use
   its station**, written as readable rules, e.g. `ALL ITEMS[ Bronze Bar ] AND ALL ACTORS[ BP_Crafting_ToolsMeleeWeapons_C ]`,
   `ALL ITEMS[ Raw Trout ] AND ALL ACTORS[ BP_Crafting_Stone_Range_C ]`. A few need a station only (jewellery, food at the
   range). **A skill level shows up only 18 times, always with an item:** `ALL ITEMS[ Adamant Bolt ] AND SKILL LEVEL 35[ Ranged ]`
   (every bolt type), `ALL ITEMS[ Feathers ] AND SKILL LEVEL 3[ Fishing ]` (rods and lures), `ALL ITEMS[ Amylase Crystal ]
   AND SKILL LEVEL 53[ Agility ]`. That's the "found it, and you're good enough" gate.
2. **Skill perks (`SkillPerkModule_Recipes`).** 45 perks unlock recipes directly at a level, shown on the skill page.
   - **Runecrafting, one tier per perk:** Air Runes 1, Water 11, Earth 15, Fire 25, Nature 38, Law 50 (Astral read as 3).
     Text: "Unlocks recipe for Law Runes, craftable at the Rune Altar."
   - **Cooking, a bundle per perk:** Teamonger 14 (3 teas), Amateur Culinaromancer 16 (3 dishes), Adept Culinaromancer 36
     (3 dishes), Yes Chef 40 (the chef's hat).
   - **Single tools or gear:** Magic Focus 39 ("Allows crafting of magic focus at the Blacksmith's Bench…"), Lesser
     potions at 34, Prayer's incense burners and rings, Farming's secateurs and compost bin.
   - **Every skill at 99 unlocks its Skillcape recipe:** "A true showcase of Skill Mastery. Unlocks the ability to craft
     and wear the <Skill> Skillcape."

RuneSchema can do both for us: a recipe's `Discovery` block (`AllItems`/`AnyItems`, `AllActors`/`AnyActors`,
`SkillLevel`, one `All`/`Any` pair; docs/RECIPE-DISCOVERY.md) and a perk's `Recipes` list (skills.schema.json, up to 16).
Neither is tried with our own skill yet.

## Run 1 in game (2026-12-28): a Discovery block with our skill is rejected

The goblin recipe got `Discovery: All [ AllItems [goblin skull], SkillLevel { SKILL_Necromancy, 10 } ]`. At startup:
`[RECIPES][DISCOVERY][REJECTED] No new discovery policy was accepted: Failed to resolve object reference for property
Skill (path='/Game/RuneSchema/Necromancy/Skills/SKILL_Necromancy.SKILL_Necromancy' ...)` (log line 783), and the skill
was created only after it (line 789: `skills | created= 1`). RuneSchema handles recipes before skills, and the order is
fixed inside it. Worse, `recipes | loaded= 1 | updated= 1 | placed= 0`: Neal found no Necromancy tab on the workbench at
all. Back to `Unlock: true`. Next: our own code grants the recipe when both are true (option 1), using the native
unlock RuneSchema calls; the function is not found yet. A Discovery block naming only items should still work, since
it doesn't refer to our skill; untested.

## Probe in game (2026-12-28 11:51-11:55, Tester): what Lua can reach

`recipes` (read-only): after reinstalling with `Unlock: true`, `recipes | ... placed= 1` again and the tab is back
(Neal). `DominionPlayerController.ProgressComponent` is `BP_Components_Progress_C`; `RecipesUnlocked` reads (209
entries, ours among them: `RSRecipe_RECIPE_Necromancy_Soulbearer_Goblin_d643b4596726cb78`), and Lua sees Add, Remove,
Contains, Empty, ForEach on it. `probefns Recipe Unlock` found nothing (the class search misses native classes), so
`recipes` lists the class's functions directly. **ProgressComponent has (73 functions):** `UnlockRecipes(RecipeDatas)`,
`IsRecipeUnlocked(RecipeData, ReturnValue)`, **`HasPickedUpItem(ItemData, ReturnValue)`** (the native pickup history the
"ALL ITEMS" rules use), `UnlockSpells`, `UnlockBuildings`, `OnUnlockedPerk(PerkModule)`, `BP_OnItemFirstPickup(ItemData)`,
`Client_OnItemFirstPickup(ItemData)`, `Client_OnRecipesUnlocked(RecipeDataIds, bFromLoadedState)`,
`MarkRecipeNoLongerNew`, `OnAIKilled`, and more. Plan: the recipe stays placed but `Unlock: false`; our code calls
`UnlockRecipes` once `HasPickedUpItem(family skull)` and the Necromancy level are both true.

## The gate, run 1 (2026-12-28 11:58-12:01, Tester): PASS for the unlock

Recipe `Unlock: false`, our code grants it (`game.unlockRecipe`, `app.checkRecipes`). On entering the world: `recipe gate:
goblin_warrior: skull picked up true, level 99 of 10, unlocked true` (HasPickedUpItem and IsRecipeUnlocked both read;
`recipes | placed= 1`). `forgetrecipe` (Remove from RecipesUnlocked): "forgotten", then within 5 s "unlocked false",
"UNLOCKED", "unlocked true". **Neal: the game's own new-recipe pop-up showed, and the recipe is at the workbench.**
Still to see: a character with no skull or too low a level doesn't get it, and does once both are true.

## The gate, run 2 (2026-12-28, new character modtest1, 0 XP): the "not yet" side

- World entry: `skull picked up false, level 1 of 10, unlocked false`.
- `enemies 3`, three goblins killed, a goblin skull picked up: `skull picked up true, level 1 of 10, unlocked false`. The
  game's own first-kill unlocks and milestone pop-up appeared; not the goblin recipe (Neal).
- `xp 1200` (level 16, the game's own XP curve): `unlocked false`, then `UNLOCKED`, then `unlocked true`.

## The game's skillcapes (read 2026-12-31, build 271820, retoc `to-legacy --filter Skillcape`, decoded with the usmap)

- Per skill: `ITEM_Cape_Skillcape_<Skill>` and `ITEM_Cape_Trimmed_Skillcape_<Skill>` (WearableEquipmentData), each with
  `_MeshData_Male` and `_MeshData_Female` (WearableEquipmentMeshData), recipes `RECIPE_Armour_T0_Cape_Skillcape_<Skill>`
  and `..._TrimmedSkillcape_<Skill>`, a perk `PerkV2_<Skill>_Skillcape` (SkillPerkModule_Recipes, 1 recipe: the plain
  cape), a worn effect `GE_Skillcape_<Skill>`, and journal entries.
- Mesh data: every cape shares `/Game/Art/Skeleton/Armour/M_MED/CapeOfAccomplishment_01/SK_M_MED_CAPE_CapeOfAccomplishment_01`
  (and a female twin); only the material differs (`MI_SkillCape_<Skill>_01`, its own D/N/ORM textures; trimmed adds a Trim
  material).
- Recipes: no ingredients, `SkillUsedToCraft` SKILL_Artisan, `SkillXPAwardedOnCraft` 0, `AchievementUnlockedOnCraft`
  `<Skill>Mastery`, AudioTag Audio.Cloth.
- The trimmed recipe is named on the skill: `SkillData.TrimmedCapeRecipe` (SKILL_Runecrafting). The rule that grants it is
  native and not read yet. RuneSchema's skill schema has no field for it.
- Worn bonuses (ST_ItemBuffs): "small chance" effects (Attack, Ranged, Magic: no stamina cost; Woodcutting, Mining,
  Fishing: instant finish), Artisan "10% chance to not use resources", Runecrafting double runes from Anima Vents,
  Construction free repairs, Farming infinite plant cure, Prayer faster Prayer Point recharge. Description
  (ST_ItemDescriptions): "Congratulations! Reaching level 99 in <Skill> is an astonishing feat. Wear this cape with pride."
