# Necromancy skill: spec

A new 1–99 **Necromancy** skill for RuneScape: Dragonwilds. You raise what you kill, or harvest its
soul and save it for a fight that deserves it. The grind is the point: harder monsters take more
work to store and repay it when you release them.

Inspired by how Princess Donut fights in *Dungeon Crawler Carl*: raise a corpse, then multiply it.

Status: design agreed, nothing built. **Start with milestone 0.** Numbers marked *(tune)* are first
guesses and live in data files, never in code.

## 1. The loop

Every corpse has **one** use, shared by the whole party:

- **Raise** it now. It fights for you for a short time. No fragments.
- **Harvest** it. You get one fragment of that monster and nothing else.

Enough fragments of one monster plus a crafted **soul vessel** bind into one **soul**. Releasing a
soul summons that monster anywhere, no corpse needed, and uses the soul up.

The moment to build toward: farm Abyssal demons, bind one, carry it to a boss, release it, triple
it, then rupture the copies as they run out.

## 2. Spells

| Spell | Level | What it does |
| --- | --- | --- |
| **Second Chance** | 1 | Raises the nearest fresh corpse within 10 m *(tune)* as your minion |
| **Soul Harvest** | 15 | Takes one fragment from the nearest fresh corpse and consumes the corpse |
| **Soul Release** | 15 | Summons the monster in the selected soul slot and spends that soul |
| **Clockwork Triplicate** | 45 | Adds two temporary copies of one minion, so three fight. 30 s, or 60 s from level 75 |
| **Soul Rupture** | 60 | Detonates your copies for area damage. Never hurts players, buildings or minions |

- Spells cost runes and have cooldowns *(tune)*. Triplicate has the longest cooldown, 5 minutes to start.
- Copies have 40% of the original's health and damage *(tune)*. A copy can't be copied, harvested,
  raised or refunded.
- Display names come from `spells/*.jsonc` only, so any name can be changed in one place. Code and
  asset IDs use neutral names: `Raise`, `Harvest`, `Release`, `Triplicate`, `Rupture`.

## 3. Progression

| Level | Unlock |
| --- | --- |
| 1 | Second Chance on power level 1 monsters |
| 10 / 20 / 35 / 50 / 65 / 80 | Raise and bind power level 2 / 3 / 4 / 5 / 6 / 7 |
| 15 | Soul Harvest, Soul Release, 1 soul slot |
| 30 / 45 / 65 / 80 | 2 / 3 / 4 / 5 soul slots |
| 40 / 65 / 90 | 2 / 3 / 4 minions at once (1 before that) |
| 45 | Clockwork Triplicate |
| 60 | Soul Rupture |
| 75 | Triplicate lasts 60 s |
| 99 | Boss souls |

Copies don't count against the minion cap, so the most one player can have is 4 minions + 2 copies.

**XP** *(tune)*, where PL is the monster's power level: raise `10 × PL`, harvest `10 × PL`,
bind `25 × PL²`, release `25 × PL²`. High-level souls must always beat farming rats. Kills made by
minions credit the player as normal.

## 4. Soul economy

| Power level | Example | Fragments | After mastery | Vessel | Slots | Lasts |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | Giant rat | 3 | 2 | Basic | 1 | 2 min |
| 2 | Goblin warrior | 4 | 3 | Basic | 1 | 2 min |
| 3 | Dire wolf | 5 | 4 | Mid | 1 | 3 min |
| 4 | Abyssal demon | 6 | 4 | Mid | 1 | 4 min |
| 5 | Zogre | 8 | 6 | High | 1 | 5 min |
| 6–7 | Hellhound, Kalphite guardian | 10 | 7 | Top | 2 | 5 min |
| Boss | Velgar, Imaru, Kalphite queen | Decide in M5 | – | Top | 3 | 1 min |

- **Raised corpses** last half as long as the same monster released from a soul.
- **Fragments** are unlimited and per monster type. Only whole souls use slots.
- **Mastery:** after releasing 5 souls of a monster, its cost drops by a third (rounded up).
- **Survivor refund:** if a released minion is alive when its time ends, refund a third of the
  fragments that were spent (rounded down, minimum 1). Dismissing early counts as surviving only in
  the last 10 s. Copies never refund.
- **Feeding:** sacrifice a stored soul to add `20 s × its PL` to a living minion, up to double its
  normal time. This keeps low-level souls useful.
- **Vessels** are crafted items. Basic uses early materials; each tier uses that stage's resources.
- **It has to feel strong.** A released monster keeps its real attacks, health and power level.
  Nobody farms a weak copy twice.

**No farming loops:** minions and copies never leave a usable corpse. Feeding and refunds must never
return more than was spent.

## 5. Rules that must never break

1. Minions never target or damage players, other minions, tamed creatures or buildings. This
   includes area attacks.
2. Minions are never saved into the world. No orphans after quit, crash, death or reload.
3. Removing the mod never stops a character or world from loading.
4. The host decides everything: kills, corpse claims, spawns, XP and souls. Clients only ask.
5. A soul is spent only after its monster has spawned. If spawning fails, the player keeps it.
6. Minions are dismissed on owner death, disconnect, world exit, or when more than 80 m away and
   unable to catch up *(tune)*.

## 6. What we know about the game

Checked 2026-12-16 against RuneSchema source commit `b225c34` (2026-12-11) and the
`dungeon-crawler-carl` spike notes. **Re-check after every game or RuneSchema update.**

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
  spells/10-spells.jsonc          the five spells: names, icons, costs, cooldowns
  assets/, recipes/               soul vessels
  quests/, npc/, dialogue/        the intro quest (M6)
  ue4ss/Necromancy/Scripts/
    main.lua                      startup and wiring only
    config.lua                    every number marked (tune)
    roster.lua                    one row per monster, data only
    rules.lua                     costs, slots, XP, refunds, mastery. Pure Lua, no game calls
    corpses.lua                   kill tracking and one-use claims
    minions.lua                   spawn, friendliness, timers, dismissal
    souls.lua                     fragments, slots, saving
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
  -- optional overrides: fragments, slots, seconds, boss
}
```

Saved per character: fragments by monster id, filled slots, releases per monster (for mastery) and a
schema version. Unknown ids are kept, not deleted, so a removed monster can come back.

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

### M2: a real skill

Necromancy in the Skills panel, gaining saved XP. Second Chance, Soul Harvest and Soul Release cast
from the Spellbook. **Done when** the debug keys are gone and levels gate what you can raise.

### M3: the soul economy

Fragments, vessels, slots, mastery, refunds, feeding and saving, plus a way to see and select souls.
Start with an on-screen message and a key to cycle slots. **Done when** every rule in section 4 has a
passing test and a full farm, bind and release cycle works after a restart.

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

1. Can other players in your party see your fragments or trade souls? Assumed no.
2. Should a raised monster look undead (ghostly tint)? Assumed yes, if it's cheap to do.
3. Which fragments and slots do bosses cost? Decide in M5 after trying one.
