"""Make the mod's own build-menu pieces under /Game/Mods/Necromancy/Buildings (P27, 2026-12-29).

The Ossuary Altar is a cooked BuildingPieceData registered by mods/Necromancy/buildings/10-ossuary-altar.jsonc with
`Asset`, because RuneSchema loses building $Clones (P26). The class comes from the stub Dominion module, whose fields
match the game's usmap (CL-271820). Step 1 places the game's own Rune Altar actor and reuses its placement data and
icon (paths from the game's cooked BUILDPIECE_CraftingStation_Rune_Altar). Names, cost and XP are in
the jsonc: our editor can't load the game's tables and items, and names and numbers belong in data files.

Run headless:  UnrealEditor-Cmd.exe unreal/RSDragonwilds.uproject -run=pythonscript -script=<this file> -unattended
Then `python tools/dw.py cook` and `pack`. The PersistenceID comes from `make new-id` and never changes.
"""
import unreal

DEST = "/Game/Mods/Necromancy/Buildings"

# name: (PersistenceID, InternalName, actor, derived data, icon)
PIECES = {
    "BUILDPIECE_Necromancy_OssuaryAltar": (
        "qPunkLezNGzCGIofFPO9dw",
        "buildpiece_necromancy_ossuary_altar",
        "/Game/Gameplay/World/Stations/BP_Crafting_Rune_Altar.BP_Crafting_Rune_Altar_C",
        "/Game/Gameplay/BaseBuilding/Data/BuildingPieces_DerivedData/Structures/Crafting/"
        "BUILDPIECE_CraftingStation_Rune_Altar_DerivedData.BUILDPIECE_CraftingStation_Rune_Altar_DerivedData",
        # our own picture (import_icons.py), since 2026-12-31; it was the Rune Altar's
        "/Game/Mods/Necromancy/UI/Icons/T_Icon_Building_OssuaryAltar.T_Icon_Building_OssuaryAltar"),
}

# Stand-in for the game's stability table, so the piece can link to it the way the Rune Altar does (row Prop).
# Never packed (the pack takes only Content/Mods/Necromancy) or committed; the game resolves the link to its own table.
STABILITY_DIR, STABILITY_NAME = "/Game/Gameplay/BaseBuilding", "StabilityProfileDataTable"

tools = unreal.AssetToolsHelpers.get_asset_tools()
lib = unreal.NecromancyCookLibrary
stability_path = f"{STABILITY_DIR}/{STABILITY_NAME}"
if unreal.EditorAssetLibrary.does_asset_exist(stability_path):
    stability = unreal.load_asset(stability_path)
else:
    dt_factory = unreal.DataTableFactory()
    dt_factory.set_editor_property("struct", unreal.StabilityProfile.static_struct())
    stability = tools.create_asset(STABILITY_NAME, STABILITY_DIR, unreal.DataTable, dt_factory)
    unreal.EditorAssetLibrary.save_loaded_asset(stability, only_if_is_dirty=False)
for name, (pid, internal, actor, derived, icon) in PIECES.items():
    path = f"{DEST}/{name}"
    asset = unreal.load_asset(path) if unreal.EditorAssetLibrary.does_asset_exist(path) else None
    if asset is None:
        factory = unreal.DataAssetFactory()
        factory.set_editor_property("data_asset_class", unreal.BuildingPieceData)
        asset = tools.create_asset(name, DEST, unreal.BuildingPieceData, factory)
    if asset is None:
        raise RuntimeError(f"[Necromancy] could not create {path}")
    asset.set_editor_property("persistence_id", pid)
    asset.set_editor_property("internal_name", internal)
    asset.set_editor_property("representation_category",
                              unreal.BuildingPieceRepresentationCategory.INDIVIDUALLY_REPLICATED_AND_PERSISTED_ACTOR)
    lib.set_building_piece_paths(asset, actor, derived, icon)
    lib.set_building_piece_stability(asset, stability, "Prop")
    if not lib.set_building_piece_tag(asset, "BaseBuilding.PieceType.Prop"):
        raise RuntimeError("[Necromancy] BaseBuilding.PieceType.Prop is not in Config/DefaultGameplayTags.ini")
    unreal.EditorAssetLibrary.save_loaded_asset(asset, only_if_is_dirty=False)
    unreal.log(f"[Necromancy] building {path}: {lib.describe_building_piece(asset)}")
