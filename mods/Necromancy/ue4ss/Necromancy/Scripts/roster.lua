-- One row per monster. Data only. `id` is permanent: saves use it.
local rows = {
    {
        id = "goblin_warrior",
        name = "Goblin Warrior",
        class = "/Game/Gameplay/AI/GoblinFaction/MeleeGoblin/BP_AI_MeleeGoblin_Character.BP_AI_MeleeGoblin_Character_C",
        powerLevel = 2,
        role = "melee",
        enabled = true,
        -- M1: summoned through the game's follower data asset, re-pointed at this class by
        -- assets/90-probe-goblin-follower.jsonc (probe P3d).
        follower = "/UmbralSands/Gameplay/AI/Kalphite_Faction/Kalphite_Friend/DA_Kalphite_Friend.DA_Kalphite_Friend",
        -- M3: its items, cloned in assets/20-items.jsonc (path = /Game/RuneSchema/Necromancy/Items/<InternalName>).
        items = {
            ember = "/Game/RuneSchema/Necromancy/Items/necromancy_goblin_ember.necromancy_goblin_ember",
            skull = "/Game/RuneSchema/Necromancy/Items/necromancy_goblin_skull.necromancy_goblin_skull",
            soulbound = "/Game/RuneSchema/Necromancy/Items/necromancy_goblin_soulbound.necromancy_goblin_soulbound",
            recipe = "RECIPE_Necromancy_Soulbearer_Goblin",   -- key in recipes/10-soulbearer.jsonc
        },
    },
}

local M = { rows = rows }
local byId, byClass = {}, {}
for _, row in ipairs(rows) do
    byId[row.id] = row
    byClass[row.class] = row
end

function M.byId(id) return byId[id] end
function M.byClass(class) return byClass[class] end

return M
