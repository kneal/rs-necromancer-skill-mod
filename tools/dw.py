#!/usr/bin/env python3
"""dw.py - RuneScape: Dragonwilds mod-development CLI (RuneSchema / UE4SS).

Single entry point behind the Makefile. Pure standard library except for
`jsonschema` (schema validation). Run `python tools/dw.py --help`.

Source of truth for every format rule here is the gh0sted5456-us/RuneSchema
documentation (MOD-PACKAGING.md, PAK-CONTENT-GUIDE.md, users/manage-mods.md,
modders/item-clones.md, QUEST-SCROLLS.md, ...).
"""
from __future__ import annotations

import argparse
import base64
import configparser
import datetime as _dt
import json
import os
import re
import secrets
import shlex
import shutil
import subprocess
import sys
import time
import urllib.request
import zipfile
from dataclasses import dataclass, field
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
MODS_DIR = REPO_ROOT / "mods"
SCHEMA_DIR = REPO_ROOT / ".cache" / "schemas"
BACKUP_DIR = REPO_ROOT / ".backups"
DIST_DIR = REPO_ROOT / "dist"

STEAM_APP_ID = "1374490"
GAME_PROCESS_MARKER = "rsdragonwilds"
SCHEMA_BASE_URL = "https://raw.githubusercontent.com/gh0sted5456-us/RuneSchema/main/docs/schemas/"
SCHEMA_SITE_URL = "https://gh0sted5456-us.github.io/RuneSchema/schemas/"

# The schemas published in docs/schemas/ (SCHEMAS.md).
SCHEMA_FILES = [
    "asset-patch-v2", "assets", "blueprints", "buildings",
    "character-customization-v1", "cooked-registry", "courses", "dialogue",
    "effects", "enums", "equipment", "events", "journal", "lore",
    "nameplates", "niagara", "npc", "players", "quests", "raw",
    "recipe-discovery", "recipes", "registry", "registry-patch-v1",
    "skills", "spawns", "strings", "vendors",
    "mounts", "regions", "spells",   # added in RuneSchema 1.0
]

# Loader folders with a JSON/JSONC loader (docs/reference/loaders/*.md + skills).
DATA_LOADER_FOLDERS = {
    "assets", "blueprints", "buildings", "courses", "dialogue", "effects",
    "enums", "equipment", "events", "journal", "lore", "nameplates", "niagara",
    "npc", "players", "quests", "raw", "recipes", "registry", "skills",
    "spawns", "strings", "vendors",
    "mounts", "regions", "spells",   # added in RuneSchema 1.0
}
# Container / companion folders (not schema-validated).
# retoc mounts every container at ../../../, so the input must be the cooked platform folder
# (holding RSDragonwilds/Content/...) and --filter keeps only this mod's content root.
DEFAULT_RETOC_ARGS = "to-zen --version {ue_version} --filter RSDragonwilds/Content/Mods/{mod}/ {input} {output}"

CONTAINER_FOLDERS = {"paks", "logicmods", "ue4ss", "cache"}
EXTRA_ALLOWED_FOLDERS = {"art"}  # banner art only
ALLOWED_ROOT_FOLDERS = DATA_LOADER_FOLDERS | CONTAINER_FOLDERS | EXTRA_ALLOWED_FOLDERS
ALLOWED_ROOT_FILES = {"mod.json", "id.txt"}

# Files that are never packaged/installed (dev-only).
DEV_ONLY_SUFFIXES = (".md", ".blend", ".blend1", ".blend2")

# Never ship these inside a mod (MOD-PACKAGING.md "Do not ship ...").
FORBIDDEN_NAMES = {"runeschema.txt", "settings.ini", "settings.jsonc", "plugins.txt",
                   "main.dll", "mods.txt", "helpy.exe", "ue4ss.dll", "ue4ss-settings.ini"}
FORBIDDEN_SUFFIXES = (".sav", ".dll", ".exe", ".usmap")

SAMPLE_IDS = {
    "AAECAwQFBgcICQoLDA0ODw",
    "AAAAAAAAAAAAAAAAAAAAAA",
    "h6qYUGm3Qkq7jEC8WHt1xA",
    "m8WyO5c2SsKnv3JX7Dq2AQ",
}
ID_RE = re.compile(r"^[A-Za-z0-9_-]{22}$")
MOD_ID_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9 _-]*$")
WINDOWS_DEVICE_NAMES = {"CON", "PRN", "AUX", "NUL",
                        *(f"COM{i}" for i in range(1, 10)),
                        *(f"LPT{i}" for i in range(1, 10))}
BANNER_SUFFIXES = {".png", ".jpg", ".jpeg", ".webp"}
BANNER_MAX_BYTES = 20 * 1024 * 1024
PLACEHOLDER_RE = re.compile(r"\b(?:REPLACE_|TODO_)[A-Za-z0-9_]*")
CONTAINER_EXTS = {".pak", ".utoc", ".ucas", ".sig"}


# --------------------------------------------------------------------------- output

def _supports_color() -> bool:
    return sys.stdout.isatty() and os.environ.get("NO_COLOR") is None


def say(level: str, msg: str) -> None:
    colors = {"OK": "32", "WARN": "33", "FAIL": "31", "ERROR": "31", "INFO": "36"}
    tag = f"[{level}]"
    if _supports_color() and level in colors:
        tag = f"\033[{colors[level]}m{tag}\033[0m"
    print(f"{tag} {msg}")


class DwError(Exception):
    """A user-facing failure; message is printed and the CLI exits non-zero."""


# --------------------------------------------------------------------------- JSONC

def strip_jsonc(text: str) -> tuple[str, bool]:
    """Remove // and /* */ comments and trailing commas outside of strings.

    Returns (json_text, had_trailing_commas). Newlines inside comments are kept
    so json error line numbers still match the source file.
    """
    out: list[str] = []
    i, n = 0, len(text)
    in_str = False
    while i < n:
        c = text[i]
        if in_str:
            out.append(c)
            if c == "\\" and i + 1 < n:
                out.append(text[i + 1])
                i += 2
                continue
            if c == '"':
                in_str = False
            i += 1
            continue
        if c == '"':
            in_str = True
            out.append(c)
            i += 1
        elif text.startswith("//", i):
            j = text.find("\n", i)
            i = n if j == -1 else j
        elif text.startswith("/*", i):
            j = text.find("*/", i + 2)
            if j == -1:
                raise ValueError("unterminated /* comment")
            out.append("\n" * text.count("\n", i, j))
            i = j + 2
        else:
            out.append(c)
            i += 1
    no_comments = "".join(out)

    # Second pass: drop a comma whose next significant char is } or ].
    res: list[str] = []
    had_trailing = False
    in_str = False
    i, n = 0, len(no_comments)
    while i < n:
        c = no_comments[i]
        if in_str:
            res.append(c)
            if c == "\\" and i + 1 < n:
                res.append(no_comments[i + 1])
                i += 2
                continue
            if c == '"':
                in_str = False
            i += 1
            continue
        if c == '"':
            in_str = True
        elif c == ",":
            j = i + 1
            while j < n and no_comments[j] in " \t\r\n":
                j += 1
            if j < n and no_comments[j] in "}]":
                had_trailing = True
                i += 1
                continue
        res.append(c)
        i += 1
    return "".join(res), had_trailing


class DuplicateKeyError(ValueError):
    pass


def _no_dup_pairs(pairs):
    obj = {}
    for k, v in pairs:
        if k in obj:
            raise DuplicateKeyError(f"duplicate key {k!r}")
        obj[k] = v
    return obj


def load_jsonc(path: Path) -> tuple[object, bool]:
    """Parse a JSON/JSONC file. Returns (data, had_trailing_commas)."""
    raw = path.read_text(encoding="utf-8-sig")
    text, trailing = strip_jsonc(raw)
    return json.loads(text, object_pairs_hook=_no_dup_pairs), trailing


# --------------------------------------------------------------------------- IDs

def new_persistence_id() -> str:
    return base64.urlsafe_b64encode(secrets.token_bytes(16)).decode("ascii").rstrip("=")


def id_problem(value: object) -> str | None:
    """Return why `value` is not a canonical PersistenceID, or None if it is."""
    if not isinstance(value, str):
        return "PersistenceID must be a string"
    if not ID_RE.match(value):
        return f"PersistenceID {value!r} must be 22 URL-safe base64 chars (A-Z a-z 0-9 - _)"
    raw = base64.urlsafe_b64decode(value + "==")
    if base64.urlsafe_b64encode(raw).decode().rstrip("=") != value:
        return f"PersistenceID {value!r} is not canonical (last char has non-zero padding bits)"
    if value in SAMPLE_IDS:
        return f"PersistenceID {value!r} is a sample ID copied from the RuneSchema docs; run `make new-id`"
    return None


# --------------------------------------------------------------------------- runeschema.txt

_ENTRY_RE = re.compile(r"^\s*([^:#;]+?)\s*:\s*([01])\s*$")


def parse_enable_line(line: str) -> tuple[str, int] | None:
    m = _ENTRY_RE.match(line)
    if not m:
        return None
    return m.group(1), int(m.group(2))


def set_mod_enabled(text: str, mod_id: str, enabled: bool) -> str:
    """Return runeschema.txt content with `mod_id : 1|0`.

    Keeps the existing position (load order) of the first matching line,
    removes duplicate lines for the same mod (case-insensitive), keeps every
    other line untouched, and appends new mods at the end.
    """
    newline = "\r\n" if "\r\n" in text else "\n"
    lines = text.splitlines()
    target = mod_id.casefold()
    entry = f"{mod_id} : {1 if enabled else 0}"
    out: list[str] = []
    placed = False
    for line in lines:
        parsed = parse_enable_line(line)
        if parsed and parsed[0].casefold() == target:
            if not placed:
                out.append(entry)
                placed = True
            continue  # drop duplicates
        out.append(line)
    if not placed:
        while out and not out[-1].strip():
            out.pop()
        out.append(entry)
    return newline.join(out) + newline


def effective_enabled(text: str, mod_id: str) -> bool | None:
    """RuneSchema semantics: a disabled duplicate wins. None = not listed."""
    states = [v for n, v in filter(None, map(parse_enable_line, text.splitlines()))
              if n.casefold() == mod_id.casefold()]
    if not states:
        return None
    return all(states)


# --------------------------------------------------------------------------- config

@dataclass
class Config:
    path: Path | None
    values: dict[str, str] = field(default_factory=dict)

    def get(self, key: str, default: str = "") -> str:
        return (self.values.get(key) or default).strip()

    def path_value(self, key: str) -> Path | None:
        v = self.get(key)
        if not v:
            return None
        p = Path(os.path.expandvars(os.path.expanduser(v)))
        return p if p.is_absolute() else (REPO_ROOT / p)

    def save_dirs(self) -> list[Path]:
        """save_dir may list several folders separated by ';'."""
        out = []
        for part in self.get("save_dir").split(";"):
            part = part.strip()
            if part:
                p = Path(os.path.expandvars(os.path.expanduser(part)))
                out.append(p if p.is_absolute() else REPO_ROOT / p)
        return out

    # Derived game paths ---------------------------------------------------
    @property
    def game_dir(self) -> Path:
        p = self.path_value("game_dir")
        if not p:
            raise DwError("game_dir is not set in config.ini (copy config.example.ini to config.ini)")
        return p

    @property
    def win64(self) -> Path:
        return self.game_dir / "RSDragonwilds" / "Binaries" / "Win64"

    @property
    def ue4ss_mods(self) -> Path:
        return self.win64 / "ue4ss" / "Mods"

    @property
    def runeschema_root(self) -> Path:
        return self.ue4ss_mods / "RuneSchema"

    @property
    def rs_mods(self) -> Path:
        return self.runeschema_root / "mods"

    @property
    def enable_list(self) -> Path:
        return self.rs_mods / "runeschema.txt"

    @property
    def ue4ss_log(self) -> Path:
        return self.win64 / "ue4ss" / "UE4SS.log"


def load_config(path: str | None = None) -> Config:
    cfg_path = Path(path or os.environ.get("DW_CONFIG") or (REPO_ROOT / "config.ini"))
    cfg = Config(path=cfg_path if cfg_path.exists() else None)
    if cfg.path:
        cp = configparser.ConfigParser(interpolation=None)
        cp.read(cfg_path, encoding="utf-8")
        for section in cp.sections():
            cfg.values.update({k: v for k, v in cp.items(section)})
    return cfg


# --------------------------------------------------------------------------- validation

@dataclass
class Report:
    errors: list[str] = field(default_factory=list)
    warnings: list[str] = field(default_factory=list)

    def error(self, where: str, msg: str) -> None:
        self.errors.append(f"{where}: {msg}")

    def warn(self, where: str, msg: str) -> None:
        self.warnings.append(f"{where}: {msg}")

    def extend(self, other: "Report") -> None:
        self.errors += other.errors
        self.warnings += other.warnings


def mod_id_problem(mod_id: object) -> str | None:
    if not isinstance(mod_id, str) or not mod_id:
        return "id must be a non-empty string"
    if mod_id != mod_id.rstrip(" ."):
        return f"id {mod_id!r} must not end with a space or dot"
    if not MOD_ID_RE.match(mod_id):
        return (f"id {mod_id!r} may only use letters, numbers, spaces, '_' and '-', "
                "and must start with a letter or number")
    if mod_id.split(".")[0].strip().upper() in WINDOWS_DEVICE_NAMES:
        return f"id {mod_id!r} is a reserved Windows device name"
    return None


def check_manifest(mod_dir: Path, report: Report) -> dict | None:
    where = f"{mod_dir.name}/mod.json"
    mpath = mod_dir / "mod.json"
    if not mpath.is_file():
        report.error(mod_dir.name, "missing mod.json manifest")
        return None
    try:
        data, _ = load_jsonc(mpath)
    except (ValueError, UnicodeDecodeError) as exc:
        report.error(where, f"cannot parse: {exc}")
        return None
    if not isinstance(data, dict):
        report.error(where, "manifest must be a JSON object")
        return None
    if data.get("format") != 1:
        report.error(where, f"format must be 1 (got {data.get('format')!r})")
    problem = mod_id_problem(data.get("id"))
    if problem:
        report.error(where, problem)
    elif data["id"] != mod_dir.name:
        report.error(where, f"id {data['id']!r} must exactly match the folder name {mod_dir.name!r}")
    for key in ("name", "version", "author", "description"):
        if key in data and not isinstance(data[key], str):
            report.error(where, f"{key} must be a string")
        elif key in ("name", "version") and not data.get(key):
            report.warn(where, f"{key} is empty or missing")
    if "history" in data:
        hist = data["history"]
        if not isinstance(hist, list) or not all(
                isinstance(h, dict) and isinstance(h.get("version"), str) for h in hist):
            report.error(where, "history must be a list of {\"version\": ..., \"notes\": ...}")
    if "banner" in data and data["banner"] not in (None, ""):
        check_banner(mod_dir, data["banner"], report)
    return data


def check_banner(mod_dir: Path, banner: object, report: Report) -> None:
    where = f"{mod_dir.name}/mod.json banner"
    if not isinstance(banner, str):
        report.error(where, "must be a string path")
        return
    norm = banner.replace("\\", "/")
    if norm.startswith("/") or re.match(r"^[A-Za-z]:", norm) or ".." in norm.split("/"):
        report.error(where, f"{banner!r} must be a relative path inside the mod with no '..'")
        return
    p = mod_dir / norm
    if Path(norm).suffix.lower() not in BANNER_SUFFIXES:
        report.error(where, f"{banner!r} must be a PNG, JPEG or WebP image")
    if not p.is_file():
        report.error(where, f"{banner!r} does not exist")
    elif p.is_symlink():
        report.error(where, f"{banner!r} must not be a link")
    elif p.stat().st_size >= BANNER_MAX_BYTES:
        report.error(where, f"{banner!r} must be under 20 MiB")


def is_dev_only(path: Path) -> bool:
    return path.name.lower().endswith(DEV_ONLY_SUFFIXES) or path.name.startswith(".")


def iter_mod_files(mod_dir: Path):
    """Every regular file in the mod, skipping dot-folders."""
    for p in sorted(mod_dir.rglob("*")):
        rel = p.relative_to(mod_dir)
        if any(part.startswith(".") for part in rel.parts[:-1]):
            continue
        if p.is_file():
            yield p, rel


def check_layout(mod_dir: Path, report: Report) -> None:
    name = mod_dir.name
    for child in sorted(mod_dir.iterdir()):
        if child.name.startswith("."):
            continue
        if child.is_dir():
            if child.name not in ALLOWED_ROOT_FOLDERS:
                report.error(name, f"unsupported folder {child.name!r} at mod root "
                                   "(RuneSchema loaders only; don't invent loader directories)")
        elif child.name.lower() not in ALLOWED_ROOT_FILES and not is_dev_only(child):
            report.warn(name, f"unexpected file {child.name!r} at mod root")

    for p, rel in iter_mod_files(mod_dir):
        lname = p.name.lower()
        where = f"{name}/{rel.as_posix()}"
        if lname in FORBIDDEN_NAMES or lname.endswith(FORBIDDEN_SUFFIXES):
            report.error(where, "must not ship inside a mod (saves, settings, loader DLL, "
                                "executables, mappings and runeschema.txt are never packaged)")
        if p.is_symlink():
            report.error(where, "links are not allowed in a mod")
        if len(rel.parts) > 1 and lname == "mod.json":
            report.error(where, "nested mod.json: a mod must not contain another mod")
        if lname.endswith(".jsonc.txt") or lname.endswith(".json.txt"):
            report.error(where, "hidden .txt extension: rename to .json/.jsonc")


def check_containers(mod_dir: Path, report: Report) -> None:
    """PAK-CONTENT-GUIDE.md: a .pak alone, or .pak+.utoc+.ucas (optionally .sig),
    kept together. Never a partial IoStore set."""
    for top in ("paks", "logicmods"):
        root = mod_dir / top
        if not root.is_dir():
            continue
        groups: dict[Path, set[str]] = {}
        for p in root.rglob("*"):
            if not p.is_file() or p.suffix.lower() not in CONTAINER_EXTS:
                continue
            depth = len(p.relative_to(root).parts)
            if depth > 2:
                report.warn(f"{mod_dir.name}/{p.relative_to(mod_dir).as_posix()}",
                            f"containers may sit at most one package folder below {top}/")
            groups.setdefault(p.with_suffix(""), set()).add(p.suffix.lower())
        if top == "logicmods" and groups and not any(len(k.relative_to(root).parts) == 2 for k in groups):
            report.warn(f"{mod_dir.name}/logicmods", "expected logicmods/<PackageName>/<container files>")
        for stem, exts in sorted(groups.items()):
            where = f"{mod_dir.name}/{stem.relative_to(mod_dir).as_posix()}"
            if ".pak" not in exts:
                report.error(where, f"has {sorted(exts)} but no .pak")
            if (".utoc" in exts) != (".ucas" in exts):
                report.error(where, "incomplete IoStore set: .utoc and .ucas must ship together with the .pak")
            if top == "paks" and len(stem.relative_to(root).parts) == 1 and ".utoc" in exts:
                report.warn(where, "IoStore containers loose in paks/ were not mounted in game: "
                                   "use paks/<PackageName>/<PackageName>.pak/.utoc/.ucas")
            if exts == {".pak"} and top == "paks":
                report.warn(where, "lone .pak (valid legacy pak; UE 5.6 zen cooks normally produce .pak+.utoc+.ucas)")


_schema_cache: dict[str, object] = {}


def _load_validator(schema_name: str):
    """Return a jsonschema validator for `<schema_name>.schema.json`, or None."""
    if schema_name in _schema_cache:
        return _schema_cache[schema_name]
    path = SCHEMA_DIR / f"{schema_name}.schema.json"
    if not path.is_file():
        _schema_cache[schema_name] = None
        return None
    import jsonschema  # noqa: WPS433 - optional dependency
    try:
        from referencing import Registry, Resource
        from referencing.jsonschema import DRAFT7
    except ImportError:  # very old jsonschema
        Registry = None
    schema = json.loads(path.read_text(encoding="utf-8"))
    cls = jsonschema.validators.validator_for(schema, default=jsonschema.Draft7Validator)
    if Registry is not None:
        resources = []
        for f in SCHEMA_DIR.glob("*.schema.json"):
            contents = json.loads(f.read_text(encoding="utf-8"))
            res = Resource.from_contents(contents, default_specification=DRAFT7)
            for uri in (f.name, SCHEMA_SITE_URL + f.name, SCHEMA_BASE_URL + f.name):
                resources.append((uri, res))
        registry = Registry().with_resources(resources)
        validator = cls(schema, registry=registry)
    else:  # pragma: no cover
        resolver = jsonschema.RefResolver(base_uri=path.as_uri(), referrer=schema)
        validator = cls(schema, resolver=resolver)
    _schema_cache[schema_name] = validator
    return validator


def _explain_schema_error(err) -> list[tuple[str, str]]:
    """Turn an anyOf/oneOf failure into the leaf errors of its closest branch."""
    if err.context:
        branches: dict[object, list] = {}
        for sub in err.context:
            branches.setdefault(sub.relative_schema_path[0], []).append(sub)
        best = min(branches.values(), key=len)
        leaves = [leaf for sub in best for leaf in _explain_schema_error(sub)]
        if leaves:
            return leaves
    loc = "/" + "/".join(str(x) for x in err.absolute_path)
    msg = err.message if len(err.message) < 300 else err.message[:300] + "..."
    return [(loc, msg)]


def schema_name_for(folder: str, data: object) -> str:
    if isinstance(data, dict) and isinstance(data.get("$schema"), str):
        base = data["$schema"].rsplit("/", 1)[-1]
        if base.endswith(".schema.json") and base[: -len(".schema.json")] in SCHEMA_FILES:
            return base[: -len(".schema.json")]
    return folder


@dataclass
class IdUse:
    value: str
    owner: str      # what object this ID identifies
    where: str      # file for messages


def _collect_ids(node, json_path: str, where: str, out: list[IdUse], report: Report) -> None:
    if isinstance(node, dict):
        pid = node.get("PersistenceID")
        if pid is not None:
            problem = id_problem(pid)
            if problem:
                report.error(f"{where} {json_path or '/'}", problem)
            else:
                out.append(IdUse(pid, f"{where}#{json_path or '/'}", where))
        qs = node.get("$QuestScroll")
        if isinstance(qs, dict) and "PersistenceID" in qs:
            expected = qs.get("PersistenceID")
            if expected != pid:
                report.error(f"{where} {json_path}/$QuestScroll",
                             "PersistenceID must repeat its own item's PersistenceID "
                             f"({pid!r}), got {expected!r}")
        for k, v in node.items():
            if k == "$QuestScroll":
                continue  # identity check only, not a new identity
            _collect_ids(v, f"{json_path}/{k}", where, out, report)
    elif isinstance(node, list):
        for i, v in enumerate(node):
            _collect_ids(v, f"{json_path}/{i}", where, out, report)


def _clone_checks(mod_dir: Path, rel: str, data: object, report: Report,
                  clone_paths: set[str], scroll_quests: list[tuple[str, str]]) -> None:
    if not isinstance(data, dict):
        return
    for key, item in data.items():
        if not isinstance(item, dict):
            continue
        where = f"{mod_dir.name}/{rel} {key}"
        if "$Clone" in item:
            internal = item.get("InternalName")
            if not internal:
                report.error(where, "$Clone needs a unique InternalName")
            if "PersistenceID" not in item:
                report.error(where, "$Clone needs its own new PersistenceID")
            if internal:
                expected = f"/Game/RuneSchema/{mod_dir.name}/Items/{internal}.{internal}"
                if key != expected and not str(item.get("$Clone", "")).startswith("REPLACE_"):
                    report.warn(where, f"clone runtime path is normally {expected!r}")
                clone_paths.add(expected)
            clone_paths.add(key)
        qs = item.get("$QuestScroll")
        if isinstance(qs, dict) and isinstance(qs.get("QuestID"), str):
            scroll_quests.append((where, qs["QuestID"]))


def _quest_records(data: object):
    if isinstance(data, list):
        yield from (d for d in data if isinstance(d, dict))
    elif isinstance(data, dict):
        yield data


def _walk_strings(node):
    if isinstance(node, dict):
        for v in node.values():
            yield from _walk_strings(v)
    elif isinstance(node, list):
        for v in node:
            yield from _walk_strings(v)
    elif isinstance(node, str):
        yield node


def validate_mod(mod_dir: Path, ids: list[IdUse] | None = None,
                 require_schemas: bool = False) -> Report:
    """Validate one mod folder. `ids` collects PersistenceIDs across mods."""
    report = Report()
    mod_dir = mod_dir.resolve()
    if not mod_dir.is_dir():
        report.error(str(mod_dir), "mod folder does not exist")
        return report
    problem = mod_id_problem(mod_dir.name)
    if problem:
        report.error(mod_dir.name, f"folder name: {problem}")
    check_manifest(mod_dir, report)
    check_layout(mod_dir, report)
    check_containers(mod_dir, report)

    local_ids: list[IdUse] = [] if ids is None else ids
    clone_paths: set[str] = set()
    scroll_quests: list[tuple[str, str]] = []
    quest_ids: set[str] = set()
    reward_refs: list[tuple[str, str]] = []
    missing_schemas: set[str] = set()

    for p, rel in iter_mod_files(mod_dir):
        top = rel.parts[0] if len(rel.parts) > 1 else ""
        relposix = rel.as_posix()
        where = f"{mod_dir.name}/{relposix}"
        if p.suffix.lower() in (".json", ".jsonc", ".lua", ".txt", ".ini") and top != "cache":
            try:
                text = p.read_text(encoding="utf-8-sig")
            except UnicodeDecodeError:
                report.error(where, "not UTF-8 text")
                continue
            for m in sorted(set(PLACEHOLDER_RE.findall(text))):
                report.warn(where, f"placeholder {m} still needs a real value")
        if top not in DATA_LOADER_FOLDERS:
            continue
        if p.suffix.lower() not in (".json", ".jsonc"):
            if not is_dev_only(p):
                report.warn(where, "non-JSON file inside a loader folder is ignored by RuneSchema")
            continue
        try:
            data, trailing = load_jsonc(p)
        except (ValueError, UnicodeDecodeError) as exc:
            report.error(where, f"invalid JSON/JSONC: {exc}")
            continue
        if trailing:
            report.warn(where, "trailing comma(s): RuneSchema docs say not to assume the game "
                               "parser accepts them (testing-and-compatibility.md); remove them")

        # Schema validation.
        sname = schema_name_for(top, data)
        validator = _load_validator(sname)
        if validator is None:
            if (SCHEMA_DIR / f"{sname}.schema.json").exists() is False:
                missing_schemas.add(sname)
        else:
            errs = [leaf for e in validator.iter_errors(data) for leaf in _explain_schema_error(e)]
            for loc, msg in errs[:20]:
                report.error(where, f"schema {sname}: {loc}: {msg}")
            if len(errs) > 20:
                report.error(where, f"schema {sname}: ... {len(errs) - 20} more errors")

        _collect_ids(data, "", where, local_ids, report)
        if top == "assets":
            _clone_checks(mod_dir, relposix, data, report, clone_paths, scroll_quests)
        if top == "quests":
            for q in _quest_records(data):
                if isinstance(q.get("Id"), str):
                    quest_ids.add(q["Id"])
                for s in _walk_strings(q.get("Reward", {})):
                    reward_refs.append((where, s))
                for s in _walk_strings(q.get("RepeatReward", {})):
                    reward_refs.append((where, s))

    if missing_schemas:
        msg = f"schemas not downloaded ({', '.join(sorted(missing_schemas))}); run `make schemas`"
        (report.error if require_schemas else report.warn)(mod_dir.name, msg)

    # Cross-file checks inside this mod.
    own_prefix = f"/Game/RuneSchema/{mod_dir.name}/Items/"
    for where, ref in reward_refs:
        if ref.startswith(own_prefix) and ref not in clone_paths:
            report.warn(where, f"reward {ref!r} does not match any clone declared in this mod's assets/")
    for where, qid in scroll_quests:
        mod_part, _, local = qid.rpartition(":")
        if (not mod_part or mod_part == mod_dir.name) and local not in quest_ids:
            report.error(where, f"$QuestScroll QuestID {qid!r} has no matching quest in quests/")

    if ids is None:
        check_duplicate_ids(local_ids, report)
    return report


def check_duplicate_ids(ids: list[IdUse], report: Report) -> None:
    seen: dict[str, IdUse] = {}
    for use in ids:
        first = seen.get(use.value)
        if first and first.owner != use.owner:
            report.error(use.where, f"PersistenceID {use.value!r} is already used by {first.owner}")
        else:
            seen.setdefault(use.value, use)


def mod_dirs_for(names: list[str]) -> list[Path]:
    if names:
        return [Path(n) if (os.sep in n or "/" in n) else MODS_DIR / n for n in names]
    return sorted(p for p in MODS_DIR.iterdir() if p.is_dir() and not p.name.startswith("."))


def run_validation(dirs: list[Path], require_schemas: bool = False, quiet: bool = False) -> Report:
    total = Report()
    ids: list[IdUse] = []
    for d in dirs:
        total.extend(validate_mod(d, ids=ids, require_schemas=require_schemas))
    check_duplicate_ids(ids, total)
    if not quiet:
        for w in total.warnings:
            say("WARN", w)
        for e in total.errors:
            say("ERROR", e)
        names = ", ".join(d.name for d in dirs)
        if total.errors:
            say("FAIL", f"{names}: {len(total.errors)} error(s), {len(total.warnings)} warning(s)")
        else:
            say("OK", f"{names}: valid ({len(total.warnings)} warning(s))")
    return total


# --------------------------------------------------------------------------- game safety

def game_running() -> bool:
    if os.environ.get("DW_ASSUME_GAME_RUNNING") == "1":
        return True
    try:
        if os.name == "nt":
            out = subprocess.run(["tasklist", "/FO", "CSV", "/NH"], capture_output=True,
                                 text=True, errors="replace", check=False).stdout
        else:
            out = subprocess.run(["ps", "-A", "-o", "comm="], capture_output=True,
                                 text=True, errors="replace", check=False).stdout
    except OSError:
        return False
    return GAME_PROCESS_MARKER in out.lower()


def refuse_if_running(action: str) -> None:
    if game_running():
        raise DwError(f"Dragonwilds is running. Close the game completely before {action} "
                      "(mods are only read at launch).")


def _inside(child: Path, parent: Path) -> bool:
    try:
        child.resolve().relative_to(parent.resolve())
        return True
    except ValueError:
        return False


def installed_mod_dir(cfg: Config, mod_id: str) -> Path:
    problem = mod_id_problem(mod_id)
    if problem:
        raise DwError(problem)
    dest = cfg.rs_mods / mod_id
    if not _inside(dest, cfg.rs_mods) or dest.resolve() == cfg.rs_mods.resolve():
        raise DwError(f"refusing to touch {dest}: not inside {cfg.rs_mods}")
    return dest


def require_runtime(cfg: Config) -> None:
    if not cfg.rs_mods.is_dir():
        raise DwError(f"RuneSchema mods folder not found: {cfg.rs_mods}\n"
                      "Install UE4SS + RuneSchema first (see README), or fix game_dir in config.ini.")


# --------------------------------------------------------------------------- backups

def _copy_tree(src: Path, dst: Path) -> None:
    shutil.copytree(src, dst, symlinks=False)


def make_backup(cfg: Config, mod_id: str, action: str) -> Path:
    stamp = _dt.datetime.now().strftime("%Y%m%d-%H%M%S-%f")
    dest = BACKUP_DIR / f"{stamp}-{mod_id}-{action}"
    dest.mkdir(parents=True)
    installed = cfg.rs_mods / mod_id
    meta = {"mod": mod_id, "action": action, "time": stamp,
            "had_mod": installed.is_dir(), "had_enable_list": cfg.enable_list.is_file(),
            "game_dir": str(cfg.game_dir), "saves": None}
    if installed.is_dir():
        _copy_tree(installed, dest / "mod")
    if cfg.enable_list.is_file():
        shutil.copy2(cfg.enable_list, dest / "runeschema.txt")
    saved = []
    for save_dir in cfg.save_dirs():
        if save_dir.is_dir():
            _copy_tree(save_dir, dest / "saves" / save_dir.name)
            saved.append(str(save_dir))
        else:
            say("WARN", f"save_dir {save_dir} does not exist; NOT backed up")
    meta["saves"] = saved or None
    (dest / "backup.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")
    say("OK", f"backup written to {dest}")
    return dest


def latest_backup(mod_id: str) -> Path | None:
    if not BACKUP_DIR.is_dir():
        return None
    candidates = []
    for d in BACKUP_DIR.iterdir():
        meta_path = d / "backup.json"
        if not meta_path.is_file():
            continue
        meta = json.loads(meta_path.read_text(encoding="utf-8"))
        if meta.get("mod", "").casefold() == mod_id.casefold() and meta.get("action") != "pre-rollback":
            candidates.append((meta.get("time", ""), d))
    return max(candidates)[1] if candidates else None


def write_enable_list(cfg: Config, mod_id: str, enabled: bool) -> None:
    text = cfg.enable_list.read_text(encoding="utf-8-sig") if cfg.enable_list.is_file() else ""
    new = set_mod_enabled(text, mod_id, enabled)
    tmp = cfg.enable_list.with_suffix(".txt.dw-tmp")
    tmp.write_bytes(new.encode("utf-8"))
    os.replace(tmp, cfg.enable_list)
    say("OK", f"{cfg.enable_list.name}: {mod_id} : {1 if enabled else 0}")


def _ignore_dev_files(_dir: str, names: list[str]) -> list[str]:
    return [n for n in names if n.lower().endswith(DEV_ONLY_SUFFIXES) or n.startswith(".")]


# --------------------------------------------------------------------------- commands

def cmd_doctor(args, cfg: Config) -> int:
    fails = 0

    def check(ok: bool, label: str, warn_only: bool = False) -> None:
        nonlocal fails
        if ok:
            say("OK", label)
        elif warn_only:
            say("WARN", label)
        else:
            say("FAIL", label)
            fails += 1

    check(sys.version_info >= (3, 10), f"Python {sys.version.split()[0]} (need 3.10+)")
    try:
        import importlib.metadata
        import jsonschema  # noqa: F401
        check(True, f"jsonschema {importlib.metadata.version('jsonschema')}")
    except ImportError:
        check(False, "jsonschema not installed: python -m pip install -r requirements.txt")
    check(cfg.path is not None, "config.ini found" if cfg.path else
          "config.ini missing: copy config.example.ini to config.ini")
    check(SCHEMA_DIR.is_dir() and len(list(SCHEMA_DIR.glob("*.schema.json"))) >= len(SCHEMA_FILES),
          f"schemas cached in {SCHEMA_DIR.relative_to(REPO_ROOT)} (run `make schemas`)", warn_only=True)
    if not cfg.get("game_dir"):
        check(False, "game_dir not set in config.ini")
    else:
        check(cfg.game_dir.is_dir(), f"game folder {cfg.game_dir}")
        check(cfg.ue4ss_mods.is_dir(), f"UE4SS Mods folder {cfg.ue4ss_mods}")
        mods_txt = cfg.ue4ss_mods / "mods.txt"
        enabled = False
        if mods_txt.is_file():
            enabled = any((pe := parse_enable_line(line)) and pe[0].casefold() == "runeschema" and pe[1] == 1
                          for line in mods_txt.read_text(encoding="utf-8-sig", errors="replace").splitlines())
        check(enabled, "UE4SS mods.txt contains `RuneSchema : 1`")
        check((cfg.runeschema_root / "dlls" / "main.dll").is_file(), "RuneSchema core dlls/main.dll")
        check(cfg.rs_mods.is_dir(), f"RuneSchema mods folder {cfg.rs_mods}")
        check(cfg.enable_list.is_file(), "RuneSchema mods/runeschema.txt", warn_only=True)
        check((cfg.runeschema_root / "settings" / "settings.ini").is_file(), "RuneSchema settings/settings.ini", warn_only=True)
        plugins = cfg.runeschema_root / "settings" / "plugins.txt"
        check(plugins.is_file(), "RuneSchema settings/plugins.txt", warn_only=True)
        if plugins.is_file():
            ptxt = plugins.read_text(encoding="utf-8-sig", errors="replace")
            check(effective_enabled(ptxt, "RuneSchema.QuestItems") is not False,
                  "RuneSchema.QuestItems plugin not disabled (needed for quest scrolls)", warn_only=True)
        check((cfg.runeschema_root / "Helpy" / "Helpy.exe").is_file(), "Helpy/Helpy.exe", warn_only=True)
        check(cfg.ue4ss_log.is_file(), f"UE4SS.log ({cfg.ue4ss_log})", warn_only=True)
        sds = cfg.save_dirs()
        if not sds:
            check(False, "save_dir not set: saves will NOT be backed up", warn_only=True)
        for sd in sds:
            check(sd.is_dir(), f"save_dir {sd}", warn_only=True)
    ue = cfg.path_value("unreal_editor_cmd")
    check(bool(ue and ue.is_file()), f"Unreal Editor 5.6 cmd ({ue or 'unset'}) - optional", warn_only=True)
    proj = cfg.path_value("unreal_project")
    check(bool(proj and proj.is_file()), f"Unreal project ({proj or 'unset'}) - optional", warn_only=True)
    retoc = _retoc_path(cfg)
    check(retoc is not None, f"retoc ({retoc or 'not found'}) - optional", warn_only=True)
    check(not game_running(), "game is not running", warn_only=True)
    return 1 if fails else 0


def cmd_schemas(args, cfg: Config) -> int:
    SCHEMA_DIR.mkdir(parents=True, exist_ok=True)
    failed = 0
    for name in SCHEMA_FILES:
        url = SCHEMA_BASE_URL + f"{name}.schema.json"
        try:
            with urllib.request.urlopen(url, timeout=30) as resp:
                body = resp.read()
            json.loads(body)
            (SCHEMA_DIR / f"{name}.schema.json").write_bytes(body)
            say("OK", f"{name}.schema.json")
        except Exception as exc:  # noqa: BLE001 - report and continue
            say("FAIL", f"{name}.schema.json: {exc}")
            failed += 1
    return 1 if failed else 0


def cmd_validate(args, cfg: Config) -> int:
    dirs = [Path(p) for p in args.path] if args.path else mod_dirs_for(args.mods)
    if not dirs:
        say("WARN", "no mods found")
        return 0
    report = run_validation(dirs, require_schemas=args.strict)
    return 1 if report.errors else 0


def cmd_new_id(args, cfg: Config) -> int:
    for _ in range(args.count):
        print(new_persistence_id())
    return 0


def cmd_new_mod(args, cfg: Config) -> int:
    mod_id = args.mod
    problem = mod_id_problem(mod_id)
    if problem:
        raise DwError(problem)
    dest = MODS_DIR / mod_id
    if dest.exists():
        raise DwError(f"{dest} already exists")
    (dest / "assets").mkdir(parents=True)
    (dest / "quests").mkdir()
    for sub in ("assets", "quests"):
        (dest / sub / ".gitkeep").write_text("", encoding="utf-8")
    manifest = {
        "format": 1, "id": mod_id, "name": mod_id, "version": "0.1.0",
        "author": cfg.get("author", "Unknown"), "description": "TODO_DESCRIPTION",
        "history": [{"version": "0.1.0", "notes": "Initial release."}],
    }
    (dest / "mod.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    say("OK", f"created {dest.relative_to(REPO_ROOT)} (assets/, quests/, mod.json)")
    return 0


def _validate_or_block(mod_dir: Path, force: bool) -> None:
    report = run_validation([mod_dir])
    if report.errors:
        if force:
            say("WARN", "validation failed but --force given; continuing")
        else:
            raise DwError("validation failed; fix errors or pass --force")


def cmd_install(args, cfg: Config) -> int:
    src = MODS_DIR / args.mod if not args.src else Path(args.src)
    if not src.is_dir():
        raise DwError(f"no such mod: {src}")
    mod_id = src.name
    refuse_if_running("installing")
    require_runtime(cfg)
    dest = installed_mod_dir(cfg, mod_id)
    _validate_or_block(src, args.force)
    make_backup(cfg, mod_id, "install")
    staging = cfg.rs_mods / f".{mod_id}.dw-staging"
    if staging.exists():
        shutil.rmtree(staging)
    shutil.copytree(src, staging, ignore=_ignore_dev_files)
    if dest.exists():
        shutil.rmtree(dest)
    os.replace(staging, dest)
    say("OK", f"installed {mod_id} -> {dest}")
    write_enable_list(cfg, mod_id, True)
    return 0


def cmd_uninstall(args, cfg: Config) -> int:
    refuse_if_running("uninstalling")
    require_runtime(cfg)
    mod_id = args.mod
    dest = installed_mod_dir(cfg, mod_id)
    make_backup(cfg, mod_id, "uninstall")
    if dest.exists():
        shutil.rmtree(dest)
        say("OK", f"removed {dest}")
    else:
        say("WARN", f"{dest} was not installed")
    write_enable_list(cfg, mod_id, False)
    say("WARN", "SAVE SAFETY: characters/worlds that used this mod may hold its items or quest "
                "progress. Load only a backed-up test save first; RuneSchema's orphan cleanup can "
                "remove the mod's items and reinstalling will not restore them "
                "(RuneSchema docs: SAFE-SAVE-AND-LEDGER.md).")
    return 0


def cmd_rollback(args, cfg: Config) -> int:
    refuse_if_running("rolling back")
    require_runtime(cfg)
    mod_id = args.mod
    dest = installed_mod_dir(cfg, mod_id)
    backup = latest_backup(mod_id)
    if not backup:
        raise DwError(f"no backup found for {mod_id} in {BACKUP_DIR}")
    meta = json.loads((backup / "backup.json").read_text(encoding="utf-8"))
    say("INFO", f"restoring {backup.name} (taken before {meta.get('action')})")
    make_backup(cfg, mod_id, "pre-rollback")
    if dest.exists():
        shutil.rmtree(dest)
    if (backup / "mod").is_dir():
        shutil.copytree(backup / "mod", dest)
        say("OK", f"restored {dest}")
    else:
        say("OK", f"{mod_id} was not installed at that point; folder removed")
    if (backup / "runeschema.txt").is_file():
        shutil.copy2(backup / "runeschema.txt", cfg.enable_list)
        say("OK", "restored runeschema.txt")
    elif cfg.enable_list.is_file():
        write_enable_list(cfg, mod_id, False)
    if (backup / "saves").is_dir():
        say("WARN", f"saves were NOT restored automatically. Backup copy: {backup / 'saves'} "
                    f"(original locations: {meta.get('saves')})")
    return 0


def cmd_play(args, cfg: Config) -> int:
    url = f"steam://rungameid/{STEAM_APP_ID}"
    say("INFO", f"launching {url}")
    if os.name == "nt":
        os.startfile(url)  # type: ignore[attr-defined]
    elif sys.platform == "darwin":
        subprocess.run(["open", url], check=False)
    else:
        subprocess.run(["xdg-open", url], check=False)
    return 0


def cmd_logs(args, cfg: Config) -> int:
    log = cfg.ue4ss_log
    if not log.is_file():
        raise DwError(f"log not found: {log}")
    needles = [n.lower() for n in ([args.mod, "runeschema"] if args.mod else [])]

    def show(line: str) -> None:
        if not needles or any(n in line.lower() for n in needles):
            print(line.rstrip("\r\n"))

    with open(log, encoding="utf-8", errors="replace") as fh:
        lines = fh.readlines()
        for line in lines[-args.lines:]:
            show(line)
        if not args.follow:
            return 0
        say("INFO", "following log, Ctrl+C to stop")
        try:
            while True:
                line = fh.readline()
                if line:
                    show(line)
                else:
                    time.sleep(0.5)
        except KeyboardInterrupt:
            return 0


def cmd_cook(args, cfg: Config) -> int:
    ue = cfg.path_value("unreal_editor_cmd")
    proj = cfg.path_value("unreal_project")
    if not ue or not ue.is_file():
        raise DwError("unreal_editor_cmd is not set or missing (UE 5.6 UnrealEditor-Cmd.exe)")
    if not proj or not proj.is_file():
        raise DwError(f"unreal_project not found: {proj} (see unreal/README.md)")
    extra = shlex.split(cfg.get("cook_args", "-run=cook -targetplatform=Windows -unversioned -iterate -unattended"),
                        posix=False)
    cmd = [str(ue), str(proj), *extra]
    say("INFO", " ".join(cmd))
    return subprocess.run(cmd, check=False).returncode


def cmd_level(args, cfg: Config) -> int:
    """Run an editor Python script (default: build the test level) in the full editor, unattended."""
    ue = cfg.path_value("unreal_editor_cmd")
    proj = cfg.path_value("unreal_project")
    if not ue or not ue.is_file():
        raise DwError("unreal_editor_cmd is not set or missing (UE 5.6 UnrealEditor-Cmd.exe)")
    if not proj or not proj.is_file():
        raise DwError(f"unreal_project not found: {proj} (see unreal/README.md)")
    editor = ue.with_name("UnrealEditor.exe")   # the full editor: level editing needs it
    script = (proj.parent / "Scripts" / args.script).resolve()
    if not script.is_file():
        raise DwError(f"script not found: {script}")
    cmd = [str(editor), str(proj), f"-ExecutePythonScript={script}", "-DCCQuit", "-unattended", "-nosplash", "-nop4"]
    say("INFO", " ".join(cmd))
    return subprocess.run(cmd, check=False).returncode


# --------------------------------------------------------------------------- asset lookup

def iostore_paths(utoc: Path) -> list[str]:
    """File paths from an unencrypted IoStore .utoc directory index (read-only)."""
    import struct
    data = utoc.read_bytes()
    hdr_size, entries, blocks, blk_size, cm_count, cm_len, _, dir_size, _ = struct.unpack_from("<9I", data, 20)
    base = 16 + 4 + 36 + 8 + 16          # magic, version, 9 u32, container id, key guid
    flags = data[base]
    seeds, = struct.unpack_from("<I", data, base + 4)
    no_phash, = struct.unpack_from("<I", data, base + 16)
    if flags & 0x2:
        raise DwError(f"{utoc.name} directory index is encrypted")
    if not flags & 0x8:
        raise DwError(f"{utoc.name} has no directory index")
    off = hdr_size + entries * 22 + seeds * 4 + no_phash * 4 + blocks * blk_size + cm_count * cm_len
    if flags & 0x4:  # signed
        hs, = struct.unpack_from("<i", data, off)
        off += 4 + 2 * hs + 20 * blocks
    d = memoryview(data)[off:off + dir_size]
    pos = 0

    def u32() -> int:
        nonlocal pos
        v, = struct.unpack_from("<I", d, pos)
        pos += 4
        return v

    def fstr() -> str:
        nonlocal pos
        n, = struct.unpack_from("<i", d, pos)
        pos += 4
        if n < 0:
            raw = bytes(d[pos:pos - 2 * n]).decode("utf-16-le")
            pos += -2 * n
        else:
            raw = bytes(d[pos:pos + n]).decode("latin-1")
            pos += n
        return raw.rstrip("\x00")

    mount = fstr()
    dirs = [(u32(), u32(), u32(), u32()) for _ in range(u32())]
    files = [(u32(), u32(), u32()) for _ in range(u32())]
    names = [fstr() for _ in range(u32())]
    none = 0xFFFFFFFF
    out: list[str] = []
    stack = [(0, mount)]
    while stack:
        i, path = stack.pop()
        name, child, _sib, f = dirs[i]
        here = path + (names[name] + "/" if name != none else "")
        while f != none:
            out.append(here + names[files[f][0]])
            f = files[f][1]
        c = child
        while c != none:
            stack.append((c, here))
            c = dirs[c][2]
    return out


_CONTENT_RE = re.compile(r"^(?:\.\./)*([^/]+)/(?:Content/|Plugins/(?:.*/)?([^/]+)/Content/)(.*)\.uasset$")


def to_object_path(file_path: str) -> str | None:
    """../../../RSDragonwilds/Content/A/X.uasset -> /Game/A/X.X ; Engine/Content -> /Engine/... ;
    plugin content -> /<Plugin>/..."""
    m = _CONTENT_RE.match(file_path)
    if not m:
        return None
    top, plugin, rest = m.groups()
    root = plugin or ("Engine" if top == "Engine" else "Game")
    leaf = rest.rsplit("/", 1)[-1]
    return f"/{root}/{rest}.{leaf}"


def cmd_find_asset(args, cfg: Config) -> int:
    paks = cfg.game_dir / "RSDragonwilds" / "Content" / "Paks"
    utocs = sorted(paks.glob("*.utoc"))
    if not utocs:
        raise DwError(f"no .utoc files in {paks}")
    needle = args.query.lower()
    hits = 0
    for utoc in utocs:
        if utoc.name.lower() == "global.utoc":
            continue
        for fp in iostore_paths(utoc):
            if needle in fp.lower():
                obj = to_object_path(fp)
                if obj:
                    print(obj)
                    hits += 1
    say("OK" if hits else "WARN", f"{hits} asset(s) matching {args.query!r}. Names only; confirm the class in Helpy/FModel.")
    return 0


def _retoc_path(cfg: Config) -> str | None:
    p = cfg.path_value("retoc")
    if p:
        return str(p) if p.is_file() else None
    return shutil.which("retoc")


def cmd_pack(args, cfg: Config) -> int:
    retoc = _retoc_path(cfg)
    if not retoc:
        raise DwError("retoc not found: set `retoc` in config.ini or put it on PATH "
                      "(https://github.com/trumank/retoc/releases)")
    cooked = cfg.path_value("cooked_content_dir")
    if not cooked or not cooked.exists():
        raise DwError(f"cooked_content_dir not found: {cooked}")
    mod_dir = MODS_DIR / args.mod
    if not mod_dir.is_dir():
        raise DwError(f"no such mod: {mod_dir}")
    pak_name = cfg.get("pak_name") or args.mod
    # PAK-CONTENT-GUIDE.md: RuneSchema mounts paks/<PackageName>/<PackageName>.pak/.utoc/.ucas.
    # Containers loose in paks/ were not mounted in game (2026-12-13).
    out_dir = mod_dir / "paks" / pak_name
    out_dir.mkdir(parents=True, exist_ok=True)
    out = out_dir / f"{pak_name}.utoc"
    template = cfg.get("retoc_args", DEFAULT_RETOC_ARGS)
    fmt = {"ue_version": cfg.get("retoc_ue_version", "UE5_6"), "input": str(cooked), "output": str(out),
           "mod": args.mod}
    argv = [part.format(**fmt) for part in shlex.split(template, posix=False)]
    cmd = [retoc, *argv]
    say("INFO", " ".join(cmd))
    rc = subprocess.run(cmd, check=False).returncode
    if rc == 0:
        report = Report()
        check_containers(mod_dir, report)
        for w in report.warnings:
            say("WARN", w)
        for e in report.errors:
            say("ERROR", e)
        return 1 if report.errors else 0
    return rc


def build_dist(mod_dir: Path, out_dir: Path = DIST_DIR) -> tuple[Path, list[str]]:
    """Write dist/<id>-<version>.zip as RuneSchema/mods/<id>/... Returns (zip, names)."""
    manifest, _ = load_jsonc(mod_dir / "mod.json")
    mod_id, version = manifest["id"], manifest.get("version") or "0.0.0"
    out_dir.mkdir(parents=True, exist_ok=True)
    zpath = out_dir / f"{mod_id}-{version}.zip"
    names: list[str] = []
    with zipfile.ZipFile(zpath, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        for p, rel in iter_mod_files(mod_dir):
            if is_dev_only(p) or any(part.startswith(".") for part in rel.parts):
                continue
            arc = f"RuneSchema/mods/{mod_id}/{rel.as_posix()}"
            info = zipfile.ZipInfo(arc, date_time=(1980, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            zf.writestr(info, p.read_bytes())
            names.append(arc)
    return zpath, names


def cmd_dist(args, cfg: Config) -> int:
    mod_dir = MODS_DIR / args.mod if not args.src else Path(args.src)
    report = run_validation([mod_dir], require_schemas=True)
    if report.errors:
        raise DwError("validation failed; not building a release")
    zpath, names = build_dist(mod_dir)
    for n in names:
        print(f"  {n}")
    say("OK", f"wrote {zpath} ({len(names)} files)")
    if not (mod_dir / "cache").is_dir():
        say("INFO", "no cache/ folder: optional. To ship one, install + enable the mod, then in "
                    "Helpy > Mods right-click it > Export source cache into the mod's cache/ "
                    "(never hand-make or copy an AppData cache).")
    if report.warnings:
        say("WARN", f"{len(report.warnings)} validation warning(s) above; review before publishing")
    return 0


# --------------------------------------------------------------------------- CLI

def build_parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(prog="dw", description=__doc__.splitlines()[0])
    ap.add_argument("--config", help="path to config.ini (default: repo config.ini or $DW_CONFIG)")
    sub = ap.add_subparsers(dest="command", required=True)

    sub.add_parser("doctor", help="check environment and game install").set_defaults(func=cmd_doctor)
    sub.add_parser("schemas", help="download RuneSchema JSON schemas").set_defaults(func=cmd_schemas)

    p = sub.add_parser("validate", help="validate mods (default: all under mods/)")
    p.add_argument("mods", nargs="*", help="mod folder names under mods/")
    p.add_argument("--path", action="append", help="validate an arbitrary mod folder (repeatable)")
    p.add_argument("--strict", action="store_true", help="missing schemas are errors")
    p.set_defaults(func=cmd_validate)

    p = sub.add_parser("new-id", help="print fresh PersistenceIDs")
    p.add_argument("--count", "-n", type=int, default=1)
    p.set_defaults(func=cmd_new_id)

    p = sub.add_parser("new-mod", help="scaffold mods/<MOD>/")
    p.add_argument("mod")
    p.set_defaults(func=cmd_new_mod)

    for name, func, hlp in (("install", cmd_install, "back up, copy mod into the game, enable it"),
                            ("dist", cmd_dist, "build dist/<id>-<version>.zip")):
        p = sub.add_parser(name, help=hlp)
        p.add_argument("mod")
        p.add_argument("--src", help=argparse.SUPPRESS)
        if name == "install":
            p.add_argument("--force", action="store_true", help="install even if validation fails")
        p.set_defaults(func=func)

    for name, func, hlp in (("uninstall", cmd_uninstall, "back up, remove and disable a mod"),
                            ("rollback", cmd_rollback, "restore the latest backup of a mod")):
        p = sub.add_parser(name, help=hlp)
        p.add_argument("mod")
        p.set_defaults(func=func)

    sub.add_parser("play", help="launch Dragonwilds through Steam").set_defaults(func=cmd_play)

    p = sub.add_parser("logs", help="show UE4SS.log")
    p.add_argument("mod", nargs="?", help="only lines mentioning this mod or RuneSchema")
    p.add_argument("--lines", "-n", type=int, default=200)
    p.add_argument("--follow", "-f", action="store_true")
    p.set_defaults(func=cmd_logs)

    p = sub.add_parser("find-asset", help="search the game's IoStore index for object paths")
    p.add_argument("query", help="case-insensitive substring, e.g. ITEM_Cape_")
    p.set_defaults(func=cmd_find_asset)

    p = sub.add_parser("level", help="run an unreal/Scripts/ editor script in the full editor, then quit")
    p.add_argument("script", nargs="?", default="build_test_level.py")
    p.set_defaults(func=cmd_level)
    sub.add_parser("cook", help="cook the UE 5.6 project").set_defaults(func=cmd_cook)

    p = sub.add_parser("pack", help="retoc cooked content into mods/<MOD>/paks/<MOD>/")
    p.add_argument("mod")
    p.set_defaults(func=cmd_pack)
    return ap


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    cfg = load_config(args.config)
    try:
        return args.func(args, cfg)
    except DwError as exc:
        say("FAIL", str(exc))
        return 1


if __name__ == "__main__":
    sys.exit(main())
