"""Make the mod's own follower data assets, one per summonable monster, under /Game/Mods/Necromancy/Followers.

Every summon goes through a FollowerDataAsset, and the game ships only one (the Pharaoh's Sceptre Kalphite). These are
ours, so several kinds of minion can be out at once (Neal, 2026-12-23). The class comes from the stub Dominion module
in unreal/Source, which matches the game's fields (usmap CL-271820).

Run headless:  UnrealEditor-Cmd.exe unreal/RSDragonwilds.uproject -run=pythonscript -script=<this file> -unattended
Then `python tools/dw.py cook` and `pack`. Each PersistenceID comes from `make new-id` and never changes.
"""
import unreal

DEST = "/Game/Mods/Necromancy/Followers"

# asset name -> (PersistenceID, monster class path from the game's asset list, power level, lifetime s)
FOLLOWERS = {
    # The green dragon hatchling, the Dark Altar's Ensouled class (docs/probes/07-world-spawns.md).
    "DA_Necromancy_Follower_HatchlingGreen": (
        "QSWK90qAGCb-_cO-c1HpIw",
        "/Game/Gameplay/AI/Ensouled/DragonGreen/BP_AI_DragonHatchlingGreen_Ensouled_Character.BP_AI_DragonHatchlingGreen_Ensouled_Character_C",
        5, 90.0),
    # The skeleton warrior, for Night of the Living Dead's horde (Neal, 2026-12-27). The class most of the game's spawn
    # tables use (BP_AI_SkeletalWarrior_Character_C, 10 tables; asset list). No Ensouled skeleton exists. Lifetime is the
    # horde's 3 minutes.
    "DA_Necromancy_Follower_SkeletonWarrior": (
        "jJ0fLUDc5RgS1BwriR0YgQ",
        "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MeleeSkeleton/OneHandSwordVariant/BP_AI_SkeletalWarrior_Character.BP_AI_SkeletalWarrior_Character_C",
        3, 180.0),
    # The rest of the horde's mix (Neal, 2026-12-27): marauder (2-handed), archer, and the necromancer as a rare leader.
    # Classes from the asset list, as the spawn tables name them; each has its own out-of-the-ground animation.
    "DA_Necromancy_Follower_SkeletonMarauder": (
        "hIlBWD_XdN8C_7cuPm65pw",
        "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MeleeSkeleton/TwoHandSwordVariant/BP_AI_SkeletalMarauder_Character.BP_AI_SkeletalMarauder_Character_C",
        3, 180.0),
    "DA_Necromancy_Follower_SkeletonArcher": (
        "RomBoHmL_EdYBsXiGVg1tw",
        "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/RangedSkeleton/BP_AI_SkeletalArcher_Character.BP_AI_SkeletalArcher_Character_C",
        3, 180.0),
    "DA_Necromancy_Follower_SkeletonNecromancer": (
        "uVSDfGaO-eXW3PjLwE-TYQ",
        "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MagicSkeleton/BP_AI_SkeletalNecromancer_Character.BP_AI_SkeletalNecromancer_Character_C",
        3, 180.0),
    # Probe only: the warrior at power level 6, to see whether FollowerPowerLevel scales health and damage.
    "DA_Necromancy_Follower_SkeletonWarrior_P6": (
        "l_Y-avjnm7O6hJM-sAxgVw",
        "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MeleeSkeleton/OneHandSwordVariant/BP_AI_SkeletalWarrior_Character.BP_AI_SkeletalWarrior_Character_C",
        6, 180.0),
}

tools = unreal.AssetToolsHelpers.get_asset_tools()
lib = unreal.NecromancyCookLibrary
for name, (pid, cls, power, lifetime) in FOLLOWERS.items():
    path = f"{DEST}/{name}"
    asset = unreal.load_asset(path) if unreal.EditorAssetLibrary.does_asset_exist(path) else None
    if asset is None:
        factory = unreal.DataAssetFactory()
        factory.set_editor_property("data_asset_class", unreal.FollowerDataAsset)
        asset = tools.create_asset(name, DEST, unreal.FollowerDataAsset, factory)
    if asset is None:
        raise RuntimeError(f"[Necromancy] could not create {path}")
    asset.set_editor_property("persistence_id", pid)
    asset.set_editor_property("internal_name", name)
    asset.set_editor_property("follower_lifetime", lifetime)
    asset.set_editor_property("follower_cooldown", 0.0)
    asset.set_editor_property("follower_power_level", power)
    lib.set_follower_class_path(asset, cls)
    unreal.EditorAssetLibrary.save_loaded_asset(asset, only_if_is_dirty=False)
    unreal.log(f"[Necromancy] follower {path}: class {lib.get_follower_class_path(asset)}, power {power}")
