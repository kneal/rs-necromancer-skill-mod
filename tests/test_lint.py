"""tools/lint.py: lint and complexity are part of the test run (M6, Neal 2026-12-31)."""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import lint  # noqa: E402


def test_the_whole_codebase_passes_lint():
    for name, check in (("luacheck", lint.luacheck), ("ruff", lint.ruff), ("complexity", lint.complexity)):
        ok, out = check()
        assert ok, f"{name}:\n{out}"


def test_a_complex_function_needs_a_reason_just_above_it(tmp_path):
    f = tmp_path / "x.lua"
    f.write_text("local a = 1\n-- complexity: it routes every command; covered by selftest summon\n\n"
                 "function M.big()\nend\n", encoding="utf-8")
    assert lint.documented(f, 4)
    f.write_text("-- complexity: too far above\n\n\n\nfunction M.big()\nend\n", encoding="utf-8")
    assert not lint.documented(f, 5)
