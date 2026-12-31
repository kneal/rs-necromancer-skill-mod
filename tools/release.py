"""Build the release: the mod with its debug commands switched off, then zipped by dw.py dist (M6, 2026-12-31).

    python tools/release.py            stage dist/release/Necromancy and build dist/Necromancy-<version>.zip
    python tools/release.py --stage    stage only (to install it for play: dw.py install Necromancy --src <that folder>)

The repo's own copy always keeps the commands (config.lua debugCommands = true), so `make install` stays a debug
build. dw.py is read-only for this project, so this wraps it instead of changing it.
"""
from __future__ import annotations

import argparse
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MOD = ROOT / "mods" / "Necromancy"
CONFIG = Path("ue4ss") / "Necromancy" / "Scripts" / "config.lua"
DEBUG_ON, DEBUG_OFF = "    debugCommands = true,", "    debugCommands = false,"


class ReleaseError(Exception):
    pass


def stage(mod_dir: Path, out_dir: Path) -> Path:
    """Copy mod_dir to out_dir/<name> with the debug commands off. Returns the copy."""
    dest = out_dir / mod_dir.name
    if dest.exists():
        shutil.rmtree(dest)
    shutil.copytree(mod_dir, dest, ignore=shutil.ignore_patterns("command.txt"))
    path = dest / CONFIG
    text = path.read_bytes().decode("utf-8") if path.is_file() else ""   # keeps its line endings
    lines = text.splitlines(keepends=True)
    hits = [i for i, line in enumerate(lines) if line.rstrip("\r\n") == DEBUG_ON]
    if len(hits) != 1:
        raise ReleaseError(f"{CONFIG}: expected the line {DEBUG_ON.strip()!r} exactly once, found {len(hits)}")
    i = hits[0]
    lines[i] = DEBUG_OFF + lines[i][len(DEBUG_ON):]
    path.write_text("".join(lines), encoding="utf-8", newline="")
    return dest


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--stage", action="store_true", help="stage the release copy only; don't zip it")
    args = ap.parse_args()
    try:
        staged = stage(MOD, ROOT / "dist" / "release")
    except ReleaseError as e:
        print(f"[FAIL] {e}")
        return 1
    print(f"[OK] staged {staged} (debug commands off)")
    if args.stage:
        return 0
    return subprocess.call([sys.executable, str(ROOT / "tools" / "dw.py"), "dist", "Necromancy", "--src", str(staged)])


if __name__ == "__main__":
    sys.exit(main())
