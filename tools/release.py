"""Build the release: the mod with its debug commands switched off, then zipped by dw.py dist (M6, 2026-12-31).

    python tools/release.py            stage dist/release/Necromancy and build dist/Necromancy-<version>.zip
    python tools/release.py --stage    stage only (to install it for play: dw.py install Necromancy --src <that folder>)
    python tools/release.py --check v0.2.0
                                       before `gh release create`: the tag is mod.json's version, the zip matches
                                       the committed source, nothing is uncommitted, and lint and tests pass

The repo's own copy always keeps the commands (config.lua debugCommands = true), so `make install` stays a debug
build. dw.py is read-only for this project, so this wraps it instead of changing it.
"""
from __future__ import annotations

import argparse
import json
import shutil
import tempfile
import zipfile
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


def check_release(tag: str, mod_dir: Path, zip_path: Path) -> list[str]:
    """What's wrong with publishing zip_path as tag: empty when it may go. Compares the zip with a fresh staging
    of mod_dir, so a zip built from older source, or with the test commands on, fails."""
    version = json.loads((mod_dir / "mod.json").read_text(encoding="utf-8"))["version"]
    problems = [] if tag == f"v{version}" else [f"tag {tag} is not mod.json's version v{version}"]
    if not zip_path.is_file():
        return [*problems, f"{zip_path} not found: run python tools/release.py"]
    prefix = f"RuneSchema/mods/{mod_dir.name}/"
    with tempfile.TemporaryDirectory() as tmp, zipfile.ZipFile(zip_path) as z:
        staged = stage(mod_dir, Path(tmp))
        names = [n for n in z.namelist() if not n.endswith("/")]
        for name in names:
            rel = name[len(prefix):] if name.startswith(prefix) else None
            if rel is None:
                problems.append(f"{name}: outside {prefix}")
            elif not (staged / rel).is_file() or (staged / rel).read_bytes() != z.read(name):
                problems.append(f"{rel}: differs from the committed source (rebuild with python tools/release.py)")
        if prefix + CONFIG.as_posix() not in names:
            problems.append(f"{CONFIG.as_posix()}: missing from the zip")
    return problems


def publish_check(tag: str) -> int:
    version = json.loads((MOD / "mod.json").read_text(encoding="utf-8"))["version"]
    problems = check_release(tag, MOD, ROOT / "dist" / f"Necromancy-{version}.zip")
    dirty = subprocess.run(["git", "status", "--porcelain", "--untracked-files=no"], cwd=ROOT,
                           capture_output=True, text=True).stdout.rstrip()
    if dirty:
        problems.append("uncommitted changes:\n" + dirty)
    for name, cmd in (("lint", [sys.executable, "tools/lint.py"]), ("tests", [sys.executable, "-m", "pytest", "-q"])):
        if subprocess.run(cmd, cwd=ROOT, capture_output=True).returncode != 0:
            problems.append(f"{name} failed: run {' '.join(cmd[1:])}")
    for p in problems:
        print(f"[FAIL] {p}")
    if not problems:
        print(f"[OK] {tag} may be published: gh release create {tag} dist/Necromancy-{version}.zip")
    return 1 if problems else 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--stage", action="store_true", help="stage the release copy only; don't zip it")
    ap.add_argument("--check", metavar="TAG", help="check the built zip may be published as TAG (e.g. v0.2.0)")
    args = ap.parse_args()
    if args.check:
        return publish_check(args.check)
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
