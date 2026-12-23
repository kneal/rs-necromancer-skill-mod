"""Make the friendly-fire guard: BP_Necromancy_NoFriendlyFire (a DamageModifier Blueprint) and its instance
DA_Necromancy_NoFriendlyFire, under /Game/Mods/Necromancy/DamageModifiers.

Its ModifyDamage returns 0 when the attacker carries this same modifier, else the amount unchanged. The mod adds it
to a monster's damage-component template just while summoning one, so only our minions carry it and only their hits
on each other are stopped (docs/probes/01-minions.md, 2026-12-23). The graph is built in C++
(Source/NecromancyCook/Private/NoFriendlyFireBuilder.cpp); the classes come from the stub Dominion module.

Run headless like make_followers.py, then `python tools/dw.py cook` and `pack`.
"""
import unreal

DEST = "/Game/Mods/Necromancy/DamageModifiers"
BP = f"{DEST}/BP_Necromancy_NoFriendlyFire"
DA = f"{DEST}/DA_Necromancy_NoFriendlyFire"

for path in (DA, BP):
    if unreal.EditorAssetLibrary.does_asset_exist(path):
        unreal.EditorAssetLibrary.delete_asset(path)

bp, log = unreal.NecromancyCookLibrary.build_no_friendly_fire_modifier(BP)
for line in log.splitlines():
    unreal.log(f"[Necromancy] modifier: {line}")
if bp is None or " 0 error(s)" not in log or "MISSING" in log:
    raise RuntimeError("[Necromancy] the friendly-fire modifier did not build cleanly")
unreal.EditorAssetLibrary.save_loaded_asset(bp, only_if_is_dirty=False)

cls = unreal.load_object(None, f"{BP}.BP_Necromancy_NoFriendlyFire_C")
factory = unreal.DataAssetFactory()
factory.set_editor_property("data_asset_class", cls)
da = unreal.AssetToolsHelpers.get_asset_tools().create_asset("DA_Necromancy_NoFriendlyFire", DEST, cls, factory)
if da is None:
    raise RuntimeError(f"[Necromancy] could not create {DA}")
unreal.EditorAssetLibrary.save_loaded_asset(da, only_if_is_dirty=False)
unreal.log(f"[Necromancy] modifier: made {BP} and {DA} ({da.get_class().get_name()})")
