# Removing the mod

Removing Necromancy never stops a character or world from loading. But it does lose the mod's items, **even if you
install it again later.**

## What you lose

Every one of these, wherever it is (your bag, chests, the world):

- soul wisps, family skulls and soulbearer skulls
- the Necromancy capes
- Ossuary Altars
- the Necromancy spells on your spell wheel

## What comes back if you reinstall

**Your Necromancy level.** The mod keeps its own copy of your XP. About 10 seconds after you enter a world, it gives it
back and tells you: "Your Necromancy level ... has been restored".

XP you earned in the last 10 seconds or so before you quit may be missed.

## Steps

1. **Quit to the main menu**, then close the game. Your minions go when you leave the world.
2. **Back up your saves.** Copy these two folders somewhere safe:
   - `%LOCALAPPDATA%\RSDragonwilds\Saved\SaveGames`
   - `%LOCALAPPDATA%\RSDragonwilds\Saved\SaveCharacters`
3. **Delete the mod's folder:** `RSDragonwilds\Binaries\Win64\ue4ss\Mods\RuneSchema\mods\Necromancy` in the game's
   install folder.
4. **Leave RuneSchema and RSSaves installed** for at least one load of each character and world. RuneSchema uses that
   load to clean up the mod's items. Removing them at the same time hasn't been tested.
5. **Start the game** and load each of your characters and worlds once.

## What we've tested

On a test character with the mod's items in its bag and in a crate: the character and world loaded, every other skill and
item was unchanged, and the mod's items were gone.

Not tested yet: removing it with a built Ossuary Altar or a cape.

If something goes wrong, restore your backup and tell us in the
[Issues](https://github.com/kneal/rs-necromancer-skill-mod/issues).
