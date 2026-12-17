# M3 probes: the item loop

Game: Steam build 27443598 (usmap `...+++dominion+hotfix-30afe5ff`), UE4SS 4.0.0, RuneSchema 1.0.2.
Single player, throwaway character. Results confirmed by Neal unless marked otherwise.

## P8: items exist (2026-12-17)
- `items` gave the Wraith Ember x4, Goblin Skull x1 and Soulbearer Goblin Skull x1. RuneSchema: assets
  loaded=5, created=5, errors=0. Neal: "All of them were given".
- Still to confirm: icons and names in the bag, stacking.
- Dropping a Wraith Ember: it vanished much faster than most dropped items. Not investigated
  (probably the donor's despawn time).

## P11: using a Soulbearer skull summons its monster (2026-12-17, open)
The skull is consumed on use (Neal: "It did disappear once used"). Detecting the use, as a solo host:

| Attempt | Hook | Result |
|---|---|---|
| 1 | `InventoryComponent:RemoveItemByData` (RuneSchema RegistryBridge observes it) | never fired on use |
| 2 | `OnConsumeSuccess`, found on `ConsumableItemInterface` | **crashed the game on use**. Never hook an interface function |
| 3 | `InventoryController:Server_UseItemFromInventory` (RuneSchema GameplayEventFeed) | registered, never fired: a solo host uses items without the server RPC |
| 4 | `LocalPlayerInventoryAudioManager:HandleOnItemUse` (exe strings, Dominion Audio/Inventory) | **fires on use** with one argument, a `DelayedItemAction` struct |

`DelayedItemAction` fields (usmap): SourceInventory, TargetInventory (weak objects), SourceSlotIndex,
TargetSlotIndex, ActionType (EItemActionType), Delay.

Run 2 (commit f9778a3) read the slot when HandleOnItemUse fired. It works for other items:
`ITEM_Consumable_GoblinPack x3`, then `x2`; `ITEM_Resources_AnimalBone x3` (bury bones). But for the
single Soulbearer skull the slot was already **empty**: the last of a stack is gone by then. Next:
also hook `HandleOnStartItemUseDelay` on the same manager (fires as the animation starts), remember
the slot there, and summon on HandleOnItemUse.
This hook belongs to the local player, so it can't see other players' uses: multiplayer (M7) needs
another route, probably RuneSchema's consumable bridge.

### Use animation
- Run 1, `DT_Consumable_Montages:Necromancy_Summon` pointing at the Firesprite spell cast: only the
  hand glow showed and the arm stayed still.
- Run 2, the Wardstone touch (`AM_PlayerM_Interact_Wardstone` / `_Crouch`): the arm raises and the hands
  crush the item. Neal: "all the animations to raise the hand and item were perfect".
- Neal: potions and better food show a buff icon with a countdown near the toolbar. Worth copying
  later, e.g. for a summon's remaining time.
- Neal's idea: show the skull, not the crystal, being crushed. Needs a cloned montage with our prop. Later.
