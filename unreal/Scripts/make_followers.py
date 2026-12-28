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
        6, 180.0),
    # The rest of the horde's mix (Neal, 2026-12-27): marauder (2-handed), archer, and the necromancer as a rare leader.
    # Classes from the asset list, as the spawn tables name them; each has its own out-of-the-ground animation.
    "DA_Necromancy_Follower_SkeletonMarauder": (
        "hIlBWD_XdN8C_7cuPm65pw",
        "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MeleeSkeleton/TwoHandSwordVariant/BP_AI_SkeletalMarauder_Character.BP_AI_SkeletalMarauder_Character_C",
        6, 180.0),
    "DA_Necromancy_Follower_SkeletonArcher": (
        "RomBoHmL_EdYBsXiGVg1tw",
        "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/RangedSkeleton/BP_AI_SkeletalArcher_Character.BP_AI_SkeletalArcher_Character_C",
        6, 180.0),
    "DA_Necromancy_Follower_SkeletonNecromancer": (
        "uVSDfGaO-eXW3PjLwE-TYQ",
        "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MagicSkeleton/BP_AI_SkeletalNecromancer_Character.BP_AI_SkeletalNecromancer_Character_C",
        3, 180.0),
    # M5 roster batch (2026-12-28): every allowed monster, tested by `selftest roster` before it gets items. Classes from
    # the asset list; the Dark Altar's Ensouled class where one exists (not the Kot-Haar Ket's, which is Fuzan's minion).
    "DA_Necromancy_Follower_GoblinArcher": (
        "8Yz96L7RMdyQKfNeoOd3dg",
        "/Game/Gameplay/AI/GoblinFaction/RangedGoblin/BP_AI_RangedGoblin_Character.BP_AI_RangedGoblin_Character_C",
        2, 180.0),
    "DA_Necromancy_Follower_GoblinShield": (
        "4pl0XQ37ku9tZIpKzZsQBQ",
        "/Game/Gameplay/AI/GoblinFaction/ShieldGoblin/BP_AI_ShieldGoblin_Character.BP_AI_ShieldGoblin_Character_C",
        2, 180.0),
    "DA_Necromancy_Follower_GoblinRunt": (
        "MDYVf8k6EWV1mWm6YOWjcQ",
        "/Game/Gameplay/AI/GoblinFaction/MeleeGoblin/RuntGoblinVariant/BP_AI_RuntGoblin_Character.BP_AI_RuntGoblin_Character_C",
        1, 180.0),
    "DA_Necromancy_Follower_GiantRat": (
        "J3D1MBa8rusUb-GIKYhflQ",
        "/Game/Gameplay/AI/GiantRat/BP_AI_GiantRat_Character.BP_AI_GiantRat_Character_C",
        2, 180.0),
    "DA_Necromancy_Follower_Wolf": (
        "3sIQfECtb2KCnAzDJuqRvA",
        "/Game/Gameplay/AI/Wolf/BP_AI_Wolf_Character.BP_AI_Wolf_Character_C",
        1, 180.0),
    "DA_Necromancy_Follower_WolfElite": (
        "_6EkJNNw2lrMeCb6Alrmvw",
        "/Game/Gameplay/AI/Wolf/WolfEliteVariant/BP_AI_WolfElite_Character.BP_AI_WolfElite_Character_C",
        4, 180.0),
    "DA_Necromancy_Follower_GarouBerserker": (
        "gOjhBhQLS15Xe9zhHOMX-A",
        "/Game/Gameplay/AI/Ensouled/GarouBerserker/BP_AI_MediumBeast_Ensouled_Character.BP_AI_MediumBeast_Ensouled_Character_C",
        3, 180.0),
    "DA_Necromancy_Follower_GarouRunt": (
        "miPqO3uZEIQa-f4h8K0zyw",
        "/Game/Gameplay/AI/BeastFaction/MediumBeast/RuntVariant/BP_AI_MediumBeast_Runt_Character.BP_AI_MediumBeast_Runt_Character_C",
        3, 180.0),
    "DA_Necromancy_Follower_GarouRanger": (
        "5KV2OenrWzm2meB7r6ffng",
        "/Game/Gameplay/AI/BeastFaction/RangedBeast/BP_AI_RangedBeast_Character.BP_AI_RangedBeast_Character_C",
        3, 180.0),
    "DA_Necromancy_Follower_GarouShaman": (
        "8e3yuFG9GeVvuMq83fYatQ",
        "/Game/Gameplay/AI/BeastFaction/MagicBeast/BP_AI_MagicBeast_Character.BP_AI_MagicBeast_Character_C",
        3, 180.0),
    "DA_Necromancy_Follower_FungalRat": (
        "zgxf7WC4cgV3-SXSIicuQw",
        "/Game/Gameplay/AI/GiantRat/FungalRatVariant/BP_AI_FungalRat_Character.BP_AI_FungalRat_Character_C",
        3, 180.0),
    "DA_Necromancy_Follower_Terrorbird": (
        "mMq1qBsBNbpSXi6DxpJ00A",
        "/Game/Gameplay/AI/Terrorbird/BP_AI_Terrorbird_Character.BP_AI_Terrorbird_Character_C",
        3, 180.0),
    "DA_Necromancy_Follower_AbyssalDemon": (
        "u2P9HZqqTH9-KrRxNeB_aQ",
        "/Game/Gameplay/AI/AbyssalDemon/BP_AI_AbyssalDemon_Character.BP_AI_AbyssalDemon_Character_C",
        4, 180.0),
    "DA_Necromancy_Follower_Zombie": (
        "9dzVJf1sG7XlzZZ5zcNvbQ",
        "/Game/Gameplay/AI/Ensouled/Zombie/BP_AI_Zombie_Ensouled_Character.BP_AI_Zombie_Ensouled_Character_C",
        5, 180.0),
    "DA_Necromancy_Follower_ZombieRat": (
        "_jkf2h-2GjKrRhnh3xLUrg",
        "/FutureMajorVersion/Gameplay/AI/GiantRat/ZombieVariant/BP_AI_GiantRatZombie_Character.BP_AI_GiantRatZombie_Character_C",
        5, 180.0),
    "DA_Necromancy_Follower_WitheredRat": (
        "rjRjVvXETfWAuw5zHKdVkQ",
        "/FutureMajorVersion/Gameplay/AI/GiantRat/WitheredVariant/BP_AI_GiantRatWithered_Character.BP_AI_GiantRatWithered_Character_C",
        5, 180.0),
    "DA_Necromancy_Follower_RotswornWarrior": (
        "FG2Gc8RnYsKLkY4pT1V8oQ",
        "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MeleeSkeleton/OneHandSwordVariant/WitheredVariant/BP_AI_RotswornWarrior_Character.BP_AI_RotswornWarrior_Character_C",
        5, 180.0),
    "DA_Necromancy_Follower_RotswornMarauder": (
        "z9EPDnHWQtmmSRr9Re_Q0g",
        "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MeleeSkeleton/TwoHandSwordVariant/WitheredVariant/BP_AI_RotswornMarauder_Character.BP_AI_RotswornMarauder_Character_C",
        5, 180.0),
    "DA_Necromancy_Follower_RotswornZombie": (
        "tIWVXr3z9X2UQ09CeIiASg",
        "/FutureMajorVersion/Gameplay/AI/ZombieFaction/RotswornZombie/BP_AI_RotswornZombie_Character.BP_AI_RotswornZombie_Character_C",
        5, 180.0),
    "DA_Necromancy_Follower_SkeletonHoplite": (
        "POjMR1HtNGvLYBTHmi3PdQ",
        "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/ShieldSkeleton/BP_AI_SkeletalHoplite_Character.BP_AI_SkeletalHoplite_Character_C",
        5, 180.0),
    "DA_Necromancy_Follower_SkeletonFire": (
        "O0D8B64LSlOQcDBuBbevCw",
        "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MeleeSkeleton/OneHandSwordVariant/FireVariant/BP_AI_SkeletonMeleeFire_Character.BP_AI_SkeletonMeleeFire_Character_C",
        5, 180.0),
    "DA_Necromancy_Follower_SkeletonShock": (
        "tBunxWlb3LDqe4rr15NDow",
        "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MeleeSkeleton/OneHandSwordVariant/ShockVariant/BP_AI_SkeletonMeleeShock_Character.BP_AI_SkeletonMeleeShock_Character_C",
        5, 180.0),
    "DA_Necromancy_Follower_SkeletonShockMage": (
        "dzEe96te2BHe-i_QjHLOvw",
        "/FutureMajorVersion/Gameplay/AI/SkeletonFaction/MagicSkeleton/ShockVariant/BP_AI_SkeletonMagicShock_Character.BP_AI_SkeletonMagicShock_Character_C",
        5, 180.0),
    "DA_Necromancy_Follower_DragonWolf": (
        "HLbGpzL8KSWfdQASraFnig",
        "/FutureMajorVersion/Gameplay/AI/Wolf/DragonWolf/BP_AI_DragonWolf_Character.BP_AI_DragonWolf_Character_C",
        5, 180.0),
    "DA_Necromancy_Follower_ZombieCow": (
        "GYGlUkskvBuEmCT_ELiekQ",
        "/FutureMajorVersion/Gameplay/AI/Cow/ZombieVariant/BP_AI_CowZombie_Character.BP_AI_CowZombie_Character_C",
        5, 180.0),
    "DA_Necromancy_Follower_Raven": (
        "EDFGsF2pLBLDkg1X2W5ohw",
        "/Game/Gameplay/AI/Birds/Raven/BP_AI_Raven_Character.BP_AI_Raven_Character_C",
        5, 180.0),
    "DA_Necromancy_Follower_KalphiteWorker": (
        "VllzM63Lb7Yqk2954-Cw0Q",
        "/UmbralSands/Gameplay/AI/Kalphite_Faction/Kalphite_Worker/BP_AI_KalphiteWorker_Character.BP_AI_KalphiteWorker_Character_C",
        7, 180.0),
    "DA_Necromancy_Follower_KalphiteSoldier": (
        "cTx_FEWV77lOFcvH4J17IA",
        "/UmbralSands/Gameplay/AI/Kalphite_Faction/Kalphite_Soldier/BP_AI_KalphiteSoldier_Character.BP_AI_KalphiteSoldier_Character_C",
        7, 180.0),
    "DA_Necromancy_Follower_KalphiteGuardian": (
        "kXM2E5xNxpdgFJ72Z6AVbQ",
        "/Game/Gameplay/AI/Ensouled/KalphiteGuardian/BP_AI_KalphiteGuardian_Ensouled_Character.BP_AI_KalphiteGuardian_Ensouled_Character_C",
        7, 180.0),
    "DA_Necromancy_Follower_KotHaarHur": (
        "xn2oCp4tCIqeYI-RLGiYmQ",
        "/UmbralSands/Gameplay/AI/KotHaar/KotHaar_Hur/BP_AI_KotHaar_Hur_Character.BP_AI_KotHaar_Hur_Character_C",
        7, 180.0),
    "DA_Necromancy_Follower_KotHaarKet": (
        "-LHhCHjfORmF9rc7Ufbrrw",
        "/UmbralSands/Gameplay/AI/KotHaar/KotHaar_Ket/BP_AI_KotHaar_Ket_Character.BP_AI_KotHaar_Ket_Character_C",
        7, 180.0),
    "DA_Necromancy_Follower_KotHaarXil": (
        "3XAj2KCl6jLhMHYll03wYA",
        "/UmbralSands/Gameplay/AI/KotHaar/KotHaar_Xil/BP_AI_KotHaar_Xil_Character.BP_AI_KotHaar_Xil_Character_C",
        7, 180.0),
    "DA_Necromancy_Follower_KotHaarXilRanged": (
        "YGxU8aW8eLS6-ggXtUPAVQ",
        "/UmbralSands/Gameplay/AI/KotHaar/KotHaar_Xil_Ranged/BP_AI_KotHaar_Xil_Ranged_Character.BP_AI_KotHaar_Xil_Ranged_Character_C",
        7, 180.0),
    "DA_Necromancy_Follower_TokXil": (
        "upW5nvaU4bXRxZliAJL6pg",
        "/UmbralSands/Gameplay/AI/KotHaar/Tok_Xil/BP_AI_TokXil_Character.BP_AI_TokXil_Character_C",
        7, 180.0),
    "DA_Necromancy_Follower_Vulture": (
        "nKlJlcr5RlILxWht538IOA",
        "/UmbralSands/Gameplay/AI/Wildlife/Vulture/BP_AI_Vulture_Character.BP_AI_Vulture_Character_C",
        7, 180.0),
    "DA_Necromancy_Follower_HatchlingBlue": (
        "92cmPFg9Q7yVzjl403j9rg",
        "/Game/Gameplay/AI/Ensouled/DragonBlue/BP_AI_DragonHatchlingBlue_Ensouled_Character.BP_AI_DragonHatchlingBlue_Ensouled_Character_C",
        5, 180.0),
    "DA_Necromancy_Follower_HatchlingRed": (
        "nX-w00Cr-zAOA_jhOV7EVw",
        "/Game/Gameplay/AI/Ensouled/DragonRed/BP_AI_DragonHatchlingRed_Ensouled_Character.BP_AI_DragonHatchlingRed_Ensouled_Character_C",
        7, 180.0),
    "DA_Necromancy_Follower_HatchlingBlack": (
        "pAmThCHpHtPQ0hGpMAWAsA",
        "/Game/Gameplay/AI/Ensouled/DragonBlack/BP_AI_DragonHatchlingBlack_Ensouled_Character.BP_AI_DragonHatchlingBlack_Ensouled_Character_C",
        7, 180.0),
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
