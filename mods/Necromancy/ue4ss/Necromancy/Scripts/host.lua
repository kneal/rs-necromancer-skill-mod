-- Keeps the hooks and timers while the rest of the mod is swapped in the running game (P32, the reload command).
-- Never reloaded itself: a change here or in main.lua needs a restart.
-- UE4SS's own RestartMod can't be used: RuneSchema runs us inside its Lua state, so it would restart RuneSchema.
local M = {}

-- Everything a reload replaces: every script except main and host.
M.MODULES = { "aim", "app", "config", "corpses", "game", "messages", "minions", "roster", "rules", "souls" }

local hooked = {}        -- function path -> true. Each is registered with UE4SS once and never removed.
local current = nil      -- the running copy: { app, hooks = path -> fn }
local starting = nil     -- the copy being loaded, before it takes over

-- Like RegisterHook. Returns true, or false plus the error.
function M.hook(path, fn)
    if not hooked[path] then
        local ok, err = pcall(RegisterHook, path, function(...)
            local f = current and current.hooks[path]
            if f then return f(...) end
        end)
        if not ok then return false, err end
        hooked[path] = true
    end
    (starting or current).hooks[path] = fn
    return true
end

-- Runs fn on the game thread every ms, until it returns true or a reload replaces the copy that asked.
function M.loop(ms, fn)
    local owner = starting or current
    local handle
    handle = LoopInGameThreadWithDelay(ms, function()
        if owner ~= current or fn() == true then CancelDelayedAction(handle) end
    end)
end

local function load()
    starting = { hooks = {} }
    local ok, app = pcall(require, "app")
    local copy = starting
    starting = nil
    if not ok then return nil, app end
    copy.app = app
    return copy
end

function M.start()
    local copy, err = load()
    if not copy then error(err, 0) end
    current = copy
end

-- Returns true (plus a warning if the old copy did not stop cleanly), or nil plus why nothing changed.
function M.reload()
    local why = current.app.busy()
    if why then return nil, why end
    local kept = {}
    for _, name in ipairs(M.MODULES) do kept[name], package.loaded[name] = package.loaded[name], nil end
    local copy, err = load()
    if not copy then
        for _, name in ipairs(M.MODULES) do package.loaded[name] = kept[name] end
        return nil, err
    end
    local stopped, problem = pcall(current.app.stop)
    current = copy
    return true, not stopped and problem or nil
end

return M
