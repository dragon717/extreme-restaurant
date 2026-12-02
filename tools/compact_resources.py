"""Lower-resolution release assets for the same Godot scenes, scripts and saves.

Requires Python 3.9+, Pillow, fonttools[woff], zstandard, Godot and FFmpeg.
"""
from collections import OrderedDict
from hashlib import md5
from io import BytesIO
from pathlib import Path
import json
import re
import shutil
import struct
import subprocess

from PIL import Image
from fontTools import subset
import zstandard

from build_lan_web import ROOT, find_godot


def read_pack(path):
    data = path.read_bytes()
    magic, version, _, _, _, flags, base, directory = struct.unpack_from("<4s5I2Q", data)
    if (magic, version, flags) != (b"GDPC", 3, 2):
        raise ValueError("Expected an unencrypted Godot 4.6 pack")
    count, = struct.unpack_from("<I", data, directory)
    cursor = directory + 4
    for _ in range(count):
        length, = struct.unpack_from("<I", data, cursor)
        cursor += 4
        name = data[cursor:cursor + length].rstrip(b"\0").decode("utf-8")
        cursor += length
        offset, size, digest, flags = struct.unpack_from("<QQ16sI", data, cursor)
        cursor += 36
        payload = data[base + offset:base + offset + size]
        if flags or md5(payload).digest() != digest:
            raise ValueError("Invalid pack entry " + name)
        yield name, payload


def write_pack(template, output, files):
    # Multiple import variants can point to the same portable WebP texture.
    header = bytearray(template.read_bytes()[:112])
    offsets = {}
    directory = BytesIO()
    directory.write(struct.pack("<I", len(files)))
    with output.open("wb") as out:
        out.write(header)
        for name, data in files.items():
            digest = md5(data).digest()
            if digest not in offsets:
                offsets[digest] = out.tell() - 112
                out.write(data)
                out.write(bytes(-out.tell() % 16))
            key = name.encode("utf-8")
            key += bytes(-len(key) % 4)
            directory.write(struct.pack("<I", len(key)) + key)
            directory.write(struct.pack("<QQ16sI", offsets[digest], len(data), digest, 0))
        end = out.tell()
        out.write(directory.getvalue())
        out.seek(32)
        out.write(struct.pack("<Q", end))


def unpack_scene(data):
    # Rejoin the engine's individually compressed blocks for whole-pack compression.
    if data[:4] != b"RSCC":
        return data
    mode, block, size = struct.unpack_from("<III", data, 4)
    if mode != 2:
        return data
    count = size // block + 1
    lengths = struct.unpack_from("<%dI" % count, data, 16)
    offset = 16 + 4 * count
    decoder = zstandard.ZstdDecompressor()
    # Resource offsets in RSCC count from the decompressed stream's byte zero.
    # Preserve the resource container and use raw Zstandard blocks. The outer XZ
    # stream can then compress geometry across meshes without relocating offsets.
    frames = []
    total = 0
    for length in lengths:
        raw = decoder.decompress(data[offset:offset + length], max_output_size=block)
        total += len(raw)
        frame = b"\x28\xb5\x2f\xfd\xa0" + struct.pack("<I", len(raw))
        frame += ((len(raw) << 3) | 1).to_bytes(3, "little") + raw
        frames.append(frame)
        offset += length
    if total != size:
        raise ValueError("Invalid compressed scene")
    index = struct.pack("<%dI" % count, *(len(frame) for frame in frames))
    return data[:16] + index + b"".join(frames) + data[offset:]


def webp(image, quality):
    data = BytesIO()
    image.save(data, "WEBP", quality=quality, method=5)
    return data.getvalue()


def texture(source, header, max_side=None, quality=44):
    if header[:4] != b"GST2":
        raise ValueError("Invalid Godot texture " + str(source))
    with Image.open(source) as raw:
        image = raw.convert("RGBA" if "A" in raw.getbands() or "transparency" in raw.info else "RGB")
    limit = 128
    if any(part in source.parts for part in ("story_covers", "events")): limit = 480
    if "crew" in source.parts or "abilities" in source.parts: limit = 384
    if "icons" in source.parts: limit = 48
    if max_side is not None:
        limit = max_side
    image.thumbnail((limit, limit), Image.Resampling.LANCZOS)
    # The first header retains the original logical dimensions for atlas regions and UI.
    levels = [image]
    if struct.unpack_from("<I", header, 44)[0]:
        while max(levels[-1].size) > 1:
            levels.append(levels[-1].resize(tuple(max(1, value // 2) for value in levels[-1].size), Image.Resampling.LANCZOS))
    out = bytearray(header[:36])
    out.extend(struct.pack("<IHHII", 2, *image.size, len(levels) - 1, 5 if image.mode == "RGBA" else 4))
    for level in levels:
        payload = webp(level, quality)
        out.extend(struct.pack("<I", len(payload)) + payload)
    return bytes(out)


def compact_fonts(temp):
    folder = temp / "fonts-project"
    dest = folder / "assets/fonts"
    dest.mkdir(parents=True, exist_ok=True)
    (folder / "project.godot").write_text('config_version=5\n[application]\nconfig/name="Canyon Fonts"\n', encoding="utf-8")
    chars = set(chr(i) for i in range(32, 127))
    for sub in ["scripts", "scenes", "localization", "data"]:
        for path in (ROOT / sub).rglob("*"):
            if path.suffix in (".gd", ".po", ".json", ".tscn"):
                chars.update(path.read_text(encoding="utf-8"))
    for src in (ROOT / "assets/fonts").glob("*"):
        if src.suffix not in (".ttf", ".woff2"): continue
        opts = subset.Options()
        opts.flavor = "woff2" if src.suffix == ".woff2" else None
        font = subset.load_font(str(src), opts)
        worker = subset.Subsetter(options=opts)
        worker.populate(text="".join(chars))
        worker.subset(font)
        subset.save_font(font, str(dest / src.name), opts)
        info = Path(str(src) + ".import")
        shutil.copyfile(info, dest / info.name)
    subprocess.run([find_godot(), "--headless", "--path", str(folder), "--editor", "--import"], check=True, stdout=subprocess.DEVNULL)
    return {p.name: p.read_bytes() for p in (folder / ".godot/imported").glob("*.fontdata")}


def compact_pack(source, out, temp, roster, gltfpack):
    entries = dict(read_pack(source))
    sources = {}
    for name, payload in entries.items():
        if name.endswith(".import") and (ROOT / name[:-7]).is_file():
            for remap in re.findall(r'res://([^"\n]+\.ctex)', payload.decode("utf-8")):
                sources[remap] = ROOT / name[:-7]
    profiles = json.loads((ROOT / "data/pc_heroes.json").read_text(encoding="utf-8"))
    icons = {profiles[key][field].removeprefix("res://") for key in roster for field in ("badge", "portrait_icon")}
    unused_icons = set()
    for name, path in sources.items():
        rel = path.relative_to(ROOT).as_posix()
        if rel.startswith("assets/league/icons/") and rel not in icons:
            unused_icons.update((name, rel + ".import"))
    models = compact_models(temp, gltfpack)
    if not models or not models.keys() <= entries.keys():
        raise ValueError("Compact 3D model imports differ from main project")
    fonts = compact_fonts(temp)
    if not fonts:
        raise ValueError("Compact fonts did not import")
    textures = {}
    files = OrderedDict()
    for name, data in entries.items():
        if name in unused_icons: continue
        if name.startswith("assets/tavern/shells/") and name.endswith(".scn"):
            # The existing procedural builder constructs the same room when its bake is absent.
            continue
        if name in sources and sources[name].suffix.lower() != ".svg":
            src = sources[name]
            if src not in textures: textures[src] = texture(src, data)
            data = textures[src]
        elif name.endswith(".fontdata"):
            data = fonts[Path(name).name]
        elif name.endswith(".scn"):
            data = models[name] if name in models else unpack_scene(data)
        elif name.endswith(".web-mp3"):
            data = subprocess.run(["ffmpeg", "-v", "error", "-i", "pipe:0", "-ac", "1", "-ar", "16000", "-b:a", "20k", "-f", "mp3", "pipe:1"], input=data, stdout=subprocess.PIPE, check=True).stdout
        files[name] = data
    write_pack(source, out, files)


def hero_picture(path):
    with Image.open(path) as image:
        if path.name in ("atlas.webp", "normal.webp", "cast.webp", "cast-normal.webp"):
            # Preserve square frames and their UV feet/pivots after downsampling.
            divisor = 8 if "normal" not in path.name else 4
            image = image.resize((image.width // divisor, image.height // divisor), Image.Resampling.LANCZOS)
        else:
            image.thumbnail((272, 272), Image.Resampling.LANCZOS)
        return webp(image, 48)


def hero_model(path, target, gltfpack):
    # The same named bones, clips and hero mesh remain available to the 3D showcase.
    subprocess.run([gltfpack, "-i", str(path), "-o", str(target), "-kn", "-km", "-ke", "-si", "0.28", "-af", "12"], check=True, stdout=subprocess.DEVNULL)
    data = target.read_bytes()
    json_size, = struct.unpack_from("<I", data, 12)
    doc = json.loads(data[20:20 + json_size])
    binary = data[28 + json_size:]
    images = {item["bufferView"]: item for item in doc.get("images", []) if "bufferView" in item}
    result = bytearray()
    for i, view in enumerate(doc["bufferViews"]):
        start = view.get("byteOffset", 0)
        raw = binary[start:start + view["byteLength"]]
        if i in images:
            with Image.open(BytesIO(raw)) as picture:
                picture.thumbnail((128, 128), Image.Resampling.LANCZOS)
                encoded = BytesIO()
                # Core glTF images accept PNG/JPEG without a format extension.
                if "A" in picture.getbands() and picture.getchannel("A").getextrema()[0] < 255:
                    picture.save(encoded, "PNG", optimize=True)
                    images[i]["mimeType"] = "image/png"
                else:
                    picture.convert("RGB").save(encoded, "JPEG", quality=52)
                    images[i]["mimeType"] = "image/jpeg"
                raw = encoded.getvalue()
        result.extend(bytes(-len(result) % 4))
        view["byteOffset"], view["byteLength"] = len(result), len(raw)
        result.extend(raw)
    doc["buffers"][0]["byteLength"] = len(result)
    result.extend(bytes(-len(result) % 4))
    meta = json.dumps(doc, separators=(",", ":")).encode("utf-8")
    meta += b" " * (-len(meta) % 4)
    return struct.pack("<4sII", b"glTF", 2, 28 + len(meta) + len(result)) + struct.pack("<I4s", len(meta), b"JSON") + meta + struct.pack("<I4s", len(result), b"BIN\0") + result


def compact_models(temp, gltfpack):
    from concurrent.futures import ThreadPoolExecutor
    folder = temp / "models-project"
    folder.mkdir(exist_ok=True)
    (folder / "project.godot").write_text('config_version=5\n[application]\nconfig/name="Canyon Models"\n', encoding="utf-8")

    shutil.copytree(ROOT / "assets/materials", folder / "assets/materials", dirs_exist_ok=True)

    def convert(source):
        dest = folder / source.relative_to(ROOT)
        dest.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run([gltfpack, "-i", str(source), "-o", str(dest), "-kn", "-km", "-ke", "-tr", "-noq", "-si", "0.32"], check=True, stdout=subprocess.DEVNULL)
        settings = Path(str(source) + ".import").read_text(encoding="utf-8")
        settings = settings.replace("meshes/generate_lods=true", "meshes/generate_lods=false").replace("meshes/create_shadow_meshes=true", "meshes/create_shadow_meshes=false")
        Path(str(dest) + ".import").write_text(settings, encoding="utf-8")

    with ThreadPoolExecutor(max_workers=4) as workers:
        list(workers.map(convert, sorted((ROOT / "assets/tavern").rglob("*.glb"))))
    subprocess.run([find_godot(), "--headless", "--editor", "--import", "--path", str(folder)], check=True, stdout=subprocess.DEVNULL)
    return {".godot/imported/" + p.name: unpack_scene(p.read_bytes()) for p in (folder / ".godot/imported").glob("*.scn")}
