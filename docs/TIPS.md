# Tips for a fresh Claude session

What earlier sessions had to find out the hard way. Read CLAUDE.md and docs/SPEC.md first; this is the practical
layer under them. `<game>` is the Steam folder `steamapps/common/RSDragonwilds`; `<ue4ss>` is
`<game>/RSDragonwilds/Binaries/Win64/ue4ss`; `<mod>` is `<ue4ss>/Mods/RuneSchema/mods/Necromancy`.

## Where to look

| What | Where |
|---|---|
| Our log lines (`[Necromancy] ...`) | `<ue4ss>/UE4SS.log` |
| The game's own log | `%LOCALAPPDATA%/RSDragonwilds/Saved/Logs/RSDragonwilds.log` (older runs: `-backup-*.log`) |
| Crash dumps | `<ue4ss>/crash_<date>.dmp` (UE4SS writes them), as well as the game's own crash folder |
| RuneSchema's log and settings | `<ue4ss>/Mods/RuneSchema/RuneSchema.log`, `.../settings/` |
| Saves (never edit them) | `%LOCALAPPDATA%/RSDragonwilds/Saved/SaveGames` and `.../SaveCharacters` |
| The enable list | `<ue4ss>/Mods/RuneSchema/mods/runeschema.txt` (`Necromancy : 1`) |
| What we've proven in game | `docs/probes/*.md`: check here before probing anything again |

## Running the game loop

- **Is the game running?** `tasklist | grep -c RSDragonwilds-` gives 0 when it's closed. Check it before every
  install, even after Neal says "closed".
- **Install:** `python tools/dw.py install Necromancy` (backs up saves first). Then confirm it with
  `diff -r -x .gitkeep -x command.txt mods/Necromancy "<mod>"`: no output means the game has what the repo has.
- **Lua-only changes** go into the running game with `python tools/reload.py` (set `DW_CONFIG`). Wait for
  `reload: done` in UE4SS.log. It dismisses minions. `main.lua`, `host.lua` and data files need a closed game.
- **Test commands:** write `<unix-ms> <command>` to `<mod>/ue4ss/Necromancy/command.txt` (for example
  `1798817296670 selftest guard`), then read UE4SS.log from the line count you noted before writing.
  `selftest <name>` logs `selftest: PASS|FAIL|LOOK ...` and ends with `selftest: done in N s: X passed, Y failed`.
  Only the debug build reads command.txt; the release build logs `loaded (release build: test commands off)`.
- **Quick Launch:** RuneSchema's `settings.ini` `[quickLaunch]` starts the game straight into Tester's test world.
  Holding Shift at startup skips it. Turn it off when Neal plays a real character.
- **Screenshots:** the DCC repo's `tools/shot.ps1 -Out <file>.jpg` takes one; Read the file to see it.

## Building content

- **The Unreal editor headless must be started from PowerShell**, with `Start-Process ... -Wait`. From Git Bash it
  exits at once, prints "Preparing to exit" and writes no log:
  `UnrealEditor-Cmd.exe <repo>\unreal\RSDragonwilds.uproject -run=pythonscript -script=<repo>\unreal\Scripts\<x>.py
  -unattended -nosplash -stdout -FullStdOutLogOutput`. Look for `LogPython:` lines and
  `Python script executed successfully`.
- Then `python tools/dw.py cook` (iterative: seconds, not minutes), `python tools/cooked_layout.py`,
  `python tools/dw.py pack Necromancy`, `python tools/dw.py validate Necromancy`.
- Check a new asset really reached the pak: `dw.iostore_paths(Path("mods/Necromancy/paks/Necromancy/Necromancy.utoc"))`.
- New cooked assets (`unreal/Content/...uasset`) are committed (Git LFS). The pak isn't.
- IDs: `python tools/dw.py new-id`. Never change one after release.

## Editing files

- `app.lua`, `game.lua`, `config.lua` and `roster.lua` use CRLF line endings. Edit them with a script that turns
  CRLF into LF, replaces exactly one match, and puts CRLF back. Check `git diff --stat` afterwards: a whole-file
  diff means the line endings broke.
- The jsonc files accept `//` comments only on their own line.
- Quick Lua compile check without the game: lupa's `load(source)`.
- `tools/dw.py`, `tests/test_dw.py`, `Makefile` and `requirements.txt` are read-only (copied from another repo).
  `.gitignore` is write-protected: use `.git/info/exclude`.

## Tests and checks

- `python tools/lint.py` (luacheck, ruff, complexity; under a second).
- Tests in three parallel groups, about 3 s in all:
  `tests/test_dw.py tests/test_reload.py tests/test_release.py tests/test_lint.py`, `tests/test_lua_logic.py`, and
  `tests/test_lua_host.py tests/test_cooked_layout.py` (add `tests/test_wiki.py` to the first group). Wiki tables: `python tools/wiki.py` fills them from the data.
- The GitHub Action runs the same on each push and fails on any skipped test. `make schemas` first, locally, or two
  validation tests skip.
- Release: `python tools/release.py`, then `python tools/release.py --check v<version>`.

## Things the game does that surprised us

- **`HealthComponent:IsDead()` can say false on a dead actor** (spawned goblins at health 0, 2027-01-01), while the
  same actor found through `FindAllOf` says true. `game.isDead` also counts health 0.
- **`IsValid` stays true after `K2_DestroyActor`** until garbage collection; so do `KismetSystemLibrary.IsValid`
  and `IsActorBeingDestroyed`. A removed body can only be checked on screen.
- **UE4SS refuses game calls from a Lua coroutine.** Long tests run as a list of steps on the tick.
- **`FindAllOf` over a big class (e.g. `RecipeData`) with field reads froze the game.** Keep scans narrow.
- **Enemies a test spawns must be removed when it ends**, pass or fail; leftovers off the navmesh flooded the
  game log with `ProjectPointOnNavmesh` errors before a crash (2026-12-31).
- **Nothing of the game's own may be rewritten.** An early probe re-pointed the Pharaoh's Sceptre's follower at
  the goblin and it nearly shipped. A test now fails on it.

## Reading a crash dump

No debugger is installed; the `minidump` pip package works. Read the exception record (code, address, the module it
falls in), then scan the crashing thread's stack for return addresses inside `UE4SS.dll` or `RuneSchema*.dll`: none
below the crash point means our Lua wasn't in the call chain. The game has no symbols, so functions can't be named.

## Working with Neal

- Only Neal confirms what happens on screen. Give exact steps and the log lines that mean pass or fail, or better,
  a `selftest` that logs them.
- Plain words, short sentences, they/them. Warn about low health, food or water before a fight test.
- Publishing (wiki pushes, releases, Runeforge) needs his go-ahead each time.
