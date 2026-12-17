# Necromancy skill: spec

A new 1–99 **Necromancy** skill for RuneScape: Dragonwilds. Monsters drop pieces of their souls; you
craft them into a soulbearer skull and use it to summon that monster to fight for you. The grind is the
point: harder monsters drop less, cost more to craft and repay it when you summon them.

Inspired by how Princess Donut fights in *Dungeon Crawler Carl*: summon a monster, then multiply it.

Status: M0 done (2026-12-16); M1 in testing. **Redesigned with Neal 2026-12-17** around items and
crafting instead of hidden fragment counts and soul slots. Numbers marked *(tune)* are first guesses and
live in data files, never in code.

## 1. The loop

1. **Kill.** Monsters drop a **soul fragment** of their kind as normal loot: almost every kill for easy
   monsters, less often for harder ones. Rarely they also drop a **skull** of their kind.
2. **Craft.** At an **Ossuary Altar**, combine fragments and one skull of the same monster into a
   **soulbearer skull** of it. Your Necromancy level decides which monsters you can craft.
3. **Summon.** A soulbearer skull is a consumable, like food or a potion. Put it on your toolbar and
   use it: the monster appears beside you as your minion for a limited time, and the skull is used up.
   The summon should look like it: a use animation on your character and the monster appearing with
   an effect, not just popping in.
4. **Multiply.** Cast **Clockwork Triplicate** from the Spellbook on a minion to add two temporary
   copies.

Fragments, skulls and soulbearer skulls are ordinary items. They stack, sit in chests and can be dropped
or traded like food and potions. The game saves them, so the mod keeps no save data of its own.

The moment to build toward: farm Abyssal demons for fragments and a skull, craft one, carry it to a
boss, summon it, triple it, then rupture the copies as they run out.

## 2. Spells

| Spell | Level | What it does |
| --- | --- | --- |
| **Second Chance** | 1 | Tries to raise the nearest fresh corpse within 10 m *(tune)* as your minion, for half the normal time. Works 25% of the time at level 1, rising to 60% at 99 *(tune; Neal raised it from 15% after M2 testing)*. One try per corpse, by anyone in the party: it's used up whether the raise works or not |
| **Clockwork Triplicate** | 45 | Adds two temporary copies of one minion, so three fight. 30 s, or 60 s from level 75 |
| **Soul Rupture** | 60 | Detonates your copies for area damage. Never hurts players, buildings or minions |

- **Second Chance** (decided with Neal 2026-12-17) gives a new player something from the first kill:
  luck and speed, where skulls are planning and reliability. Bodies vanish soon after death, so it's
  cast in the moment. The fresh window must not outlast the body: tie it to the game's own
  `AiDeathComponent.DespawnTime` (usmap), not a fixed 60 s.
- Spells cost runes and have cooldowns *(tune)*. Triplicate has the longest cooldown, 5 minutes to start.
- Copies have 40% of the original's health and damage *(tune)*. A copy can't be copied or raised.
- More spells that strengthen what you summon come later. Before designing them, look at how many
  spells and abilities Melee and Magic have and how they unlock, and match that shape.
- Display names come from `spells/*.jsonc` only, so any name can be changed in one place. Code and
  asset IDs use neutral names: `Raise`, `Triplicate`, `Rupture`.

## 3. Progression

| Level | Unlock |
| --- | --- |
| 1 | Second Chance; craft and summon power level 1 monsters |
| 10 / 20 / 35 / 50 / 65 / 80 | Craft and summon power level 2 / 3 / 4 / 5 / 6 / 7 |
| 40 / 65 / 90 | 2 / 3 / 4 minions at once (1 before that) |
| 45 | Clockwork Triplicate |
| 60 | Soul Rupture |
| 75 | Triplicate lasts 60 s |
| 99 | Boss skulls |

Copies don't count against the minion cap, so the most one player can have is 4 minions + 2 copies.

**XP** *(tune)*, where PL is the monster's power level. Like other skills, there's more than one way
to earn it, and fighting pays best:

| Action | XP |
| --- | --- |
| Craft a soulbearer skull | `5 × PL` (small) |
| Summon from a skull | `15 × PL` (a bit more) |
| Raise a corpse (Second Chance) | `10 × PL` if it works, `3 × PL` if it fails |
| Your minion or copy kills a monster | bonus `10 × the victim's PL` |

High-level summons must always beat farming rats. Kills made by minions also credit the player in
the normal combat way.

## 4. Drops and recipes

| Power level | Example | Fragment drop | Skull drop | Fragments per skull | Lasts |
| --- | --- | --- | --- | --- | --- |
| 1 | Giant rat | 90% | 35% | 3 | 2 min |
| 2 | Goblin warrior | 85% | 30% | 4 | 2 min |
| 3 | Dire wolf | 70% | 22% | 5 | 3 min |
| 4 | Abyssal demon | 60% | 18% | 6 | 4 min |
| 5 | Zogre | 50% | 15% | 8 | 5 min |
| 6–7 | Hellhound, Kalphite guardian | 40% | 10% | 10 | 5 min |
| Boss | Velgar, Imaru, Kalphite queen | Decide in M5 | | | 1 min |

All of it *(tune)*. A first goblin skull takes about 5 kills on average; fragments are the
slower part, so spare skulls pile up. **Neal, 2026-12-17: spare skulls are fine for now.**

- **Raised corpses** last half as long as the same monster summoned from a skull.
- The **Ossuary Altar** is a crafting bench. If a new bench proves too hard, the recipes go on an
  existing bench first and the altar comes later.
- **It has to feel strong.** A summoned monster keeps its real attacks, health and power level.
  Nobody farms a weak copy twice.
- **Ideas parked from the first design**, to decide after M3: mastery (cheaper skulls after many
  summons), a refund of fragments when a minion survives its time, and feeding a spare skull to a
  living minion for more time.

**No farming loops:** minions and copies never drop fragments or skulls and never leave a usable
corpse. Nothing may return more than it cost.

## 5. Rules that must never break

1. Minions never target or damage players, other minions, tamed creatures or buildings. This
   includes area attacks.
2. Minions are never saved into the world. No orphans after quit, crash, death or reload.
3. Removing the mod never stops a character or world from loading, even with our items in
   inventories and chests.
4. The host decides everything: kills, corpse claims, spawns and XP. Clients only ask.
5. A soulbearer skull is used up only after its monster has spawned. If spawning fails, the player
   keeps it.
6. Minions are dismissed on owner death, disconnect, world exit, or when more than 80 m away and
   unable to catch up *(tune)*.

## 6. What we know about the game

Checked 2026-12-16 against RuneSchema source commit `b225c34` (2026-12-11) and the
`dungeon-crawler-carl` spike notes. **Re-check after every game or RuneSchema update.**

**M0 results replace the leads below** where they differ: see `docs/probes/01-minions.md` (kills by
polling, friendly minions through `ToggleFollower` and a follower data asset, XP through
`OnRep_Skills`, casts through `Multicast_SendPayloadForAbility`, saves through RSSaves). Bodies are
left alone since the 2026-12-17 redesign, so `AiDeathComponent:Despawn` is no longer needed.

### Proven in game (Neal's DCC spike, 2026-12-09)

- `world:SpawnActor(class, location, rotation)` followed by `SpawnDefaultController` gives a working
  monster that walks and attacks. A `BP_SpawnPoint_*` on its own spawns nothing.
- Working Lua patterns for logging, loading assets and finding the player are in
  `../dungeon-crawler-carl/mods/DungeonCrawlerCarl/ue4ss/DCCDungeon/Scripts/main.lua`.

### Documented in RuneSchema, not yet tried by us

- `skills/` can create a skill from JSON alone (`NewSkills`), with perks that unlock spells.
- `spells/` can create spells from JSON (`NewSpells`). It arrived in RuneSchema **1.0**. Neal's README
  lists 0.9.0.1 installed, which has no `spells` loader.
- `raw/` can append items to creature loot tables without replacing them.
- The bundled save service (`J4SSavesReadV1` / `J4SSavesWriteV1`) stores up to 128 KiB of mod data per
  character, with revision checks. Adapter: RuneSchema `source/rssaves/examples/character_section.lua`.
- Lua packages live at `mods/Necromancy/ue4ss/Necromancy/Scripts/main.lua` and need no `mods.txt` line.

### Seen in RuneSchema's code, needs a probe

| Need | Lead |
| --- | --- |
| Detect a kill | `/Script/Dominion.ProgressComponent:OnAIKilled` with `KilledCharacter`, `Instigator`, `DamageEvent` (`bIsFatalHit`). It can fire once per credited player, so dedupe by victim |
| Make a monster friendly | The game has a native confused-follower state: `DominionAICharacter:IsConfused`, `:ShouldFollowConfuser`, and `/Script/Dominion.FollowerComponent` with a `Follower` field. **How to switch it on is unknown** |
| Check it's friendly | `/Script/Dominion.DominionAiFunctionLibrary:GetAttitude(AI, Target)` returns `0` for friendly |
| Several minions | `FollowerComponent.Follower` holds one actor. RuneSchema accepts several components on one player, so plan on **one component per minion** |
| Kill credit | RuneSchema credits a minion's kill to you when its `Owner` and `Instigator` are your character, exactly one of your `FollowerComponent`s enrolls it, and it is friendly, confused and following |
| Keep minions out of saves | Set `bSkipSpudStore = true` on the actor **before** spawning finishes |
| Set power level | Set the numeric `PowerLevel` property **before** spawning finishes. Needs a deferred spawn |
| Remove a corpse | `/Script/Dominion.AiDeathComponent:Despawn` |
| Award XP | `/Script/Dominion.SkillComponent:AwardSkillXP`. JSON XP sources only give fixed amounts, and ours vary by power level |
| Know a spell was cast | Unknown. Set `skillFunctionWatch = "Spell"` in RuneSchema's `settings.ini` and read the log |

RuneSchema also ships a cooked-Blueprint route for summoning items (`docs/SUMMONING-AUTHORITY-BRIDGE.md`).
It needs Unreal cooking, so it's the fallback.

Known monster classes (confirm with `make find-asset`):

- `/Game/Gameplay/AI/GoblinFaction/MeleeGoblin/BP_AI_MeleeGoblin_Character.BP_AI_MeleeGoblin_Character_C`
- `/Game/Gameplay/AI/GoblinFaction/ShieldGoblin/BP_AI_ShieldGoblin_Character.BP_AI_ShieldGoblin_Character_C`
- `/Game/Gameplay/AI/GoblinFaction/RangedGoblin/BP_AI_RangedGoblin_Character.BP_AI_RangedGoblin_Character_C`

## 7. Architecture

```
mods/Necromancy/
  mod.json
  skills/10-necromancy.jsonc      the skill, its perks and unlock levels
  spells/10-spells.jsonc          the spells: names, icons, costs, cooldowns
  items/, recipes/, raw/          fragments, skulls, soulbearer skulls, the altar, loot drops
  quests/, npc/, dialogue/        the intro quest (M6)
  ue4ss/Necromancy/Scripts/
    main.lua                      startup and wiring only
    config.lua                    every number marked (tune)
    roster.lua                    one row per monster, data only
    rules.lua                     level gates, minion cap, durations, XP. Pure Lua, no game calls
    corpses.lua                   kill tracking and one-use claims (Second Chance)
    minions.lua                   spawn, friendliness, timers, dismissal
    souls.lua                     M1 only: a stand-in soul store until skulls are items (M3)
    game.lua                      the ONLY file that touches Unreal objects or function paths
```

- `rules.lua`, `roster.lua` and the logic in `corpses.lua` and `souls.lua` must run outside the game, so
  pytest can test them. Use the `lupa` package with Lua 5.4.
- Keeping all game calls in `game.lua` means a game patch breaks one file. It also makes a move to
  Jagex's official modding tools (planned for the first half of 2027) realistic.

A roster row:

```lua
{
  id = "goblin_warrior",           -- permanent: saves use it
  name = "Goblin Warrior",
  class = "/Game/Gameplay/AI/GoblinFaction/MeleeGoblin/BP_AI_MeleeGoblin_Character.BP_AI_MeleeGoblin_Character_C",
  powerLevel = 2,
  role = "melee",                  -- melee | ranged | support | distract
  enabled = true,                  -- false until it passes the M5 checklist
  -- optional overrides: fragments, dropChance, skullChance, seconds, boss
}
```

From M3 the mod saves nothing of its own: the items are the save. Until then, M1's stand-in soul
store saves per character through RSSaves.

## 8. Milestones

Each one ends with Neal testing in game on a **throwaway character and world**. Don't start the next
until he confirms.

### M0: setup and probes

1. Update UE4SS and RuneSchema (1.0.2 or newer; UE4SS 4.0.0 or newer). The game install is shared with
   the DCC mod, so Neal does the update, then checks that mod still loads.
2. Copy `config.example.ini` to `config.ini` if it's missing, then run `make schemas`, `make doctor`, `make test`.
3. Write small, separate probes behind debug keys and record results in `docs/probes/01-minions.md`
   with date, game version, pass or fail, and log lines:

| Probe | Pass when |
| --- | --- |
| P1 Kill | Killing a goblin logs its class, power level and position once |
| P2 Spawn | A goblin spawns with a set power level and `bSkipSpudStore`, and is gone after save, quit and reload |
| P3 Friendly | A spawned goblin follows you, attacks another goblin and never attacks you. **Biggest risk** |
| P4 Three at once | Three friendly goblins work together, each with its own follower component |
| P5 XP | A chosen amount of XP lands on a skill |
| P6 Cast | We can tell which spell was cast, by whom |
| P7 Save | A value written for one character survives a restart and doesn't leak to another |

**If P3 fails in Lua:** look for the game's own confuse effect and apply it, then try the cooked
Blueprint route. If both fail, stop and tell Neal. The design depends on it.

### M1: the goblin loop

Debug keys only, no skill or spells. **Done when** Neal can kill a goblin, harvest it, walk away,
release it, triple it, and watch all three fight another goblin for 60 seconds. Then everything
despawns and a reload shows nothing left behind.

**Scope decided with Neal, 2026-12-16:** M1 skips the soul economy. One harvest binds one soul at
once, with no fragment count and no vessel. With no skill yet, M1 plays as if the player were level
99 (all slots, minion cap and the 60 s Triplicate). Copies at 40% strength wait until M3, when we
know how to scale a monster's health and damage. The `assets/90-probe-goblin-follower.jsonc` patch
supplies the goblin follower asset until per-monster assets exist.

**After the 2026-12-17 redesign** M1 stays as it is: its `harvest` and `release` commands stand in
for "get a soulbearer skull" and "use it", and everything else (summon, triple, timers, leash,
cleanup) carries over. Harvest no longer removes the body.

### M2: a real skill

Necromancy in the Skills panel, gaining saved XP. Clockwork Triplicate and Second Chance cast from the
Spellbook. **Done when** the Triplicate debug command is gone and levels gate what you can raise.

**Plan (2026-12-17).** Sources: RuneSchema `docs/reference/loaders/skills.md` and `spells.md`
(commit `b225c34`), and M0's probes.

Probe first, recording results in `docs/probes/04-skill.md`:

| Probe | Pass when |
| --- | --- |
| P15 Skill | A `NewSkills` entry puts Necromancy in the Skills panel with its name, how-to-level line and a stand-in icon (the game's `T_Icon_Spectral_Chinchompa_Skull`), at the path the docs give: `/Game/RuneSchema/Necromancy/Skills/SKILL_Necromancy`. Its XP survives a restart. Turning the mod off still loads the character (RuneSchema's `[PERSISTENCE-PRUNER]`) |
| P16 XP | The P5 method (raise `CurrentXP` on the skill's record, then `OnRep_Skills`) levels Necromancy. Note whether the game's XP pop-up and level-up effect play: the docs warn they may not |
| P17 Spell | A `NewSpells` entry, `Unlock` on Necromancy at level 1, shows in the Spellbook under Necromancy and can be cast, taking runes and starting its cooldown. The P6 hook sees the cast with our spell's path. **Passed 2026-12-17 (docs/probes/04-skill.md), but not as first planned:** a stripped spell (`ReplaceModules`) takes no runes, because every game spell has `Activate + CostItems + PlayMontage`. Ours are whole clones of `USD_Surge`, and `game.quietSpells` swaps only our copies' dash for the empty `AbilityModuleBlueprintGraph` |
| P18 Icon | A texture we cooked into `paks/Necromancy/` (UE 5.6.1, the `unreal/` project; content at `/Game/Mods/Necromancy/UI/Icons/`, the layout DCC proved in game) shows as the skill icon. A side track: M2 doesn't wait for it |

Then build, test-first for everything outside `game.lua`:

1. `skills/10-necromancy.jsonc`: name, description, how-to-level line, icons, a `make new-id`
   PersistenceID, `MenuAfter` Magic. `spells/10-spells.jsonc`: Second Chance (level 1) and Clockwork
   Triplicate (level 45), with rune costs and cooldowns. Display names live only here.
2. `rules.lua`: the raise chance by level (25% at 1 to 60% at 99), the highest power level you can
   raise or summon at your level, and the XP formulas from section 3.
3. `game.lua`: read the player's Necromancy level, award Necromancy XP, and read a corpse's
   `AiDeathComponent.DespawnTime` so Second Chance's window ends when the body does.
4. `main.lua`: a cast of Second Chance rolls the chance on the nearest fresh corpse your level
   allows. Either way the corpse is used up and XP is awarded (`10 × PL` on success, `3 × PL` on a
   miss). A cast of Triplicate copies your newest non-copy minion. Durations and the minion cap come
   from your real level, not M1's level 99. The `triple` and `raise` commands go; `harvest` and
   `release` stay as stand-ins until M3, and `enemy` stays as a test tool.
5. A dev-only `xp <amount>` command so Neal can reach level 45 to test Triplicate.

**Rune costs** *(tune)*, from the game's runes (Air, Water, Earth, Fire, Nature, Law, Astral):
Second Chance 2 Earth + 1 Nature, Clockwork Triplicate 2 Law + 2 Astral.

**Skill icon (chosen by Neal 2026-12-17):** `art/icons/T_Skill_Necromancy_eyes.png` and its tag
`T_Icon_Tag_Skill_Necromancy_eyes.png`, drawn in the game's flat icon style. It ships once P18 passes.

### M3: soulbearer skulls

Probe first, then build. Record results in `docs/probes/03-items.md`:

| Probe | Pass when |
| --- | --- |
| P8 Items | A fragment, a skull and a soulbearer skull for the goblin exist as items, with icons and names |
| P9 Drops | Goblins drop fragments and skulls through a `raw/` loot table append, and the rest of their loot is unchanged |
| P10 Altar | A recipe turns fragments and a skull into a soulbearer skull at a bench; then at a new Ossuary Altar |
| P11 Use | Using a soulbearer skull from the toolbar is detected, plays a use animation and uses up exactly one |
| P12 Appear | The summoned monster appears with an effect |
| P13 Kill credit | We can tell a monster was killed by our minion or copy, for the bonus XP |
| P14 Removal | With our items in a bag and a chest, the mod removed, the character and world still load |

**Done when** a full cycle works after a restart: farm goblins, craft at the altar, summon from the
toolbar, and XP arrives for the craft, the summon and the minion's kills.

**Plan (2026-12-17).** Goblin only, as in M1. What we found, from RuneSchema's docs and the game files:

- **Items (P8).** `assets/` with `$Clone` makes a new ItemData with its own PersistenceID at
  `/Game/RuneSchema/Necromancy/Items/<InternalName>` (RuneSchema `modders/item-clones.md`). A clone
  keeps its donor's mesh, icon and behaviour, so pick donors that act right. Fragment and skull clone a
  resource; the soulbearer skull clones a consumable. Our own icons come later, cooked like the skill's.
- **Drops (P9).** A `raw/` `$Append` to `DT_LootDropTable:MeleeGoblin`'s `Resources` array keeps the
  goblin's other loot (`modders/creature-drops.md`). The game's own goblin row already drops
  `ITEM_Resources_Ensouled_Bones_Goblin` (a Prayer item; we don't reuse it). `DropChance`'s unit is
  unknown: read the goblin row's existing values first, then check by counting real kills.
- **Recipe (P10).** `recipes/` adds a recipe to a native station with `AddTo` (`STATIONS-AND-RECIPES.md`).
  First home: the game's **Rune Altar** (`BUILDPIECE_CraftingStation_Rune_Altar`, in
  `DT_CraftingStationsDataTable`). A building `$Clone` only renames the menu entry: the recipe list
  lives on the cooked station actor. So a real **Ossuary Altar** needs a cooked station actor in our
  `unreal/` project, and it comes after the loop works.
- **Use (P11).** Unknown: find what the game calls when a consumable is used (usmap and hooks, as P6
  found casts). The game removes the item itself, so rule 5 becomes: if the spawn fails, give the skull
  back. The donor's own effect (a potion's heal) must be swapped out, as the spells' dash was.
- **Appear (P12).** A game VFX played where the minion spawns. Find one in the game files.
- **Kill credit (P13).** Unknown: who dealt the killing blow. Try the death poll plus the victim's last
  damage instigator.
- **Removal (P14).** RuneSchema's orphan cleanup handles our items when the mod is gone; test on a backup.

**Build order.** (1) P8 items, given by a test command; (2) P9 drops; (3) P10 Rune Altar recipe, craft
XP; (4) P11 use and summon XP, retiring the stand-in `harvest` and `release`; (5) P12 effect;
(6) P13 kill XP; (7) P14 removal; (8) the Ossuary Altar.

### M4: the big fight

Clockwork Triplicate and Soul Rupture. **Done when** tripled copies plus a Rupture work against a
regular boss with no damage to players or buildings.

### M5: the roster

One monster per body type first (humanoid, beast, flyer, large), then the rest in batches by power level
from the [wiki list](https://dragonwilds.runescape.wiki/w/Monsters). Bosses last, one at a time.
A monster is enabled only when it spawns, follows, fights, uses its area attacks safely, dies, times
out and leaves nothing after reload. Some won't work. Leave those `enabled = false` with a reason.

### M6: the quest

An original NPC teaches the skill: a vain talking cat who expects an audience, with a new ritual every
10–20 levels. Her name and lines are ours, not from the books. Neal approves the script first.

### M7: multiplayer and release

Test with a second player and a dedicated server: corpse claims, kill credit, disconnects and
performance. Add a host setting for the party's minion limit, starting at 8. Write safe-removal steps
and test them, then run `make dist`.

## 9. Names and permissions

Not legal advice.

- *Second Chance* and *Clockwork Triplicate* stay as a nod to Donut. Short names and phrases
  generally aren't protected by copyright in the US. Trademark is a separate question, and the risk
  for a free fan mod looks low. They can be renamed in one file if anyone asks.
- Don't use the books' text, spell descriptions, art, logos, or the characters Donut, Carl or Mongo.
- A credit line such as "Inspired by Dungeon Crawler Carl by Matt Dinniman. Not affiliated or
  endorsed" is fine.
- Follow Jagex's modding guidelines: free, no donations or ads, only assets we own or may use.
- Don't copy code or assets from the existing *Summoning Skill*, *Shadow Necromancy* or
  *Astral Companions* mods. RuneSchema's own code is MIT: keep its notice if we reuse any.

## 10. Open questions for Neal

1. ~~Can other players trade souls?~~ **Decided 2026-12-17: yes.** They're items, like food and potions.
2. Should a raised monster look undead (ghostly tint)? Assumed yes, if it's cheap to do.
3. What do boss skulls cost and how do they drop? Decide in M5 after trying one.
4. Mastery, survivor refunds and feeding (section 4): keep any of them? Decide after M3.
5. Which spells come next, after looking at Melee's and Magic's? Decide after M4.
