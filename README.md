# Necromancy skill mod for RuneScape: Dragonwilds

Raise what you kill, or harvest its soul and save it for a fight that deserves it.

An unofficial fan mod, not affiliated with or endorsed by Jagex.

**Tested in single player only.** Multiplayer and dedicated servers haven't been tested yet. Don't use it in a
shared world.

- **Design and plan:** [docs/SPEC.md](docs/SPEC.md)
- **Working on the mod:** [CONTRIBUTING.md](CONTRIBUTING.md)

## Installing (players)

You need the game on Windows (Steam), with:
- **UE4SS** 4.0.0 or newer
- **RuneSchema** 1.0.2 or newer, from [RuneSchema](https://github.com/gh0sted5456-us/RuneSchema). It includes RSSaves,
  which keeps your Necromancy level if the mod is ever removed and reinstalled.

Follow RuneSchema's own guide to install both, and start the game once with them before adding this mod.

1. Close the game and back up your saves: `%LOCALAPPDATA%\RSDragonwilds\Saved\SaveGames` and
   `%LOCALAPPDATA%\RSDragonwilds\Saved\SaveCharacters`.
2. Download `Necromancy-<version>.zip` from this repo's Releases page.
3. Unzip it into the game's `RSDragonwilds\Binaries\Win64\ue4ss\Mods` folder. It holds `RuneSchema\mods\Necromancy`,
   so the mod lands next to RuneSchema's other mods.
4. Make sure `RSDragonwilds\Binaries\Win64\ue4ss\Mods\RuneSchema\mods\runeschema.txt` has the line
   `Necromancy : 1`. Add it if it's missing.
5. Start the game. The UE4SS log (`ue4ss\UE4SS.log`) says `[Necromancy] loaded (release build: test commands off)`.

These steps haven't been tried on a clean PC yet; tell us in an issue if one doesn't match what you see.

To update, close the game, delete the old `RuneSchema\mods\Necromancy` folder, and unzip the new release the same
way. Your level and items stay: they're in your character's save.

## Setup for development (Windows)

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
