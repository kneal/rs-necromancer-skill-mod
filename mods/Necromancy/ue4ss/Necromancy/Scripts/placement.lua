-- Where a summoned monster lands, relative to the player (M3 P12). Pure maths; Unreal axes and yaw
-- (degrees): forward = (cos, sin), right = (-sin, cos). player = { x, y, z, yaw }, positions { x, y, z }.
local M = {}

function M.offset(player, pos)
    local a = math.rad(player.yaw)
    local dx, dy = pos.x - player.x, pos.y - player.y
    return { forward = dx * math.cos(a) + dy * math.sin(a), right = dy * math.cos(a) - dx * math.sin(a),
             up = pos.z - player.z }
end

function M.spot(player, offset)
    local a = math.rad(player.yaw)
    return { x = player.x + offset.forward * math.cos(a) - offset.right * math.sin(a),
             y = player.y + offset.forward * math.sin(a) + offset.right * math.cos(a),
             z = player.z + offset.up }
end

return M
