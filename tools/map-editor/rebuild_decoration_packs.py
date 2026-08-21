#!/usr/bin/env python3
import json
import shutil
import struct
import sys
import zipfile
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DOWNLOADS = ROOT / "downloaded-ressources"
MODELS = ROOT / "assets" / "models"
ICONS = ROOT / "tools" / "map-editor" / "icons" / "decorations"
MANIFEST = ROOT / "tools" / "map-editor" / "decoration_models.json"

KEEP_PACKS = {"mini_arena", "nature_kit"}

KENNEY = [
    {
        "zip": "kenney_mini-dungeon.zip",
        "pack": "mini_dungeon",
        "dest": "kenney_mini_dungeon",
        "floor": ("dirt", "floor", "floor-detail", "stones"),
        "floor_prefixes": ("floor",),
    },
    {
        "zip": "kenney_modular-dungeon-kit_1.0.zip",
        "pack": "modular_dungeon",
        "dest": "kenney_modular_dungeon",
        "floor": (),
        "floor_prefixes": ("template-floor",),
    },
    {
        "zip": "kenney_modular-cave-kit_1.0.zip",
        "pack": "modular_cave",
        "dest": "kenney_modular_cave",
        "floor": (),
        "floor_prefixes": ("template-floor",),
    },
    {
        "zip": "kenney_graveyard-kit_5.0.zip",
        "pack": "graveyard",
        "dest": "kenney_graveyard",
        "floor": ("road",),
        "floor_prefixes": (),
    },
    {
        "zip": "kenney_pirate-kit.zip",
        "pack": "pirate",
        "dest": "kenney_pirate",
        "floor": (
            "hole",
            "grass",
            "grass-patch",
            "patch-grass",
            "patch-grass-foliage",
            "patch-sand",
            "patch-sand-foliage",
            "platform",
            "platform-planks",
        ),
        "floor_prefixes": ("patch-",),
    },
]


def is_floor(name, floor, prefixes):
    if name in floor:
        return True
    return any(name.startswith(p) for p in prefixes)


def label_for(name):
    return name.replace("_", " ").replace("-", " ").strip().title()


def write_png(path, rgb, size=64):
    r, g, b = rgb

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    raw = b"".join(b"\x00" + bytes((r, g, b)) * size for _ in range(size))
    ihdr = struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def hash_rgb(name):
    h = zlib.crc32(name.encode()) & 0xFFFFFFFF
    return (40 + (h & 0x7F), 40 + ((h >> 8) & 0x7F), 40 + ((h >> 16) & 0x7F))


def extract_member(zf, member, dest):
    dest.parent.mkdir(parents=True, exist_ok=True)
    with zf.open(member) as src, open(dest, "wb") as out:
        out.write(src.read())


def convert_gltf_to_glb(gltf_path, out_path):
    src = Path(gltf_path)
    gltf = json.loads(src.read_text())
    blob = bytearray()

    def append_padded(data):
        start = len(blob)
        blob.extend(data)
        blob.extend(b"\x00" * ((4 - (len(data) % 4)) % 4))
        return start, len(data)

    offsets = []
    for buf in gltf.get("buffers", []):
        uri = buf.get("uri")
        if not uri:
            raise ValueError(f"buffer without uri in {gltf_path}")
        if uri.startswith("data:"):
            import base64
            data = base64.b64decode(uri.split(",", 1)[1])
        else:
            data = (src.parent / uri).read_bytes()
        start, _length = append_padded(data)
        offsets.append(start)

    for bv in gltf.get("bufferViews", []):
        bi = bv.get("buffer", 0)
        bv["byteOffset"] = bv.get("byteOffset", 0) + offsets[bi]
        bv["buffer"] = 0

    for img in gltf.get("images", []):
        uri = img.get("uri")
        if not uri:
            continue
        if uri.startswith("data:"):
            import base64
            header, b64 = uri.split(",", 1)
            data = base64.b64decode(b64)
            mime = "image/jpeg" if "jpeg" in header else "image/png"
        else:
            data = (src.parent / uri).read_bytes()
            mime = "image/jpeg" if uri.lower().endswith((".jpg", ".jpeg")) else "image/png"
        start, length = append_padded(data)
        gltf.setdefault("bufferViews", []).append({"buffer": 0, "byteOffset": start, "byteLength": length})
        img.pop("uri", None)
        img["bufferView"] = len(gltf["bufferViews"]) - 1
        img["mimeType"] = mime

    gltf["buffers"] = [{"byteLength": len(blob)}]
    json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    json_bytes += b" " * ((4 - (len(json_bytes) % 4)) % 4)
    bin_pad = (4 - (len(blob) % 4)) % 4
    blob.extend(b"\x00" * bin_pad)
    total = 12 + 8 + len(json_bytes) + 8 + len(blob)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_bytes(
        struct.pack("<4sII", b"glTF", 2, total)
        + struct.pack("<I4s", len(json_bytes), b"JSON")
        + json_bytes
        + struct.pack("<I4s", len(blob), b"BIN\x00")
        + bytes(blob)
    )


def import_kenney(spec):
    zpath = DOWNLOADS / spec["zip"]
    dest = MODELS / spec["dest"]
    icon_dir = ICONS / spec["pack"]
    dest.mkdir(parents=True, exist_ok=True)
    icon_dir.mkdir(parents=True, exist_ok=True)
    entries = []
    with zipfile.ZipFile(zpath) as zf:
        names = zf.namelist()
        if "License.txt" in names:
            extract_member(zf, "License.txt", dest / "License.txt")
        for n in names:
            if n.endswith("Models/GLB format/Textures/colormap.png"):
                extract_member(zf, n, dest / "Textures" / "colormap.png")
        glbs = sorted(n for n in names if n.startswith("Models/GLB format/") and n.endswith(".glb") and n.count("/") == 2)
        for n in glbs:
            model_id = Path(n).stem
            extract_member(zf, n, dest / f"{model_id}.glb")
            preview = f"Previews/{model_id}.png"
            icon_rel = f"icons/decorations/{spec['pack']}/{model_id}.png"
            if preview in names:
                extract_member(zf, preview, icon_dir / f"{model_id}.png")
            else:
                write_png(icon_dir / f"{model_id}.png", hash_rgb(model_id))
            cat = "floor" if is_floor(model_id, spec["floor"], spec["floor_prefixes"]) else "prop"
            entries.append({"id": model_id, "label": label_for(model_id), "category": cat, "pack": spec["pack"], "icon": icon_rel})
    print(f"  {spec['pack']}: {len(entries)} models")
    return entries


def import_gltf_zip(zip_name, pack, dest_name, gltf_prefix, preview_prefix, license_name, floor_prefixes):
    zpath = DOWNLOADS / zip_name
    dest = MODELS / dest_name
    icon_dir = ICONS / pack
    dest.mkdir(parents=True, exist_ok=True)
    icon_dir.mkdir(parents=True, exist_ok=True)
    tmp = ROOT / ".tmp_pack_import" / pack
    if tmp.exists():
        shutil.rmtree(tmp)
    tmp.mkdir(parents=True)
    entries = []
    with zipfile.ZipFile(zpath) as zf:
        names = set(zf.namelist())
        if license_name in names:
            extract_member(zf, license_name, dest / "License.txt")
        gltfs = sorted(n for n in names if n.startswith(gltf_prefix) and n.endswith(".gltf"))
        needed = set()
        for n in gltfs:
            needed.add(n)
            gltf = json.loads(zf.read(n))
            base = n.rsplit("/", 1)[0]
            for collection_key in ("buffers", "images"):
                for item in gltf.get(collection_key, []) or []:
                    uri = item.get("uri")
                    if uri and not uri.startswith("data:"):
                        needed.add(f"{base}/{uri}")
        for n in needed:
            if n in names and not n.endswith("/"):
                rel = n[len(gltf_prefix):] if n.startswith(gltf_prefix) else Path(n).name
                extract_member(zf, n, tmp / rel)
        for n in gltfs:
            model_id = Path(n).stem
            rel = n[len(gltf_prefix):]
            convert_gltf_to_glb(tmp / rel, dest / f"{model_id}.glb")
            preview = f"{preview_prefix}{model_id}.png" if preview_prefix else None
            icon_rel = f"icons/decorations/{pack}/{model_id}.png"
            icon_path = icon_dir / f"{model_id}.png"
            if preview and preview in names:
                extract_member(zf, preview, icon_path)
            elif not icon_path.exists():
                write_png(icon_path, hash_rgb(model_id))
            cat = "floor" if is_floor(model_id, (), floor_prefixes) else "prop"
            entries.append({"id": model_id, "label": label_for(model_id), "category": cat, "pack": pack, "icon": icon_rel})
    shutil.rmtree(tmp, ignore_errors=True)
    print(f"  {pack}: {len(entries)} models")
    return entries


def main():
    if not DOWNLOADS.is_dir():
        print("missing downloaded-ressources", file=sys.stderr)
        sys.exit(1)
    print("Importing decoration packs…")
    new_entries = []
    for spec in KENNEY:
        new_entries.extend(import_kenney(spec))

    new_entries.extend(import_gltf_zip(
        "KayKit_Dungeon_Pack_1.1_FREE.zip",
        "kaykit_dungeon",
        "kaykit_dungeon",
        "KayKit_Dungeon_Pack_1.1_FREE/Assets/gltf/",
        None,
        "KayKit_Dungeon_Pack_1.1_FREE/License.txt",
        ("floor", "tile_"),
    ))
    new_entries.extend(import_gltf_zip(
        "Ultimate Fantasy RTS - Aug 2022-20260818T160047Z-1-001.zip",
        "fantasy_rts",
        "quaternius_fantasy_rts",
        "Ultimate Fantasy RTS - Aug 2022/glTF/",
        "Ultimate Fantasy RTS - Aug 2022/PNG/",
        "Ultimate Fantasy RTS - Aug 2022/License.txt",
        (),
    ))

    shutil.rmtree(ROOT / ".tmp_pack_import", ignore_errors=True)
    existing = json.loads(MANIFEST.read_text()) if MANIFEST.exists() else []
    kept = [e for e in existing if e.get("pack") in KEEP_PACKS]
    merged = kept + new_entries
    MANIFEST.write_text(json.dumps(merged, indent=2) + "\n")
    print(f"Wrote {len(merged)} entries ({len(kept)} kept, {len(new_entries)} new) to {MANIFEST}")


if __name__ == "__main__":
    main()
