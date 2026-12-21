-- Picks the spot the player is looking at, for Scout (M4 P19; first built for P23). Pure maths, in
-- Unreal units (cm) and degrees. Positions are { x, y, z }; game.lua does the tracing and the moving.
local M = {}

M.PULLBACK_CM = 60          -- stop this short of what was hit, so the monster isn't inside a wall
M.NEAREST_CM = 150          -- never closer to the player than this
local MIN_FLOOR_Z = 0.7     -- floor normal; about 45 degrees, Unreal's default walkable slope

function M.forward(pitch, yaw)
    local p, y = math.rad(pitch), math.rad(yaw)
    return { x = math.cos(p) * math.cos(y), y = math.cos(p) * math.sin(y), z = math.sin(p) }
end

-- hit = the point the camera looks at, or nil (sky). Returns { x, y, top, bottom }: look for ground there
-- between those heights.
function M.target(player, viewYaw, hit, rangeMetres)
    local range = rangeMetres * 100
    local a = math.rad(viewYaw)
    local dirX, dirY, distance, height = math.cos(a), math.sin(a), range, player.z
    if hit then
        local dx, dy = hit.x - player.x, hit.y - player.y
        local d = math.sqrt(dx * dx + dy * dy)
        if d > M.NEAREST_CM then dirX, dirY = dx / d, dy / d end
        if d - M.PULLBACK_CM <= range then
            distance, height = math.max(d - M.PULLBACK_CM, M.NEAREST_CM), hit.z
        end
    end
    return { x = player.x + dirX * distance, y = player.y + dirY * distance,
             top = height + 150, bottom = height - 1000 }
end

function M.walkable(normalZ) return normalZ ~= nil and normalZ >= MIN_FLOOR_Z end

return M
