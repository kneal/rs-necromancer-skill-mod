# Necromancy skill mod for RuneScape: Dragonwilds

Raise what you kill, or harvest its soul and save it for a fight that deserves it.

An unofficial fan mod, not affiliated with or endorsed by Jagex.

**Tested in single player only.** Multiplayer and dedicated servers haven't been tested yet. Don't use it in a
shared world.

- **Design and plan:** [docs/SPEC.md](docs/SPEC.md)
- **Start here with Claude Code:** [docs/KICKOFF.md](docs/KICKOFF.md)

## Setup (Windows)

1. Install Python 3.10+, then run `python -m pip install -r requirements.txt`.
2. Install UE4SS 4.0.0 or newer and RuneSchema 1.0.2 or newer. Skills and spells need RuneSchema 1.0.
3. Copy `config.example.ini` to `config.ini` and check the paths.
4. Run `make schemas`, `make doctor` and `make test`.

`make dev` validates, installs and starts the game. Close the game before installing.

## Removing the mod safely

Removing the mod never stops a character or world from loading. It does lose the mod's items, **even if you
reinstall it later.**

**What's lost:** every soul wisp, skull and Soulbearer skull, the Necromancy capes, and Ossuary Altars, wherever
they are (bags, chests, the world), plus the Necromancy spells on your wheel.

**What comes back if you reinstall:** your Necromancy level. The mod keeps its own copy of your XP and gives it back
about 10 seconds after you enter a world ("Your Necromancy level ... has been restored"). XP from the last 10 seconds
before you quit may be missed.

1. Quit to the main menu (your minions go when you leave the world) and close the game.
2. Back up your saves: copy `%LOCALAPPDATA%\RSDragonwilds\Saved\SaveGames` and
   `%LOCALAPPDATA%\RSDragonwilds\Saved\SaveCharacters` somewhere safe.
3. Delete the folder `RSDragonwilds\Binaries\Win64\ue4ss\Mods\RuneSchema\mods\Necromancy` in the game's
   install folder (from this repo: `make uninstall`, which backs up first and does the same).
4. **Leave RuneSchema and RSSaves installed** for at least one load of each character and world, so RuneSchema can
   clean up the mod's items. Removing them at the same time hasn't been tested.
5. Start the game and load your character and world.

Tested 2026-12-20 on a test character with the mod's items in its bag and a crate: the character and world loaded,
every other skill and item was unchanged, and the mod's items were gone (docs/probes/03-items.md, P14 and P25).
Not yet tested with a built Ossuary Altar or a cape.
