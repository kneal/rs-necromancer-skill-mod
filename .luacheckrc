-- luacheck settings for the mod's Lua (M6, 2026-12-31). Run through `python tools/lint.py`.
std = "lua54"
codes = true
-- Globals that UE4SS and RuneSchema give the scripts. Each is used in game.lua or host.lua and works in play
-- (UE4SS's Lua API; RuneSchema's RSSaves and RuneSchemaUE4SS, from its source). Only game.lua should touch the
-- Unreal ones; host.lua owns the hook and timer ones.
read_globals = {
    "StaticFindObject", "StaticConstructObject", "FindAllOf", "FindFirstOf", "LoadAsset",
    "FName", "FText", "EFindName",
    "RegisterHook", "LoopInGameThreadWithDelay", "CancelDelayedAction",
    "RuneSchemaUE4SS", "RSSavesReadV1", "RSSavesWriteV1",
}
-- 120 is the aim for new lines; 160 for now because 383 older lines run 121 to 160 (2026-12-31). Lower it as they
-- get rewrapped.
max_code_line_length = 160
max_string_line_length = false
max_comment_line_length = 160
-- `self` is part of UE4SS's callback signatures even when unused.
ignore = { "212/self" }
