"""Write the editor's cooked property order for every class and struct to Saved/Necromancy/editor_layouts.txt.

tools/cooked_layout.py compares it with the game's usmap and renumbers our cooked fields to the game's order. Every
asset of the mod is loaded first, so its Blueprint classes are in the file too. Run it after changing C++ stubs or a
Blueprint's components, before tools/cooked_layout.py:

  UnrealEditor-Cmd.exe <uproject> -run=pythonscript -script=<this file> -unattended
"""
import os

import unreal

ROOT = "/Game/Mods/Necromancy"

loaded = 0
for path in unreal.EditorAssetLibrary.list_assets(ROOT, recursive=True, include_folder=False):
    if unreal.EditorAssetLibrary.load_asset(path):
        loaded += 1
out = os.path.abspath(os.path.join(unreal.Paths.project_saved_dir(), "Necromancy", "editor_layouts.txt"))
os.makedirs(os.path.dirname(out), exist_ok=True)
count = unreal.NecromancyCookLibrary.write_all_cooked_layouts(out)
unreal.log(f"[Necromancy] {loaded} assets loaded, {count} layouts -> {out}")
