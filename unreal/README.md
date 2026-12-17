# unreal/: UE 5.6 cooking project

A blank **Unreal Engine 5.6** project used only to cook mod content (it's not the game). Copied from
`../dungeon-crawler-carl/unreal` (2026-12-17), whose pipeline is proven in game.

**Why the name:** retoc mounts every container at `../../../`, so cooked files must sit under
`RSDragonwilds/Content/...` to resolve as `/Game/...` in the game.

- All mod content lives in `Content/Mods/Necromancy/` (= `/Game/Mods/Necromancy`). Only that folder
  is cooked (`Config/DefaultGame.ini`) and packed (`--filter` in `config.ini`).
- `Scripts/import_icons.py` imports `art/icons/T_*_eyes.png` as UI textures (UserInterface2D, no mips).

## Loop

1. Import, headless (no window):
   `"C:\Program Files\Epic Games\UE_5.6\Engine\Binaries\Win64\UnrealEditor-Cmd.exe" unreal/RSDragonwilds.uproject -run=pythonscript -script=<abs path>/unreal/Scripts/import_icons.py -unattended`
2. `python tools/dw.py cook`, output in `Saved/Cooked/Windows/RSDragonwilds/...`
3. `python tools/dw.py pack Necromancy` writes `mods/Necromancy/paks/Necromancy/Necromancy.{pak,utoc,ucas}`
   (git-ignored build output; RuneSchema mounts packages in their own folder under `paks/`).
4. `python tools/dw.py install Necromancy` (game closed).

`Saved/`, `Intermediate/`, `DerivedDataCache/` and `Binaries/` are git-ignored. `.uasset` goes through Git LFS.
