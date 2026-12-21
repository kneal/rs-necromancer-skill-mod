"""host.lua: keeps hooks and timers alive while the rest of the mod is reloaded in the running game (P32)."""
from pathlib import Path

import pytest

lupa = pytest.importorskip("lupa.lua54")

SCRIPTS = Path(__file__).resolve().parents[1] / "mods" / "Necromancy" / "ue4ss" / "Necromancy" / "Scripts"

# Stand-ins for UE4SS: registered hooks and timers are kept so a test can fire them.
FAKES = r"""
HOOKS, LOOPS, CANCELLED, SEEN = {}, {}, {}, {}
function RegisterHook(path, fn)
    if path == "/bad" then error("no such function") end
    HOOKS[path] = HOOKS[path] or {}
    table.insert(HOOKS[path], fn)
end
function LoopInGameThreadWithDelay(ms, fn) table.insert(LOOPS, fn) return #LOOPS end
function CancelDelayedAction(h) CANCELLED[h] = true return true end
function fire(path, ...) for _, f in ipairs(HOOKS[path] or {}) do f(...) end end
function pump() for h = 1, #LOOPS do if not CANCELLED[h] then LOOPS[h]() end end end
function see(what) table.insert(SEEN, what) end
function seen() local s = table.concat(SEEN, ","); SEEN = {}; return s end
function clearSeen() SEEN = {} end
"""

APP = r"""
local host, helper = require("host"), require("rules")
host.hook("/cast", function(x) see("{v}-hook-" .. tostring(x) .. helper.v) end)
host.loop(250, function() see("{v}-tick") end)
return {{ busy = function() return BUSY end, stop = function() see("{v}-stop") end }}
"""


@pytest.fixture
def world(tmp_path):
    rt = lupa.LuaRuntime(unpack_returned_tuples=True)
    (tmp_path / "host.lua").write_text((SCRIPTS / "host.lua").read_text(encoding="utf-8"), encoding="utf-8")
    rt.execute(f'package.path = [[{tmp_path.as_posix()}/?.lua]]')
    rt.execute(FAKES)

    def write(version, app=None):
        (tmp_path / "app.lua").write_text(app or APP.format(v=version), encoding="utf-8")
        (tmp_path / "rules.lua").write_text(f"return {{ v = '{version}' }}", encoding="utf-8")

    write("a")
    rt.execute('require("host").start()')
    return rt, write


def reload(rt):
    return rt.eval('(function() local ok, why = require("host").reload() return tostring(ok), tostring(why) end)()')


def test_hooks_and_timers_reach_the_app(world):
    rt, _ = world
    rt.execute('fire("/cast", 7) pump()')
    assert rt.eval("seen()") == "a-hook-7a,a-tick"


def test_reload_swaps_every_module_and_registers_no_second_hook(world):
    rt, write = world
    write("b")
    assert reload(rt)[0] == "true"
    assert rt.eval("seen()") == "a-stop"
    rt.execute('fire("/cast", 1) pump() pump()')
    assert rt.eval("seen()") == "b-hook-1b,b-tick,b-tick"      # one hook, one timer, both new
    assert rt.eval('#HOOKS["/cast"]') == 1
    assert rt.eval("CANCELLED[1]") is True                     # the old timer is gone, not just quiet


def test_broken_new_code_keeps_the_old_code_running(world):
    rt, write = world
    for broken in ("return {", "local host = require('host') host.loop(1, function() see('half') end) error('boom')"):
        write("b", broken)
        ok, why = reload(rt)
        assert ok == "nil" and why != "nil"
        rt.execute('fire("/cast", 2) pump()')
        assert rt.eval("seen()") == "a-hook-2a,a-tick"
    write("c")
    assert reload(rt)[0] == "true"


def test_reload_waits_while_the_app_is_busy(world):
    rt, write = world
    write("b")
    rt.execute('BUSY = "a summon is running"')
    assert reload(rt) == ("nil", "a summon is running")
    rt.execute("pump()")
    assert rt.eval("seen()") == "a-tick"


def test_a_failed_stop_does_not_block_the_new_code(world):
    rt, write = world
    write("b", APP.format(v="b").replace('see("b-stop")', 'error("stop broke")'))
    assert reload(rt)[0] == "true"
    write("c")
    ok, why = reload(rt)
    assert ok == "true" and "stop broke" in why
    rt.execute("clearSeen() pump()")
    assert rt.eval("seen()") == "c-tick"


def test_a_timer_stops_when_it_returns_true(world):
    rt, _ = world
    rt.execute('N = 0 require("host").loop(10, function() N = N + 1 return N == 2 end) pump() pump() pump()')
    assert rt.eval("N") == 2


def test_hook_reports_a_missing_function(world):
    rt, _ = world
    ok, err = rt.eval('(function() return require("host").hook("/bad", function() end) end)()')
    assert ok is False and "no such function" in err


def test_every_script_is_reloadable_except_the_two_that_stay():
    rt = lupa.LuaRuntime(unpack_returned_tuples=True)
    rt.execute(f'package.path = [[{SCRIPTS.as_posix()}/?.lua]]')
    listed = set(rt.eval('(function() return (require("host")) end)()').MODULES.values())
    assert listed == {p.stem for p in SCRIPTS.glob("*.lua")} - {"main", "host"}
