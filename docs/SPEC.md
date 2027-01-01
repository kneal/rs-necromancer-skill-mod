# Necromancy skill: spec

A new 1–99 **Necromancy** skill for RuneScape: Dragonwilds. Monsters drop pieces of their souls; you
craft them into a soulbearer skull and use it to summon that monster to fight for you. The grind is the
point: harder monsters drop less, cost more to craft and repay it when you summon them.

Inspired by how Princess Donut fights in *Dungeon Crawler Carl*: summon a monster, then multiply it.

Status: M0 to M5 done (M5 on 2026-12-31); M6 (release prep) next; milestones reordered 2026-12-31. **Redesigned with Neal 2026-12-17** around items and
crafting instead of hidden fragment counts and soul slots. Numbers marked *(tune)* are first guesses and
live in data files, never in code.

## 1. The loop

1. **Kill.** Every hostile kill can drop **Soul Wisps** of the region it lived in (called a Wraith Ember until
   2026-12-21; ids and code still say "ember"). Often it also drops a **skull** of its family: goblin, Garou,
   skeleton, and so on. See section 4 (crafting redesign, Neal 2026-12-23).
2. **Craft.** At an **Ossuary Altar**, combine wisps and one family skull, then **pick which monster of that family**
   you are making: a goblin warrior, archer or shield goblin. The result is a **soulbearer skull** of that monster.
   Your Necromancy level decides which monsters you can craft.
3. **Summon.** A soulbearer skull is a consumable, like food or a potion. Put it on your toolbar and
   use it: the monster appears beside you as your minion for a limited time, and the skull is used up.
   The summon should look like it: a use animation on your character and the monster appearing with
   an effect, not just popping in.
4. **Combine.** Spells build on each other: **Scout** sends a minion in, **Last Rites** keeps it
   alive while it kills, **Clockwork Triplicate** makes it three and **Soul Rupture** blows them up.

Wisps, skulls and soulbearer skulls are ordinary items. They stack, sit in chests and can be dropped
or traded like food and potions. The game saves them. The mod's own save section holds only a copy of your
highest Necromancy XP (P25).

The moment to build toward: farm Abyssal demons for a demon skull and wisps, craft one, carry it to a
boss, summon it, scout it in, triple it, then rupture all three before they run out.

## 2. Spells

| Spell | Level | What it does |
| --- | --- | --- |
| **Second Chance** | 1 | Tries to raise the nearest fresh corpse within 10 m *(tune)* as your minion, for half the normal time. Works 25% of the time at level 1, rising to 60% at 99 *(tune; Neal raised it from 15% after M2 testing)*. One try per corpse, by anyone in the party: it's used up whether the raise works or not |
| **Scout** | 15 | Sends all your minions, copies too, to where you're aiming, up to 40 m away *(tune)*, to fight there instead of at your side. They come back once the fight is over |
| **Last Rites** | 30 | Blesses a minion for 30 s. Each kill it makes in that time adds 15 s to its life, up to double the time it started with |
| **Clockwork Triplicate** | 45 | Adds two temporary copies of one minion, so three fight. They appear beside it, even after Scout. Copies last 30 s at level 45, rising evenly to 60 s at 99 |
| **Soul Rupture** | 60 | Aimed like Splinter: a 3.5 m dome, 27 m reach; minions inside glow green, and those explode, copies too, for area damage when the cast animation hits. Goes off with or without an enemy near; hits what is hostile to you or fighting your minions. A minion from a skull hits harder than a raised corpse. Never hurts players or buildings |
| **Night of the Living Dead** | 99 | **10 skeletons** claw up out of the ground around you and fight for **3 minutes** *(Neal 2026-12-27; was 30 s, far too short; tune)*. Never fails and ignores the minion cap. Soul Rupture then detonates the whole horde |

- **Second Chance** (decided with Neal 2026-12-17) gives a new player something from the first kill:
  luck and speed, where skulls are planning and reliability. Bodies vanish soon after death, so it's
  cast in the moment. The fresh window must not outlast the body: tie it to the game's own
  `AiDeathComponent.DespawnTime` (usmap), not a fixed 60 s.
- **The spell list was chosen with Neal 2026-12-17.** The game's combat skills have 2 to 5 spells each
  (Attack 5, Magic 4, Ranged 2; wiki, December 2026). We have five to learn along the way, one every
  15 levels or so, plus a level 99 reward. Every number on the new spells is *(tune)*.
- **Targets:** Scout acts on every minion you have, Rupture on every one inside the circle you aim (Neal, 2026-12-21). Last Rites and
  Triplicate act on your newest minion that isn't a copy, so they chain. Choosing a minion by aiming can come later.
- **Peaceful animals:** minions leave them alone unless one hurts a minion or you (Neal, 2026-12-21).
  Not working yet: three tries failed (2026-12-21: hiding animals from targeting, walk orders, stopping the AI; see
  probes/05-spells.md). A minion sees animals as hostile and the mod can't change that; planned with our own goblin class in M5.
- **Last Rites** also counts kills by the blessed minion's copies. Copies' own time is never extended.
- **Night of the Living Dead** never raises bosses, and only raises monsters on the roster. Its horde
  doesn't count against the minion cap, but it has a limit of its own: **8** (Neal, 2026-12-22, after P22: the game
  runs 20-25 friendly goblins, but meets you with groups of 5-6, so a bigger horde is impractical). The horde can't be
  copied or extended.
- **Night of the Living Dead, direction agreed** (Neal, 2026-12-22; details still open): the dead claw up out of the
  ground around you instead of needing corpses. The horde is one family drawn from **the land you stand on**, with a
  mix of fighting styles: goblins in Brynmoor, Garou in Ghornfell, and the dead (zombies, skeletons, Rotsworn) in
  Fellhollow. The game's own spawn tables say what lives where (`docs/probes/07-world-spawns.md`). A rare leader may
  rise with them (a Garou thane). **No dragon spell** (Neal, 2026-12-23): with the crafting redesign a dragon is a
  recipe like any other (its colour's skull + wisps summons that colour's hatchling), so Last Rites stays and
  Night of the Living Dead stays at 99.
- **Night of the Living Dead, rising and timing** (Neal, 2026-12-27): Neal worries the rise won't work on every enemy
  model. The game's skeletons have their own out-of-the-ground animations (asset list:
  `NPC_SkeletonFaction/.../A_NPC_SkeletonMelee_Spawn_OutofGround` and the 2H, magic and ranged ones); goblins and
  Garou have none. Plan: skeletons play their own; the rest are moved up out of the ground as a whole body under the
  Dark Altar reanimate effect (seen working, blessfx 1), which doesn't depend on the model; fallback: rise in place with
  the effect. To probe first. Timing: 30 s is useless, the horde must live a long time.
- **Skeletons, not the land's family (Neal, 2026-12-27):** "if that works we just change the skill to raising like 10
  skeletons at once". The game's skeletons have their own out-of-the-ground animations, so one family that rises
  properly beats faking a rise on every model. It replaces the 2026-12-22 "family from the land you stand on" idea.
  **10 skeletons, an exception:** the limit of 8 below still stands for everything else; "this is supposed to be
  special summon so its fine" (Neal). P22 ran 20-25 friendly goblins smoothly. First probe: a skeleton follower asset
  (`BP_AI_SkeletalWarrior_Character`, the class most spawn tables use; there's no Ensouled skeleton), then does it
  rise by itself when summoned, and does it behave as a minion. **Result (2026-12-27):** warriors, marauders and
  archers all rise by themselves and are friendly. **No skeletal necromancer:** it raises wild skeletons of its own,
  and one killed Neal. The mix: warriors, marauders and archers *(proportions tune)*.
- **Built (2026-12-28):** 4 warriors, 3 marauders, 3 archers, mixed as they rise (`config.hordeMix`), for 180 s, at
  **power level 6** (Neal: "a lvl 99 skill earned wiping out anything"; the follower's power level sets health and damage,
  probes/05-spells.md). Runes: 3 astral, 3 law, 3 nature *(tune)*. No second cast while the horde is out: the 15-minute cooldown outlasts its 3 minutes (Neal, 2027-01-01).
- **Rethink all the timings (open, Neal 2026-12-27):** "the balance seems wrong". Compare each minion's life with how
  long a real fight takes: Second Chance's half-length minions, skull minions' 120 s, Triplicate's copies, the horde.
  A balance pass of its own, in M6 (release prep), from real play.
- **Big minions (Neal, 2026-12-23, after the Zogre and dragon tests):** **no Zogre minions**, and never a full-size
  dragon. Full-size big monsters come with the boss health bar across the screen and fight like wild monsters (the
  adult green dragon went after animals and its attacks hurt Neal). **Dragon hatchlings are fine as minions**: the
  game's own built-for-reanimation `…_Ensouled_Character` classes (green, blue, red, black) are hatchlings, which the
  Dark Altar spawns at normal-enemy size. A dragon skull's recipe summons a hatchling in its colour
  (`docs/probes/07-world-spawns.md`; the green hatchling worked as a minion, 2026-12-23). Each summonable monster
  needs its own follower data asset; today there is one, pointed at the goblin.
- Spells cost runes and have cooldowns *(tune)*. Night of the Living Dead has the longest, 15 minutes
  to start, then Triplicate at 5 minutes.
- Copies are as strong as their original, in health, damage and Soul Rupture's blast (Neal, 2027-01-01: "triplicates
  should not be weaker"). A copy can't be copied or raised.
- **No spell ranks or spell upgrades** (Neal, 2026-12-17). The small per-level bonuses in section 3 are
  enough to keep early spells useful, Second Chance included.
- Display names come from `spells/*.jsonc` only, so any name can be changed in one place. Code and
  asset IDs use neutral names: `Raise`, `Scout`, `LastRites`, `Triplicate`, `Rupture`, `Horde`.

### Spell ideas we aren't using

Kept so they aren't lost. None is planned; Neal picks one up by moving it into the table above.

| Idea | What it would do | Notes |
| --- | --- | --- |
| Heel | Pulls your minions back to you | Takes Scout's place at level 15 if Scout can't work (M4) |
| Grave Offering | Spends a corpse to heal minions | |
| Grave Swap | You trade places with a minion | Could use the minion teleport that P23 proved |
| Unholy Might | One much stronger minion | |
| Minion teleport | Moves a minion to where you're looking, up to 15 m, with the appear effect there | Neal, 2026-12-20, after trying it on skulls (P23): not right for summoning, but could suit a Scout-like spell. If walking works for Scout (P19), this stays a separate idea; if not, it is Scout (P20) |

## 3. Progression

| Level | Unlock |
| --- | --- |
| 1 | Second Chance; **Brynmoor Souls** (power level 1: goblin runts, wolves) |
| 10 | **Brynmoor Souls II** (power level 2: goblins, giant rats) |
| 20 | **Ghornfell Souls** (power level 3: the Garou, fungal rats, terrorbirds) |
| 35 | **Ghornfell Souls II** (power level 4: dire wolves) |
| 50 | **Fellhollow Souls** (power level 5: zombies, Rotsworn, skeletons, rats, dragon wolves, zombie cows, green and blue hatchlings) |
| 65 | Power level 6 (no monster on the roster has it, so no perk) |
| 80 | **Umbral Souls** (power level 7: the Kalphite, the Kot-Haar, red and black hatchlings) |
| 40 / 65 / 90 | 2 / 3 / 4 minions at once (1 before that) |
| 15 | Scout |
| 30 | Last Rites |
| 45 | Clockwork Triplicate |
| 60 | Soul Rupture |
| 95 | **Undying Bond** (Neal 2026-12-31, replacing boss skulls): when one of your minions makes a kill, all your minions heal 15% of their maximum health |
| 99 | Night of the Living Dead |

Copies don't count against the minion cap, so the most one player can have is 4 minions + 2 copies,
except during Night of the Living Dead.

Every unlock here should show as a perk in the Skills panel, including monster power levels and
minion slots. Otherwise players never see most of what they're earning.

The Souls perks (M5, 2026-12-28) are worded like Runecrafting's rune perks ("Unlocks recipe for Earth Runes, craftable
at the Rune Altar."): "Unlocks soulbearer skull recipes for …, craftable at the Crafting Table once you find their
family's skull." A test keeps each one at its real level and naming every family it unlocks.

**Every level** *(tune; chosen with Neal 2026-12-17)*. These need no save data, because they follow
from skill level:

| Bonus | Per level | At 99 |
| --- | --- | --- |
| Minions last longer | 0.5% | About 50% longer |
| Triplicate's copies last longer (instead of the 0.5%) | About 0.56 s, from level 45 | 60 s, from 30 s at level 45 |
| Second Chance works more often | About 0.36% | 60%, from 25% at level 1 (built in M2) |
| **Soul Recovery:** chance to get a wisp back when a skull minion's time ends | 0.25% | About 25% |

- **Soul Recovery** gives back one wisp of that monster's region at most. It never applies to raised
  corpses, copies or Night of the Living Dead's horde. It's our version of Ranged's ammo recovery.
- **Longest life:** the level bonus and Last Rites stack, so a 5 minute minion can reach about
  15 minutes at 99. Neal is fine with that: they earned it.

**Levels never raise a minion's health or damage** (Neal, 2026-12-17). A stronger minion comes from
farming a stronger monster. Otherwise players are paid twice, and late-game minions become
unkillable. Triplicate's copies match their original at every level.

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

**Redesigned with Neal 2026-12-23** after reading the game's spawn and loot tables (`docs/probes/07-world-spawns.md`).
The first design gave every monster its own wisp and skull. That meant about three items per monster, and rare
monsters (a Zogre comes back every 3-4 hours of play) almost never dropped theirs. Now:

**Soul Wisps: one per region.** Any hostile kill can drop wisps of its region. Tougher monsters drop more; wildlife
drops few or none *(tune)*. The region is the monster's **power level**, which the game already sets by region, so the
mod never has to work out where you are:

| Wisp | Power level | Region (the game's own names) | Colour |
| --- | --- | --- | --- |
| 1 | 1-2 | Brynmoor | gold |
| 2 | 3-4 | Ghornfell (Fractured Plains, Stormtouched Highlands) | blue |
| 3 | 5 | Fellhollow | orange |
| 4 | 6 | Dowdun Reach | purple |
| 5 | 7 | Umbral Sands | red |

- Each wisp gets **its own colour** and a description naming its region, the way the game's farm plots say "Plants
  found in Fellhollow grow better in this plot" (`ST_Farming`). The wisp art is already built to be recoloured.
- Scorned Wilderness (power level 8 in its tables) and Luminance aren't placed yet. Decide when the roster gets there.
- Colours picked by Neal on a glowing goblin (2026-12-23). **Every minion glows** like the Dark Altar's reanimated
  monsters: its ghostly body in the soul wisp's green, its edge in its region's colour (`config.soulEdgeColours`,
  `docs/probes/07-world-spawns.md`). Minions use the game's Ensouled version of a monster where one exists.

**Skulls: one per family, dropped often.** Families follow the game's own loot packs and ensouled remains: goblins,
Garou, skeletons (with Rotsworn), zombies, Kalphites, KotHaar, Zamorakians, demons and rats. Grunts drop their family
skull about 30% of the time *(tune)*. **Big monsters have their own skull, dropped on every kill**:
each colour of dragon (the dragon skull summons that colour's hatchling). No Zogre skull: Zogres
aren't minions. A dragon is rare, so killing one should always pay (in the code since 2027-01-01, `alwaysSkull`; Neal: "for now"). No boss skulls: bosses are never minions (Neal, 2026-12-28). **The Garou thane** (Neal, 2026-12-31, after it passed `selftest roster`) is
Ghornfell's elite: the Garou skull at the normal chance, but its recipe takes twice its tier's wisps
(`config.eliteWispFactor`), and it unlocks with Ghornfell Souls II (power level 4, level 35). The Garou King stays out.

**The recipe:** wisps + one family skull, then **pick the monster at the bench**. Each monster in a family is its own
recipe using the same skull (Neal: "You want to pick what you're crafting, not just a random enemy").

| Power level | Wisps | Lasts |
| --- | --- | --- |
| 1-2 | 3 | 2 min |
| 3-4 | 5 | 3-4 min |
| 5 | 8 | 5 min |
| 6-7 | 10 | 5 min |

All *(tune)*. A recipe takes wisps of the monster's own tier, and its power level sets the Necromancy level needed (section 3).

- **Built 2026-12-23, seen working in game by Neal the same day:** five region wisps (`necromancy_wisp_<region>`, the Brynmoor one keeps
  the old goblin wisp's PersistenceID), the goblin family skull, drops by region and family (`rules.rollSoulDrops`:
  wisp 60% from any hostile kill, family skull 30%, runts at half), the goblin recipe (3 Brynmoor wisps + goblin
  skull; a test checks every recipe against `rules.wispCost`), and Soul Recovery giving back a region wisp. One wisp
  per kill for now: "tougher monsters drop more" and wildlife rates come with tuning. Only the goblin family exists.
- **Uniqueness within a family** (Neal, 2026-12-23: parked). Members of a family should still feel different. Revisit
  when the roster grows.
- **Not used:** the game's ensouled remains (Prayer's Dark Altar items, 3%) and its family loot packs. They belong to
  other parts of the game and stay as they are.
- **Raised corpses** last half as long as the same monster summoned from a skull.
- The **Ossuary Altar** is a crafting bench. If a new bench proves too hard, the recipes go on an
  existing bench first and the altar comes later.
- **It has to feel strong.** A summoned monster keeps its real attacks, health and power level.
  Nobody farms a weak copy twice.
- **Ideas parked from the first design**, to decide later: mastery (cheaper skulls after many
  summons) and feeding a spare skull to a living minion for more time. The survivor refund became
  Soul Recovery (section 3).

**No farming loops:** minions and copies never drop wisps or skulls and never leave a usable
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
  items/, recipes/, raw/          wisps, skulls, soulbearer skulls, the altar, loot drops
  quests/, npc/, dialogue/        the intro quest (roadmap)
  ue4ss/Necromancy/Scripts/
    main.lua                      starts host.lua, nothing else
    host.lua                      owns the hooks and timers, so the rest can be reloaded in the running game
    app.lua                       the mod's wiring: ticks, spells, skulls and test commands
    config.lua                    every number marked (tune)
    roster.lua                    one row per monster, data only
    rules.lua                     level gates, minion cap, durations, XP. Pure Lua, no game calls
    corpses.lua                   kill tracking and one-use claims (Second Chance)
    minions.lua                   spawn, friendliness, timers, dismissal
    souls.lua                     the mod's own save section: a copy of the highest XP (P25)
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
  -- optional overrides: dropChance, skullChance, seconds, boss
}
```

The items are the save. The mod's own section, kept per character through RSSaves, holds only the XP copy (P25).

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
99 (all slots, minion cap and the 60 s Triplicate). Copies at 40% strength were to wait until M3 (dropped 2027-01-01), when we
know how to scale a monster's health and damage. The `assets/90-probe-goblin-follower.jsonc` patch
supplied the goblin follower asset until per-monster assets existed; since M6 (2027-01-01) the goblin has its own.

**After the 2026-12-17 redesign** M1 stays as it is: its `harvest` and `release` commands stand in
for "get a soulbearer skull" and "use it", and everything else (summon, triple, timers, leash,
cleanup) carries over. Harvest no longer removes the body. Both commands and the soul store were removed on 2026-12-20.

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

### TL: the test loop (before the rest of M3)

Added by Neal, 2026-12-20. M3 pauses here: Claude should be able to launch the game, load the test character
and run a scripted test, so Neal isn't needed for every restart and command. Record results in
`docs/probes/06-test-loop.md`.

**Safety, before anything else**
- **Only ever load the character `Tester` and the world `Mod Testing`.** Never pick by list position or "last
  played". Check both names on screen before pressing play, and again from the log or the save's ID once in.
  If either can't be read or doesn't match, stop, press nothing more and tell Neal.
- Back up saves before each run, as `make install` does. Afterwards, check that no other character or world
  file changed.
- Send input only while the game window is in front. Have a stop key and a time limit per run. Never run while
  Neal is using the PC, unless he says so.
- Single-player only. Check Jagex's and Steam's rules on simulated input first. Don't get around any
  protection that blocks it: if the game refuses input, that is the answer.

**Steps**
1. **Search** the web and GitHub for tools that do screen control, game input and screen capture on Windows.
   Include ones Claude can call directly (MCP servers) and plain libraries.
2. **Compare the top five** in a table: stars, last update, license, and safety (who maintains it, what it can
   access, whether it sends anything off the PC, known problems, install scripts). Record the date and links.
   Neal approves the choice before anything is installed.
3. **Probe input and capture**, smallest first:

| Probe | Pass when |
| --- | --- |
| P27 Capture | A screenshot of the running game shows the real picture, not black |
| P28 Menu input | A simulated key press and a mouse click each work in the main menu |
| P29 World input | In the world, simulated input can move, open the build menu and use a toolbar item |

4. **Build,** each part working before the next:
   - **Launch:** start the game, wait for the menu, and notice a crash or a hang.
   - **Auto-load:** load Tester into Mod Testing under the safety rules above, then wait for our
     `entered a world` log line.
   - **Scripted tests:** a script is a list of steps (command, input, wait for a log line, screenshot) that
     ends in pass or fail with its evidence. Use `command.txt` and the log wherever they can do the job, and
     simulated input only for what they can't (menus, building, crafting, using items).

**On hold (2026-12-20): P28 and P29.** Jagex's terms appear to ban simulated input, with no single-player exception
found (`docs/probes/06-test-loop.md`). Send no input to the game until Neal decides.

**Working without input (2026-12-20):** RuneSchema's `[quickLaunch]` loads Tester into Mod Testing at startup (P30), and
`tools/reload.py` swaps Lua changes into the running game (P32). See `docs/probes/06-test-loop.md`. Still to do: P27
capture and scripted tests.

**If input is refused (P28 fails):** look for loading a world from Lua or a launch option, keep the
`command.txt` and log tests, and leave the rest to Neal.

**What still needs Neal:** how things look, feel and sound, and confirming each milestone. A scripted pass is
evidence, not his confirmation.

**Done when** one command launches the game, loads Tester into Mod Testing, runs a short test with a
screenshot and a clear pass or fail, and closes the game, three times in a row, with no other save touched.
First real use: the Ossuary Altar test (P26).

### M3: soulbearer skulls

Probe first, then build. Record results in `docs/probes/03-items.md`:

| Probe | Pass when |
| --- | --- |
| P8 Items | A wisp, a skull and a soulbearer skull for the goblin exist as items, with icons and names |
| P9 Drops | Goblins drop wisps and skulls (built through the game's `BP_AddAdditionalLootDrop`), and the rest of their loot is unchanged |
| P10 Altar | A recipe turns a wisp and a skull into a soulbearer skull at the workbench (the Ossuary Altar comes after M3) |
| P11 Use | Using a soulbearer skull from the toolbar is detected, plays a use animation and uses up exactly one |
| P12 Appear | The summoned monster appears with an effect |
| P13 Kill credit | We can tell a monster was killed by our minion or copy, for the bonus XP |
| P14 Removal | With our items in a bag and a chest, the mod removed, the character and world still load |

**Done when** a full cycle works after a restart: farm goblins, craft at the workbench, summon from the
toolbar, and XP arrives for the craft, the summon and the minion's kills.

**Plan (2026-12-17).** Goblin only, as in M1. What we found, from RuneSchema's docs and the game files:

- **Items (P8).** `assets/` with `$Clone` makes a new ItemData with its own PersistenceID at
  `/Game/RuneSchema/Necromancy/Items/<InternalName>` (RuneSchema `modders/item-clones.md`). A clone
  keeps its donor's mesh, icon and behaviour, so pick donors that act right. Wisp and skull clone a
  resource; the soulbearer skull clones a consumable. Our own icons come later, cooked like the skill's.
- **Drops (P9, done).** A `raw/` `$Append` to the goblin's loot table failed at load. Instead `app.lua` rolls each monster's
  drops once and adds them with the game's `LootDropComponent:BP_AddAdditionalLootDrop`, so its other loot stays. **Keep:**
  wisps and skulls fly to the player, even from a minion's kill, because we name the player in that call
  (`PlayerToMagnetizeTo`). Neal, 2026-12-21: "Really cool". The multiplayer work (roadmap) must decide which player that is in a party. The
  game's own goblin row already drops `ITEM_Resources_Ensouled_Bones_Goblin` (a Prayer item; we don't reuse it).
- **Recipe (P10, done).** `recipes/` adds the recipe to the **workbench** with `AddTo` (`STATIONS-AND-RECIPES.md`). The Rune
  Altar was tried first, but its screen can't switch to a new category. A real **Ossuary Altar** needs a cooked station
  actor in our `unreal/` project, and it comes after M3.
- **Use (P11).** Unknown: find what the game calls when a consumable is used (usmap and hooks, as P6
  found casts). The game removes the item itself, so rule 5 becomes: if the spawn fails, give the skull
  back. The donor's own effect (a potion's heal) must be swapped out, as the spells' dash was.
- **Appear (P12).** A game VFX played where the minion spawns. Find one in the game files.
- **On-screen warnings (Neal, 2026-12-20; P24, done).** When a summon is refused (level too low, minion limit
  reached), warn the player the way the game does when a tool's level is too low for a tree. Found so far,
  not tried by us:
  - `/Script/Dominion.DominionPlayerController:Client_DisplayTextNotification(NotificationTag, Text)` shows
    our own text. RuneSchema calls it with an empty tag for quest and event messages
    (`DragonWildsNpcLoader.cpp`), so it is the first thing to probe.
  - The game's own refusals pair a gameplay tag with fixed text: `LowPowerLevelNotification`
    (`AbilityModule_NetFishing`), `PlayerTooLowLevelNotificationTag` (`AgilityCourseStarter`), both from the
    usmap. `/Game/UI/Notifications/FTN_Generic` is the tag-to-text table.
  - The axe-on-a-tree warning is almost certainly `UI.Notification.DamageModifier.WeakWeapon.Hatchet`
    ("BetterAxeNeeded" in that table). Its first-time hint is `FTUE_NeedStrongerAxe`. See P24.
- **Kill credit (P13).** Unknown: who dealt the killing blow. Try the death poll plus the victim's last
  damage instigator.
- **Removal (P14).** RuneSchema's orphan cleanup handles our items when the mod is gone; test on a backup.

**Build order.** (1) P8 items, given by a test command; (2) P9 drops; (3) P10 Rune Altar recipe, craft
XP; (4) P11 use and summon XP, retiring the stand-in `harvest` and `release`; (5) P12 effect;
(6) P13 kill XP; (7) P14 removal. The Ossuary Altar moved after M3 (2026-12-20, P26): RuneSchema loses copied
buildings on this setup, so it needs our own cooked bench. Until then the workbench is the bench.

**Lessons from other mods (2026-12-20):** `docs/reference/other-mods.md` covers a working custom bench, rising from the
ground, area-attack safety and probes P31 to P35. All unproven for us.

### M4: the big fight

Scout, Last Rites, Clockwork Triplicate and Soul Rupture, working as a combo. Probe first, recording
results in `docs/probes/05-spells.md`:

| Probe | Pass when |
| --- | --- |
| P19 Scout, walking. **Passed 2026-12-21** | A minion walks to a point we choose and fights there, instead of running straight back. One order is enough: it fights there and returns when the enemies are dead |
| P20 Scout, teleport. **Not needed** | Only if P19 fails: the minion is moved to that point instead, and stays to fight. Aiming and moving already worked on skulls (P23, code in commit `c0c2565`); whether it stays there to fight is untested |
| P21 Rupture | A detonation damages enemies in an area, and never players, buildings or other minions. Health and damage changes are unproven: P3c failed to apply an effect to a monster |
| P22 Crowd | Friendly goblins are added a few at a time until something breaks or slows down. P4 only proved three. The result sets the horde limit |

- **If P19 and P20 both fail,** Heel takes Scout's place at level 15. Tell Neal first.
- **Last Rites** needs P13 (M3) to say *which* minion made the kill, not only that one of ours did. The
  mod already controls minion timers, so adding time needs no probe.
- **Triplicate's time** rises evenly from 30 s at level 45 to 60 s at 99. **Built 2026-12-21.**
- **Per-level bonuses** (section 3): longer life and Soul Recovery are built here too. Both are rules in
  `rules.lua`, tested outside the game. Showing them as rows in the Skills panel needs RuneSchema's
  `MinorPerks`, which wants a real game effect behind each row, so look for a harmless one.
- **Aiming** may need a placed or aimed cast (RuneSchema's `CastType`). Our spells are instant Surge
  clones today, so check that runes and cooldowns still work after changing it.
- **Minion countdown** (Neal, 2026-12-21): an icon with the time left, beside the health bar, like the one food,
  drinks and potions show, one per minion. When Last Rites adds time it should blink or visibly gain the 15 s: without that, Neal
  couldn't tell the spell had done anything. Leads in `docs/probes/05-spells.md`; the fallback is a panel of our own
  (`docs/reference/other-mods.md` section 6).
- **No room to summon** (Neal, 2026-12-21, beside a waterfall): the game sometimes finds no place for a minion. Today the
  player sees a message and keeps the skull, which is the least we accept. **Better:** pick a good spot ourselves, with no
  message. It happens on player-built platforms. Retrying and summoning from open ground nearby both failed (probe notes 05);
  the idea left is spawning the minion ourselves and making it friendly. Second Chance still spends
  the corpse and runes when this happens; fix that too.
- **Our own spell and perk icons** (Neal chose them and saw them in game, 2026-12-21; done): flat silver silhouettes in the
  game's spell-icon style (`art/icons/necromancy_spell_icons.py`): Second Chance a zombie hand out of a grave, Last
  Rites a blessing cross, Clockwork Triplicate three screaming skulls, Soul Rupture the cracked skull bursting, Night of
  the Living Dead hands erupting under the moon. Scout is a running skeleton foot, modelled in 3D in silver like the
  item icons' bones (`art/icons/scout_foot.py`). Every spell's badge (`TagIcon`) is our skull. The passive rows have
  pictures too (`art/icons/necromancy_passive_icons.py`): Soul Recovery the Wraith Ember in silver inside a return arrow,
  Stronger Souls the skull with two chevrons, Second to Fourth Minion two to four skulls. All silver: the game's own
  skill pages have no coloured icons.
- **Friendly fire between minions** (done, Neal 2026-12-23): every minion is born carrying our damage modifier
  `DA_Necromancy_NoFriendlyFire`, which zeroes a hit from anything else carrying it (probe notes 01). Two fights with
  hatchlings and goblins: every own hit did 0. Still to see: a summon landing late (after a pause) being removed, and
  rule 1's other half: no minion splash on players, tamed creatures or buildings. The guard can't cover those; test
  them when a fight puts one beside a hatchling. Giving health back after a stray hit stays on as a safety net.
- **Rule 1, players and buildings** (2026-12-27, probe notes 01): players: hatchling splash 3 m away never hurt Neal.
  Tamed creatures: none in the game (Neal). Buildings: the guard also goes on each building piece and its kind's
  template, so pieces built or loaded later in a session take 0 from our minions (a hatchling hit the bench for 0). Not
  covered: pieces standing when the first world loads after launch (adding the guard to them does nothing; guarding the
  native base class crashed the game), and walls, which aren't actors. **Neal's decision:** warn instead; the skill's
  description now says minions' area attacks can damage buildings near a fight. Rule 1's building half stays open: fix
  it completely if a way turns up (giving the health back after a hit from ours is the next idea).
- **Night of the Living Dead** is built last, once P22 passes. It only comes into its own with M5's
  roster, so test it again there.

**Done when** Neal can summon a goblin, scout it into a group, bless it, triple it and rupture all
three; the same combo works against a regular boss; and nothing hurts players or buildings.

### M5: the roster

One monster per body type first (humanoid, beast, flyer, large), then the rest in batches by power level
from the [wiki list](https://dragonwilds.runescape.wiki/w/Monsters).

**Decided with Neal, 2026-12-28:**
- **No bosses as minions** (Velgar, Imaru, Fuzan, Kuldra). This replaces "bosses last" and section 4's "Bosses: decide in M5".
- **Every dragon is its hatchling form** (green, blue, red, black), never the lesser or full-size dragon.
- **No necromancers** (skeletal or Rotsworn): they raise wild skeletons of their own, which attack you and your horde.
- **The Ossuary Altar is part of M5, and M5 isn't done without it** (Neal, 2026-12-28: "we need it to call the idea
  complete"). Route B: our own bench built and cooked in the editor, loaded as an asset (route A, a RuneSchema copy, was
  lost at the main menu in P26). The soulbearer recipes move to it from the workbench.
  **Built in three steps (Neal, 2026-12-29):** (1) our cooked piece placing the game's Rune Altar (P27); (2) the
  soulbearer recipes on our own altar row; (3) its own look. **Look (Neal, 2026-12-29):** "very gothic and symbolic",
  something you walk up to and craft at. His two references were a stone altar slab on pillars covered in dripping
  candles, and a round stone ritual dais with an engraved circle and runes, steps and standing stones. Our own model
  in that mood; never copy either product's design.
- **Crafting is part of M5:** every monster on the roster needs a craftable soulbearer skull, gated in a way players
  find intuitive.
- **The recipe gate (decided and built 2026-12-28, Neal: "that worked"):** a soulbearer recipe appears once you've
  **picked up its family's skull AND your Necromancy level allows its power**, the game's own pattern for bolts
  (`ALL ITEMS[ Adamant Bolt ] AND SKILL LEVEL 35[ Ranged ]`; probes/08-recipe-unlocks.md). RuneSchema can't name our skill in
  a recipe rule, so recipes are placed with `Unlock: false` and our code calls the game's `UnlockRecipes`, which shows the
  game's own new-recipe pop-up. Proven on the goblin with a fresh character. **Next:** the skill page names what each
  level gives, Runecrafting style, one perk per region ("Ghornfell Souls: …craftable at the Workbench once you find their
  family's skull"), replacing "Craft and summon power level N". Later: a Necromancy Skillcape at 99, like every skill.
- **The Necromancy Skillcape (decided 2026-12-31, Neal):** built like the game's skillcapes: a plain and a trimmed
  cape, each with its own recipe (free, like theirs), the plain one unlocked by a level-99 perk, the trimmed one named
  by the skill (`SkillData.TrimmedCapeRecipe`, read from the game's SKILL_Runecrafting) and unlocked, like the
  game's, once Necromancy and at least one other skill are at max level (probes/03-items.md, P29 step 2). The game's cape shape with the
  skill symbol on the back, in our colours: near-black cloth, soul-green trim, a bone-white Necromancy symbol. The
  game's mesh and maps by path only; our own colour texture. **Worn bonus: your minions' timers run 25% longer**
  (in the game's style: "While worn, ..."), either cape, on top of the level bonus, for raised and summoned minions
  made while it is worn (not Triplicate's copies, which have their own time). Game cape facts: probes/08-recipe-unlocks.md.
A monster is enabled only when it spawns, follows, fights, uses its area attacks safely, dies, times
out and leaves nothing after reload. Some won't work. Leave those `enabled = false` with a reason.

**Telling minions apart on their countdown icons: built 2026-12-31** (Neal: "I'd call it good"): the game's journal
portrait of each monster, by path, with the game's Attack, Ranged or Magic skill icon as a badge and our Clockwork
Triplicate icon on a copy (probes/04-skill.md). The earlier idea, kept for reference (Neal, 2026-12-21). A rat
and a goblin must look different, and so must a sword goblin and a bow goblin, without drawing a picture for every
monster. Suggested, not decided: the icon is already built in layers, so draw one small picture per **family** (goblin,
rat, skeleton) and one small **badge** per fighting style (sword, bow, shield, staff), and let the mod stack them. Ten
families and four badges make 40 icons from 14 drawings. The same pieces could serve the skull items and the bench's
family skulls and the pick-the-monster recipes at the bench (section 4). Also decide then how a copy looks different from its original.

### M6: release prep (single player)

**Reordered with Neal 2026-12-31:** release what works first, so Neal can play it on a real character in a real
world. Multiplayer and the quest move to the roadmap after release (below).

- **A release build without the test commands.** `meal`, `skulls`, `forge`, `enemies`, `selftest` and the other
  debug commands would be cheats in other players' games. They stay in a separate debug build.
- **Balance from real play:** the timings pass in section 2 ("the balance seems wrong", 2026-12-27) is done here,
  from Neal's play on a real character. Claude's own tests stay on throwaway characters and worlds.
- **Safe-removal steps, written and tested.** Warn players that removing the mod loses its items, even if they
  reinstall (P14); Necromancy levels come back (P25).
- **The README says it's tested in single player only.** Then `make dist`.
- **Nothing of the game's own changed** (2027-01-01): the goblin has its own follower asset, so the Pharaoh's
  Sceptre summons its Kalphite again (the M0 probe had re-pointed the game's asset).
- **A player install guide (README) and CONTRIBUTING.md** (2027-01-01).
- **The GitHub repo** (private, 2027-01-01) and an Action that runs lint and every test on each push.
  Releases are built on Neal's PC (the pak needs the editor and the game's files): `release.py`, then
  `release.py --check v<version>`, then Neal runs `gh release create`.

**Done when** Neal has played the release build on a real character and is happy with it. Publishing outside our
git repo (Runeforge) waits for later and needs Neal's go-ahead.

### M7: the wiki

**Pulled forward into M6 (Neal, 2027-01-01):** the repo is public and Neal needs the wiki to play by. The GitHub
wiki is on (its first page made by Neal), so the "drafted, later pushed" step below is now: built in `docs/wiki/`,
then pushed to the wiki with Neal's go-ahead.

A GitHub wiki for the skill, laid out like the Dragonwilds wiki's skill pages (for example its Attack page) as if
Necromancy came with the game, and a little more detailed. **Our own words:** that wiki is CC BY-NC-SA, so we follow
its layout, never its text.

- **The skill page:** a header (released, description, icon); Equipment (the Skillcape, soulbearer skulls); Spells
  (Spell | Level | Runes | Description, with a note on each); Boosts and Perks (Perk | Description); Experience
  calculation; Levelling (Level | Ability | Type | Description, 1 to 99); Journal (in-world text of our own); and a
  navigation box (`_Sidebar.md`, `_Footer.md`).
- **More pages:** each spell, the Ossuary Altar, skull recipes (Item | Materials | Station | Level), minions
  (Monster | Power level | Region | Style | Skull), the Skillcape, and a training guide.
- **Tables built from the data files** (roster.lua, config.lua, the jsonc files) by a script, with a test that fails
  when a page is out of date.
- **Drafted in `docs/wiki/`.** The GitHub wiki is its own repo, and pushing to it publishes it: Neal pushes it, or
  tells Claude to. Later, a GitHub Action could copy `docs/wiki/` to the wiki on each push (Neal's idea).
- **No screenshots yet** (Neal is thinking about it). Our own icons and cape art are fine. They'll be wanted for
  Runeforge, but nothing is published outside our git repo for now.

### M8: look back, and a game-mod plugin

Added by Neal, 2026-12-20. Moved before the multiplayer test and the quest (Neal, 2026-12-31): the review is done
while the history is fresh, with a short section added after the release has been played.

1. **Review the whole project:** git history, `docs/probes/`, this spec, `tools/dw.py`, the tests, and Claude's
   notes and past sessions. List what sped us up, what wasted time and what broke, each with evidence (a
   commit, a probe or a count), not from memory.
2. **Pick with Neal** what is worth reusing. Likely candidates, to be checked by the review: probe first and
   record it, back up then install then compare, commands through a file and results through the log, dry runs
   outside the game, reading the game's own files instead of guessing, and the test loop above.
3. **Add a game-mod plugin to `../game-factory`,** next to `unity-game-factory` and `rust-app-factory`, following
   that repo's layout, tests and version rules. Keep what is true of any game mod apart from what is only true
   of Dragonwilds, UE4SS and RuneSchema. No game files, saves, personal paths or Jagex art go in it.
4. Work there on its own branch. Neal reviews and merges.

**Done when** Neal has approved the review, the plugin passes that repo's checks and installs, and it has set
up one small new mod project from scratch.

## Roadmap after release

Agreed with Neal 2026-12-31. In no fixed order yet.

- **Multiplayer and dedicated servers** (was M7): test with a second player and a dedicated server: corpse claims,
  kill credit, disconnects and performance, and which player wisps and skulls fly to (section 4). Add a host setting
  for the party's minion limit, starting at 8, and a separate one for Night of the Living Dead hordes.
- **The quest** (was M6): an original NPC teaches the skill: a vain talking cat who expects an audience. Her name
  and lines are ours, not from the books, and Neal approves the script first. Sketched 2026-12-31: an opening
  quest, then a ritual at the Ossuary Altar for each spell (15, 30, 45, 60, 99). Still open: whether a ritual
  teaches its spell, or the level does and the ritual is a bonus (that one needs a probe of RuneSchema's NPC and
  quest support).
- **More custom items.**
- **Polish:** crop the countdown portraits to head and shoulders.
- **Screenshots** for the wiki and a Runeforge page.

## 9. Names and permissions

Not legal advice.

- *Second Chance* and *Clockwork Triplicate* stay as a nod to Donut, and *Night of the Living Dead* as a
  nod to the film. Short names and phrases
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
2. Should a raised monster look undead (ghostly tint)? Assumed yes, if it's cheap to do. **2026-12-23:** Neal liked how
   the game's reanimated monsters glow; the idea is a glow in the colour of the minion's wisp (section 4).
3. ~~What do boss skulls cost and how do they drop?~~ **Decided 2026-12-28: no bosses as minions** (section 4).
4. Mastery and feeding (section 4): keep either of them? Decide after M3.
5. ~~Which spells come next?~~ **Decided 2026-12-17:** Scout, Last Rites and Night of the Living Dead
   (section 2).
