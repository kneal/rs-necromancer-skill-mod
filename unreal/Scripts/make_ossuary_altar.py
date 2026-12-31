"""Make the Ossuary Altar's own actor, BP_Necromancy_OssuaryAltar (P28, 2026-12-29), and point our building piece at it.

A Blueprint child of the game's BP_Crafting_CookingBench (P28 run 2, 2026-12-30), so it opens the game's ordinary
crafting screen, with a tab per recipe category. Run 1 was a child of BP_Crafting_Rune_Altar, whose script opens the
Runecrafting screen whatever the row (Neal). The Cooking Bench is a child of BP_Crafting_WeaponBench, which adds the
CraftingStation and InteractionBox; it has no tutorial hooks, and only an exact Weapon Bench deletes itself as retired.
It changes, and the cook writes, only:
  - the native Mesh part: our dais mesh (unreal/Art/OssuaryAltar, made by make_dais.py), shown, at the centre, with
    query-and-physics collision as the Rune Altar's and the workbench's (the Cooking Bench hides it 100 cm aside);
  - the native BoxComponent (the collider): sized to the dais;
  - its own copies of inherited parts: CraftingStation with our station row (NecromancyOssuaryAltar); InteractionBox
    (where the player aims to use it) sized to the dais; the stove and its three effects hidden, without collision;
  - new parts from unreal/Art/OssuaryAltar/layout.json: game meshes by path, candle flames and lights.
The names shown in game come from data files (buildings/ and blueprints/ jsonc), not from here.

The game's assets can't be loaded in this editor, so stand-ins are made at the game's paths: Weapon Bench and Cooking
Bench Blueprints whose parts have the game's own ids (from the game's cooked BP_Crafting_WeaponBench and
BP_Crafting_CookingBench, read with retoc), the station table, and cube meshes and plain materials for the game parts.
The cook writes only what differs from the parent, so the stand-ins copy the real benches' values we change. They're
never packed (the pack takes only Content/Mods/Necromancy) or committed (.git/info/exclude); in game the paths resolve
to the real assets.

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
RUNE_ALTAR = f"{STATIONS}/BP_Crafting_Rune_Altar"   # run 1's stand-in, deleted if still there
WEAPON_BENCH = f"{STATIONS}/BP_Crafting_WeaponBench"
COOKING_BENCH = f"{STATIONS}/BP_Crafting_CookingBench"
STATION_TABLE = f"{STATIONS}/DT_CraftingStationsDataTable"
# From the game's cooked packages (2026-12-30). SCS VariableGUIDs, as the editor writes them (the cooked bytes read as
# four little-endian words; the Rune Altar's CraftingStation checks out against run 1's BB36DA35...).
# BP_Crafting_WeaponBench: CraftingStation; InteractionBox on Mesh, extent (22,52,45) at (0,0,45); collider (30,60,45)
# at (0,0,45); its Mesh sets no CollisionEnabled (the Rune Altar's and workbench's set QueryAndPhysics).
WEAPON_PARTS = {"CraftingStation": "3794F40A4F1FBC5CCA24A78E8414D269",
                "InteractionBox": "438B8B0F45DF13A096CEA2BB14101815"}
WEAPON_USE_BOX = ((22, 52, 45), (0, 0, 45), (1, 1, 1))
WEAPON_BOX = ((30, 60, 45), (0, 0, 45), (1, 1, 1))
# BP_Crafting_CookingBench: its own parts on Root; overrides InteractionBox to (112,32,110) at (0,-86.3,110) and
# CraftingStation; its Mesh: no mesh, hidden, at (0,100.3014,0); collider (120,40,110) at (0,5,110).
# Parts are added in reverse of the game class's field order (usmap: Pot, Flames_A, Flames_B, SK_Cooking_Range_01):
# the editor lists a Blueprint's variables newest first, and tools/cooked_layout.py stops on a change of order (it
# can't reorder values).
COOKING_PARTS = {"SK_Cooking_Range_01": "53981C134C17C464DCF09CAADB8A1CE8",
                 "NS_CookingBench_Flames_B": "F166C295416869280662FAB42AC1B30B",
                 "NS_CookingBench_Flames_A": "5B5CC26E48EF39FF6CED5C9950EB5091",
                 "NS_CookingBench_Pot": "89E940174B52FDF9CBC30B80C0D16C7D"}
# The stove's template keeps an older name in the game's package (export BuildingSkeletalMeshComponent_0, not
# SK_Cooking_Range_01_GEN_VARIABLE); our override imports it by name, so the stand-in's must match.
COOKING_TEMPLATE_NAMES = {"SK_Cooking_Range_01": "BuildingSkeletalMeshComponent_0"}
COOKING_USE_BOX = ((112, 32, 110), (0, -86.3, 110), (1, 1, 1))
COOKING_BOX = ((120, 40, 110), (0, 5, 110), (1, 1, 1))
COOKING_MESH_AT = (0, 100.3014, 0)
OUR_ROW = "NecromancyOssuaryAltar"
# Our collider and use box: the dais (radius 135) up to the podium's top (about 150 cm).
OUR_BOX = ((135, 135, 78), (0, 0, 72), (1, 1, 1))
COLLISION_NONE, COLLISION_QUERY_AND_PHYSICS = 0, 3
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
        mi = tools.create_asset(name, folder, unreal.MaterialInstanceConstant,
                                unreal.MaterialInstanceConstantFactoryNew())
        unreal.MaterialEditingLibrary.set_material_instance_parent(
            mi, unreal.load_asset("/Engine/BasicShapes/BasicShapeMaterial"))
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


def vectors(box):
    return [unreal.Vector(*v) for v in box]


def override(bp, variable):
    comp, out = lib.override_inherited(bp, variable)
    check(comp is not None, out, f"override of {variable}")
    return comp


def make_weapon_bench_stand_in():
    bp, out = lib.make_blueprint(unreal.BaseBuildingActor.static_class(), WEAPON_BENCH)
    check(bp is not None, out, "weapon bench stand-in")
    # Reverse of the game class's field order, InteractionBox then CraftingStation (see COOKING_PARTS).
    comp, out = lib.add_component(bp, unreal.CraftingStationComponent.static_class(), "CraftingStation",
                                  WEAPON_PARTS["CraftingStation"], "None")
    check(comp is not None, out, "stand-in CraftingStation")
    box, out = lib.add_component(bp, unreal.BoxComponent.static_class(), "InteractionBox",
                                 WEAPON_PARTS["InteractionBox"], "Mesh")
    check(box is not None, out, "stand-in InteractionBox")
    ok, out = ran(lib.set_box(box, *vectors(WEAPON_USE_BOX)))
    check(ok, out, "stand-in use box")
    ok, out = ran(lib.compile_blueprint(bp))
    check(ok, out, "weapon bench compile")
    ok, out = ran(lib.set_default_box(bp, "BoxComponent", *vectors(WEAPON_BOX)))
    check(ok, out, "weapon bench box")
    # Not the game's value (unknown): off, so our altar's query-and-physics always differs and is written.
    ok, out = ran(lib.set_default_collision(bp, "Mesh", COLLISION_NONE))
    check(ok, out, "weapon bench mesh collision")
    eal.save_loaded_asset(bp, only_if_is_dirty=False)
    log(lib.describe_blueprint(bp))
    return bp


def make_cooking_bench_stand_in(weapon):
    bp, out = lib.make_blueprint(weapon.generated_class(), COOKING_BENCH)
    check(bp is not None, out, "cooking bench stand-in")
    classes = {"SK_Cooking_Range_01": unreal.BuildingSkeletalMeshComponent.static_class()}
    for name, guid in COOKING_PARTS.items():
        comp, out = lib.add_component(bp, classes.get(name, unreal.NiagaraComponent.static_class()), name, guid, "Root")
        check(comp is not None, out, f"stand-in {name}")
    for name, template in COOKING_TEMPLATE_NAMES.items():
        ok, out = ran(lib.rename_template(bp, name, template))
        check(ok, out, f"stand-in {name} template name")
    override(bp, "CraftingStation")
    ok, out = ran(lib.set_box(override(bp, "InteractionBox"), *vectors(COOKING_USE_BOX)))
    check(ok, out, "cooking bench use box")
    ok, out = ran(lib.compile_blueprint(bp))
    check(ok, out, "cooking bench compile")
    ok, out = ran(lib.set_default_placement(bp, "Mesh", unreal.Vector(*COOKING_MESH_AT), False))
    check(ok, out, "cooking bench mesh")
    ok, out = ran(lib.set_default_box(bp, "BoxComponent", *vectors(COOKING_BOX)))
    check(ok, out, "cooking bench box")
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
    return unreal.Transform(unreal.Vector(*part["loc"]), unreal.Rotator(roll=r, pitch=p, yaw=y),
                            unreal.Vector(*part["scale"]))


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
            ok, out = ran(lib.add_mesh_part(bp, f"{part['name']}Flame{i}", "Mesh", flame_mesh, ft, [mats["flame"]],
                                            False, True))
            check(ok, out, f"flame {part['name']}{i}")
            n_flames += 1
    for light in layout.get("lights", []):
        ok, out = ran(lib.add_point_light_part(bp, light["name"], "Mesh", unreal.Vector(*light["loc"]),
                                           unreal.LinearColor(*light["color"], 1.0), light["intensity"],
                                           light["radius"]))
        check(ok, out, f"light {light['name']}")
    ok, out = ran(lib.set_crafting_row(bp, "CraftingStation", True, table, OUR_ROW))
    check(ok, out, "crafting override")
    ok, out = ran(lib.set_box(override(bp, "InteractionBox"), *vectors(OUR_BOX)))
    check(ok, out, "use box")
    for name in COOKING_PARTS:
        ok, out = ran(lib.hide_part(override(bp, name)))
        check(ok, out, f"hide {name}")
    ok, out = ran(lib.compile_blueprint(bp))
    check(ok, out, "compile")
    ok, out = ran(lib.set_default_mesh(bp, "Mesh", dais))
    check(ok, out, "mesh")
    ok, out = ran(lib.set_default_placement(bp, "Mesh", unreal.Vector(0, 0, 0), True))
    check(ok, out, "mesh placement")
    ok, out = ran(lib.set_default_collision(bp, "Mesh", COLLISION_QUERY_AND_PHYSICS))
    check(ok, out, "mesh collision")
    ok, out = ran(lib.set_default_box(bp, "BoxComponent", *vectors(OUR_BOX)))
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
    for path in (ACTOR, COOKING_BENCH, WEAPON_BENCH, RUNE_ALTAR):
        delete(path)
    cooking = make_cooking_bench_stand_in(make_weapon_bench_stand_in())
    dais = import_dais(layout, mats)
    bp = make_actor(cooking, table, layout, mats, dais)
    point_piece_at(bp)
    log("ossuary altar done")


main()
