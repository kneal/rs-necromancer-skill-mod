# Kickoff prompt

Paste this into Claude Code from the repo root:

```text
Read CLAUDE.md and docs/SPEC.md, then do milestone 0 only.

First check the setup: run make schemas, make doctor and make test, and tell me what I need to
install or update myself. Don't change anything in the game folder without asking.

Then read these before writing any game code:
- ../dungeon-crawler-carl/mods/DungeonCrawlerCarl/ue4ss/DCCDungeon/Scripts/main.lua and
  ../dungeon-crawler-carl/design/spikes/01-dungeon-level.md for Lua patterns that work in the real game
- RuneSchema's source at https://github.com/gh0sted5456-us/RuneSchema, starting with
  source/raw/include/Loader/SummonAttribution.h, docs/SUMMONING-AUTHORITY-BRIDGE.md,
  docs/UE4SS-LUA-COMPANIONS.md and docs/reference/loaders/skills.md

Work on a feat/m0-probes branch. Start with P1 (kill), P2 (spawn) and P3 (friendly). P3 decides
whether this design works, so find out how the game switches on its confused-follower state before
building anything else.

For each probe, give me the debug key, the exact steps to try in game, and the log lines that mean
pass or fail. Then stop and wait for my results. Record them in docs/probes/01-minions.md.
Don't start M1.
```
