#!/usr/bin/env python3
"""Generate the 16 hammock colours + rope-and-nail content deterministically.

Hammocks ride the vanilla bed template (`minecraft:<colour>_bed`) with the
`_bed` suffix the pin's sleep path requires, and hang only between a partnered
`rope_and_nail` pair through the placement hook in `src/lib.rs` (which answers
for the whole `<colour>_hammock_bed` family). The rope rides the
`minecraft:ladder` template (facing/waterlogged) with upstream's own
`supporting` boolean declared on top: the ladder's wall-only placement and its
real waterlogged property are upstream's rope rules, and `supporting` is the
state the hammock placement sets and the rope's part clears. Recipes use the concrete vanilla members of upstream's
`c:strings` / `c:rods/wooden` / `c:dyes/<colour>` tags (string / stick /
`minecraft:<colour>_dye`), as the dyed-bag slice did. Item icons are the LGPL
jar's `assets/comforts/textures/item/hammock_<colour>.png`, copied to
`<colour>_hammock_bed.png` beside this script's output. Run from the port root:

    python3 tools/gen_hammock.py [--check]
"""
import hashlib
import json
import sys
import zipfile
from pathlib import Path

PORT = Path(__file__).resolve().parent.parent
JAR = PORT.parent / "_shared/evidence/comforts/carry-work/comforts-neoforge-9.0.5+1.21.1.jar"
ROPE = "rope_and_nail"
COLOURS = "white orange magenta light_blue yellow lime pink gray light_gray cyan purple blue brown green red black".split()
HAMMOCKS = [f"{c}_hammock_bed" for c in COLOURS]
DISPLAY = {c: c.replace("_", " ").title() for c in COLOURS}

# sha256 of the jar's hammock_<colour>.png item icons, so --check is honest on a
# machine without the jar (the hosted test branch carries neither jar nor PNG source).
ICON_SHA = {
    "white": "4a82c8f42c23fb0a1e31cdd8d8453b62308848ca10364666213536d882edad09",
    "orange": "cf0c9eecb314d28d907b3fcd0e2db77c06e3d395e2e669a1dbaa755d143d1c5f",
    "magenta": "a7edd493988d9a8573a8feeb2c22a5636ab77850df7b60dbed097285c741b0ad",
    "light_blue": "7fff687b89c8ec3cb4852ef4fe84c884f003e74a26748c6d46b34bc323af9ee2",
    "yellow": "0a8a6f1f9bd8e13ecdacd96317cd83785e6893891442a4308909b12cec0d6536",
    "lime": "6b16f9cb85d799996b233716dfb9f8a0660f2a9ca7a11e830037269d463349c6",
    "pink": "1ff4c5ac821acbba307cc7f414b5a08f2e48eba76faa4e8d4eedbc8074447662",
    "gray": "1604242dc13033c6bed23a7b989877b066f48c18b566d57434e1780bdbb7710f",
    "light_gray": "ad53f9f326e724d289e1fa8594b6aa2afc4a1d5a4519db693808a44496e4f2cb",
    "cyan": "f25315cc81187d47e96a642aa4536ea6209c3fbd430fe3251d995ab8f58ff1ea",
    "purple": "1a96649b2bdf8498ebb51358b70c9ff6b3a744072db1ff39ae921666c3a8ed68",
    "blue": "e995711e90343fe382dd6841c62420dac1358aa632b270c07f70f56c56543606",
    "brown": "412c74a534cea1e26d10ad9c0ec99d8a553aff6614036edac99e0a161fb3c5d8",
    "green": "3d5dfa44ce549ac0d2f688e102ccf1a798561daaba6911abd81b67e9595a249f",
    "red": "fad79935e05f51dd8a223c558b3ef9a5fd33acbc33855bc57a4152e95ff3c4f2",
    "black": "ad073cb3f716ac0f7c30be06850ea24d9d5aa027c1b5061b3250fbb241884c36",
}

LANG_ADD = {
    f"block.comforts.{cid}": f"{DISPLAY[c]} Hammock"
    for c, cid in zip(COLOURS, HAMMOCKS, strict=True)
} | {
    f"item.comforts.{cid}": f"{DISPLAY[c]} Hammock"
    for c, cid in zip(COLOURS, HAMMOCKS, strict=True)
} | {
    f"block.comforts.{ROPE}": "Rope and Nail",
    f"item.comforts.{ROPE}": "Rope and Nail",
    "block.comforts.hammock.no_rope": "You must hang the hammock on a pair of rope and nail",
    "block.comforts.hammock.missing_rope":
        "There must also be a rope and nail on the other end to hang the hammock",
    "block.comforts.hammock.no_space": "There is not enough space to fit the hammock",
}


ROPE_S = f"{ROPE}_s"
# The jar's two rope models and its nail texture (sha256), the source of the
# plain and the supporting-state model. --check verifies the delivered files
# against the generated models' digests instead (no jar on the hosted test
# branch).
JAR_MODEL_SHA = {
    ROPE: "6e2eb0b3bda1256457e212a566d5efe5571efd6e4fe64cf0256316352b1e5161",
    ROPE_S: "92775cb20ae6d1692ee5913ca8de8c8cf5aa9e08dc91380d66520bc9aa68491f",
}
JAR_NAIL_SHA = "cd628c952ca974c651969a20831703a18cbc20f01ec70249eb7bacb096e97645"
# sha256 of json.dumps(jar model with the 26.3 lead-knot path, indent=2) + "\n".
MODEL_SHA = {
    ROPE: "b1d1591a5762783e6cfa0840a76cf4a73c3d50883eafe0d0f5f2f622fcf2e237",
    ROPE_S: "49345e2193f6dd2a0089e4c775991a785905388daa848e44601a49504db16526",
}
# 26.3 moved entity textures into per-entity folders; the 1.21.1 jar's
# minecraft:entity/lead_knot resolves to nothing here (the file is
# entity/lead_knot/lead_knot.png), so the carried models name the real path.
LEAD_KNOT = "minecraft:entity/lead_knot/lead_knot"
# The jar blockstate's own y rotations, identical for both models: the nail
# sits on the unrotated model's north side, so facing=north turns it 180, east
# 270, south none and west 90. Re-read from the jar at generation time.
JAR_ROPE_TURNS = {"north": 180, "east": 270, "south": None, "west": 90}


def file_sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def carry_rope_models(a: Path) -> None:
    """Carry the jar's plain and supporting rope models and the nail texture, reproducibly."""
    nail = a / "textures/block/nail.png"
    models = {name: (JAR_MODEL_SHA[name], MODEL_SHA[name]) for name in (ROPE, ROPE_S)}
    if "--check" in sys.argv:
        wanted = [(nail, JAR_NAIL_SHA)] + [
            (a / f"models/block/{name}.json", text_sha)
            for name, (_, text_sha) in models.items()
        ]
        for path, want in wanted:
            if not path.exists() or file_sha(path) != want:
                raise SystemExit(f"CHECK FAIL: {path} is missing or differs (regenerate)")
        return
    with zipfile.ZipFile(JAR) as jar:
        nail_png = jar.read("assets/comforts/textures/block/nail.png")
        raws = {name: jar.read(f"assets/comforts/models/block/{name}.json") for name in models}
        jar_state = json.loads(jar.read(f"assets/comforts/blockstates/{ROPE}.json"))
    if hashlib.sha256(nail_png).hexdigest() != JAR_NAIL_SHA:
        raise SystemExit("the jar's nail.png no longer matches the recorded sha")
    for facing, turns in JAR_ROPE_TURNS.items():
        for supporting in ("false", "true"):
            key = f"facing={facing},supporting={supporting},waterlogged=false"
            if jar_state["variants"][key].get("y") != turns:
                raise SystemExit(f"the jar's {ROPE} blockstate no longer maps {key} to {turns}")
    for name, (jar_sha, text_sha) in models.items():
        raw = raws[name]
        if hashlib.sha256(raw).hexdigest() != jar_sha:
            raise SystemExit(f"the jar's {name}.json no longer matches the recorded sha")
        model = json.loads(raw)
        for key, value in model["textures"].items():
            if value == "minecraft:entity/lead_knot":
                model["textures"][key] = LEAD_KNOT
        text = json.dumps(model, indent=2) + "\n"
        if hashlib.sha256(text.encode()).hexdigest() != text_sha:
            raise SystemExit(f"the generated {name} model drifted from the recorded sha")
        (a / f"models/block/{name}.json").write_text(text)
        print("wrote", (a / f"models/block/{name}.json").relative_to(PORT))
    if not nail.exists() or nail.read_bytes() != nail_png:
        nail.write_bytes(nail_png)
        print("wrote", nail.relative_to(PORT))


def rope_blockstate() -> dict:
    """Every facing x supporting x waterlogged rope variant.

    Both models are the jar's, drawn with the nail on the block's north side
    when unrotated, so both states carry the jar blockstate's own rotations
    (north 180, east 270, south none, west 90).
    """
    variants = {}
    for facing in ("north", "east", "south", "west"):
        for state, model in (("false", ROPE), ("true", ROPE_S)):
            for waterlogged in ("false", "true"):
                variant = {"model": f"comforts:block/{model}"}
                if JAR_ROPE_TURNS[facing] is not None:
                    variant["y"] = JAR_ROPE_TURNS[facing]
                variants[f"facing={facing},supporting={state},waterlogged={waterlogged}"] = variant
    return {"variants": variants}


def dump(path: Path, obj) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    text = json.dumps(obj, indent=2) + "\n"
    if "--check" in sys.argv:
        if not path.exists() or path.read_text() != text:
            raise SystemExit(f"CHECK FAIL: {path} differs (regenerate)")
        return
    path.write_text(text)
    print("wrote", path.relative_to(PORT))


def bed_blockstate(cid: str) -> dict:
    variants = {}
    for facing, y in (("north", None), ("east", 90), ("south", 180), ("west", 270)):
        for part in ("foot", "head"):
            v = {"model": f"comforts:block/{cid}_{part}"}
            if y is not None:
                v["y"] = y
            variants[f"facing={facing},part={part}"] = v
    return {"variants": variants}


def cloth_model(colour: str) -> dict:
    face = {f: {"texture": "#bed"} for f in ("down", "up", "north", "south", "west", "east")}
    face["down"]["cullface"] = "down"
    return {
        "textures": {"particle": f"minecraft:block/{colour}_wool",
                     "bed": f"minecraft:block/{colour}_wool"},
        "elements": [{"from": [1.0, 0.0, 1.0], "to": [15.0, 1.0, 15.0], "faces": face}],
    }


def rope_shapes() -> dict:
    return {"properties": ["facing"], "values": {
        "north": [[0.375, 0.0, 0.75, 0.625, 0.5, 1.0]],
        "south": [[0.375, 0.0, 0.0, 0.625, 0.5, 0.25]],
        "east": [[0.0, 0.0, 0.375, 0.25, 0.5, 0.625]],
        "west": [[0.75, 0.0, 0.375, 1.0, 0.5, 0.625]],
    }}


def head_only_loot(cid: str) -> dict:
    return {
        "type": "minecraft:block",
        "pools": [{"condition": {"type": "minecraft:survives_explosion"},
                   "entries": [{"type": "minecraft:item",
                                "condition": {"type": "minecraft:match_block",
                                              "blocks": f"comforts:{cid}",
                                              "state": {"part": "head"}},
                                "name": f"comforts:{cid}"}],
                   "rolls": 1}],
        "random_sequence": f"comforts:blocks/{cid}"}


def copy_icon(colour: str) -> None:
    cid = f"{colour}_hammock_bed"
    target = PORT / "assets/comforts/textures/item" / f"{cid}.png"
    if "--check" in sys.argv:
        if not target.exists():
            raise SystemExit(f"CHECK FAIL: {target} is missing (regenerate)")
        got = hashlib.sha256(target.read_bytes()).hexdigest()
        if got != ICON_SHA[colour]:
            raise SystemExit(f"CHECK FAIL: {target} sha256 {got} != jar's {ICON_SHA[colour]}")
        return
    with zipfile.ZipFile(JAR) as jar:
        data = jar.read(f"assets/comforts/textures/item/hammock_{colour}.png")
    if hashlib.sha256(data).hexdigest() != ICON_SHA[colour]:
        raise SystemExit(f"the jar's hammock_{colour}.png no longer matches the recorded sha")
    target.parent.mkdir(parents=True, exist_ok=True)
    if not target.exists() or target.read_bytes() != data:
        target.write_bytes(data)
        print("wrote", target.relative_to(PORT))


def main() -> None:
    A = PORT / "assets/comforts"
    D = PORT / "data/comforts"
    for colour, cid in zip(COLOURS, HAMMOCKS, strict=True):
        copy_icon(colour)
        dump(D / "horizon/block" / f"{cid}.json", {
            "template": f"minecraft:{colour}_bed",
            "properties": {"hardness": 0.1, "explosion_resistance": 0.1, "requires_tool": False,
                           "sounds": f"minecraft:{colour}_wool", "occludes": False},
            "shapes": {"default": [[0.0625, 0.0, 0.0625, 0.9375, 0.0625, 0.9375]]},
            "collision_shapes": {"default": [[0.0625, 0.0, 0.0625, 0.9375, 0.0625, 0.9375]]},
            "item": True})
        dump(A / "blockstates" / f"{cid}.json", bed_blockstate(cid))
        for part in ("foot", "head"):
            dump(A / "models/block" / f"{cid}_{part}.json", cloth_model(colour))
        dump(A / "models/item" / f"{cid}.json",
             {"parent": "minecraft:item/generated",
              "textures": {"layer0": f"comforts:item/{cid}"}})
        dump(A / "items" / f"{cid}.json",
             {"model": {"type": "minecraft:model", "model": f"comforts:item/{cid}"}})
        dump(D / "loot_table/blocks" / f"{cid}.json", head_only_loot(cid))
        dump(D / "recipe" / f"{cid}.json", {
            "type": "minecraft:crafting_shaped", "category": "misc", "group": "comforts:hammock",
            "key": {"#": f"minecraft:{colour}_wool", "S": "minecraft:string",
                    "X": "minecraft:stick"},
            "pattern": [" X ", "S#S", " X "],
            "result": {"count": 1, "id": f"comforts:{cid}"}})
        others = [f"comforts:{o}" for o in HAMMOCKS if o != cid]
        dump(D / "recipe" / f"dye_{cid}.json", {
            "type": "minecraft:crafting_shapeless", "category": "building",
            "group": "comforts:hammock",
            "ingredients": [f"minecraft:{colour}_dye", others],
            "result": {"count": 1, "id": f"comforts:{cid}"}})
        # crafting/placement proofs live in tools/e2e.sh phases H/H2 (hosted-safe)

    dump(D / "horizon/block" / f"{ROPE}.json", {
        "template": "minecraft:ladder",
        "properties": {"hardness": 0.2, "explosion_resistance": 0.2, "requires_tool": False,
                       "sounds": "minecraft:iron_block", "occludes": False},
        "state_properties": {"supporting": {"type": "boolean"}},
        "shapes": rope_shapes(),
        "collision_shapes": rope_shapes(),
        "item": True})
    # The ladder template carries facing + waterlogged, and the declaration adds
    # `supporting`: every state needs its variant, and each state draws its own
    # jar model (plain `rope_and_nail`, supporting `rope_and_nail_s`).
    dump(A / "blockstates" / f"{ROPE}.json", rope_blockstate())
    carry_rope_models(A)
    dump(A / "models/item" / f"{ROPE}.json",
         {"parent": "minecraft:item/generated",
          "textures": {"layer0": f"comforts:item/{ROPE}"}})
    dump(A / "items" / f"{ROPE}.json",
         {"model": {"type": "minecraft:model", "model": f"comforts:item/{ROPE}"}})
    dump(D / "loot_table/blocks" / f"{ROPE}.json", {
        "type": "minecraft:block",
        "pools": [{"condition": {"type": "minecraft:survives_explosion"},
                   "entries": [{"type": "minecraft:item", "name": f"comforts:{ROPE}"}],
                   "rolls": 1}],
        "random_sequence": f"comforts:blocks/{ROPE}"})
    dump(D / "recipe" / f"{ROPE}.json", {
        "type": "minecraft:crafting_shaped", "category": "misc",
        "group": "comforts:rope_and_nail",
        "key": {"A": "minecraft:string", "X": "minecraft:iron_ingot"},
        "pattern": ["AA ", "AX ", "  A"],
        "result": {"count": 2, "id": f"comforts:{ROPE}"}})
    for kind in ("block", "item"):
        dump(D / f"tags/{kind}/hammocks.json",
             {"values": [f"comforts:{h}" for h in HAMMOCKS]})

    # lang + creative tab merges (verified in --check mode too)
    lang_p = A / "lang/en_us.json"
    lang = json.loads(lang_p.read_text())
    merged = {**lang, **LANG_ADD}
    tab_p = D / "horizon/creative_tab/comforts.json"
    tab = json.loads(tab_p.read_text())
    family = {f"comforts:{h}" for h in HAMMOCKS} | {f"comforts:{ROPE}"}
    items = [i for i in tab["items"] if i not in family]
    items += [f"comforts:{h}" for h in HAMMOCKS] + [f"comforts:{ROPE}"]
    tab["items"] = items
    if "--check" in sys.argv:
        if merged != lang:
            raise SystemExit("CHECK FAIL: en_us.json lacks the hammock/rope keys")
        if tab_p.read_text() != json.dumps(tab, indent=2) + "\n":
            raise SystemExit("CHECK FAIL: creative tab differs (regenerate)")
    else:
        lang_p.write_text(json.dumps(merged, indent=2) + "\n")
        tab_p.write_text(json.dumps(tab, indent=2) + "\n")
        print("merged lang + creative tab")
    print("hammocks + rope generated for:", ", ".join(COLOURS))


if __name__ == "__main__":
    main()
