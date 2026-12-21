-- Fragments, souls and their save format (SPEC 4 and 7). Pure Lua, no game calls.
-- M1: one harvest binds one soul at once (no fragment count, no vessel).
-- SPEC 5 rule 5: a soul is spent only after its monster has spawned, so releasing is reserve, then
-- commit (spawned) or cancel (failed). Reservations are never saved.
local M = {}

M.SCHEMA = 1

function M.new()
    return { souls = {}, fragments = {}, releases = {}, pending = {}, xp = 0 }
end

function M.count(state) return #state.souls end

-- Adds a fragment; binds it into a soul when a slot is free. Returns ok, reason.
function M.harvest(state, monsterId, slots)
    state.fragments[monsterId] = (state.fragments[monsterId] or 0) + 1
    if #state.souls >= slots then return false, "soul slots full" end
    table.insert(state.souls, monsterId)
    return true, nil
end

-- Returns token, monsterId; or nil, reason.
function M.reserve(state, slot)
    local id = state.souls[slot]
    if not id then return nil, "no soul in that slot" end
    if state.pending[slot] then return nil, "soul is already being released" end
    local token = { slot = slot, monsterId = id }
    state.pending[slot] = token
    return token, id
end

function M.cancel(state, token)
    if state.pending[token.slot] == token then state.pending[token.slot] = nil end
end

function M.commit(state, token)
    if state.pending[token.slot] ~= token then return false end
    table.remove(state.souls, token.slot)
    state.pending[token.slot] = nil
    -- Later slots moved down by one; keep their reservations attached to the same soul.
    local moved = {}
    for slot, t in pairs(state.pending) do
        if slot > token.slot then t.slot = slot - 1 end
        moved[t.slot] = t
    end
    state.pending = moved
    state.releases[token.monsterId] = (state.releases[token.monsterId] or 0) + 1
    return true
end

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
-- Plain lines, one fact each, so a removed monster's id is kept as text:
--   schema=1 / soul=<id> (in slot order) / fragment=<id>=<n> / release=<id>=<n> / xp=<n>
local ID = "^[%w_%-]+$"

local function sortedKeys(t)
    local keys = {}
    for k in pairs(t) do table.insert(keys, k) end
    table.sort(keys)
    return keys
end

function M.encode(state)
    local lines = { "schema=" .. M.SCHEMA }
    for _, id in ipairs(state.souls) do table.insert(lines, "soul=" .. id) end
    for _, id in ipairs(sortedKeys(state.fragments)) do table.insert(lines, ("fragment=%s=%d"):format(id, state.fragments[id])) end
    for _, id in ipairs(sortedKeys(state.releases)) do table.insert(lines, ("release=%s=%d"):format(id, state.releases[id])) end
    if state.xp > 0 then table.insert(lines, ("xp=%d"):format(state.xp)) end
    return table.concat(lines, "\n") .. "\n"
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
        elseif key == "soul" and value:match(ID) then
            table.insert(state.souls, value)
        elseif (key == "fragment" or key == "release") and value:match("^[%w_%-]+=%d+$") then
            local id, n = value:match("^(.+)=(%d+)$")
            state[key == "fragment" and "fragments" or "releases"][id] = tonumber(n)
        else
            return nil, "unreadable save line: " .. line
        end
    end
    return state, nil
end

return M
