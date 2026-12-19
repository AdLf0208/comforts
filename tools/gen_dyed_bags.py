#!/usr/bin/env python3
"""Generate the 15 dyed sleeping-bag content files (0.2.2) deterministically.

Each colour mirrors the white bag exactly, with the vanilla bed template and
wool of its colour, upstream's recipes (3-wool column; shapeless dye over any
other bag), head-only loot, lang names and creative-tab/tag membership. Ids are
`<colour>_sleeping_bed` (upstream `sleeping_bag_<colour>`), keeping the `_bed`
suffix the pin's bed path requires; `runtime::is_sleeping_bed` already matches
`comforts:*_bed`, so no Rust changes. Run from the port root:

    python3 tools/gen_dyed_bags.py [--check]
"""
import json
import sys
from pathlib import Path

PORT = Path(__file__).resolve().parent.parent
COLOURS = "orange magenta light_blue yellow lime pink gray light_gray cyan purple blue brown green red black".split()
ALL = ["sleeping_bed"] + [f"{c}_sleeping_bed" for c in COLOURS]
DISPLAY = {c: c.replace("_", " ").title() for c in COLOURS}


def dump(path: Path, obj) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    text = json.dumps(obj, indent=2) + "\n"
    if "--check" in sys.argv:
        if not path.exists() or path.read_text() != text:
            raise SystemExit(f"CHECK FAIL: {path} differs (regenerate)")
        return
    path.write_text(text)
    print("wrote", path.relative_to(PORT))


def blockstate(cid: str) -> dict:
    variants = {}
    for facing, y in (("north", None), ("east", 90), ("south", 180), ("west", 270)):
        for part in ("foot", "head"):
            v = {"model": f"comforts:block/{cid}_{part}"}
            if y is not None:
                v["y"] = y
            variants[f"facing={facing},part={part}"] = v
    return {"variants": variants}


def model(cid: str, colour: str, head: bool) -> dict:
    tex = {"particle": f"minecraft:block/{colour}_wool", "bed": f"minecraft:block/{colour}_wool"}
    elements = [{
        "from": [0.0, 0.0, 0.0], "to": [16.0, 3.0, 16.0],
        "faces": {f: {"texture": "#bed", **({"cullface": "down"} if f == "down" else {})}
                  for f in ("down", "up", "north", "south", "west", "east")},
    }]
    if head:
        tex["pillow"] = "minecraft:block/white_terracotta"
        elements.append({
            "from": [1.0, 3.0, 1.0], "to": [15.0, 5.0, 6.0],
            "faces": {f: {"texture": "#pillow"}
                      for f in ("down", "up", "north", "south", "west", "east")},
        })
    return {"textures": tex, "elements": elements}


def main() -> None:
    A = PORT / "assets/comforts"
    D = PORT / "data/comforts"
    for c in COLOURS:
        cid = f"{c}_sleeping_bed"
        dump(D / "horizon/block" / f"{cid}.json", {
            "template": f"minecraft:{c}_bed",
            "properties": {"hardness": 0.1, "explosion_resistance": 0.1, "requires_tool": False,
                           "sounds": f"minecraft:{c}_wool", "occludes": False},
            "shapes": {"default": [[0.0, 0.0, 0.0, 1.0, 0.1875, 1.0]]},
            "collision_shapes": {"default": [[0.0, 0.0, 0.0, 1.0, 0.1875, 1.0]]},
            "item": True})
        dump(A / "blockstates" / f"{cid}.json", blockstate(cid))
        dump(A / "models/block" / f"{cid}_head.json", model(cid, c, True))
        dump(A / "models/block" / f"{cid}_foot.json", model(cid, c, False))
        dump(A / "models/item" / f"{cid}.json",
             {"parent": "minecraft:item/generated", "textures": {"layer0": f"comforts:item/{cid}"}})
        dump(A / "items" / f"{cid}.json",
             {"model": {"type": "minecraft:model", "model": f"comforts:item/{cid}"}})
        dump(D / "loot_table/blocks" / f"{cid}.json", {
            "type": "minecraft:block",
            "pools": [{"condition": {"type": "minecraft:survives_explosion"},
                       "entries": [{"type": "minecraft:item",
                                    "condition": {"type": "minecraft:match_block",
                                                  "blocks": f"comforts:{cid}",
                                                  "state": {"part": "head"}},
                                    "name": f"comforts:{cid}"}],
                       "rolls": 1}],
            "random_sequence": f"comforts:blocks/{cid}"})
        dump(D / "recipe" / f"{cid}.json", {
            "type": "minecraft:crafting_shaped", "category": "misc",
            "group": "comforts:sleeping_bag", "key": {"#": f"minecraft:{c}_wool"},
            "pattern": [" # ", " # ", " # "],
            "result": {"count": 1, "id": f"comforts:{cid}"}})
        others = [f"comforts:{o}" for o in ALL if o != cid]
        dump(D / "recipe" / f"dye_{cid}.json", {
            "type": "minecraft:crafting_shapeless", "category": "building",
            "group": "comforts:sleeping_bag",
            "ingredients": [f"minecraft:{c}_dye", others],
            "result": {"count": 1, "id": f"comforts:{cid}"}})
        # crafting proofs live in tools/e2e.sh phase G3 (hosted-safe, no specs)
    # lang, creative tab, tags: merge into the white bag's files
    if "--check" not in sys.argv:
        lang_p = A / "lang/en_us.json"
        lang = json.loads(lang_p.read_text())
        for c in COLOURS:
            lang[f"block.comforts.{c}_sleeping_bed"] = f"{DISPLAY[c]} Sleeping Bag"
            lang[f"item.comforts.{c}_sleeping_bed"] = f"{DISPLAY[c]} Sleeping Bag"
        lang_p.write_text(json.dumps(lang, indent=2) + "\n")
        tab_p = D / "horizon/creative_tab/comforts.json"
        tab = json.loads(tab_p.read_text())
        tab["items"] = [f"comforts:{i}" for i in ALL]
        tab_p.write_text(json.dumps(tab, indent=2) + "\n")
        for kind in ("block", "item"):
            tag_p = D / f"tags/{kind}/sleeping_bags.json"
            tag_p.write_text(json.dumps(
                {"values": [f"comforts:{i}" for i in ALL]}, indent=2) + "\n")
    print("dyed bags generated for:", ", ".join(COLOURS))


if __name__ == "__main__":
    main()
