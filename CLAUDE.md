# Necromancy skill mod (RuneScape: Dragonwilds)

Adds a 1–99 Necromancy skill: raise what you kill, or harvest and store its soul for a bigger fight.
**Read `docs/SPEC.md` before any work.** It holds the design, known game functions and milestones.
**Then `docs/TIPS.md`:** where the logs and dumps are, the game loop, the editor, and what surprised us.

**Current phase: M6 (release prep; then M7 the wiki, M8 the review and plugin; milestones reordered 2026-12-31). M5 confirmed by Neal 2026-12-31; M4 on 2026-12-28; M3 on 2026-12-21; M2 and M1 on 2026-12-17; M0 on 2026-12-16.** Update this line when Neal confirms a milestone.

## Layout
- `mods/Necromancy/` the mod; its id and folder name are `Necromancy` forever
- `tools/dw.py` validate, install, back up, package. Copied from `../dungeon-crawler-carl` (2026-12-16)
- `docs/probes/` what we've tested in the real game, with dates and game versions
- `../dungeon-crawler-carl` is Neal's other mod. Read it for working patterns; never edit it from here

## Commands
Everything also runs as `python tools/dw.py <command>`.
- `make doctor`, `make schemas`, `make test`, `make validate`
- `make find-asset Q=MeleeGoblin` finds object paths in the game files
- `python tools/reload.py` copies Lua changes into the running game and reloads them (not `main.lua` or `host.lua`)
- `make install` (game closed; backs up saves first), `make play`, `make logs`, `make rollback`
- `python tools/lint.py` runs luacheck, ruff and a complexity check (also run by `make test`, through
  tests/test_lint.py). Needs luacheck.exe on PATH and `pip install ruff lizard`; see the tool's header
- `python tools/release.py` builds the release zip with the test commands off (`--stage` to install it for play)
- `config.ini` is git-ignored, so Orca worktrees don't have it. Set
  `DW_CONFIG=%USERPROFILE%\github\kneal\rs-necromancer-skill-mod\config.ini`

## Rules
- Never guess an Unreal function, property or asset path. Find it in RuneSchema's source, the game's
  files or a probe, and note which. "It compiled" or "no error in the log" is not a pass.
- Only Neal can confirm an in-game result. Give him exact steps and the log lines to look for.
- One game install is shared by all worktrees and the DCC mod. Never install from two at once.
- Test only on throwaway characters and worlds. Never touch saves directly.
- Only `game.lua` touches Unreal. Only data files hold balance numbers and display names.
- The rules in SPEC section 5 are never traded away for a feature.
- After three failed attempts at the same problem, stop and explain it.

## Conventions
- Red, green, refactor for anything testable outside the game. Never weaken a test to pass it.
- Lint stays clean. Fix a finding rather than silence it; when silencing is the only way, say why on that line.
  A function over complexity 15 needs a `complexity:` comment just above it: why, and what the risk is.
- Generate PersistenceIDs with `make new-id`. Never change one after release.
- Work on `feat/` branches. Never push to main, force-push, merge, tag or publish.
- game-factory's plugins are for Unity and Rust. Don't run their `/factory` flow here.
