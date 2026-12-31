"""Import the Necromancy skill and spell icons (art/icons/) and item icons (art/items/) as UI textures under /Game/Mods/Necromancy/UI/Icons.

Run headless:  UnrealEditor-Cmd.exe unreal/RSDragonwilds.uproject -run=pythonscript -script=<this file>
(or `python tools/dw.py level import_icons.py` in the full editor).
Settings follow the game's own skill icons: UI group, no mips, sRGB, uncompressed RGBA (UserInterface2D).
"""
import os
import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
DEST = "/Game/Mods/Necromancy/UI/Icons"
# source file (from the repo root) -> asset name. Neal chose the mismatched-eyes skill icon (2026-12-17).
ICONS = {
    "art/icons/T_Skill_Necromancy_eyes.png": "T_Skill_Necromancy",
    "art/icons/T_Icon_Tag_Skill_Necromancy_eyes.png": "T_Icon_Tag_Skill_Necromancy",
    "art/icons/T_Icon_SkillTree_Necromancy.png": "T_Icon_SkillTree_Necromancy",
    "art/items/T_Icon_Wraith_Ember.png": "T_Icon_Wraith_Ember",
    "art/items/T_Icon_Wisp_Gold.png": "T_Icon_Wisp_Gold",  # region wisps (SPEC 4, art/items/soul_wisp.py)
    "art/items/T_Icon_Wisp_Blue.png": "T_Icon_Wisp_Blue",
    "art/items/T_Icon_Wisp_Orange.png": "T_Icon_Wisp_Orange",
    "art/items/T_Icon_Wisp_Purple.png": "T_Icon_Wisp_Purple",
    "art/items/T_Icon_Wisp_Red.png": "T_Icon_Wisp_Red",
    "art/items/T_Icon_Skull.png": "T_Icon_Skull",
    "art/items/T_Icon_Soulbound_Skull.png": "T_Icon_Soulbound_Skull",
    # spell icons (Neal, 2026-12-21; drawn by art/icons/necromancy_spell_icons.py and scout_foot.py)
    "art/icons/spells/T_Skill_Necromancy_SecondChance.png": "T_Skill_Necromancy_SecondChance",
    "art/icons/spells/T_Skill_Necromancy_Scout.png": "T_Skill_Necromancy_Scout",
    "art/icons/spells/T_Skill_Necromancy_LastRites.png": "T_Skill_Necromancy_LastRites",
    "art/icons/spells/T_Skill_Necromancy_SoulRupture.png": "T_Skill_Necromancy_SoulRupture",
    "art/icons/spells/T_Skill_Necromancy_ClockworkTriplicate.png": "T_Skill_Necromancy_ClockworkTriplicate",
    "art/icons/spells/T_Skill_Necromancy_NightOfTheLivingDead.png": "T_Skill_Necromancy_NightOfTheLivingDead",
    # the passive perks' unlock pictures (art/icons/necromancy_passive_icons.py)
    "art/icons/spells/T_Skill_Necromancy_SoulRecovery.png": "T_Skill_Necromancy_SoulRecovery",
    "art/icons/spells/T_Skill_Necromancy_StrongerSouls.png": "T_Skill_Necromancy_StrongerSouls",
    "art/icons/spells/T_Skill_Necromancy_SecondMinion.png": "T_Skill_Necromancy_SecondMinion",
    "art/icons/spells/T_Skill_Necromancy_ThirdMinion.png": "T_Skill_Necromancy_ThirdMinion",
    "art/icons/spells/T_Skill_Necromancy_FourthMinion.png": "T_Skill_Necromancy_FourthMinion",
    "art/icons/spells/T_Skill_Necromancy_UndyingBond.png": "T_Skill_Necromancy_UndyingBond",       # level 95 (2026-12-31)
    # the Ossuary Altar's build-menu picture (SpriteCook, Neal chose it 2026-12-31; art/icons/spritecook-assets.json)
    "art/icons/T_Icon_Building_OssuaryAltar.png": "T_Icon_Building_OssuaryAltar",
    # the Skillcapes' bag icons, drawn from our own cape textures (art/capes/cape_icons.py; Neal 2026-12-31)
    "art/capes/T_Icon_Necromancy_Skillcape.png": "T_Icon_Necromancy_Skillcape",
    "art/capes/T_Icon_Necromancy_Skillcape_Trim.png": "T_Icon_Necromancy_Skillcape_Trim",
}

tasks = []
for src, name in ICONS.items():
    path = os.path.join(ROOT, src)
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
