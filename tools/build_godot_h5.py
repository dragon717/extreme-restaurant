"""Package the original Godot game for H5 hosts that support its Web runtime."""
from pathlib import Path
import shutil
import subprocess
import tempfile
import zipfile

from build_lan_web import ROOT, find_godot
from build_platform_web import WEB, art_files, read_json

OUTPUT = ROOT / "build/release/TapTap"
ARCHIVE = "峡谷餐厅-Godot原版-十英雄.zip"
FOLDER = "canyon-tavern"
LAUNCHER = "启动TapTap-H5试玩.command"


def add_art(package):
    catalog = read_json("pc_heroes.json")
    ids = read_json("ten_heroes.json")
    if len(ids) != 10 or len(set(ids)) != 10:
        raise ValueError("Expected ten unique heroes")
    heroes = {catalog[key]["asset"] for key in ids} | {"SivirPizza"}
    for unit in sorted(heroes | set(read_json("rift_fauna.json"))):
        files = art_files(WEB / unit)
        required = {"atlas.webp", "normal.webp"}
        if unit in heroes:
            required.update({"stage.glb", "portrait.webp", "figure.webp"})
        missing = required - {item.name for item in files}
        if missing:
            raise ValueError(f"{unit} missing {sorted(missing)}")
        for item in files:
            package.write(item, f"{FOLDER}/champion-art/{unit}/{item.name}")


def build():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    (ROOT / "build/.gdignore").touch()
    with tempfile.TemporaryDirectory(dir=OUTPUT) as temp:
        stage = Path(temp)
        site = stage / FOLDER
        site.mkdir()
        command = [find_godot(), "--headless", "--path", str(ROOT)]
        subprocess.run(command + ["--editor", "--import"], check=True)
        subprocess.run(command + ["--export-release", "Web", str(site / "index.html")], check=True)
        for name in ("index.html", "index.pck", "index.js", "index.wasm"):
            if not (site / name).stat().st_size:
                raise ValueError("Empty export: " + name)
        shutil.copyfile(ROOT / "scripts/audio/web_audio.js", site / "index.canyon-audio.js")
        index = site / "index.html"
        html = index.read_text(encoding="utf-8")
        marker = "const engine = new Engine(GODOT_CONFIG);"
        if html.count(marker) != 1:
            raise ValueError("Unknown Godot export template")
        loader = '<script src="index.js"></script>'
        if html.count(loader) != 1:
            raise ValueError("Unknown Godot script loader")
        html = html.replace(loader, '<script src="index.canyon-audio.js"></script>\n' + loader)
        config = 'GODOT_CONFIG.experimentalVK = true;\nGODOT_CONFIG.args.push("--", "--ten-heroes");\n'
        index.write_text(html.replace(marker, config + marker), encoding="utf-8")
        archive = stage / ARCHIVE
        with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as package:
            # Some uploaders require a directory entry even when every file is nested.
            package.writestr(FOLDER + "/", b"")
            for item in sorted(site.iterdir()):
                package.write(item, FOLDER + "/" + item.name)
            add_art(package)
            for license_file in [ROOT / "assets/input/License.txt", *sorted((ROOT / "assets/fonts").glob("*-OFL.txt"))]:
                package.write(license_file, FOLDER + "/licenses/" + license_file.name)
        if archive.stat().st_size > 300_000_000:
            raise ValueError("TapTap H5 ZIP exceeds 300 MB")
        with zipfile.ZipFile(archive) as package:
            damaged = package.testzip()
            if damaged:
                raise ValueError("Damaged ZIP member: " + damaged)
        shutil.copy2(ROOT / "tools/web" / LAUNCHER, stage / LAUNCHER)
        archive.replace(OUTPUT / ARCHIVE)
        (stage / LAUNCHER).replace(OUTPUT / LAUNCHER)
    print(OUTPUT / ARCHIVE)


if __name__ == "__main__":
    build()
