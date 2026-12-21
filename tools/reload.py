"""Copy changed Lua scripts into the running game, then tell the mod to reload them (P32).

Usage: python tools/reload.py [MOD]. Only Lua changes; anything else needs the game closed and `dw.py install`.
"""
from __future__ import annotations

import os
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import dw  # noqa: E402

# Scripts a reload can't replace: they hold the hooks and timers (host.lua explains why).
RESTART_ONLY = {"main.lua", "host.lua"}


def installed_files(root: Path) -> dict[str, bytes]:
    """Every file install would copy, by relative path. command.txt is left out: it is written during play."""
    out = {}
    for path in root.rglob("*"):
        rel = path.relative_to(root)
        if path.is_file() and path.name != "command.txt" and not dw._ignore_dev_files("", list(rel.parts)):
            out[rel.as_posix()] = path.read_bytes()
    return out


def reload(mod: str, cfg: dw.Config) -> None:
    src, dest = dw.MODS_DIR / mod, dw.installed_mod_dir(cfg, mod)
    if not src.is_dir() or not dest.is_dir():
        raise dw.DwError(f"{mod} must exist under mods/ and be installed first")
    if not dw.game_running():
        raise dw.DwError("the game isn't running; use dw.py install instead")
    package = Path("ue4ss") / mod
    scripts = (package / "Scripts").as_posix() + "/"
    ours, theirs = installed_files(src), installed_files(dest)
    changed = sorted(f for f in ours.keys() | theirs.keys() if ours.get(f) != theirs.get(f))
    restart = [f for f in changed if f not in ours or not (f.startswith(scripts) and f.endswith(".lua"))
               or Path(f).name in RESTART_ONLY]
    if restart:
        raise dw.DwError("these changes need the game closed and an install: " + ", ".join(restart))
    dw._validate_or_block(src, False)
    for rel in changed:
        tmp = dest / (rel + ".dw-tmp")
        tmp.write_bytes(ours[rel])
        os.replace(tmp, dest / rel)
    (dest / package / "command.txt").write_text(f"{time.time_ns() // 1_000_000} reload", encoding="ascii")
    dw.say("OK", f"sent reload; changed: {', '.join(changed) or 'nothing'}. Look for 'reload: done' in UE4SS.log")


def main(argv: list[str]) -> int:
    try:
        reload(argv[0] if argv else "Necromancy", dw.load_config())
    except dw.DwError as e:
        dw.say("ERROR", str(e))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
