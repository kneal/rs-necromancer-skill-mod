# Test loop: tool search (2026-12-20)

Desk research. Nothing was installed and no input was sent to the game. Stars and dates are from GitHub's API that day.

## Rules check: simulated input is on hold
- [Jagex Terms and Conditions](https://legal.jagex.com/docs/terms/terms-and-conditions), about Jagex Products in general:
  "you may not use any automation tools, macros, bots, auto-typers and tools to circumvent any technical mechanisms or
  protections in place". The wording could be read two ways, but the plain reading covers simulated keys and clicks. We
  found no exception for single-player.
- The [macro rule](https://legal.jagex.com/docs/rules/macro-and-client-features-not-permitted) also bans generated input.
  It talks about "game worlds" and "game applets", so it reads as RuneScape's online games.
- [Dragonwilds modding guidelines](https://legal.jagex.com/docs/policies/runescape-dragonwilds-community-modding-guidelines):
  mods are welcome and "single-player cheats are fine". They say nothing about simulated input, and still require the terms
  and the [EULA](https://legal.jagex.com/docs/terms/eula). EULA Schedule 1 allows third-party tools for making
  modifications.
- The EULA and Fan Content Policy also restrict decompiling and reverse engineering. Read Schedule 1 against how we read
  the game's files before M7.
- **So:** P28 and P29 wait until Neal decides, ideally after an answer from Jagex. No anti-cheat files were found by name in
  the game's top folders; Steam's own rules were not checked.

## Top five
| Tool | Does | Stars | Last update | License | Safety |
| --- | --- | --- | --- | --- | --- |
| [AutoHotkey](https://github.com/AutoHotkey/AutoHotkey) | Input | 13,671 | 2026-12-20 | GPL-2.0 | Long-running project (2009). A full scripting language, so a script can do anything the user can |
| [Windows-MCP](https://github.com/CursorTouch/Windows-MCP) | Input, capture, called by Claude | 13,117 | 2026-12-14 | MIT | Riskiest: also gives PowerShell, registry and file access. 6 advisories in 2026, 4 of them high, including [CVE-2026-48989](https://osv.dev/vulnerability/CVE-2026-48989). Sends usage data unless turned off |
| [python-mss](https://github.com/BoboTiG/python-mss) | Capture only | 1,296 | 2026-12-14 | MIT | Small, no required dependencies, no published advisories |
| [windows-capture](https://github.com/NiiightmareXD/windows-capture) | Capture only, one window | 540 | 2026-12-06 | MIT | Compiled code; needs numpy and opencv; no published advisories |
| [pydirectinput_rgx](https://github.com/ReggX/pydirectinput_rgx) | Input made for games | 86 | 2026-10-11 | MIT | Small, essentially one maintainer, no dependencies on our Python; no published advisories |

Left out: pyautogui (last update 2024-08) and pydirectinput (2023-07). DXcam (807) was close to windows-capture.
Orca's `orca computer` is already on this PC and can click, press keys and take screenshots, but needs the game in front.
"No published advisories" means none on GitHub or PyPI, not that the code was reviewed.

## Proposed instead: no simulated input
- **Launch** through Steam, as `make play` does.
- **Load and act** from our own mod in Lua, calling the game's functions as it already does for commands. Unknown: whether Lua can
  load Tester into Mod Testing, and place and open a building. Whether Jagex sees this as automation is also untested;
  it is a single-player mod doing it, not a tool pressing keys.
- **See** with python-mss, on Neal's approval. The game runs windowed at 1920x1080.

## P30: auto-load with RuneSchema's Quick Launch (from its 1.0.2-era source, untried)
`settings.ini` `[quickLaunch]`: `enabled`, `characterName`, `worldName`, `softLoading`. Read at startup only. No input is sent.
`QuickLoad.cpp` looks safe for our rule:
- The character must match exactly one save by its full name (upper and lower case count as the same). Two matches stop it.
- The world must match exactly. If either is missing it waits, then gives up and leaves the normal menu. It never falls
  back to "last played".
- Holding Shift cancels it.
- **Test:** back up saves, set `Tester` and `Mod Testing`, launch. **Pass when** Tester stands in Mod Testing untouched, our log
  shows Tester's ID `FFC0A5AF45E17D86EDEB908CF1BB0137`, and no other save changed. Then try a made-up name: it must stay
  at the menu.

### P30 run 1: straight into the world (2026-12-20 22:15, RuneSchema 1.0.2)
- Neal: loaded directly into the world with no menu screens. UE4SS started at 22:15:22.7 and our log said
  `entered a world` at 22:15:36.0, about 13 seconds later.
- The log shows Tester's ID `FFC0A5AF45E17D86EDEB908CF1BB0137`, 62062 XP kept. No loader errors.
- All 8 character and world save files had the same checksums as before launch, checked while still in the world.
- After quitting, only `Tester.json` and `Mod Testing.sav` had changed, so it was the right world.

### P30 run 2: a made-up name loads nothing (2026-12-20 22:18). P30 passes.
- `characterName = "NoSuchCharacter"`. Neal: it stayed at the title screen until they pressed something, then reached the main
  menu and "attempted to load but never could so it just ran forever". They quit with the menu's exit button.
- Our log never said `entered a world`, the game's log shows no world load, and all 8 save files were unchanged.
- **Not settled:** the menu was open about 20 seconds (22:20:12 to 22:20:32), and neither log explains the endless loading.
  RuneSchema's source hides the game's loading screen while it is still looking for the name. So a wrong name may also get in
  the way of loading by hand: turn Quick Launch off, don't leave a bad name in it.
- **Now:** left on, set to Tester and Mod Testing. For normal play set `enabled = false`, or hold Shift at startup.

## P31 and P32: direct timers, and reloading Lua in the running game (built 2026-12-20, not yet run in game)
- **Why not UE4SS's `RestartMod`:** RuneSchema runs our script inside its own Lua state, so that would restart RuneSchema.
- **How ours works:** `main.lua` starts `host.lua`, which stays loaded and owns the hooks and timers. The rest is `app.lua`
  (the old `main.lua`) and its modules. `reload` loads the files on disk, dismisses minions, then switches over.
  - Each game function is hooked once. The hook calls whichever copy is current.
  - If the new files fail to load, the old copy carries on.
  - It refuses while an item is being used or a summon is running, so a skull can't be lost (SPEC rule 5).
- **Limits:** Lua only. Items, recipes, skills, spells, `main.lua` and `host.lua` need a restart. Nearby wild monsters may roll
  their drops a second time after a reload, so don't measure drop rates across one.
- **Checked outside the game:** unit tests, the dry run, and RuneSchema's real loader with fake game functions (reload, a broken
  file, then a fixed one).
- **P31 passes when** a skull still summons with the effect on the monster, `dismiss` works, and there is no `[FAIL]` in the log.
- **P32 passes when** `python tools/reload.py` logs the new `loaded (...)` text and `reload: done`, the minion disappears, and
  after it one skull summons one monster and gives its XP once.

### P31 and P32 pass (2026-12-20 22:30 to 22:32, confirmed by Neal)
- **P31:** a skull summoned its goblin with the effect 150 ms after the call, as before. No `[FAIL]` or `[LOOP-ERROR]`.
- **P32:** `python tools/reload.py` swapped `app.lua` in while Neal played: command at 22:31:17.652, `reload: done` at 22:31:17.693.
  The goblin was dismissed and 62092 XP carried over. The next skull gave one goblin and one +30 XP (62122).
  Neal: "everything worked as expected no errors".
- Session totals: 2 skulls used, 2 summons, 2 XP awards.
