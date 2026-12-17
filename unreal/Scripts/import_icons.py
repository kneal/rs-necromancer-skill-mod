"""Import the Necromancy skill icons from art/icons/ as UI textures under /Game/Mods/Necromancy/UI/Icons.

Run headless:  UnrealEditor-Cmd.exe unreal/RSDragonwilds.uproject -run=pythonscript -script=<this file>
(or `python tools/dw.py level import_icons.py` in the full editor).
Settings follow the game's own skill icons: UI group, no mips, sRGB, uncompressed RGBA (UserInterface2D).
"""
import os
import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
ART = os.path.normpath(os.path.join(HERE, "..", "..", "art", "icons"))
DEST = "/Game/Mods/Necromancy/UI/Icons"
# source file -> asset name (Neal chose the mismatched-eyes variant, 2026-12-17)
ICONS = {
    "T_Skill_Necromancy_eyes.png": "T_Skill_Necromancy",
    "T_Icon_Tag_Skill_Necromancy_eyes.png": "T_Icon_Tag_Skill_Necromancy",
}

tasks = []
for src, name in ICONS.items():
    path = os.path.join(ART, src)
    if not os.path.isfile(path):
        raise RuntimeError(f"[Necromancy] missing {path}")
    t = unreal.AssetImportTask()
    t.filename = path
    t.destination_path = DEST
    t.destination_name = name
    t.replace_existing = True
    t.automated = True
    t.save = False
    tasks.append(t)

unreal.AssetToolsHelpers.get_asset_tools().import_asset_tasks(tasks)

for name in ICONS.values():
    asset_path = f"{DEST}/{name}"
    tex = unreal.EditorAssetLibrary.load_asset(asset_path)
    if not isinstance(tex, unreal.Texture2D):
        raise RuntimeError(f"[Necromancy] import failed: {asset_path}")
    tex.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_EDITOR_ICON)
    tex.set_editor_property("mip_gen_settings", unreal.TextureMipGenSettings.TMGS_NO_MIPMAPS)
    tex.set_editor_property("lod_group", unreal.TextureGroup.TEXTUREGROUP_UI)
    tex.set_editor_property("srgb", True)
    tex.set_editor_property("never_stream", True)
    unreal.EditorAssetLibrary.save_asset(asset_path, only_if_is_dirty=False)
    unreal.log(f"[Necromancy] imported {asset_path} {tex.blueprint_get_size_x()}x{tex.blueprint_get_size_y()}")

if "-dccquit" in unreal.SystemLibrary.get_command_line().lower():
    unreal.SystemLibrary.quit_editor()
