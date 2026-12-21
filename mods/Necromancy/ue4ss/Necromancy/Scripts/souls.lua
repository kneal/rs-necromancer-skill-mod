-- What the mod saves for itself, per character: the highest Necromancy XP seen. Pure Lua, no game calls.
-- Skulls are ordinary items, so the game saves those.
local M = {}

M.SCHEMA = 1

function M.new() return { xp = 0 } end

-- ------------------------------------------------------------------ kept XP (P25)
-- Removing the mod and installing it again wipes the skill's XP, but not this section (P14). So the
-- highest XP seen is kept here, and what the skill is missing is given back.

-- Returns true if it is a new highest.
function M.rememberXP(state, xp)
    if xp <= state.xp then return false end
    state.xp = math.floor(xp)
    return true
end

function M.lostXP(state, xp) return math.max(0, state.xp - xp) end

-- ------------------------------------------------------------------ save format
-- Plain lines: schema=1 / xp=<n>. Until 2026-12-20 it also held the M1 stand-in souls. Those lines are
-- still read, so an old save loads, and are gone after the next save.
local OLD = { soul = true, fragment = true, release = true }

function M.encode(state)
    return "schema=" .. M.SCHEMA .. "\n" .. (state.xp > 0 and ("xp=%d\n"):format(state.xp) or "")
end

-- Returns state, nil; or nil, reason. Empty text is a fresh state.
function M.decode(text)
    local state = M.new()
    for line in (text or ""):gmatch("[^\n]+") do
        local key, value = line:match("^(%a+)=(.+)$")
        if key == "schema" then
            local n = tonumber(value)
            if not n then return nil, "unreadable save line: " .. line end
            if n > M.SCHEMA then return nil, "incompatible schema " .. value end
        elseif key == "xp" and value:match("^%d+$") then
            state.xp = math.tointeger(tonumber(value))
        elseif not OLD[key] then
            return nil, "unreadable save line: " .. line
        end
    end
    return state, nil
end

return M
