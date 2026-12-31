# Probe 05: the new spells (M4)

Probes P19 to P22 are defined in `docs/SPEC.md`, M4. Only Neal's in-game results count.

## P19 Scout, walking (PASSED 2026-12-21)

**Question:** does a minion obey a walking order, and does it stay to fight or run straight back?

What we know, and from where:
- `AIController:MoveToLocation` is Unreal's own walking order (string in the game's exe; inputs from
  `AIController.h` in the installed 5.6 engine).
- A minion follows because it is "confused": `DominionAICharacter:ShouldFollowConfuser`. The switch is
  `bShouldFollowConfuser` on `GE_Confuse` (usmap). `IsConfused` is a separate check, so turning only the follow part off
  might keep it friendly. That is the next try if orders are ignored.
- Aiming (`game.lookSpot`) already worked in P23.
- The leash (`leashM`, 80 m) still applies. Scout reaches 40 m.

Commands, with a minion out and looking at a spot 15 to 30 m away:
- `scout`: one order, then 40 s of log lines.
- `scout hold`: the order is repeated every half second until the minion arrives, then it is left alone.

**Pass:** `scout: ARRIVED`, and with enemies near the spot it fights them there.
**Fail:** `result 0`, or its distance to the spot never drops, or it turns round at once after arriving with enemies near.

### Run 1 (2026-12-21 08:04): the game crashed before the order was given
- Last line: `scout: effect GE_Confuse bShouldFollowConfuser=not found`. The dump shows an access violation in `UE4SS.dll`
  0.4 ms later. The next step was `paramsOf` listing the inputs of `MoveToLocation`; the line it logs never appeared.
- `paramsOf` had worked on other functions. Which input broke it is not known. It is no longer used here.
- Says nothing about walking: no order reached the goblin.
- `GE_Confuse`'s default object was not found, and no `ConfuseGameplayEffectInstance` matched the goblin. The backup
  plan (turning the follow switch off) needs another way to reach it.

### Run 2 (2026-12-21 08:08): it goes there, then comes back
- One `scout` order, no enemies. Neal: the effect appeared where they aimed, the goblin ran to it, and it came back.
- Log: order result 2 (accepted). Still for 2 s, then 36 m in 7.5 s (`ARRIVED after 9.5 s`). It stood 1.3 m from the
  spot until about 12 s, then ran back and stopped 4.4 m from Neal at 19 s.
- `IsConfused` and `ShouldFollowConfuser` stayed true throughout, so it was still friendly and following.
- So one order overrides following, but only until about 2 s after it arrives.
- **Next:** the same with enemies at the spot. Does it stay and fight?

### Run 3 (2026-12-21 08:10): it fights there. P19 passes.
- One `scout` order, 28.8 m, with enemies near the spot. Neal: "it charges in to kill enemies and kills them all once
  all enemies are dead and the aggro is gone it comes back to me".
- Log: arrived after 8 s, stood 2 s, moved off, then killed a giant rat (16 s) and a goblin archer (26 s), +20 XP each.
  It was still 28 m from Neal when the log stopped at 40 s.
- So the order needs no repeating, and P20 (teleport) isn't needed. `scout hold` was never used and is removed.

## Scout, the spell (PASSED 2026-12-21)
Cast from the Spellbook: Surge clone, 2 air and 1 nature rune, 10 s cooldown *(tune)*, level 15. The icon is a stand-in from
the game. **Check:** a character already past level 15 gets it, runes are taken, no dash, the goblin goes, the messages show.

### Run 1 (2026-12-21 09:56 to 10:00): passes
- Tester, already level 55, has the spell, so adding one below a character's level works. Neal: "everything is working
  as expected".
- Log: with no minion out, "no minion to send" and its message. Then four casts on one goblin, all accepted: 36 to 44 m
  away, arriving in 9 to 12 s. The fourth, cast 2 s after it arrived, sent it straight on to a new spot.
- No enemies died in these casts. Fighting at the spot was seen in P19 run 3, which used the same order.
- **Still open:** our own icon, and runes are spent even when there is no minion to send.

## Last Rites, the spell (rules work; the effect was not noticed)
Level 30, Surge clone, 2 nature and 1 law rune, 60 s cooldown *(tune)*. Blesses the newest minion for 30 s; each kill adds
15 s, up to double its starting time. The effect is the game's `NS_VFX_PrayerActivate_Reanimate`, unseen by us so far.

**Pass:** the effect shows on the goblin and ends by itself; a kill within 30 s logs `Last Rites: +15 s`; a kill after that
adds nothing; the goblin really outlives its 2 minutes.

**Watch:** the follower asset's `FollowerLifetime` is 90 s. A goblin was still friendly and following 98 s after its summon
(Scout run 1), but none has been seen near the 4 minutes Last Rites allows. The log prints `friendly=` every 10 s.

### Run 1 (2026-12-21 10:04): the time is added, but the player can't tell
- Neal: the goblin killed its target; "I'm not sure I saw anything happen", and suggested the countdown show it.
- Log: blessed at 24 s old with 96 s left. It killed a goblin archer 21 s later: 76 s became 91 s. It was dismissed at
  about 2 min 19 s ("time is up") instead of 2 min, and was friendly throughout.
- The effect call gave no error, but Neal didn't notice an effect. Whether it drew at all is unknown.
- **Not seen yet:** a kill after the blessing ends, several kills, or a goblin near 4 minutes.

## Minion countdown (leads only, UNPROBED)
From the asset list and the usmap, 2026-12-21:
- Widgets: `/Game/UI/HUD/VitalsBars/WBP_HUD_PotionBuffListEntry` (has minutes and seconds text) and its food and drink twins;
  `/Game/UI/HUD/StatusEffects/WBP_HUD_EffectsDisplayLists` and `WBP_HUD_StatusEffectListEntry`.
- **First choice:** a status effect of our own that does nothing. `DominionGameplayEffectData` has `Name`, `Icon`, `bShowInHUD`
  and `Data` (which holds the duration, P3c), so the game might draw the icon and timer itself.
- **Second:** `DA_AbilityDisplay` (`AbilityDisplayDataAsset`), whose entries carry `Name`, `Icon` and `TimeLimitExpireTime`.

### Trace run 1 (2026-12-21 10:12): how the game does it
Read-only `trace` command while Neal used a focused attack potion, a redberry tea and a roast dinner, plus a screenshot.
- **Where:** one row in the bottom left corner. Water, food and carry weight, a divider, then a round icon per buff: drink,
  food, potion. The row is `WBP_HUD_PlayerVitalsBars_C` > `WBP_SurvivalCore_Upkeep`.
- **Look:** a white picture on a dark circle, a ring round it that empties, and the seconds left below as a plain number
  (`223`, not minutes). The ring is blue for drink, green for food, white for the potion.
- **How:** `WBP_HUD_DrinkBuffListEntry_C`, `..FoodBuff..`, `..PotionBuff..`. `DurationText` holds the number, `ItemImage` the
  picture, and `ProgressBarDynamicMaterial` has one number, `Percent`, from 1 down to 0.
- **They follow the food, drink and potion components**, not effects in general. `GE_Quenched` has `bShowInHUD=true` and 300 s,
  but it was the drink widget that showed it. `bShowInHUD` was also true on hidden cooldowns.
- So the "harmless effect of our own" idea probably won't draw anything by itself, and effects can't be cloned by
  RuneSchema (its effects loader only names cooked classes).
- `STATUS_EFFECT_OverEating` used the other list, `WBP_HUD_EffectsDisplayLists_C`, with a title and no number logged.
- Windstep showed no spell timer widget in the log.
- **Not tested:** a second potion while the first runs.
- **Tracing lesson:** an effect's `Data` is a class; its settings are on `Default__<class>`.

**Next to try:** our own copy of one of these round icons beside the row, with the number, picture and `Percent` set by the
mod. **Risk:** the widget may expect a real potion behind it, and crash or overwrite our values without one. If so, build the
same look from plain image and text widgets.

### Our own icons (WORK, 2026-12-21; see what is still open below)
Neal wants one icon per minion. Each is built from plain widgets with the game's art, ring and text style, and added to the
same row as the food, drink and potion icons, so no fake potion is needed. Green ring, small Necromancy skull, seconds left.
It blinks for 2 s when Last Rites adds time.

**Run 1 (10:18): the icons weren't reached.** The skull was used and no goblin came. The game's own log (RSDragonwilds.log)
says `LogFollowerComponent: OnFollowerSpawned() : Request spawn at location failed`, so the game found no place for it. Neal
kept the skull. Cause not proven; a screenshot minutes earlier shows a sloped bank beside a waterfall. The player now sees
a message.

**Pass:** an icon appears with a minion and goes with it; the number and ring count down; two minions show two icons; it lines
up with the game's icons with and without a potion running; reloading and leaving the world leave nothing behind.

**Run 2 (10:19): works, but the picture was a white square.** On open ground the goblin appeared, and its icon sat in the
row at the right size with the number counting down (screenshot: 27). `LoadAsset` can't find files from our pak, because
they aren't on the game's asset list, so the picture was empty. Now loaded with `AssetRegistryHelpers:GetAsset`.
Last Rites in the same run: +15 s for a rat killed at the end of the blessing; two later kills correctly added nothing.

**Run 3 (10:23): passes.** Neal: no white square, and Triplicate worked "with all three getting a timer". Log: one icon for the
goblin, two more for the copies, and both copies dismissed on time after 30 s.
- **Still open:** the blink when Last Rites adds time hasn't been confirmed by Neal; lining up beside a running potion or food icon;
  nothing left behind after leaving the world.

**Run 4 (10:26):** Neal confirmed the blink works and likes it, and that our icon shows beside running food and drink icons,
but too small. Measured from a screenshot: the game's circles are about 1.33 times ours. Resized from 48 to 64.

**Run 5 (10:27): the size matches.** Screenshot beside running drink and food icons: same circle size and spacing, 2 pixels too
low (`DROP` changed from 5 to 1, not yet seen). Still open: nothing left behind after leaving the world.

## P21 Soul Rupture (plan, nothing tried yet)
**Don't use the game's area damage.** Its blasts are `DelayedDamage` actors with a `DelayedDamageInflictionComponent`, which hits
whatever overlaps and needs `IgnoreActor` per player (usmap, exe strings, `docs/reference/other-mods.md` section 3). One
missed name hurts a player or a building.

**Instead, pick the targets ourselves:** go through the living monsters near the minion (`DominionAICharacter`, as the death
scan already does), keep only hostile ones that aren't our minions, and damage each one directly. Players and buildings
are never on the list, so they can't be hit by mistake. The explosion is then only a visual effect.

**To find out, in this order:**
1. Which call damages one monster. Candidates: Unreal's `GameplayStatics:ApplyDamage` (does the game's health listen to
   it?), then the health component's own functions, which already worked on the player (`SetHealth`).
2. Whether the kill counts as the player's or the minion's (XP, drops, quests).
3. Then the spell: the minion and its copies vanish with an effect, and each does its share.

**Test command:** `hurt` (way 1), `hurt health` (way 2), `hurt kill` (way 2, enough to kill). Each picks the nearest hostile
monster within 25 m and logs its health a second later.

**Pass:** hostile monsters in range lose health; the player, a building, a second minion and peaceful animals lose none.

### Icons and Triplicate, run 6 (2026-12-21 10:28)
Screenshot: three minion icons level with running drink, food and potion icons. Triplicate's copies started at 36 s at about
level 56, as the new even rise says.

### P21 run 1 (2026-12-21 12:51): one monster can be hurt and killed
On a spawned hostile goblin, 12 m away. No crash.
- **`GameplayStatics:ApplyDamage` does nothing here:** it returned 10, but health stayed at 140.
- **`HealthComponent:SetHealth` works:** 140 -> 130. Neal: the health bar moved, but the goblin "didn't react at all".
- **`SetHealth` to 0 kills:** dead=true, and our death scan saw it (corpse can be raised). `FatalDamageInfo` named
  **no killer**, so the spell has to credit the player itself.
- **Waiting on Neal:** how the death looked, whether the wisp dropped and flew over, any XP.
- **Not tested:** player, building, second minion and peaceful animals staying unhurt; bosses; whether survivors get angry.
- **Neal on run 1:** it looked like it hovered, then fell, made a dying expression and slowly disappeared. No XP.

### P21: the spell (built 2026-12-21, UNPROBED)
Soul Rupture: level 60, 3 fire + 1 astral rune, 60 s. Your newest minion and its copies explode; each hits hostile monsters
within 6 m of itself. Per power level: 50 from a skull minion, half that from a raised one, 40% of the original from a copy
(goblin and two copies: 100 + 40 + 40). Kills give Necromancy kill XP from us. Nothing in reach: the minion stays, with a message.
Test command: `rupture`. A second later the log lists any other creature nearby, or the player, that lost health.
**Pass:** enemies lose the listed health; "others nearby lost nothing" with the player, a second minion and a peaceful animal
within 25 m; a building next to the blast is undamaged (Neal looks).

**Run 1 (2026-12-21 13:00): works with one goblin.** Test command, not the Spellbook. A giant rat with 43 health took 100 and
died; +20 kill XP; "2 others nearby lost nothing" (the player and one creature the log doesn't name). At 12:59, with nothing in
reach, the minion stayed. Neal: "I think it looked good".
- **Still open:** copies, a second minion, a peaceful animal, a building, a boss, sound, casting it from the Spellbook.

**Run 2 (13:03): one goblin, scouted to a full-health goblin.** Asked for 100 of 140; Neal saw the health bar drop, and "it
actually looks really cool". The player lost nothing. The survivor **did not chase** Neal: the hit doesn't make monsters angry.
To decide: should survivors turn on the player? No building of Neal's was near, so buildings are still untested.

**Run 3 (13:05): two enemies in one blast, no copies.** Goblins with 83 and 140 health each took 100; the first died. Kill XP
is right: +20 took the skill from 62,882 to 62,902, and the skill itself read 62,902 afterwards. "2 others nearby lost nothing".
Neal on their wall: "I believe it was undamaged" (not a firm check; repeat with the triple blast).

**Run 4 (13:08): the copies failed, the blast worked.** `triple` got no copies; the original hit a goblin archer for 100 of
120, and "5 others nearby lost nothing".

### No room to summon: retry (built 2026-12-21, UNPROBED)
The game's log had six `OnFollowerSpawned() : Request spawn at location failed` between 12:59 and 13:08, against four summons
that worked. `Request spawn AI failed!` follows about 70 ms later. `FollowerComponent` and `FollowerDataAsset` have no
setting for the spot (usmap), so we can't choose it. Now we ask again every 0.75 s, 8 times in all (about 6 s), before the
message and refund. **Not known:** whether the same spot can work a moment later, or only once the player moves or turns.
The log's `appear: ... try N` will tell.

**Neal on run 4:** "The explosion piece worked and no damage to structures but damage to enemy". Buildings: **passes**.
**Neal on the failed copies:** they were standing on a platform. A minion should land on the platform or on the ground nearby.

**No room, run 1 (13:12, on the platform, no walls or roof): 8 tries, 8 failures.** `K2_ProjectPointToNavigation` said the
player's feet were on walkable ground, so a missing navmesh under the player is **not** the cause, and asking again in the
same place doesn't help. Next (UNPROBED): `AiDirector.PendingAdhocSpawnRequests[].SpawnInfo.SpawnLocation` holds the landing
spot. Log what the game picked, and point each retry at another walkable spot 3 m around the player (`spawn spot:` lines).

**No room, runs 2 and 3 (13:13, same platform): still nothing, two more causes ruled out.** Stopped here after three tries
(CLAUDE.md rule).
- Steering never ran: `PendingAdhocSpawnRequests` has no new entry right after `ToggleFollower` (reading it didn't crash).
- Not a monster limit: 32 of `MaxNumberOfAI` 200, dynamic spawning on.
- **Not known:** whether the platform itself is the cause. The same spot hasn't been compared with open ground a few steps away.
- **Next ideas:** (a) for one frame, stand the player on open ground nearby, call `ToggleFollower`, and put them straight back;
  (b) spawn the goblin ourselves, as `enemy` does, and find how the game makes it friendly (P3c failed at that).

**The platform is the cause (13:16).** A few steps away on open ground the goblin came on try 1, after 121 ms, with the same
walkable-ground reading and the same monster count (32 of 200).
**Built (UNPROBED):** each retry stands the player on walkable ground nearby (4 m, then 6, 8 and 10 m, different directions)
for the `ToggleFollower` call only, then puts them straight back in the same frame. Log: `borrowed spot: ...`,
`appear: ... try N`, `appear: it landed ... m from you`. Works only if the game reads the player's position during the call.

**No room, run 4 (13:17): summoning from a borrowed spot fails too.** The player really stood 4 to 10 m away for each of 7
calls and was put back at once; every call was refused. So the game probably reads the position later than the call (not
proven). `OnFollowerSpawned` isn't listed beside the component's callable functions (exe strings), so we can't hand it a goblin
of our own. **All of this experiment was removed from the code** (02573bf to 33595aa hold it). A failed summon now shows its
message after 2 s instead of 5.
**Left to try, later:** spawn the goblin ourselves (works anywhere, as `enemy` does) and make it friendly with the game's
Confuse effect. P3c tried that in the same frame as the spawn and it didn't take; try it a second or so after instead.

**P21 run 5 (13:22): the triple blast works.** Summoned, Clockwork Triplicate cast as a spell, Scout, then `rupture` 20 s later.
All three exploded and the enemy goblin took 180 (100 + 40 + 40; it had 83 left), so both copies were within 6 m of it. +20
kill XP; "3 others nearby lost nothing". Scout only orders the original, but the copies were at the fight by then.

**P21 run 6 (13:24 to 13:26, level 62): passes from the Spellbook.** With two minions out, only the newest exploded; the "2 others
nearby" lost nothing. At 13:26:38 the spell itself was cast: 100 to a full-health goblin. Neal: "I believe everything worked and
it feels honestly surprisingly fluid thus far".
- **Still open for P21:** a peaceful animal seen unhurt, a boss.

## Per-level bonuses (SPEC 3; built 2026-12-21, UNPROBED)
Minions last 0.5% longer per level above 1 (a goblin at 62: 156 s from a skull, 78 s raised). Soul Recovery: 0.25% per level (about
15% at 62) for one wisp when a skull minion's time ends; never for raised minions, copies, or a minion that dies, is
ruptured or is dismissed. Test command: `luck` also makes the next one certain. Log: `Soul Recovery: one ... wisp back`.

## The Skills panel (built 2026-12-21, UNPROBED)
Neal: our per-level bonuses don't show; Prayer's panel is the example (a "1% increase prayer duration" row per level, the total
under the icon). RuneSchema `MinorPerks` makes those rows, but each applies a real game effect ending in `_C` to the player. We
borrow `GE_Skills_Prayer_MinorPerk` and clear `AttributeToModify` on our own copy before the world loads (`quietRows`).
Also new in the list, without effects of their own: Soul Recovery (shown at 2; it really starts at level 1 with 0.25%),
Stronger Souls (10), Second, Third and Fourth Minion (40, 65, 90).
**Pass:** rows read "0.5% longer lasting minions"; the total at 62 reads 30.5%; the log says `quiet rows: ... -> nothing` **before**
`entered a world`; prayers don't last longer than before.
**Watch:** the panel may round 0.5%. Only one text fits on the rows, so Soul Recovery is a perk instead.

**Per-level bonuses, run 1 (13:33, level 62):** summoned for 157 s, dismissed 161 s later by the clock (our timer counts ticks and
runs about 2.5% slow), and the log says `Soul Recovery: one goblin_warrior wisp back` (forced with `luck`). Neal: "yes I did. It
worked as expected". **Passes.**

**Skills panel rows, run 1 (13:38, level 62):** a row per level and the 30.5% total show, but with Prayer's words, and the borrowed
effect was still active: UE4SS ignores `nil` for class fields. Fixed by copying an empty class field and setting
`Data.OverrideTooltipStatName`; after a live reload a row read "0.5% Longer lasting minions" (`rows` command). Prayer's own effect is
unchanged. Neal: the rows should use a small one-colour symbol like the other skills. Those are `T_Icon_SkillTree_<Skill>` (read
from the open page with `rows`); ours is `art/icons/necromancy_row_icon.py`. After a clean start (13:44) the log shows our copy cleared before the world
loaded and Prayer untouched. Neal: "everything looked good". **Passes.**

**Boss combo, plan:** `boss` spawns the Garou King (`BP_AI_ThaneBeast_MiniBoss_Character`, from the game files; its Prayer soul is
built on that class) 20 m ahead at the game's own power level, unsaved, and logs its health whenever it changes. Neal then summons,
scouts, blesses, triples and ruptures. **Pass:** all three explode, the boss loses 180 at level 62, and nothing else is hurt. Also
watch whether it turns on Neal afterwards.

**Boss combo, run 1 (14:00, level 62, two goblins out):** the Garou King has 810 health at power level 4. Triplicate, then Rupture:
one goblin exploded for exactly 100 (525 -> 425), 2 others nearby lost nothing. Neal: the boss chased them afterwards, and the
remaining goblin killed it (+40 XP, the kill credited to our minion). **Not a full pass**: no Last Rites was cast, and only one
exploded. Found:
- The goblin that was copied died first, so its copies had no original; Rupture took the other goblin, which had no copies.
- The log says that goblin was killed by one of our own minions (`..._2147456514 <- your minion`). That breaks SPEC 5 rule 1. Cause
  unknown; a stray swing is a guess. **To fix.**
- Scout sent only the newest goblin. Neal: it should send all of them. Changed: every minion and copy goes. **Unprobed.**

**Scout sends everyone, run 1 (14:06):** `sent 4 of your 4 minions` (two goblins, two copies). Three were logged arriving in 7 to 8 s;
the fourth got within 7 m and joined the fight. Neal: "that worked all ran into battle". **Passes.**

**Boss combo, run 2 (same fight):** Triplicate, Scout, Last Rites and Rupture were all used on the Garou King, and Tester killed it.
Rupture took exactly 100 (246 -> 146), 2 others nearby lost nothing. Again only one goblin exploded: one copy was killed by the boss at
33 s, the other ran out of its 39 s, 10 s before Rupture. Both minions that died were killed by the boss, none by ours.
**Left:** a triple blast on the boss (cast Rupture soon after Triplicate).

**Boss combo, run 3 (14:09, `triple` command used while the spell was on cooldown):** Rupture 11 s after the copies appeared. All
three exploded and the Garou King took 180 at once (639 -> 459); 3 others nearby lost nothing. Neal: "they all exploded". Neal
thought the blast killed another goblin: the second one died 9 s later, killed by the Garou King per the log. **The triple blast on a
boss passes.** Last Rites wasn't cast in this run; it was in run 2.

Neal on the boss combo: "i'd call this a success at this point. The initial concept is working as we'd want". **Boss combo passes.**

**Goblins hurting each other, plan:** one of the five minions that died in the boss fights was killed by another of ours (first fight).
Read-only hit log: when a minion loses health, `hit:` names everyone within 5 m and how each sees the other (`GetAttitude`: 0
friendly, 1 neutral, 2 hostile). If ours see each other as 2, they pick fights; if 0 or 1, it's stray swings.

**Goblins hurting each other, run 1 (14:14, four minions on the Garou King, no Rupture):** every reading between two of ours is
`2` (hostile), both ways. Three minions died, all to the King. Two of the seven hits were for 57, the same amount the King lost at a
time, and the King's clear hits were 82 and 50; at the first 57 the King was 4.8 m away and another of ours 1.1 m away. So those two
were probably ours; the log can't prove who landed a hit. Neal couldn't tell by eye.
- Next: `DamageNativeComponent.LastDamageEvent.Instigator` (usmap) should name who landed each hit. **Unprobed.**
- What sets the attitude is unknown. The mod never sets one between minions; the Confuse effect that makes them ours is the suspect.
- Fix ideas: make them friendly to each other (preferred, no known way yet), or give back health lost to another of ours. The second
  can't undo a killing blow.

**Who hits whom, plan:** `LastDamageEvent` sits in an instanced struct, so it isn't read. Instead `attack:` lines come from each creature's
`AiAttackComponent` records (usmap): damage, and the victim nearest to the recorded spot; `<- OUR OWN` marks one of ours hitting another.
Neal also asked: can the player stand back and use fire spells without hurting their minions? `staff` gives the Ancestral Staff and 200
fire, air, earth and water runes (the game's Tier 8 preset). A `hit:` line with no matching `attack:` line points to the player's spell.
**Unprobed.**

**Who hits whom, run 1 (14:18, two goblins and two copies, player with staff and fire spells):** the `attack:` records work. Every
one of the six logged losses on our minions matches a hit by the Garou King (50, 82, 133), as do the killing blows; **no `OUR OWN` hit** this
time. Our goblins hit for 57 or 93. So the 57s seen in the 14:14 fight fit a goblin, but that is still not proven.
**Fire spells:** 9 fire casts (14:19:18 to 14:19:40), no minion lost health without a matching King hit, so none was hurt by fire. Whether a
shot ever struck a minion isn't known.
**Neal:** ranged was "quite annoying because it felt like my autoattacking was locking onto our minions".
**Aim, plan:** set `DominionAICharacter.bIsTargetable = false` on each minion as it appears. **Pass:** the log says `true -> false`,
Neal's aim goes past them to the boss, and monsters still fight them. **Unprobed.**

**Aim, run 1 (14:26, two goblins, two copies, fire spells):** Neal: "my mage ranged attacks felt like normal. Much much improved". The King
still attacked the goblins (50, 50, 133). 7 fire casts during the fight; no loss on a minion that a creature's hit doesn't explain. **Passes.**

**Who hits whom, run 2 (same fight): proven, ours hurt each other.** The same swing hits the King and the goblin next to him:
14:26:21 a copy hit the King and another copy for 57 each; 14:26:23 again, killing that copy; 14:26:28 a goblin's 93 killed the King and
the other copy together. Both minions lost in this fight were killed by ours. So these are swings catching a neighbour, not goblins
picking fights, and they count because ours see each other as hostile. Breaks SPEC 5 rule 1. **To fix.**

**Making minions friends, plan:** the friendly kalphite (`BP_AI_KalphiteFriend_Character`, read from the cooked asset) overrides
`BP_CanDamageEachOther(OtherActor) -> bool`, using an "is it a ..." check: the game's own way to stop a pet hurting its kind. Of the 250
cooked creature classes searched, only it and the Black Knight Titan override it. The goblin class doesn't, so our hook may never see the question.
- `friends`: asks it for every pair of our minions and the boss, then counts for 60 s how often the hook sees the game ask.
- **Hook sees it:** answer "no" for two of ours. **Never seen:** cook a goblin class with its own version, or give back lost health.
- Seen but not used: the Summoning Skill mod notes a damage-modifier filter for this. SPEC section 9: don't copy it.
**Unprobed.**

**Making minions friends, run 1 (14:33): the hook never sees it.** Asked directly, the game says two of ours can damage each other
(`true`, both ways), and the hook saw those 2 calls. During the fight it counted 0 questions from the game, while our goblins landed
hits. So the mod can't answer for them without a goblin class of our own (cooking; kept as a later option).
**Backup, plan:** when an `OUR OWN` hit is recorded, give the victim back what it lost, never more than it lost. A killing blow can't be
undone. **Pass:** a `stray hit: gave back` line follows each `OUR OWN` line on a survivor, and its next health reading is up. **Unprobed.**

**Stray hits given back, run 1 (14:38, two goblins and two copies on the Garou King): works in the log.** 14:38:25 one of ours hit the
King and a copy in one swing; the copy went 140 -> 83, and 2 ms after the loss was logged `stray hit: gave back 57 ..., now 140`. The King's
hits (50, 50, 133) were not given back. The only minion lost was killed by the King. Waiting on Neal's view.
- Weak spot: two victims standing close can both be matched to the same recorded spot (14:38:18: the King's two hits were both put on one
  goblin). The give-back can't exceed what the named one really lost, but a stray hit could go unreturned.

**Rupture takes orphaned copies, plan:** copies whose original has died now explode too, at the strength of what they were copied from, even
when no original is left. The log says `Soul Rupture: N exploding`. **Unprobed.**

**Rupture with orphaned copies, run 1 (14:42): not tested.** Both originals were alive, so no copy was an orphan. Rupture was cast at
14:42:30 and refused: `no enemies in reach; your minion stays`. It looks only at the newest goblin and its copies; that goblin was away from
the King, while the first goblin and its last copy were hitting him. **To decide:** pick the group that would hit the most instead of the newest.
**Stray hits, run 2 (same fight):** three given back in full (57, 93, 93). A fourth finished off a copy the King had left on 7 health.

**Rupture takes everyone.** Neal, on the choice of target: "would this be simple if we just said rupture works on all summonend minions at
once". Changed: every minion and copy explodes at once if any of them has an enemy within 6 m. Replaces the orphan rule. The Skills panel text
changes at the next install. **Unprobed.**

**Aimed Rupture, idea (Neal, 14:46):** cast it like Woodcutting's Splinter: aim a circle, and only the minions inside it explode, lit
up before the cast. "Rewards good players... and also when we have ranged minions keeps them safe likely."
**Where a placed spell is aimed: readable (14:51, Splinter, game build 267676).** `maxskill Woodcutting` unlocked Splinter. The cast hook
read `ModularAbilityActor.TargetInfo` (usmap): `aimed at 48151, 173376, -4125 (scale 1.0, 1.6 m from you)`. Screenshot: a faint ring,
and the logs touching it glow green at the edges. Splinter's circle (`BP_SpellPlacementVisualizer_Splinter`) only accepts `TreeLog`s
(sphere overlap in its `ValidateSpellPlacement`), so it can't be reused for minions; Confuse's and Enfeeble's trace one creature and skip
`AI.Friendly`. Lighting up our minions needs our own cooked circle; RuneSchema takes it as `PlacementActorClass` with `"CastType": "Placed"`.

**Aimed Rupture, step 1, plan:** `"CastType": "Placed"` with the game's plain circle (`BP_SpellPlacementVisualizer`, nothing lights
up), 25 m reach. Minions within 4 m of the aimed spot explode (`ruptureCircleM`, tune); none inside gives a warning. Without an aim spot
it falls back to every minion and logs `no aim spot`. **Unknowns:** whether the Surge-based spell accepts a placed cast; the circle's
drawn size compared with 4 m. **Pass:** the circle shows, the log says `Soul Rupture: N exploding` for just the minions inside it, and the
others stay.

**Aimed Rupture, run 1 (14:56, plain circle, Surge's animations): most casts refused.** Only 1 of several casts reached the mod (`no minion
in the circle`). Neal: "we are missing the animation aspect of it activating". Fix: on entering a world the mod copies Splinter's
`SpellPlacementMontage` (aiming pose), `PlacementAnimationEquipmentRequirements` (2 -> 3) and its cast montage
(`AM_PlayerM_Sorcery_Spellcast_Surge -> ..._Splinter`) onto Rupture.
**Run 2 (15:03): the cast goes through.** Aiming pose shown; the cast found the goblin inside the circle and, with nothing near it, gave
`No enemies are close enough to your minions` on screen. No circle is drawn: the base `BP_SpellPlacementVisualizer` shows nothing.
Next: Cabbage Rain's circle (sphere mesh, a ground trace, no requirement messages in its `ValidateSpellPlacement`). Needs an install.

**Run 3 (15:05): a giant rat fighting our goblin was not hit** (`no enemies in reach`): Rupture only counted creatures hostile to the
player. Fixed: anything that fought one of our minions in the last 10 s counts too (`foeMemorySeconds`); a peaceful animal nobody fights is
still left alone. Then Neal: "because of the aiming we should be able to blow it up even without enemies... It's a point click spell you
highlight then boom." Changed: Rupture always goes off on the minions in the circle. **Unprobed.**

**Run 4 (15:11): Rupture failed with a creature near** (`foughtAt` declared after use). Fixed; the dry run now has a minion and a creature
together, and reproduces the error on the old code.
**Run 5 (15:14): PASS, aimed Rupture explodes.** Cabbage Rain's dome shows (screenshot). Aimed "inside the goblin": the spot was 2.7 m from
it; `1 exploding, 0 enemies in reach`, `rupture check: 1 others nearby lost nothing`. Circle widened 4 -> 5 m, since a spot on the goblin
reads 2.7 m away. Neal: wants a bigger circle or the highlighting before using it in combat.

**Outline, plan (Neal: "we need that highlighting still in combat you'll never aim this easily"):** no editor work. Every 100 ms while
a minion is out, the mod looks for Cabbage Rain's circle actor (`BP_SpellPlacementVisualizer_CabbageRain_C`) and puts the game's
`MI_ValidSpellTargetOverlay` on each minion within 5 m of it (`MeshComponent:SetOverlayMaterial`; the name is in the exe, not probed);
off again when it leaves or you stop aiming. The cast uses the same `minions.inCircle`. **Pass:** the goblin glows green while the dome
is on it, `outline: aiming at ...` in the log, and the glow goes when the dome moves off or the cast ends.

**Outline, runs 1-4 (15:17-15:25):** the outline goes on (green glow, screenshot). It stayed on because `game.outline` returned nil, so
the mod never knew it was lit and never took it off (fixed). A spare circle sits at 0,0,0 (fixed: only a shown circle within 30 m).
The drawn dome is `BodySphere`, scale 1.8 = 0.9 m radius; with the dome visibly at the goblin's feet the goblin read 1.9-3.1 m from its
middle (it trails the aim, and the goblin's body). Now: the dome is scaled to 3 m, and a minion counts within 3.5 m. **Unprobed.**

**Outline, run 5 (15:27): PASS.** Neal: "the highlighting works now", on and off. The dome is drawn at the size we set (SetWorldScale3D
on `BodySphere` works). 5 m was "waaaay to big"; now 4 m.

**Run 6 (15:29): PASS** at 4 m; the blast finished a runt fighting our goblin (`takes 100 of 3.0 health`). Neal: 4 m "much better", now
3.5 m. **Run 7 (15:30):** the goblin at the edge went off 0.14 s before the cast arrived, so it was left out ("I thought he was in").
Now a minion that glowed in the last 0.5 s before the circle went away still explodes (`ruptureGraceSeconds`). **Unprobed.**

**Run 8 (15:32, Garou King): PASS.** Three glowed (a goblin and its copies), went off 0.1-0.2 s before the cast arrived, and all three
exploded thanks to the grace: `takes 180 of 696.0`. The goblin outside the dome stayed and fought. Neal: "that went really well". Two
changes asked: 2 m more reach (now 27 m, set live and in the data), and the blast at the cast animation's hit, as Splinter's logs pop,
not at the click: chosen at the click, set off after the time of the damage notify in Splinter's cast (fallback 0.7 s). **Unprobed.**

**Run 9 (15:38, Garou King): PASS, aimed Rupture accepted.** Two glowed, chosen at the click, blast 2.99 s later (Splinter's damage
notify): `takes 140 of 696.0`. Neal: "timing looked better range and selection might be a little buggy but its good enough at this point
and I'll continue providing feedback during gameplay." Keep the Rupture and outline log lines (circle position, distances, on/off,
`blast in`) so feedback from play can be checked.

**Peaceful animals, probe 1 (15:42, `targets`):** exist: `DominionAiFunctionLibrary:GetAiCurrentTarget(Actor)`,
`AiThreatSystem:GetHighestThreatActor`, `AiThreatSystem:GetAllThreatTargets`, `DominionAIController:GetThreatSystem`,
`AIController:GetFocusActor`. Not found on those classes: `IgnoreActor`, `SetTarget`, `ClearTarget`, `SetFocus`. Focus stays empty mid-fight.
The goblin killed a runt, then two chickens. Probe 2: read the target both ways, with attitudes.

**Peaceful animals, probe 2 (15:44):** `GetAiCurrentTargetActor(minion)` works: the goblin targeted a chicken. The chicken is neutral to
you (1) and to our goblin (1), but our goblin sees it as hostile (2), so it hunts it. Probe 3 (`peace`): set `bIsTargetable = false` on
creatures neutral to you within 40 m, and see whether minions still go for them.

**Peaceful animals, probe 3 (15:46): hiding didn't work.** With `bIsTargetable = false` on 17 neutral creatures, the goblin still targeted
and killed hidden chickens. **Attempt 2 (15:48): calling off didn't work.** When its target was peaceful, the mod gave a walk order back
to you (`MoveToLocation` accepted, status 2) four times in four seconds; the goblin kept chasing and killed the chicken.
Probe 4 (`effects`): whether the minion's confuse effect has an aggro pulse (`ConfuseGameplayEffectData.bShouldAgroPulse`).
**Probe 4 (15:50):** no confuse effect on a minion (only `GE_AIMaxHealthScaling`, `GE_AIHealthScaling`), so no aggro pulse to switch off.
**Attempt 3, plan (Neal: "yeah try pausing the goblin's brain"):** on a peaceful target, `BrainComponent:StopLogic` (UE 5.6 source,
AIController.h / BrainComponent.h), walk back to you, `RestartLogic` once within 4 m or after 3 s. If this fails too: stop, note it, plan
our own goblin class for M5.
**Attempt 3 (15:52-15:54): failed.** `AI running nil` every time: the goblin controller's `BrainComponent` is empty, and no component of
class `BrainComponent` was found on it, so the AI couldn't be stopped. The goblin killed a chicken, then two kebbits. **Three attempts
have failed; stopped here (CLAUDE.md).** The fix left: our own goblin class with its own choice of enemies (M5, with the friends fix).
The call-off code stays in, harmless, logging each try.

## P22 Crowd (2026-12-22, game build 271820, Tester / Mod Testing)

Test tools: `crowd N` (friendly horde goblins, not counted against the cap; logs fps, moving and stuck every 3 s),
`aiload` (the game's AI lists and movement managers, read-only), `enemies N`, `boss`.

- **Frame rate:** 110 fps with none out; 5 goblins ~100; 15 ~100; 25 ~75-100. Worst frames 25-50 ms, mostly while
  they appear. Measured with `GameplayStatics::GetWorldDeltaSeconds`, one sample per frame.
- **Appearing:** up to 23 always appeared; at 24-25 one sometimes "did not appear" (no room, same as the platform problem).
- **Freezing:** with 25, goblins froze when Neal jumped over a rock; 3 never froze at the same rock. The frozen ones
  (11 of 25 once) had move status Idle, stood on walkable ground and stayed in every AI list (`AllAiCharacters`,
  `TickableAis`, priority bucket 1): the game's following gave up after they jammed, and never retried. The movement
  managers (melee, ranged, fleeing, unreachable) had nothing registered: they're for combat. **Fixed** by the mod: a
  minion over 8 m away, still, with no target, gets the walk order back after 3 s, again every 4 s. Neal then
  couldn't get any to stay stuck; the log showed all 25 stuck once and 26 accepted orders.
- **Against a boss** (Garou King, 810 health, 20 goblins, twice): dead in ~4 min, ~94 fps average, never below 76;
  7 hits between our own goblins, 4 given back. Neal: "it was fine; a limited number were useful". Only so many fit
  round one boss. "In a crowd of tiny, with ranged and melee, it might feel powerful; without that, not so much." So a
  horde's worth depends on M5's mixed roster (ranged behind melee).
- **Against a horde** (15 of ours vs 20 hostile goblins): all 20 enemies dead in ~1.5 min, 12 of ours lost; ~87 fps
  average, lowest 64; 7 hits between our own, 6 given back. Neal: "kinda cool but impractical for how the game works;
  I'd only ever see groups of 5-6".
- **Result: passed.** Horde limit **8** (Neal, 2026-12-22).

### selftest rites (2026-12-27): the rules pass in game
Run 1: a hatchling summoned for 30 s, blessed, 3 goblins: one kill while blessed gave +15 s; it stayed friendly and ran out
at 44 s. Run 2, summoned for 20 s (cap 40 s): **+15 s, then +5 s** (capped), "ends at 40 s of its life, cap 40 s".
5 of 5 both times. The effect on blessing: Neal wasn't watching in run 1; run 2 waiting on Neal.
- **Run 3 (22:29): no effect.** A pop-up warned 3 s before the blessing; the effect was sent ("effect sent: true"), and
  Neal: "nothing appears over the hatchling". `NS_VFX_PrayerActivate_Reanimate` likely needs a character to attach to.
  Next: `blessfx 1-4` tries four other effects from the asset list on the newest minion.
- **blessfx (22:32):** played on a goblin minion. 1 `NS_VFX_DarkAltar_Reanimate_01`: shows. 2
  `NS_Beast_Druid_GarouPride_Heal_Flash`: nothing. 3 `NS_SkillLevelUp_v02`: shows. 4 `NS_VFX_PrayerActivate_Zamorak`:
  unknown (the goblin's time ran out at that moment). **Neal picked 3**, the skill level-up burst: now Last Rites' effect,
  on blessing and on each kill that adds time.
- **selftest rites with the level-up burst (22:36): PASS.** Blessed with 16 s left; kills gave +15 s, +5 s, then +0 s
  ("at its longest"). Neal: "I think it worked". Last Rites' effect is seen at last; its loose end is closed.

**Icons after leaving the world (2026-12-27 22:40): PASS.** A goblin out with its icon; Neal exited to the main menu and
loaded Mod Testing again. Log: "dismissed skull goblin_warrior: you left the world", then "entered a world". Screenshot of
the icon row: water, food, rest and the game's own heart buff (35), no Necromancy icon left. Nothing in the log about a
leftover. The icons' last open item is closed.

### Night of the Living Dead: rising from the ground (2026-12-27)
- **Rise run 1 (22:43), actor moved:** `rise` summons a goblin, moves the actor 2 m down as it lands (movement off), and
  lifts it over 1.5 s under the Dark Altar effect. Heights read back exactly as asked. Neal: "it didn't come up from the
  ground", it looked like a normal summon.
- **Run 2 (22:46), 3 s, no teleport effect, 8 screenshots over 4 s:** the goblin's body stood on the grass in every
  frame while the actor read 2 m under. The visible mesh doesn't follow the actor.
- **Run 3 (next):** move the mesh relative to its capsule instead (`Mesh`, `K2_SetRelativeLocation`).
- **Skeleton follower (2026-12-27 22:58): PASS, it rises by itself.** `big skeleton_warrior` with the new follower asset
  (`DA_Necromancy_Follower_SkeletonWarrior`, class `BP_AI_SkeletalWarrior_Character`). Screenshots 0.3 s apart:
  crouched in the grass with dirt flying, half up, standing, walking: the game's own out-of-the-ground spawn plays on our
  summon. Log: friendly, carries the guard, glow (region 2), countdown icon. **Neal: "it was perfect".** So Night of the
  Living Dead needs no fake rise: summon skeletons. The mesh-moving `rise` command stays as a test tool for other kinds.
  Not yet seen: the skeleton fighting as a minion.
- **Skeleton fight (23:00): PASS.** `enemies 3`: the skeleton hit for 70 and killed one goblin (credited "<- your
  minion"), took about 226 from three goblins and died; Tester killed the other two. No hit from it on Neal. It fights
  like the Ensouled minions; alone it loses to three goblins, so a horde of 10 should be about right.
- **The horde's other kinds (2026-12-27 23:05), screenshots 0.35 s apart:** all three climb out of the ground by
  themselves, like the warrior. Marauder: low with dirt flying, then standing; 390 health. Archer: crawls up out of the
  ground; 260 health. Necromancer: low under a green beam, then standing; 325 health. All friendly and carrying the
  guard. (Warrior at power 3: health not logged then.) Fights not yet seen for these three.
- **The necromancer is out (Neal, 23:07):** it cast the game's own raise (`DAA_SkeletalNecromancer_RaiseSpawn`, asset
  list). The raised skeleton was wild: "SkeletalWarrior hit YOU for 7", then it hit our marauder, and Neal died. Neal:
  "spawning a necromancer might be a bad idea if we can't fix that his spawns are also on our team". The horde is
  warriors, marauders and archers; roster marks the necromancer `neverHorde`.
- **Power level probe (2026-12-27): health scales.** Same warrior class, follower asset `FollowerPowerLevel` 3 vs 6
  (`big skeleton_warrior`, `big skeleton_p6`): health 260 of 260 vs 560 of 560. Damage: see the fight below.
- **Power level probe, damage: scales too.** `enemies 3` with the power-6 warrior: every hit was 108 (power 3: 70),
  it killed all three goblins itself ("<- your minion"), and took only 4 hits of 34. Neal: "still worked as expected"
  (rose and followed as normal). So `FollowerPowerLevel` sets health (260 → 560) and damage (70 → 108): the horde's
  strength is a balance number we choose per follower asset.
- **Night of the Living Dead, `horde` (2026-12-28): 10 of 10 risen.** 4 warriors, 3 marauders, 3 archers, each
  "summoned horde ... for 180 s (friendly=true)", no failures. Screenshots 0.7 s apart: they climb out all around Neal in
  a spread of dirt and rocks, one after another, the skull icons filling the bar to 10.
- **The horde fights (`enemies 3`): PASS.** All three goblins dead within seconds, each credited "<- your minion"
  (a marauder, an archer, a warrior). Hits of 108 (power 6). One goblin hit landed on the horde (34, an archer: 526
  left of 560). The marauders' wide swings caught horde members 3 times, all "for 0 <- OUR OWN": the guard holds. No
  hit on Neal.
- **Night of the Living Dead, the real spell (2026-12-28): PASS.** Tester at level 99 (`xp 13034431`, the RuneScape
  curve: level 99 at 13,142,373 XP). Cast from the spell bar: "raising 10 ... 10 of 10 risen (10 horde out)". Neal:
  "the cast worked".
  Neal: the second cast is blocked by the cooldown, and "everything looks good on spell pages and rune info" (the level
  99 perk's icon and text, the rune cost).

## Refusals give the runes back (2026-12-31)

Neal cast Clockwork Triplicate with no minion: the game took its runes and cooldown and nothing happened. We know no way
to stop one of our casts before the game takes its runes, so (Neal's pick) every spell that can't act gives its own
RuneCost back (config.spellCosts, a test keeps it equal to spells/10-spells.jsonc) with its warning plus "Your runes
were given back". The cooldown still runs. Covers Second Chance (no fresh corpse; too strong or minion limit), Scout
(no minion; can't get there), Last Rites, Soul Rupture, Clockwork Triplicate and Night of the Living Dead (horde already
out); only real casts refund, not the test commands. `selftest refusals` with no minion out, counting the bag
(game.countItem: InventoryComponent:GetItemSlots, Item.Count): Triplicate Law 344->346, Astral 312->314; Last Rites
Nature 380->382, Law 346->347; Scout Air 493->495, Nature 382->383; Rupture Fire 462->465, Astral 314->315: 4 passed.
In play after install: **passes** (Neal: "this all looks good").

## Horde retest after the M5 roster (2026-12-31): passes

Cast from the spell bar: `10 of 10 risen (10 horde out)`. `enemies 5`: all five goblins killed, each `<- your minion`
(marauders and warriors). Undying Bond on the horde: `healed skeleton_marauder 806->840 of 840`, `skeleton_archer
526->560 of 560`. Marauder swings caught horde members 5 times, all `for 0 <- OUR OWN`. No hit on Tester. After
3 minutes all 10 `dismissed horde ...: time is up`; screenshot: no skeleton bodies left (goblin loot packs only).
Seen again: an archer shot a kebbit (minions see animals as hostile; SPEC 2, the known limit).

