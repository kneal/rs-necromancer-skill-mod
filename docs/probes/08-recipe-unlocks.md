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
