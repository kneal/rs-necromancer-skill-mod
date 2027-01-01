# Working on the Necromancy mod

Thanks for helping. This is a fan mod for RuneScape: Dragonwilds, built on UE4SS and RuneSchema. Read
[docs/SPEC.md](docs/SPEC.md) first: it holds the design, the game functions we know work, and the milestones.

## Setup (Windows)

1. Python 3.10 or newer, then `python -m pip install -r requirements.txt ruff lizard lupa`.
2. [luacheck](https://github.com/lunarmodules/luacheck/releases) 1.2.0 (`luacheck.exe`) on your PATH.
3. To build the mod's game content: Unreal Engine 5.6 and [retoc](https://github.com/trumank/retoc). Lua and data
   changes don't need them.
4. To play it: the game, UE4SS 4.0.0+ and RuneSchema 1.0.2+ (see the README).
5. Copy `config.example.ini` to `config.ini` and set the paths. It's git-ignored.
6. `make schemas`, `make doctor`, `make test`.

## Where things live

| Path | What |
|---|---|
| `mods/Necromancy/` | the mod as it's installed. Its id and folder name are `Necromancy` forever |
| `mods/Necromancy/ue4ss/Necromancy/Scripts/` | the Lua. Only `game.lua` touches Unreal; the rest is plain Lua with tests |
| `mods/Necromancy/*/*.jsonc` | RuneSchema data: items, recipes, skills, spells, the altar |
| `unreal/` | the editor project and the scripts (`unreal/Scripts/`) that make our cooked assets |
| `art/` | scripts that draw every icon and texture |
| `tools/` | `dw.py` (install, pack, validate), `lint.py`, `release.py`, `reload.py` |
| `docs/probes/` | what was tested in the real game, when, and the result |

## Rules

- **Never copy Jagex art or data into the repo.** Use game assets by their path. Our own art is drawn by scripts
  in `art/`; anything generated must come from a text description only.
- **Don't guess a game function, property or asset path.** Find it in RuneSchema's source, the game's files or a
  test in the game, and note which in a comment.
- **Balance numbers and display names live only in data files** (`config.lua`, `roster.lua`, the `.jsonc` files).
- **The rules in SPEC section 5 are never traded away**, for example: minions never harm players or buildings,
  and removing the mod never stops a save from loading.
- **Test only on throwaway characters and worlds.** `make install` backs up saves first.
- **A PersistenceID comes from `make new-id` and never changes after release.**

## Making a change

1. Work on a `feat/` branch. Don't push to `main`.
2. Red, green, refactor: write the failing test first for anything testable outside the game.
   Never weaken a test to make it pass.
3. `python tools/lint.py` must stay clean. Fix a finding rather than silence it; if silencing is the only way,
   say why on that line. A function over complexity 15 needs a `complexity:` comment just above it: why, and what
   the risk is.
4. `make test`. The GitHub Action runs lint and every test on each push, and fails if any test is skipped.
5. In the game: with the game running, `python tools/reload.py` reloads Lua changes. For content changes, close the
   game, then cook, pack and `make install`. Debug builds read test commands from the mod's `command.txt`
   (`selftest <name>` runs a scenario and logs PASS or FAIL lines to `UE4SS.log`).
6. Only a person watching the game can confirm an in-game result. Write what you tested, and the result, in
   `docs/probes/`.

## Releases

`python tools/release.py` builds `dist/Necromancy-<version>.zip` with the test commands switched off.
`python tools/release.py --check v<version>` confirms the tag, `mod.json`'s version, the zip and the committed
source agree, and that lint and tests pass. Only the maintainer tags and publishes.
