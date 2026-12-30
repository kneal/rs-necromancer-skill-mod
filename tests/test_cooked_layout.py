"""tools/cooked_layout.py: cooked fields are renumbered from the editor's property order to the game's.

Our editor's engine and the game's engine order some classes differently: the game's StaticMeshComponent has one
more field (bPLAForceISMGrid) and its lights two more. Cooked (unversioned) data names fields by position only, so
without renumbering the game reads every mesh part's material and transform one slot off.
"""
import struct
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import cooked_layout as cl  # noqa: E402


# --- the unversioned header -------------------------------------------------------------------------------------

def test_header_from_our_cooked_mesh_reads_one_value_at_157():
    # The CDO's Mesh export in BP_Necromancy_OssuaryAltar (2026-12-29): skip 127, then skip 30 and one value.
    values, size = cl.read_header(bytes.fromhex("7f001e03") + b"\x09\x00\x00\x00")
    assert values == [(157, False)]
    assert size == 4


def test_header_build_matches_the_engine_bytes():
    assert cl.build_header([(157, False)]) == bytes.fromhex("7f001e03")
    assert cl.build_header([(2, False)]) == bytes.fromhex("0203")


@pytest.mark.parametrize("values", [
    [(0, False)],
    [(0, True), (1, False)],                                  # a zero mask of 2 bits: one byte
    [(i, i % 3 == 0) for i in range(12)],                     # 12 bits: two bytes
    [(i, i % 5 == 0) for i in range(40)],                     # 40 bits: two 32-bit words
    [(3, False), (300, True), (301, False), (700, False)],    # long skips split into fragments of 127
    [(i, False) for i in range(130)],                         # more than 127 values in a row
])
def test_header_round_trip(values):
    data = cl.build_header(values)
    assert cl.read_header(data + b"tail") == (values, len(data))


def test_fragments_without_zeroes_carry_no_mask_bits():
    # Two fragments: the first has a zero, the second none. Only the first's values are in the mask.
    data = cl.build_header([(0, True), (1, False), (200, False)])
    frags = [struct.unpack_from("<H", data, o)[0] for o in (0, 2, 4)]
    assert frags[0] & 0x80 and not frags[-1] & 0x80
    assert len(data) == 6 + 1


def test_empty_header_stays_as_it_is():
    original = struct.pack("<H", 127 | 0x100)
    assert cl.read_header(original) == ([], 2)
    assert cl.remap_header(original, [0] * 200) == original


# --- mapping editor order to game order -------------------------------------------------------------------------

EDITOR_SMC = [("StaticMeshComponent", "StaticMesh"), ("MeshComponent", "OverrideMaterials"),
              ("SceneComponent", "AttachParent")]
GAME_SMC = [("StaticMeshComponent", "StaticMesh"), ("StaticMeshComponent", "bPLAForceISMGrid"),
            ("MeshComponent", "OverrideMaterials"), ("SceneComponent", "AttachParent")]


def test_mapping_follows_names_past_the_game_only_field():
    assert cl.index_map(EDITOR_SMC, GAME_SMC) == [0, 2, 3]


def test_mapping_ignores_name_case():
    # The usmap spells some names differently (bOverrideMinLod, intensity); FNames compare without case.
    assert cl.index_map([("LightComponentBase", "Intensity")], [("LightComponentBase", "intensity")]) == [0]


def test_mapping_keeps_static_array_elements_in_order():
    editor = [("A", "Slots"), ("A", "Slots"), ("A", "After")]
    game = [("A", "New"), ("A", "Slots"), ("A", "Slots"), ("A", "After")]
    assert cl.index_map(editor, game) == [1, 2, 3]


def test_mapping_finds_a_field_the_game_keeps_in_another_class():
    # Our stand-in Rune Altar owns DefaultSceneRoot itself; the game's keeps it on BP_BaseBuilding_PropBase_C.
    editor = [("BP_Crafting_Rune_Altar_C", "DefaultSceneRoot"), ("Actor", "RootComponent")]
    game = [("BP_Crafting_Rune_Altar_C", "CraftingStation"), ("BP_BaseBuilding_PropBase_C", "DefaultSceneRoot"),
            ("Actor", "RootComponent")]
    assert cl.index_map(editor, game) == [1, 2]


def test_mapping_refuses_a_field_the_game_lacks():
    with pytest.raises(cl.LayoutError, match="Missing"):
        cl.index_map([("A", "Missing")], [("A", "Other")])


def test_mapping_refuses_a_change_of_order():
    with pytest.raises(cl.LayoutError, match="order"):
        cl.index_map([("A", "x"), ("A", "y")], [("A", "y"), ("A", "x")])


def test_remap_header_moves_values_past_the_new_field():
    old = cl.build_header([(0, False), (1, True), (2, False)])
    assert cl.read_header(cl.remap_header(old, [0, 2, 3]))[0] == [(0, False), (2, True), (3, False)]


# --- layouts: the editor's dump and the game's usmap ---------------------------------------------------------------

def test_editor_layouts_file(tmp_path):
    p = tmp_path / "editor_layouts.txt"
    p.write_text("## Mine_C : Base_C\n0 Mine_C Part\n1 Base_C Root\n## Base_C : None\n0 Base_C Root\n",
                 encoding="utf-8")
    layouts, supers = cl.read_editor_layouts(p)
    assert layouts["Mine_C"] == [("Mine_C", "Part"), ("Base_C", "Root")]
    assert supers == {"Mine_C": "Base_C", "Base_C": None}


def _usmap(tmp_path, structs, enums=()):
    """A version-4 usmap: structs is [(name, super, [(field, type_code, extra)])], enums [(name, [value names])]."""
    names = []

    def n(s):
        if s not in names:
            names.append(s)
        return names.index(s)

    body = b""
    for name, sup, fields in structs:
        body += struct.pack("<IIHH", n(name), n(sup) if sup else 0xFFFFFFFF, len(fields), len(fields))
        for i, (field, code, extra) in enumerate(fields):
            body += struct.pack("<HBIB", i, 1, n(field), code)
            if code == 9:                                   # Struct: its name
                body += struct.pack("<I", n(extra))
    enum_block = struct.pack("<I", len(enums))
    for name, values in enums:
        enum_block += struct.pack("<IH", n(name), len(values))
        enum_block += b"".join(struct.pack("<qI", i, n(v)) for i, v in enumerate(values))
    blob = struct.pack("<I", len(names)) + b"".join(struct.pack("<H", len(s)) + s.encode() for s in names)
    blob += enum_block + struct.pack("<I", len(structs)) + body
    p = tmp_path / "game.usmap"
    p.write_bytes(struct.pack("<HB", 0x30C4, 4) + struct.pack("<iBII", 0, 0, len(blob), len(blob)) + blob)
    return p


def test_usmap_chain_puts_own_fields_first(tmp_path):
    game = cl.read_usmap(_usmap(tmp_path, [("Base", None, [("Root", 4, None)]),
                                           ("Child", "Base", [("Part", 4, None), ("Where", 9, "Vector")])]))
    assert game.layout("Child") == [("Child", "Part"), ("Child", "Where"), ("Base", "Root")]
    assert game.field_type("Child", 1) == ("Struct", "Vector")


def test_usmap_enums_are_skipped(tmp_path):
    # Regression (2026-12-29): reading past the enums once lost their values' bytes and misread every struct.
    game = cl.read_usmap(_usmap(tmp_path, [("Base", None, [("Root", 4, None)])],
                                enums=[("EMobility", ["Static", "Movable"]), ("ESide", ["Left"])]))
    assert game.layout("Base") == [("Base", "Root")]


def test_our_class_takes_its_own_fields_from_the_editor_and_the_rest_from_the_game(tmp_path):
    game = cl.read_usmap(_usmap(tmp_path, [("Actor", None, [("RootComponent", 4, None)]),
                                           ("Rune_C", "Actor", [("UberGraphFrame", 4, None)])]))
    editor = {"Ours_C": [("Ours_C", "Pillar"), ("Actor", "RootComponent")]}
    assert cl.game_layout("Ours_C", editor, {"Ours_C": "Rune_C"}, game) == [
        ("Ours_C", "Pillar"), ("Rune_C", "UberGraphFrame"), ("Actor", "RootComponent")]


# --- whole packages -----------------------------------------------------------------------------------------------

def _package(names, imports, exports):
    """A cooked unversioned package as cooked_layout.Package reads it.

    imports: object names; exports: [(class index, name, payload bytes)]. Returns (uasset, uexp)."""
    def fstr(s):
        return struct.pack("<i", len(s) + 1) + s.encode() + b"\0"

    name_block = b"".join(fstr(n) + b"\0\0\0\0" for n in names)
    head = struct.pack("<Ii", cl.PACKAGE_TAG, -9) + struct.pack("<iiii", 864, 0, 0, 0) + b"\0" * 20
    head += struct.pack("<i", 0) + struct.pack("<i", 0) + fstr("/Game/Mods/Necromancy/Test")
    head += struct.pack("<I", cl.PKG_FILTER_EDITOR_ONLY | cl.PKG_UNVERSIONED_PROPERTIES)
    fixed_at = len(head)
    head += b"\0" * (10 * 4) + b"\0" * 8 + b"\0" * 16            # counts, then BulkDataStartOffset, then padding
    name_offset = len(head)
    import_offset = name_offset + len(name_block)
    export_offset = import_offset + 32 * len(imports)
    ua = bytearray(head + name_block)
    for name in imports:
        ua += b"\0" * 20 + struct.pack("<ii", names.index(name), 0) + b"\0" * 4
    ua_len = export_offset + 96 * len(exports)
    offset = ua_len
    for cls, name, data in exports:
        entry = bytearray(96)
        struct.pack_into("<i", entry, 0, cls)
        struct.pack_into("<ii", entry, 16, names.index(name), 0)
        struct.pack_into("<qq", entry, 28, len(data), offset)
        ua += entry
        offset += len(data)
    ue = b"".join(d for _, _, d in exports) + struct.pack("<I", cl.PACKAGE_TAG)
    struct.pack_into("<10i", ua, fixed_at, len(names), name_offset, 0, 0, 0, 0, len(exports), export_offset,
                     len(imports), import_offset)
    struct.pack_into("<q", ua, fixed_at + 40, len(ua) + len(ue) - 4)
    return bytes(ua), ue


GAME_STRUCTS = [
    ("SceneComponent", None, [("AttachParent", 4, None)]),
    ("MeshComponent", "SceneComponent", [("OverrideMaterials", 4, None)]),
    ("StaticMeshComponent", "MeshComponent", [("StaticMesh", 4, None), ("bPLAForceISMGrid", 1, None)]),
]
EDITOR = {"StaticMeshComponent": [("StaticMeshComponent", "StaticMesh"), ("MeshComponent", "OverrideMaterials"),
                                  ("SceneComponent", "AttachParent")],
          "SceneComponent": [("SceneComponent", "AttachParent")]}
SUPERS = {"StaticMeshComponent": "MeshComponent", "SceneComponent": None}


def _two_part_package():
    part = cl.build_header([(0, False), (2, False)]) + b"MESH" + b"ROOT" + b"\0\0\0\0"
    root = cl.build_header([(0, False)]) + b"NONE"
    return _package(["StaticMeshComponent", "SceneComponent", "Pillar", "Root"],
                    ["StaticMeshComponent", "SceneComponent"],
                    [(-1, "Pillar", part), (-2, "Root", root)])


def test_package_rewrite_moves_fields_and_shifts_what_follows(tmp_path):
    game = cl.read_usmap(_usmap(tmp_path, GAME_STRUCTS))
    pkg = cl.Package(*_two_part_package())
    assert [pkg.class_name(e) for e in pkg.exports] == ["StaticMeshComponent", "SceneComponent"]
    headers, notes = cl.fix_package(pkg, EDITOR, SUPERS, game)
    assert list(headers) == [0] and "Pillar" in notes[0]
    ua, ue = pkg.rewrite(headers)
    new = cl.Package(ua, ue)
    pillar, root = new.exports
    assert cl.read_header(new.payload(pillar))[0] == [(0, False), (3, False)]
    assert new.payload(pillar).endswith(b"MESHROOT\0\0\0\0")
    assert new.payload(root) == cl.build_header([(0, False)]) + b"NONE"
    assert root["offset"] == pillar["offset"] + pillar["size"]
    assert struct.unpack_from("<q", ua, new.bulk_at)[0] == len(ua) + len(ue) - 4
    assert ue.endswith(struct.pack("<I", cl.PACKAGE_TAG))


def test_fix_dir_renumbers_once(tmp_path):
    game = cl.read_usmap(_usmap(tmp_path, GAME_STRUCTS))
    cooked = tmp_path / "cooked"
    cooked.mkdir()
    ua, ue = _two_part_package()
    (cooked / "BP.uasset").write_bytes(ua)
    (cooked / "BP.uexp").write_bytes(ue)
    assert "1 export(s) renumbered" in cl.fix_dir(cooked, EDITOR, SUPERS, game)[0]
    fixed = (cooked / "BP.uexp").read_bytes()
    assert cl.fix_dir(cooked, EDITOR, SUPERS, game)[0].endswith("already fixed")
    assert (cooked / "BP.uexp").read_bytes() == fixed


def test_a_value_of_a_struct_whose_layout_differs_stops_the_run(tmp_path):
    structs = [("Inner", None, [("A", 4, None), ("New", 4, None)]),
               ("SceneComponent", None, [("Where", 9, "Inner")])]
    game = cl.read_usmap(_usmap(tmp_path, structs))
    editor = {"SceneComponent": [("SceneComponent", "Where")], "Inner": [("Inner", "A")]}
    pkg = cl.Package(*_package(["SceneComponent", "Root"], ["SceneComponent"],
                               [(-1, "Root", cl.build_header([(0, False)]) + b"xxxx")]))
    with pytest.raises(cl.LayoutError, match="Where"):
        cl.fix_package(pkg, editor, {"SceneComponent": None}, game)
