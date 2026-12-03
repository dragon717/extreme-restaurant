# /// script
# requires-python = ">=3.9"
# dependencies = ["Pillow>=10", "fonttools[woff]>=4.50", "zstandard>=0.22"]
# ///
"""Export the full itch.io game and a self-contained ten-hero HTML edition."""
import argparse
import base64
import gzip
import io
import json
import lzma
import shutil
import re
import subprocess
import tempfile
import zipfile
from pathlib import Path

from build_lan_web import ROOT, find_godot

OUT = ROOT / "build" / "release"
WEB = ROOT / "champion_art"
PARTS = ("atlas.webp", "normal.webp", "cast.webp", "cast-normal.webp", "portrait.webp", "figure.webp", "stage.glb")


def read_json(name):
    return json.loads((ROOT / "data" / name).read_text(encoding="utf-8"))


def art_files(folder):
    return [folder / part for part in PARTS if (folder / part).is_file()]


def insert_loader(html, source):
    marker = '<script src="index.js"></script>'
    if html.count(marker) != 1:
        raise ValueError("Godot HTML template changed")
    return html.replace(marker, "<script>" + source + "</script>\n" + marker)


def full(site, output):
    # One file per champion keeps the HTML5 archive below itch's file-count limit.
    manifest = {}
    with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED) as archive:
        for folder in sorted(WEB.iterdir()):
            if not folder.is_dir() or not art_files(folder):
                continue
            payload = io.BytesIO()
            for item in art_files(folder):
                data = item.read_bytes()
                manifest[f"{folder.name}/{item.name}"] = [payload.tell(), len(data)]
                payload.write(data)
            archive.writestr(f"champion-art/{folder.name}.bin", gzip.compress(payload.getvalue(), compresslevel=6), compress_type=zipfile.ZIP_STORED)
        html = (site / "index.html").read_text(encoding="utf-8")
        loader = (ROOT / "tools/web/hero_bundles.js").read_text(encoding="utf-8").replace("CANYON_ART_INDEX", json.dumps(manifest, separators=(",", ":")), 1)
        archive.writestr("index.html", insert_loader(html, loader))
        for item in sorted(site.glob("index.*")):
            if item.suffix != ".html":
                archive.write(item, item.name)
        for license_file in [ROOT / "assets/input/License.txt", *sorted((ROOT / "assets/fonts").glob("*-OFL.txt"))]:
            archive.write(license_file, "licenses/" + license_file.name)
        entries = archive.infolist()
        if len(entries) > 1000 or sum(i.file_size for i in entries) > 500_000_000 or any(i.file_size > 200_000_000 or len(i.filename) > 240 for i in entries):
            raise ValueError("Archive exceeds itch.io HTML5 limits")


def compact(site, output):
    from compact_resources import compact_pack, hero_model, hero_picture
    temp = output.parent / "compact-stage"
    temp.mkdir()
    for name in ("package.json", "package-lock.json"):
        shutil.copyfile(ROOT / "tools/web" / name, temp / name)
    subprocess.run(["npm", "ci", "--ignore-scripts", "--no-audit", "--no-fund"], cwd=temp, check=True)
    gltfpack = str(temp / "node_modules/.bin/gltfpack")
    ids = read_json("ten_heroes.json")
    heroes = read_json("pc_heroes.json")
    if len(set(ids)) != 10 or len(ids) != 10:
        raise ValueError("Expected ten unique playable heroes")
    roster = {heroes[key]["asset"] for key in ids} | {"SivirPizza"}
    units = roster | set(read_json("rift_fauna.json"))
    compact_pack(site / "index.pck", temp / "index.pck", temp, ids, gltfpack)
    embedded = {"index.wasm": site / "index.wasm", "index.pck": temp / "index.pck"}
    for unit in sorted(units):
        files = art_files(WEB / unit)
        if not any(p.name == "atlas.webp" for p in files):
            raise ValueError("Missing map animation for " + unit)
        for path in files:
            if unit not in roster and path.name not in ("atlas.webp", "normal.webp"): continue
            name = f"champion-art/{unit}/{path.name}"
            target = temp / name
            target.parent.mkdir(parents=True, exist_ok=True)
            data = hero_model(path, target, gltfpack) if path.suffix == ".glb" else hero_picture(path)
            target.write_bytes(data)
            embedded[name] = target
    decoder = (temp / "node_modules/xz-decompress/dist/package/xz-decompress.min.js").read_text(encoding="utf-8")
    write_standalone(site, output, embedded, decoder)


def write_standalone(site, output, embedded, decoder):
    engine = (site / "index.js").read_text(encoding="utf-8")
    for part in ["audio.worklet.js", "audio.position.worklet.js"]:
        old = 'return `${loadPath}.' + part + '`;'
        if engine.count(old) != 1:
            raise ValueError("Unknown engine worklet loader")
        code = json.dumps((site / ("index." + part)).read_text(encoding="utf-8"))
        engine = engine.replace(old, 'return URL.createObjectURL(new Blob([' + code + '], {type:"text/javascript"}));')
    html = (site / "index.html").read_text(encoding="utf-8")
    audio_tag = '<script src="index.canyon-audio.js"></script>'
    if audio_tag in html:
        audio = (site / "index.canyon-audio.js").read_text(encoding="utf-8")
        html = html.replace(audio_tag, "<script>" + audio + "</script>")
    for match in sorted(set(re.findall(r'(?:href|src)="(index[^"]*\.png)"', html))):
        data = base64.b64encode((site / match).read_bytes()).decode()
        html = html.replace('"' + match + '"', '"data:image/png;base64,' + data + '"')
    html = re.sub(r'("index.pck"\s*:\s*)\d+', lambda m: m.group(1) + str(embedded["index.pck"].stat().st_size), html)
    html = insert_loader(html, decoder + "\n" + (ROOT / "tools/web/standalone.js").read_text(encoding="utf-8"))
    # A literal closing tag inside a JS string must not end the embedding script.
    engine = re.sub(r"</script", lambda _: r"<\/script", engine, flags=re.I)
    before, after = html.split('<script src="index.js"></script>')
    with output.open("w", encoding="utf-8") as out:
        out.write(before)
        for name, path in embedded.items():
            payload = lzma.compress(path.read_bytes(), preset=8)
            out.write(f'<script type="application/octet-stream" id="file:{name}" data-size="{path.stat().st_size}" data-compressed="{len(payload)}">')
            out.write(base64.b85encode(payload, pad=True).replace(b"<", b".").decode("ascii"))
            out.write("</script>\n")
        out.write("<script>" + engine + "</script>" + after)

    if output.stat().st_size > 20 * 1024 * 1024:
        raise ValueError(f"SAO HTML exceeds 20 MiB: {output.stat().st_size} bytes")


def sao():
    from build_godot_h5 import ARCHIVE, FOLDER, OUTPUT
    destination = OUT / "SAO"
    destination.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination) as temp:
        stage = Path(temp)
        site = stage / FOLDER
        with zipfile.ZipFile(OUTPUT / ARCHIVE) as package:
            for item in package.infolist():
                path = Path(item.filename)
                if path.parent == Path(FOLDER) and path.name.startswith("index."):
                    package.extract(item, stage)
        if '--ten-heroes' not in (site / "index.html").read_text(encoding="utf-8"):
            raise ValueError("Expected the Godot export with five starters and tavern recruitment")
        target = stage / "峡谷餐厅-十英雄.html"
        compact(site, target)
        target.replace(destination / target.name)
        print(destination / target.name, (destination / target.name).stat().st_size, flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sao", action="store_true", help="Build the SAO single file from the ten-hero release")
    if parser.parse_args().sao:
        sao()
        return
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT.parent / ".gdignore").touch()
    with tempfile.TemporaryDirectory(dir=OUT) as temp:
        stage = Path(temp)
        site = stage / "site"
        site.mkdir()
        base = [find_godot(), "--headless", "--path", str(ROOT), "--log-file", str(stage / "godot.log")]
        subprocess.run(base + ["--editor", "--import"], check=True)
        subprocess.run(base + ["--export-release", "Web", str(site / "index.html")], check=True)
        for name, build in [("canyon-itch.zip", full), ("canyon-ten.html", compact)]:
            build(site, stage / name)
        for name in ["canyon-itch.zip", "canyon-ten.html"]:
            (stage / name).replace(OUT / name)
            print(name, (OUT / name).stat().st_size, flush=True)


if __name__ == "__main__":
    main()
