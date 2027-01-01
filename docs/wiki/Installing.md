# Installing

Necromancy is a mod for RuneScape: Dragonwilds on Windows (Steam). It runs on top of two other community tools, which you
install first.

> **Tested in single player only.** Don't use it in a shared world yet.

## What you need

- **UE4SS** 4.0.0 or newer.
- **RuneSchema** 1.0.2 or newer, from [RuneSchema's page](https://github.com/gh0sted5456-us/RuneSchema). It includes
  RSSaves, which keeps your Necromancy level safe if you ever remove the mod and put it back.

Follow RuneSchema's own guide to install both. Start the game once with them before you add Necromancy.

## Steps

1. **Close the game and back up your saves.** Copy these two folders somewhere safe:
   - `%LOCALAPPDATA%\RSDragonwilds\Saved\SaveGames`
   - `%LOCALAPPDATA%\RSDragonwilds\Saved\SaveCharacters`
2. **Download** `Necromancy-<version>.zip` from the
   [Releases page](https://github.com/kneal/rs-necromancer-skill-mod/releases).
3. **Unzip it** into the game's `RSDragonwilds\Binaries\Win64\ue4ss\Mods` folder. The zip holds
   `RuneSchema\mods\Necromancy`, so the mod lands next to RuneSchema's other mods.
4. **Check the mod list.** Open `RSDragonwilds\Binaries\Win64\ue4ss\Mods\RuneSchema\mods\runeschema.txt` and make sure it
   has this line. Add it if it's missing:

   ```
   Necromancy : 1
   ```
5. **Start the game.** Necromancy shows in your Skills panel, after Magic.

If you want to be sure it loaded, open the UE4SS log (`ue4ss\UE4SS.log`) and look for
`[Necromancy] loaded (release build: test commands off)`.

These steps haven't been tried on a fresh PC yet. If one doesn't match what you see, tell us in the
[Issues](https://github.com/kneal/rs-necromancer-skill-mod/issues).

## Updating

1. Close the game.
2. Delete the old `RuneSchema\mods\Necromancy` folder.
3. Unzip the new release the same way as above.

Your level and items stay. They are kept in your character's save.

## Removing

See [Removing the mod](Removing-the-mod). Read it first: removing the mod loses its items.
