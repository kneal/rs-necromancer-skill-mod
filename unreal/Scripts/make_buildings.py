"""Make the mod's own build-menu pieces under /Game/Mods/Necromancy/Buildings (P27, 2026-12-29).

The Ossuary Altar is a cooked BuildingPieceData registered by mods/Necromancy/buildings/10-ossuary-altar.jsonc with
`Asset`, because RuneSchema loses building $Clones (P26). The class comes from the stub Dominion module, whose fields
match the game's usmap (CL-271820). Step 1 places the game's own Rune Altar actor and reuses its placement data and
icon (paths from the game's cooked BUILDPIECE_CraftingStation_Rune_Altar). Names, cost, XP and stability are in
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
        "/Game/Art/UI/Icons/Stations_2024/T_Icon_Station_Rune_Altar.T_Icon_Station_Rune_Altar"),
}

tools = unreal.AssetToolsHelpers.get_asset_tools()
lib = unreal.NecromancyCookLibrary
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
    if not lib.set_building_piece_tag(asset, "BaseBuilding.PieceType.Prop"):
        raise RuntimeError("[Necromancy] BaseBuilding.PieceType.Prop is not in Config/DefaultGameplayTags.ini")
    unreal.EditorAssetLibrary.save_loaded_asset(asset, only_if_is_dirty=False)
    unreal.log(f"[Necromancy] building {path}: {lib.describe_building_piece(asset)}")
