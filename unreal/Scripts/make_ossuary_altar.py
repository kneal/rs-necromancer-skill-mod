"""Make the Ossuary Altar's own actor, BP_Necromancy_OssuaryAltar (P28, 2026-12-29), and point our building piece at it.

A Blueprint child of the game's BP_Crafting_Rune_Altar, so it keeps that altar's crafting screen and interaction. It
changes, and the cook writes, only:
  - the native Mesh part: our dais mesh (unreal/Art/OssuaryAltar, made by make_dais.py);
  - the native BoxComponent (the collider): sized to the dais;
  - its own copy of the inherited CraftingStation component, with our station row (NecromancyOssuaryAltar);
  - new parts from unreal/Art/OssuaryAltar/layout.json: game meshes by path, candle flames and lights.
The names shown in game come from data files (buildings/ and blueprints/ jsonc), not from here.

The game's assets can't be loaded in this editor, so stand-ins are made at the game's paths: a Rune Altar Blueprint
whose CraftingStation has the game's own component id (from the game's cooked BP_Crafting_Rune_Altar), the station
table, and cube meshes and plain materials for the game parts. They're never packed (the pack takes only
Content/Mods/Necromancy) or committed (.git/info/exclude); in game the paths resolve to the real assets.

Run headless after make_buildings.py:
  UnrealEditor-Cmd.exe unreal/RSDragonwilds.uproject -run=pythonscript -script=<this file> -unattended
"""
import json
import os

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
ART = os.path.join(HERE, "..", "Art", "OssuaryAltar")
DEST = "/Game/Mods/Necromancy/Buildings"
ACTOR = f"{DEST}/BP_Necromancy_OssuaryAltar"
DAIS = f"{DEST}/SM_Necromancy_OssuaryDais"
PIECE = f"{DEST}/BUILDPIECE_Necromancy_OssuaryAltar"

STATIONS = "/Game/Gameplay/World/Stations"
RUNE_ALTAR = f"{STATIONS}/BP_Crafting_Rune_Altar"
STATION_TABLE = f"{STATIONS}/DT_CraftingStationsDataTable"
# The game's BP_Crafting_Rune_Altar: SCS node CraftingStation, VariableGUID read from the cooked package (2026-12-29),
# station row RuneAltar; its default object's BoxComponent: extent (140,110,100) at (0,0,100), scale (0.75,1,1).
CRAFTING_GUID = "BB36DA3541B5A3D3006801B19C5572E7"
RUNE_ROW = "RuneAltar"
RUNE_BOX = ((140, 110, 100), (0, 0, 100), (0.75, 1, 1))
OUR_ROW = "NecromancyOssuaryAltar"
# Our collider: the dais (radius 135) up to the podium's top (about 150 cm).
OUR_BOX = ((135, 135, 78), (0, 0, 72), (1, 1, 1))
# The game candle's flame (BP_SM_Candle_01_v1_Lit, StaticMesh1): 1.5 cm over the wick, this scale, world rotation.
FLAME_OFFSET_Z, FLAME_SCALE = 1.5, (0.0326, 0.02, 0.05)

lib = unreal.NecromancyCookLibrary
eal = unreal.EditorAssetLibrary
tools = unreal.AssetToolsHelpers.get_asset_tools()


def log(msg):
    for line in str(msg).rstrip().splitlines():
        unreal.log(f"[Necromancy] {line}")


def object_path(path):
    return path if "." in path.rsplit("/", 1)[-1] else f"{path}.{path.rsplit('/', 1)[-1]}"


def package_of(path):
    return path.split(".")[0]


def delete(path):
    if eal.does_asset_exist(path):
        if not eal.delete_asset(path):
            raise RuntimeError(f"[Necromancy] could not delete {path}")


def stand_in_mesh(path):
    pkg = package_of(path)
    if not eal.does_asset_exist(pkg):
        # Saved, or the cook loads our Blueprint with a missing package here and drops the part's mesh.
        eal.save_loaded_asset(eal.duplicate_asset("/Engine/BasicShapes/Cube", pkg), only_if_is_dirty=False)
    mesh = unreal.load_asset(pkg)
    if mesh is None or not eal.does_asset_exist(pkg):
        raise RuntimeError(f"[Necromancy] stand-in mesh {pkg} was not saved")
    return mesh


def stand_in_material(path):
    pkg = package_of(path)
    if not eal.does_asset_exist(pkg):
        folder, name = pkg.rsplit("/", 1)
        mi = tools.create_asset(name, folder, unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
        unreal.MaterialEditingLibrary.set_material_instance_parent(mi, unreal.load_asset("/Engine/BasicShapes/BasicShapeMaterial"))
        eal.save_loaded_asset(mi, only_if_is_dirty=False)
    return unreal.load_asset(pkg)


def station_table():
    if not eal.does_asset_exist(STATION_TABLE):
        f = unreal.DataTableFactory()
        f.set_editor_property("struct", unreal.CraftingStationDataTableRow.static_struct())
        folder, name = STATION_TABLE.rsplit("/", 1)
        t = tools.create_asset(name, folder, unreal.DataTable, f)
        eal.save_loaded_asset(t, only_if_is_dirty=False)
    return unreal.load_asset(STATION_TABLE)


def ran(result):
    """A bool-returning helper with an out text comes back as the text when true and None when false."""
    return (result is not None, result or "")


def check(ok, out, what):
    log(out)
    if not ok:
        raise RuntimeError(f"[Necromancy] {what} failed")


def make_rune_altar_stand_in(table):
    bp, out = lib.make_blueprint(unreal.BaseBuildingActor.static_class(), RUNE_ALTAR)
    check(bp is not None, out, "stand-in blueprint")
    comp, out = lib.add_component(bp, unreal.CraftingStationComponent.static_class(), "CraftingStation", CRAFTING_GUID, "None")
    check(comp is not None, out, "stand-in CraftingStation")
    ok, out = ran(lib.set_crafting_row(bp, "CraftingStation", False, table, RUNE_ROW))
    check(ok, out, "stand-in row")
    ok, out = ran(lib.compile_blueprint(bp))
    check(ok, out, "stand-in compile")
    ok, out = ran(lib.set_default_box(bp, "BoxComponent", *map(lambda v: unreal.Vector(*v), RUNE_BOX)))
    check(ok, out, "stand-in box")
    eal.save_loaded_asset(bp, only_if_is_dirty=False)
    log(lib.describe_blueprint(bp))
    return bp


def import_dais(layout, mats):
    fbx = os.path.abspath(os.path.join(ART, "SM_Necromancy_OssuaryDais.fbx"))
    if not os.path.exists(fbx):
        raise RuntimeError(f"[Necromancy] {fbx} missing: run make_dais.py in Blender first")
    delete(DAIS)
    task = unreal.AssetImportTask()
    task.filename = fbx
    task.destination_path = DEST
    task.destination_name = DAIS.rsplit("/", 1)[-1]
    task.automated = True
    task.save = False
    ui = unreal.FbxImportUI()
    ui.import_mesh = True
    ui.import_as_skeletal = False
    ui.import_materials = False
    ui.import_textures = False
    ui.static_mesh_import_data.combine_meshes = True
    ui.static_mesh_import_data.auto_generate_collision = True
    ui.static_mesh_import_data.generate_lightmap_u_vs = True
    task.options = ui
    tools.import_asset_tasks([task])
    mesh = unreal.load_asset(DAIS)
    if mesh is None:
        raise RuntimeError("[Necromancy] dais import failed")
    dais = next(p for p in layout["parts"] if p["mesh"].startswith("ours:"))
    for slot, key in dais["slots"].items():
        i = mesh.get_material_index(slot)
        if i < 0:
            raise RuntimeError(f"[Necromancy] dais has no material slot {slot}")
        mesh.set_material(i, mats[key])
    eal.save_loaded_asset(mesh, only_if_is_dirty=False)
    log(f"dais {DAIS}: {mesh.get_num_vertices(0)} verts, slots "
        + ", ".join(f"{s.material_slot_name}={s.material_interface.get_path_name()}" for s in mesh.static_materials))
    return mesh


def transform(part):
    p, y, r = part["rot"]
    return unreal.Transform(unreal.Vector(*part["loc"]), unreal.Rotator(roll=r, pitch=p, yaw=y), unreal.Vector(*part["scale"]))


def make_actor(parent_bp, table, layout, mats, dais):
    bp, out = lib.make_blueprint(parent_bp.generated_class(), ACTOR)
    check(bp is not None, out, "actor blueprint")
    flame_mesh = stand_in_mesh(layout["flame_mesh"])
    n_flames = 0
    for part in layout["parts"]:
        if part["mesh"].startswith("ours:"):
            continue
        t = transform(part)
        ok, out = ran(lib.add_mesh_part(bp, part["name"], "Mesh", stand_in_mesh(part["mesh"]), t,
                                    [mats[k] for k in part.get("materials", [])], bool(part.get("collision")), False))
        check(ok, out, f"part {part['name']}")
        for i, w in enumerate(part.get("wicks", [])):
            at = t.transform_location(unreal.Vector(w[0], w[1], w[2] + FLAME_OFFSET_Z))
            ft = unreal.Transform(at, unreal.Rotator(), unreal.Vector(*FLAME_SCALE))
            ok, out = ran(lib.add_mesh_part(bp, f"{part['name']}Flame{i}", "Mesh", flame_mesh, ft, [mats["flame"]], False, True))
            check(ok, out, f"flame {part['name']}{i}")
            n_flames += 1
    for light in layout.get("lights", []):
        ok, out = ran(lib.add_point_light_part(bp, light["name"], "Mesh", unreal.Vector(*light["loc"]),
                                           unreal.LinearColor(*light["color"], 1.0), light["intensity"], light["radius"]))
        check(ok, out, f"light {light['name']}")
    ok, out = ran(lib.set_crafting_row(bp, "CraftingStation", True, table, OUR_ROW))
    check(ok, out, "crafting override")
    ok, out = ran(lib.compile_blueprint(bp))
    check(ok, out, "compile")
    ok, out = ran(lib.set_default_mesh(bp, "Mesh", dais))
    check(ok, out, "mesh")
    ok, out = ran(lib.set_default_box(bp, "BoxComponent", *map(lambda v: unreal.Vector(*v), OUR_BOX)))
    check(ok, out, "box")
    eal.save_loaded_asset(bp, only_if_is_dirty=False)
    log(f"{n_flames} flames")
    log(lib.describe_blueprint(bp))
    return bp


def point_piece_at(bp):
    piece = unreal.load_asset(PIECE)
    if piece is None:
        raise RuntimeError(f"[Necromancy] {PIECE} missing: run make_buildings.py first")
    cls = bp.generated_class().get_path_name()
    old = lib.describe_building_piece(piece)
    derived = old.split("derived=")[1].split(" ")[0]
    icon = old.split("icon=")[1].split(" ")[0]
    lib.set_building_piece_paths(piece, cls, derived, icon)
    eal.save_loaded_asset(piece, only_if_is_dirty=False)
    log(f"piece {lib.describe_building_piece(piece)}")


def main():
    layout = json.load(open(os.path.join(ART, "layout.json"), encoding="utf-8"))
    mats = {k: stand_in_material(v) for k, v in layout["materials"].items()}
    table = station_table()
    delete(ACTOR)
    delete(RUNE_ALTAR)
    rune = make_rune_altar_stand_in(table)
    dais = import_dais(layout, mats)
    bp = make_actor(rune, table, layout, mats, dais)
    point_piece_at(bp)
    log("ossuary altar done")


main()
