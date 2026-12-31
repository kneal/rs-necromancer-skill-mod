"""Lint the mod's code: luacheck (Lua), ruff (Python) and lizard (complexity), at the same time (M6, 2026-12-31).

    python tools/lint.py          all three; exit 1 on any finding

Settings: .luacheckrc and ruff.toml in the repo root. Complexity: a function whose cyclomatic complexity is over
CCN_LIMIT fails, unless one of the 3 lines above its definition holds a comment with "complexity:" that says why
it is that way and what the risk is (Neal 2026-12-31: "if gaps exist we document the risk with inline comments").

Needs luacheck 1.2+ on PATH (the official luacheck.exe from github.com/lunarmodules/luacheck releases), and
`pip install ruff lizard`. requirements.txt is read-only for this project, so they are listed here.
"""
from __future__ import annotations

import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = ROOT / "mods" / "Necromancy" / "ue4ss" / "Necromancy" / "Scripts"
PYTHON = ["tools", "tests", "unreal/Scripts", "art"]
CCN_LIMIT = 15
READ_ONLY = {Path("tools/dw.py"), Path("tests/test_dw.py")}   # copied from ../dungeon-crawler-carl


def run(cmd: list[str]) -> tuple[int, str]:
    p = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace")
    return p.returncode, (p.stdout + p.stderr).strip()


def luacheck() -> tuple[bool, str]:
    exe = shutil.which("luacheck")
    if not exe:
        return False, "luacheck not found on PATH (see tools/lint.py)"
    code, out = run([exe, "--formatter", "plain", "--no-color", *sorted(str(p) for p in SCRIPTS.glob("*.lua"))])
    return code == 0, out or "no findings"


def ruff() -> tuple[bool, str]:
    code, out = run([sys.executable, "-m", "ruff", "check", "--no-cache", *PYTHON])
    return code == 0, out


def documented(path: Path, line: int) -> bool:
    lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
    return any("complexity:" in lines[i] for i in range(max(0, line - 4), line - 1))


def complexity() -> tuple[bool, str]:
    try:
        import lizard
    except ImportError:
        return False, "lizard not installed (pip install lizard)"
    files = sorted(SCRIPTS.glob("*.lua"))
    for d in PYTHON:
        files += [p for p in (ROOT / d).rglob("*.py") if p.relative_to(ROOT) not in READ_ONLY]
    bad, excused = [], 0
    for path in files:
        for fn in lizard.analyze_file(str(path)).function_list:
            if fn.cyclomatic_complexity <= CCN_LIMIT:
                continue
            if documented(path, fn.start_line):
                excused += 1
            else:
                bad.append(f"{path.relative_to(ROOT)}:{fn.start_line}: {fn.name} has complexity "
                           f"{fn.cyclomatic_complexity} (limit {CCN_LIMIT}); simplify it, or add a "
                           f"'complexity:' comment above it saying why and what the risk is")
    summary = f"{len(files)} files; {excused} complex functions with a documented reason"
    return not bad, "\n".join(bad + [summary])


def main() -> int:
    checks = {"luacheck": luacheck, "ruff": ruff, "complexity": complexity}
    with ThreadPoolExecutor(len(checks)) as pool:
        results = {name: pool.submit(f) for name, f in checks.items()}
    failed = 0
    for name, fut in results.items():
        ok, out = fut.result()
        failed += not ok
        print(f"[{'OK' if ok else 'FAIL'}] {name}")
        if out and not ok or name == "complexity":
            print("  " + out.replace("\n", "\n  "))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
