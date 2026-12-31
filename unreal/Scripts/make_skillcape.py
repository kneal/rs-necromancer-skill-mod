"""Make the Necromancy Skillcape's look under /Game/Mods/Necromancy/Capes (P29 step 3, 2026-12-31).

Read from the game's cooked capes (probes/08-recipe-unlocks.md): every skillcape's mesh data names the shared model
SK_<M|F>_MED_CAPE_CapeOfAccomplishment_01 and one material instance of /Game/Materials/Character/Garment/M_Cape_TwoSided,
whose texture parameters are BaseColor, Normal and ORM. Ours does the same with our own textures
(art/capes/necromancy_cape.py). The parent and the models are the game's, linked by path only. The editor's stand-in
parent at the game's path exists only so the instance can name its parameters; it is never packed (the pack takes only
Content/Mods/Necromancy) nor committed (.git/info/exclude). The instance changes textures only, no static switches or
base property overrides, so the game's own shaders for the parent serve it.

Run headless:  UnrealEditor-Cmd.exe unreal/RSDragonwilds.uproject -run=pythonscript -script=<this file> -unattended
Then write_layouts.py, `python tools/dw.py cook`, tools/cooked_layout.py and `pack`.
"""
import os

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
DEST = "/Game/Mods/Necromancy/Capes"
PARENT = "/Game/Materials/Character/Garment/M_Cape_TwoSided"
MESHES = {
    "Male": "/Game/Art/Skeleton/Armour/M_MED/CapeOfAccomplishment_01/SK_M_MED_CAPE_CapeOfAccomplishment_01."
            "SK_M_MED_CAPE_CapeOfAccomplishment_01",
    "Female": "/Game/Art/Skeleton/Armour/F_MED/CapeOfAccomplishment_01/SK_F_MED_CAPE_CapeOfAccomplishment_01."
              "SK_F_MED_CAPE_CapeOfAccomplishment_01",
}
CAPES = ("Skillcape", "Skillcape_Trim")
# texture kind: (parameter, compression, sRGB, LOD group); as the game's cape textures are used
KINDS = {
    "D": ("BaseColor", unreal.TextureCompressionSettings.TC_DEFAULT, True, unreal.TextureGroup.TEXTUREGROUP_CHARACTER),
    "N": ("Normal", unreal.TextureCompressionSettings.TC_NORMALMAP, False,
          unreal.TextureGroup.TEXTUREGROUP_CHARACTER_NORMAL_MAP),
    "ORM": ("ORM", unreal.TextureCompressionSettings.TC_MASKS, False, unreal.TextureGroup.TEXTUREGROUP_CHARACTER_SPECULAR),
}

eal = unreal.EditorAssetLibrary
mel = unreal.MaterialEditingLibrary
tools = unreal.AssetToolsHelpers.get_asset_tools()
lib = unreal.NecromancyCookLibrary


def log(msg):
    unreal.log(f"[Necromancy] {msg}")


def import_textures():
    tasks, names = [], []
    for cape in CAPES:
        for kind in KINDS:
            name = f"T_Necromancy_{cape}_{kind}"
            src = os.path.join(ROOT, "art", "capes", name + ".png")
            if not os.path.isfile(src):
                raise RuntimeError(f"[Necromancy] missing {src}: run art/capes/necromancy_cape.py")
            t = unreal.AssetImportTask()
            t.filename, t.destination_path, t.destination_name = src, DEST, name
            t.replace_existing, t.automated, t.save = True, True, False
            tasks.append(t)
            names.append((name, kind))
    tools.import_asset_tasks(tasks)
    out = {}
    for name, kind in names:
        tex = unreal.load_asset(f"{DEST}/{name}")
        if not isinstance(tex, unreal.Texture2D):
            raise RuntimeError(f"[Necromancy] import failed: {name}")
        _, comp, srgb, group = KINDS[kind]
        tex.set_editor_property("compression_settings", comp)
        tex.set_editor_property("srgb", srgb)
        tex.set_editor_property("lod_group", group)
        eal.save_loaded_asset(tex, only_if_is_dirty=False)
        out[name] = tex
        log(f"imported {name} {tex.blueprint_get_size_x()}x{tex.blueprint_get_size_y()}")
    return out


def stand_in_parent(textures):
    """Rebuilt each run. Each texture parameter's default is our own texture of the right kind, so it compiles."""
    if eal.does_asset_exist(PARENT):
        eal.delete_asset(PARENT)
    folder, name = PARENT.rsplit("/", 1)
    m = tools.create_asset(name, folder, unreal.Material, unreal.MaterialFactoryNew())
    m.set_editor_property("two_sided", True)
    m.set_editor_property("blend_mode", unreal.BlendMode.BLEND_MASKED)
    slots = (("BaseColor", "D", unreal.MaterialSamplerType.SAMPLERTYPE_COLOR, unreal.MaterialProperty.MP_BASE_COLOR, "RGB"),
             ("Normal", "N", unreal.MaterialSamplerType.SAMPLERTYPE_NORMAL, unreal.MaterialProperty.MP_NORMAL, "RGB"),
             ("ORM", "ORM", unreal.MaterialSamplerType.SAMPLERTYPE_MASKS, unreal.MaterialProperty.MP_ROUGHNESS, "G"))
    for i, (param, kind, sampler, pin, out) in enumerate(slots):
        e = mel.create_material_expression(m, unreal.MaterialExpressionTextureSampleParameter2D, -400, i * 250)
        e.set_editor_property("parameter_name", param)
        e.set_editor_property("texture", textures[f"T_Necromancy_{CAPES[0]}_{kind}"])
        e.set_editor_property("sampler_type", sampler)
        mel.connect_material_property(e, out, pin)
        if param == "BaseColor":
            mel.connect_material_property(e, "A", unreal.MaterialProperty.MP_OPACITY_MASK)
    mel.recompile_material(m)
    eal.save_loaded_asset(m, only_if_is_dirty=False)
    log(f"stand-in parent {PARENT} (never packed)")
    return m


def make_instance(cape, parent, textures):
    name = f"MI_Necromancy_{cape}_01"
    path = f"{DEST}/{name}"
    mi = unreal.load_asset(path) if eal.does_asset_exist(path) else \
        tools.create_asset(name, DEST, unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
    mel.set_material_instance_parent(mi, parent)
    mel.update_material_instance(mi)
    for kind, (param, *_rest) in KINDS.items():
        tex = textures[f"T_Necromancy_{cape}_{kind}"]
        mel.set_material_instance_texture_parameter_value(mi, param, tex)
        got = mel.get_material_instance_texture_parameter_value(mi, param)
        if got is None or got.get_path_name() != tex.get_path_name():
            raise RuntimeError(f"[Necromancy] {name}: {param} reads back as {got}")
    mel.update_material_instance(mi)
    eal.save_loaded_asset(mi, only_if_is_dirty=False)
    log(f"instance {path} of {mi.get_editor_property('parent').get_path_name()}")
    return mi


def make_mesh_data(cape, mi):
    for body, mesh in MESHES.items():
        name = f"DA_Necromancy_{cape}_MeshData_{body}"
        path = f"{DEST}/{name}"
        asset = unreal.load_asset(path) if eal.does_asset_exist(path) else None
        if asset is None:
            f = unreal.DataAssetFactory()
            f.set_editor_property("data_asset_class", unreal.WearableEquipmentMeshData)
            asset = tools.create_asset(name, DEST, unreal.WearableEquipmentMeshData, f)
        lib.set_wearable_mesh_data(asset, mesh, mi.get_path_name())
        eal.save_loaded_asset(asset, only_if_is_dirty=False)
        log(f"mesh data {path}: {lib.describe_wearable_mesh_data(asset)}")


def main():
    textures = import_textures()
    parent = stand_in_parent(textures)
    for cape in CAPES:
        make_mesh_data(cape, make_instance(cape, parent, textures))
    log("skillcape done")


main()
