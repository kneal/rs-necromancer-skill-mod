# unreal/: UE 5.6 cooking project

A blank **Unreal Engine 5.6** project used only to cook mod content (it's not the game). Copied from
`../dungeon-crawler-carl/unreal` (2026-12-17), whose pipeline is proven in game.

**Why the name:** retoc mounts every container at `../../../`, so cooked files must sit under
`RSDragonwilds/Content/...` to resolve as `/Game/...` in the game.

- All mod content lives in `Content/Mods/Necromancy/` (= `/Game/Mods/Necromancy`). Only that folder
  is cooked (`Config/DefaultGame.ini`) and packed (`--filter` in `config.ini`).
- `Scripts/import_icons.py` imports `art/icons/T_*_eyes.png` as UI textures (UserInterface2D, no mips).

## Game data assets (the stub module)

`Source/Dominion` is a stub of the game's own `Dominion` module: just enough to author assets of its classes
(`FollowerDataAsset`, 2026-12-23). The cook writes fields by position, so its fields must match the game's usmap
exactly, in order. It is never shipped; the game has the real module. `Source/NecromancyCook` holds editor helpers.

- Build once, and after any change in `Source/` (needs MSVC Build Tools and a .NET Framework 4.x SDK):
  `"C:\Program Files\Epic Games\UE_5.6\Engine\Build\BatchFiles\Build.bat" RSDragonwildsEditor Win64 Development -Project=<abs path>/unreal/RSDragonwilds.uproject -WaitMutex`
- `Scripts/make_followers.py` makes one follower data asset per summonable monster under
  `/Game/Mods/Necromancy/Followers` (run it like `import_icons.py`, below).
- `Scripts/make_modifiers.py` makes the friendly-fire guard, `BP_Necromancy_NoFriendlyFire` and its instance, under
  `/Game/Mods/Necromancy/DamageModifiers`. Its graph is built in C++ (`Source/NecromancyCook`), since Python can't add
  graph nodes. The editor's log (`Saved/Logs/RSDragonwilds.log`) shows each link and the compiler's result.

## Loop

1. Import, headless (no window):
   `"C:\Program Files\Epic Games\UE_5.6\Engine\Binaries\Win64\UnrealEditor-Cmd.exe" unreal/RSDragonwilds.uproject -run=pythonscript -script=<abs path>/unreal/Scripts/import_icons.py -unattended`
2. `python tools/dw.py cook`, output in `Saved/Cooked/Windows/RSDragonwilds/...`
3. `python tools/dw.py pack Necromancy` writes `mods/Necromancy/paks/Necromancy/Necromancy.{pak,utoc,ucas}`
   (git-ignored build output; RuneSchema mounts packages in their own folder under `paks/`).
4. `python tools/dw.py install Necromancy` (game closed).

`Saved/`, `Intermediate/`, `DerivedDataCache/` and `Binaries/` are git-ignored. `.uasset` goes through Git LFS.
