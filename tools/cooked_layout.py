"""Renumber cooked fields from our editor's property order to the game's, between `dw.py cook` and `dw.py pack`.

Cooked (unversioned) packages name each field by its position in the class's property list. Our UE 5.6 editor and
the game's engine build differ in a few classes (found 2026-12-29 by comparing the editor's own dump with the game's
usmap): the game's StaticMeshComponent has bPLAForceISMGrid before MeshComponent's fields, and its lights have
LightFunctionDetailMode and CastDynamicShadowsDetailMode. Our stand-ins for game classes also leave out fields our
assets never set. Without renumbering, the game reads every mesh part's materials and transform one slot off.

The editor's order comes from unreal/Saved/Necromancy/editor_layouts.txt (written by unreal/Scripts/write_layouts.py
through UNecromancyCookLibrary::WriteAllCookedLayouts); the game's from the usmap UE4SS dumped. Values themselves are
not touched: only each export's property header is rebuilt, and export offsets shift to fit. Fields are matched by
class and name; a field the game lacks, a change of order, or a value whose struct type differs stops the run.

Usage: python tools/cooked_layout.py [--cooked DIR] [--usmap FILE] [--layouts FILE]
"""
from __future__ import annotations

import argparse
import hashlib
import json
import struct
import sys
from itertools import pairwise
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_LAYOUTS = REPO_ROOT / "unreal" / "Saved" / "Necromancy" / "editor_layouts.txt"
MOD_CONTENT = Path("RSDragonwilds") / "Content" / "Mods" / "Necromancy"
STAMP = "layout_fixed.json"

SKIP_MAX = 127
VALUE_MAX = 127
ZERO_FLAG = 0x80
LAST_FLAG = 0x100
VALUE_SHIFT = 9

PACKAGE_TAG = 0x9E2A83C1
EXPORT_SIZE = 96          # FObjectExport, UE 5.6 cooked unversioned (ObjectResource.cpp)
IMPORT_SIZE = 32          # FObjectImport, UE 5.6 cooked (filter editor-only: no PackageName)
PKG_FILTER_EDITOR_ONLY = 0x80000000
PKG_UNVERSIONED_PROPERTIES = 0x2000

USMAP_TYPES = ["Byte", "Bool", "Int", "Float", "Object", "Name", "Delegate", "Double", "Array", "Struct", "Str",
               "Text", "Interface", "MulticastDelegate", "WeakObject", "LazyObject", "AssetObject", "SoftObject",
               "UInt64", "UInt32", "UInt16", "Int64", "Int16", "Int8", "Map", "Set", "Enum", "FieldPath",
               "Optional", "Utf8Str", "AnsiStr"]


class LayoutError(Exception):
    pass


# --- the unversioned property header (UnversionedPropertySerialization.cpp) ---------------------------------------

def read_header(data: bytes, at: int = 0) -> tuple[list[tuple[int, bool]], int]:
    """The header's values as (schema index, is zero), and its size in bytes."""
    frags = []
    p = at
    while True:
        packed = struct.unpack_from("<H", data, p)[0]
        p += 2
        frags.append((packed & SKIP_MAX, bool(packed & ZERO_FLAG), packed >> VALUE_SHIFT))
        if packed & LAST_FLAG:
            break
    mask_bits = sum(n for _, zeroes, n in frags if zeroes)
    mask = 0
    if mask_bits:
        if mask_bits <= 8:
            mask = data[p]
            p += 1
        elif mask_bits <= 16:
            mask = struct.unpack_from("<H", data, p)[0]
            p += 2
        else:
            words = (mask_bits + 31) // 32
            for w in range(words):
                mask |= struct.unpack_from("<I", data, p + 4 * w)[0] << (32 * w)
            p += 4 * words
    values = []
    index = 0
    bit = 0
    for skip, zeroes, count in frags:
        index += skip
        for _ in range(count):
            zero = False
            if zeroes:
                zero = bool(mask >> bit & 1)
                bit += 1
            values.append((index, zero))
            index += 1
    return values, p - at


def build_header(values: list[tuple[int, bool]]) -> bytes:
    """The header the engine's FUnversionedHeaderBuilder writes for these values (ascending indices)."""
    frags = [[0, False, 0]]                 # skip, has zeroes, value count
    mask: list[bool] = []
    frag_bits: list[list[bool]] = [[]]

    def new_fragment():
        if not frags[-1][1]:
            del mask[len(mask) - len(frag_bits[-1]):]
        frags.append([0, False, 0])
        frag_bits.append([])

    def include(zero):
        if frags[-1][2] == VALUE_MAX:
            new_fragment()
        frags[-1][2] += 1
        frags[-1][1] |= zero
        mask.append(zero)
        frag_bits[-1].append(zero)

    def exclude():
        if frags[-1][2] or frags[-1][0] == SKIP_MAX:
            new_fragment()
        frags[-1][0] += 1

    nxt = 0
    for index, zero in values:
        if index < nxt:
            raise LayoutError(f"header indices out of order at {index}")
        while nxt < index:
            exclude()
            nxt += 1
        include(zero)
        nxt += 1
    if not frags[-1][1]:
        del mask[len(mask) - len(frag_bits[-1]):]
    while len(frags) > 1 and frags[-1][2] == 0:
        frags.pop()
    return _pack_fragments(frags) + _pack_zero_mask(mask)


def _pack_fragments(frags: list[list]) -> bytes:
    """Each fragment as one uint16: skip, has-zeroes flag, value count, and the last-fragment flag on the last."""
    last = len(frags) - 1
    return b"".join(struct.pack("<H", skip | (ZERO_FLAG if zeroes else 0) | (count << VALUE_SHIFT)
                                | (LAST_FLAG if i == last else 0))
                    for i, (skip, zeroes, count) in enumerate(frags))


def _pack_zero_mask(mask: list[bool]) -> bytes:
    """The zero mask in the smallest word that holds it: a byte, a uint16, or uint32s; nothing when empty."""
    if not mask:
        return b""
    word = sum(1 << i for i, z in enumerate(mask) if z)
    if len(mask) <= 8:
        return struct.pack("<B", word)
    if len(mask) <= 16:
        return struct.pack("<H", word)
    return b"".join(struct.pack("<I", word >> (32 * w) & 0xFFFFFFFF) for w in range((len(mask) + 31) // 32))


def remap_header(data: bytes, mapping: list[int]) -> bytes:
    """The header with each editor index moved to its game index; a header with no values is left as it is."""
    values, size = read_header(data)
    if not values:
        return data[:size]
    try:
        return build_header([(mapping[i], zero) for i, zero in values])
    except IndexError:
        raise LayoutError(f"a value's index is past the editor's {len(mapping)} fields") from None


# --- layouts ------------------------------------------------------------------------------------------------------

def index_map(editor: list[tuple[str, str]], game: list[tuple[str, str]]) -> list[int]:
    """For each editor field, the game's index of the same field: same class and name, else the only same name."""
    by_owner: dict[tuple[str, str], list[int]] = {}
    by_name: dict[str, list[int]] = {}
    for j, (owner, name) in enumerate(game):
        by_owner.setdefault((owner.lower(), name.lower()), []).append(j)
        by_name.setdefault(name.lower(), []).append(j)
    seen: dict[tuple[str, str], int] = {}
    out = []
    for owner, name in editor:
        key = (owner.lower(), name.lower())
        k = seen.get(key, 0)
        seen[key] = k + 1
        hits = by_owner.get(key) or by_name.get(name.lower(), [])
        if k >= len(hits) or (key not in by_owner and len(hits) > 1):
            raise LayoutError(f"{owner}.{name}: the game has no such field (or more than one)")
        out.append(hits[k])
    for a, b in pairwise(out):
        if b <= a:
            raise LayoutError(f"the game's field order differs at {game[b][0]}.{game[b][1]}")
    return out


def read_editor_layouts(path: Path) -> tuple[dict[str, list[tuple[str, str]]], dict[str, str | None]]:
    layouts: dict[str, list[tuple[str, str]]] = {}
    supers: dict[str, str | None] = {}
    current = None
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        if line.startswith("## "):
            name, _, sup = line[3:].partition(" : ")
            current = name
            layouts[current] = []
            supers[current] = None if sup in ("", "None") else sup
        elif line.strip() and current:
            _, owner, name = line.split(" ", 2)
            layouts[current].append((owner, name))
    return layouts, supers


class Usmap:
    def __init__(self, structs: dict[str, tuple[str | None, list[tuple[str, tuple]]]]):
        self.structs = structs

    def __contains__(self, name: str) -> bool:
        return name in self.structs

    def chain(self, name: str) -> list[tuple[str, str, tuple]]:
        out = []
        while name:
            sup, fields = self.structs[name]
            out += [(name, field, typ) for field, typ in fields]
            name = sup
        return out

    def layout(self, name: str) -> list[tuple[str, str]]:
        return [(owner, field) for owner, field, _ in self.chain(name)]

    def field_type(self, name: str, index: int) -> tuple:
        return self.chain(name)[index][2]


def read_usmap(path: Path) -> Usmap:
    data = path.read_bytes()
    magic, version = struct.unpack_from("<HB", data, 0)
    if magic != 0x30C4:
        raise LayoutError(f"{path} is not a usmap")
    has_versioning, compression, _, _ = struct.unpack_from("<iBII", data, 3)
    if has_versioning or compression or version < 3:
        raise LayoutError(f"{path}: only an uncompressed, unversioned usmap of version 3 or later is read")
    p = 3 + 4 + 1 + 8

    def take(fmt):
        nonlocal p
        v = struct.unpack_from(fmt, data, p)
        p += struct.calcsize(fmt)
        return v[0]

    names = []
    for _ in range(take("<I")):
        n = take("<H")
        names.append(data[p:p + n].decode("utf-8", "replace"))
        p += n
    for _ in range(take("<I")):          # enums: not needed
        take("<I")
        count = take("<H")
        p += count * (12 if version >= 4 else 4)

    def ptype():
        t = USMAP_TYPES[take("<B")]
        if t == "Enum":
            inner = ptype()
            return ("Enum", names[take("<I")], inner)
        if t == "Struct":
            return ("Struct", names[take("<I")])
        if t in ("Array", "Set", "Optional"):
            return (t, ptype())
        if t == "Map":
            return ("Map", ptype(), ptype())
        return (t,)

    structs = {}
    for _ in range(take("<I")):
        name = names[take("<I")]
        sup = take("<I")
        count = take("<H")
        fields: dict[int, tuple[str, tuple]] = {}
        for _ in range(take("<H")):
            index, dim, field = take("<H"), take("<B"), names[take("<I")]
            typ = ptype()
            for k in range(dim):
                fields[index + k] = (field, typ)
        structs[name] = (names[sup] if sup != 0xFFFFFFFF else None, [fields[i] for i in range(count)])
    return Usmap(structs)


def game_layout(cls: str, editor: dict, supers: dict, game: Usmap) -> list[tuple[str, str]]:
    """The game's order for a class: the usmap's, or for a class of ours its own fields then its game parent's."""
    if cls in game:
        return game.layout(cls)
    if cls not in editor:
        raise LayoutError(f"{cls} is in neither the editor's layouts nor the game's usmap")
    own = [f for f in editor[cls] if f[0] == cls]
    sup = supers.get(cls)
    return own + (game_layout(sup, editor, supers, game) if sup else [])


# --- legacy cooked packages ---------------------------------------------------------------------------------------

class Package:
    def __init__(self, uasset: bytes, uexp: bytes):
        self.ua = bytearray(uasset)
        self.ue = uexp
        p = self._check_summary(uasset)
        (self.name_count, self.name_offset, _, _, _, _, self.export_count, self.export_offset, self.import_count,
         self.import_offset) = struct.unpack_from("<10i", uasset, p)
        self.names = self._read_names(uasset)
        if self.import_offset + self.import_count * IMPORT_SIZE > self.export_offset:
            raise LayoutError("unexpected import table size")
        self.imports = [self._name(self.import_offset + k * IMPORT_SIZE + 20) for k in range(self.import_count)]
        self.exports = []
        for k in range(self.export_count):
            b = self.export_offset + k * EXPORT_SIZE
            cls = struct.unpack_from("<i", uasset, b)[0]
            size, offset = struct.unpack_from("<qq", uasset, b + 28)
            self.exports.append({"entry": b, "class_index": cls, "name": self._name(b + 16), "size": size,
                                 "offset": offset})
        total = len(uasset) + len(uexp)
        hits = [o for o in range(0, self.name_offset - 7) if struct.unpack_from("<q", uasset, o)[0] == total - 4]
        if len(hits) != 1:
            raise LayoutError("could not find BulkDataStartOffset in the summary")
        self.bulk_at = hits[0]

    @staticmethod
    def _check_summary(uasset: bytes) -> int:
        """Stop unless this is a cooked, unversioned UE5 package; returns the offset of its name count."""
        tag, legacy = struct.unpack_from("<Ii", uasset, 0)
        if tag != PACKAGE_TAG or legacy > -8:
            raise LayoutError("not a UE5 package summary")
        ue3, ue4, ue5, lic = struct.unpack_from("<iiii", uasset, 8)
        if ue4 or ue5 or lic:
            raise LayoutError("a versioned package: only cooked unversioned packages are fixed")
        p = 24 + 20 + 4                                   # SavedHash, TotalHeaderSize
        if struct.unpack_from("<i", uasset, p)[0]:
            raise LayoutError("custom versions present")
        p += 4
        n = struct.unpack_from("<i", uasset, p)[0]
        p += 4 + (n if n >= 0 else -2 * n)
        flags = struct.unpack_from("<I", uasset, p)[0]
        if not flags & PKG_FILTER_EDITOR_ONLY or not flags & PKG_UNVERSIONED_PROPERTIES:
            raise LayoutError("not a cooked package with unversioned properties")
        return p + 4

    def _read_names(self, uasset: bytes) -> list[str]:
        """The name table: each a signed length (negative for UTF-16), the text with its null, and a hash."""
        names = []
        q = self.name_offset
        for _ in range(self.name_count):
            n = struct.unpack_from("<i", uasset, q)[0]
            q += 4
            if n >= 0:
                names.append(uasset[q:q + n - 1].decode("latin-1"))
                q += n
            else:
                names.append(uasset[q:q - 2 * n - 2].decode("utf-16-le"))
                q += -2 * n
            q += 4
        return names

    def _name(self, at: int) -> str:
        index, number = struct.unpack_from("<ii", self.ua, at)
        return self.names[index] + (f"_{number - 1}" if number else "")

    def class_name(self, export: dict) -> str:
        i = export["class_index"]
        if i < 0:
            return self.imports[-i - 1]
        if i > 0:
            return self.exports[i - 1]["name"]
        raise LayoutError(f"{export['name']} has no class")

    def payload(self, export: dict) -> bytes:
        start = export["offset"] - len(self.ua)
        return self.ue[start:start + export["size"]]

    def rewrite(self, headers: dict[int, bytes]) -> tuple[bytes, bytes]:
        """New uasset and uexp with the given exports' (by position) property headers replaced."""
        order = sorted(range(len(self.exports)), key=lambda k: self.exports[k]["offset"])
        out = bytearray()
        cursor = 0
        shift = 0
        ua = bytearray(self.ua)
        for k in order:
            e = self.exports[k]
            start = e["offset"] - len(self.ua)
            out += self.ue[cursor:start]
            data = self.payload(e)
            if k in headers:
                _, old = read_header(data)
                data = headers[k] + data[old:]
            struct.pack_into("<qq", ua, e["entry"] + 28, len(data), e["offset"] + shift)
            shift += len(data) - e["size"]
            out += data
            cursor = start + e["size"]
        out += self.ue[cursor:]
        struct.pack_into("<q", ua, self.bulk_at, len(ua) + len(out) - 4)
        return bytes(ua), bytes(out)


def struct_ok(name: str, editor: dict, game: Usmap, seen: dict) -> bool:
    """A struct is safe to carry unchanged when both orders agree, and so do the structs inside it."""
    if name in seen:
        return seen[name]
    seen[name] = True
    if name not in game or name not in editor:
        seen[name] = name not in game and name not in editor
        return seen[name]
    same = [(o.lower(), f.lower()) for o, f in editor[name]] == [(o.lower(), f.lower()) for o, f in game.layout(name)]
    seen[name] = same and all(type_ok(t, editor, game, seen) for _, _, t in game.chain(name))
    return seen[name]


def type_ok(typ: tuple, editor: dict, game: Usmap, seen: dict) -> bool:
    if typ[0] == "Struct":
        return struct_ok(typ[1], editor, game, seen)
    if typ[0] in ("Array", "Set", "Optional"):
        return type_ok(typ[1], editor, game, seen)
    if typ[0] == "Map":
        return type_ok(typ[1], editor, game, seen) and type_ok(typ[2], editor, game, seen)
    if typ[0] == "Enum":
        return type_ok(typ[2], editor, game, seen)
    return True


def fix_package(pkg: Package, editor: dict, supers: dict, game: Usmap) -> tuple[dict[int, bytes], list[str]]:
    """The new headers for this package's exports, and a line per export that changed."""
    headers: dict[int, bytes] = {}
    notes = []
    seen: dict = {}
    for k, e in enumerate(pkg.exports):
        cls = pkg.class_name(e)
        if cls not in editor:
            raise LayoutError(f"{e['name']}: no editor layout for its class {cls}")
        mine, theirs = editor[cls], game_layout(cls, editor, supers, game)
        mapping = index_map(mine, theirs)
        data = pkg.payload(e)
        values, _ = read_header(data)
        for i, _ in values:
            owner, field = theirs[mapping[i]]
            if owner in game and not type_ok(_type_of(game, owner, field), editor, game, seen):
                raise LayoutError(f"{e['name']}.{field}: its struct's layout differs; not handled")
        if mapping != list(range(len(mapping))) and values:
            new = remap_header(data, mapping)
            if new != data[:read_header(data)[1]]:
                headers[k] = new
                before, after = [i for i, _ in values], [mapping[i] for i, _ in values]
                notes.append(f"{e['name']} ({cls}): fields {before} -> {after}")
    return headers, notes


def _type_of(game: Usmap, owner: str, field: str) -> tuple:
    for name, typ in game.structs[owner][1]:
        if name.lower() == field.lower():
            return typ
    raise LayoutError(f"{owner}.{field} not in the usmap")


def _digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def fix_dir(cooked: Path, editor: dict, supers: dict, game: Usmap) -> list[str]:
    """Fix every package under cooked once: a package already fixed (same bytes as we wrote) is skipped."""
    stamp_path = cooked / STAMP
    stamp = json.loads(stamp_path.read_text(encoding="utf-8")) if stamp_path.is_file() else {}
    report = []
    for ua_path in sorted(cooked.rglob("*.uasset")):
        rel = ua_path.relative_to(cooked).as_posix()
        ue_path = ua_path.with_suffix(".uexp")
        if stamp.get(rel) == [_digest(ua_path), _digest(ue_path)]:
            report.append(f"{rel}: already fixed")
            continue
        pkg = Package(ua_path.read_bytes(), ue_path.read_bytes())
        headers, notes = fix_package(pkg, editor, supers, game)
        if headers:
            ua, ue = pkg.rewrite(headers)
            ua_path.write_bytes(ua)
            ue_path.write_bytes(ue)
            check = Package(ua, ue)
            for k, h in headers.items():
                if read_header(check.payload(check.exports[k]))[0] != read_header(h)[0]:
                    raise LayoutError(f"{rel}: rewrite check failed at {check.exports[k]['name']}")
        stamp[rel] = [_digest(ua_path), _digest(ue_path)]
        # Written after each package, so a later error cannot leave a fixed package unrecorded (and fixed twice).
        stamp_path.write_text(json.dumps(stamp, indent=1, sort_keys=True), encoding="utf-8")
        report.append(f"{rel}: {len(headers)} export(s) renumbered")
        report += [f"  {n}" for n in notes]
    return report


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--cooked", type=Path, help="cooked mod folder (default: cooked_content_dir/.../Mods/Necromancy)")
    ap.add_argument("--usmap", type=Path, help="the game's usmap (default: the one in ue4ss)")
    ap.add_argument("--layouts", type=Path, default=DEFAULT_LAYOUTS)
    args = ap.parse_args(argv)
    if not args.cooked or not args.usmap:
        sys.path.insert(0, str(Path(__file__).resolve().parent))
        import dw
        cfg = dw.load_config()
        args.cooked = args.cooked or cfg.path_value("cooked_content_dir") / MOD_CONTENT
        if not args.usmap:
            # UE4SS writes one usmap per game build it has seen; the newest is the build that is installed.
            found = sorted((cfg.win64 / "ue4ss").glob("*.usmap"), key=lambda f: f.stat().st_mtime)
            if not found:
                raise LayoutError(f"no usmap in {cfg.win64 / 'ue4ss'}")
            args.usmap = found[-1]
    print(f"usmap {args.usmap.name}")
    if not args.layouts.is_file():
        raise LayoutError(f"{args.layouts} missing: run unreal/Scripts/write_layouts.py in the editor")
    editor, supers = read_editor_layouts(args.layouts)
    for line in fix_dir(args.cooked, editor, supers, read_usmap(args.usmap)):
        print(line)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except LayoutError as e:
        print(f"[ERROR] {e}", file=sys.stderr)
        sys.exit(1)
