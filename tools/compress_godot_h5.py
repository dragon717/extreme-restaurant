# /// script
# requires-python = ">=3.9"
# dependencies = ["Pillow>=10", "fonttools[woff]>=4.50", "zstandard>=0.22"]
# ///
"""Re-encode media in the ten-hero Godot export without dropping scenes or animation data."""
from concurrent.futures import ThreadPoolExecutor
from io import BytesIO
import json
from pathlib import Path
import re
import shutil
import struct
import subprocess
import tempfile
import zipfile

from PIL import Image
import zstandard

from build_godot_h5 import ARCHIVE, FOLDER, LAUNCHER, OUTPUT
from build_lan_web import ROOT
from compact_resources import read_pack, texture, webp, write_pack


def picture(data, limit, quality):
    with Image.open(BytesIO(data)) as image:
        image.thumbnail((limit, limit), Image.Resampling.LANCZOS)
        return webp(image, quality)


def model(data):
    """Change only image payloads and offsets. Skins, geometry and keyframes retain their original bytes."""
    length, = struct.unpack_from("<I", data, 12)
    document = json.loads(data[20:20 + length])
    binary = data[28 + length:]
    image_views = {image["bufferView"] for image in document.get("images", [])}
    if not image_views:
        return data
    encoded = {}
    offsets = {}
    packed = bytearray()
    for index, view in enumerate(document["bufferViews"]):
        start = view.get("byteOffset", 0)
        raw = binary[start:start + view["byteLength"]]
        if index in image_views:
            if raw not in encoded:
                encoded[raw] = picture(raw, 384, 75)
            raw = encoded[raw]
        if raw not in offsets:
            packed.extend(bytes(-len(packed) % 4))
            offsets[raw] = len(packed)
            packed.extend(raw)
        view["byteOffset"] = offsets[raw]
        view["byteLength"] = len(raw)
    for image in document["images"]:
        image["mimeType"] = "image/webp"
    extension = "EXT_texture_webp"
    for material_texture in document.get("textures", []):
        if "source" in material_texture:
            material_texture.setdefault("extensions", {})[extension] = {"source": material_texture.pop("source")}
    for field in ("extensionsUsed", "extensionsRequired"):
        names = document.setdefault(field, [])
        if extension not in names:
            names.append(extension)
    document["buffers"][0]["byteLength"] = len(packed)
    metadata = json.dumps(document, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    metadata += b" " * (-len(metadata) % 4)
    packed.extend(bytes(-len(packed) % 4))
    return (struct.pack("<4sIII4s", b"glTF", 2, 28 + len(metadata) + len(packed), len(metadata), b"JSON")
            + metadata + struct.pack("<I4s", len(packed), b"BIN\0") + packed)


def actor(item):
    path, data = item
    if path.endswith(".glb"):
        return path, model(data)
    if Path(path).name in {"atlas.webp", "normal.webp", "cast.webp", "cast-normal.webp"}:
        # Halve both grid dimensions together so every animation frame remains square.
        with Image.open(BytesIO(data)) as image:
            size = tuple(max(1, value // 2) for value in image.size)
            return path, webp(image.resize(size, Image.Resampling.LANCZOS), 67)
    return path, picture(data, 800, 73)


def scene(data):
    # A Godot RSCC container is a seekable sequence of Zstandard frames.
    if data[:4] != b"RSCC":
        return data
    mode, old_block, size = struct.unpack_from("<III", data, 4)
    if mode != 2 or size < 65536:
        return data
    count = size // old_block + 1
    lengths = struct.unpack_from(f"<{count}I", data, 16)
    cursor = 16 + 4 * count
    decoder = zstandard.ZstdDecompressor()
    raw = bytearray()
    for length in lengths:
        raw.extend(decoder.decompress(data[cursor:cursor + length], max_output_size=old_block))
        cursor += length
    if len(raw) != size:
        raise ValueError("Invalid Godot resource size")
    block = 131072
    compressor = zstandard.ZstdCompressor(level=18)
    frames = [compressor.compress(raw[start:start + block]) for start in range(0, len(raw) + 1, block)]
    header = struct.pack("<4sIII", b"RSCC", mode, block, size)
    lengths = struct.pack(f"<{len(frames)}I", *(len(frame) for frame in frames))
    result = header + lengths + b"".join(frames) + data[cursor:]
    return result if len(result) < len(data) else data


def game_pack(source, output):
    # Both desktop and mobile import variants can share the same WebP-backed Godot texture.
    files = dict(read_pack(source))
    imports = {}
    for name, remap in files.items():
        if not name.endswith(".import"):
            continue
        asset = ROOT / name[:-7]
        if not asset.is_file() or asset.suffix.lower() == ".svg":
            continue
        for target in re.findall(r'res://([^"\n]+\.ctex)', remap.decode("utf-8")):
            if target in files:
                imports.setdefault(asset, []).append(target)

    def convert(asset_targets):
        asset, targets = asset_targets
        limit = 896 if set(asset.parts) & {"story_covers", "events", "interface", "canyon_world"} else 512
        return targets, texture(asset, files[targets[0]], max_side=limit, quality=72)

    with ThreadPoolExecutor(max_workers=4) as threads:
        for targets, encoded in threads.map(convert, imports.items()):
            for name in targets:
                files[name] = encoded
    for name, raw in files.items():
        if name.endswith(".scn"):
            files[name] = scene(raw)
        elif name.endswith(".web-mp3"):
            files[name] = subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-i", "pipe:0",
                                          "-map", "0:a:0", "-ar", "32000", "-ac", "2", "-b:a", "56k",
                                          "-map_metadata", "-1", "-f", "mp3", "pipe:1"],
                                         input=raw, stdout=subprocess.PIPE, check=True).stdout
    write_pack(source, output, files)


def build():
    dest = OUTPUT / "压缩版"
    dest.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest) as temp:
        work = Path(temp)
        with zipfile.ZipFile(OUTPUT / ARCHIVE) as full, zipfile.ZipFile(work / ARCHIVE, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as compact:
            pack_name = FOLDER + "/index.pck"
            old = work / "original.pck"
            old.write_bytes(full.read(pack_name))
            pack = work / "index.pck"
            game_pack(old, pack)
            art = []
            for item in full.infolist():
                name = item.filename
                if "/champion-art/" in name:
                    art.append((name, full.read(item)))
                elif name == pack_name:
                    compact.write(pack, name)
                elif name == FOLDER + "/index.html":
                    html = full.read(item).decode("utf-8")
                    updated, matches = re.subn(r'("index\.pck":)\d+', lambda m: m[1] + str(pack.stat().st_size), html)
                    if matches != 1:
                        raise ValueError("Missing Godot pack size in HTML")
                    compact.writestr(name, updated)
                else:
                    compact.writestr(name, full.read(item))
            with ThreadPoolExecutor(max_workers=4) as threads:
                for name, encoded in threads.map(actor, art):
                    compact.writestr(name, encoded)
            if set(full.namelist()) != set(compact.namelist()):
                raise ValueError("Archive member list changed")
        with zipfile.ZipFile(work / ARCHIVE) as complete:
            damaged = complete.testzip()
            if damaged:
                raise ValueError("Damaged ZIP entry " + damaged)
        shutil.copy2(ROOT / "tools/web" / LAUNCHER, work / LAUNCHER)
        (work / ARCHIVE).replace(dest / ARCHIVE)
        (work / LAUNCHER).replace(dest / LAUNCHER)
    print(dest / ARCHIVE, (dest / ARCHIVE).stat().st_size)


if __name__ == "__main__":
    build()
