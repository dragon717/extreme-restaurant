# /// script
# requires-python = ">=3.9"
# dependencies = ["Pillow>=10", "fonttools[woff]>=4.50", "zstandard>=0.22", "scons>=4.8"]
# ///
"""Build the same Godot game as static JavaScript with a package-local virtual filesystem."""
import argparse
from hashlib import sha256
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path
import zipfile

from build_godot_h5 import ARCHIVE, FOLDER, LAUNCHER, OUTPUT
from build_lan_web import ROOT
from build_platform_web import read_json
from compact_resources import read_pack

SUPPORT = ROOT / "tools/web/offline"
MODULES = ("gdscript", "gltf", "webp", "jpg", "svg", "text_server_adv", "freetype", "ogg", "vorbis",
           "mp3", "godot_physics_3d", "godot_physics_2d", "basis_universal", "msdfgen", "navigation_2d",
           "navigation_3d", "csg", "regex", "mbedtls")  # Crypto generates independent save-slot IDs.
ENGINE_JS = "bin/godot.web.template_release.wasm32.nothreads.js"


def project_archive(web, work):
    original = work / "index.pck"
    original.write_bytes(web.read(FOLDER + "/index.pck"))
    entries = dict(read_pack(original))
    profiles = read_json("pc_heroes.json")
    roster = read_json("ten_heroes.json")
    models = {profiles[key]["asset"] for key in roster} | {"SivirPizza"}
    # Only the edition roster is offered by the tavern, draft and skill bar.
    # Restrict pruning to known catalog icons. An import may share its texture.
    def icon_imports(ids):
        return {profiles[key][field].removeprefix("res://") + ".import"
                for key in ids for field in ("badge", "portrait_icon")
                if profiles[key][field].startswith("res://assets/league/icons/")}

    unused = icon_imports(profiles) - icon_imports(roster)
    texture_ref = re.compile(rb'res://([^"\n]+\.ctex)')
    unused_textures = set()
    retained_textures = set()
    for name in list(entries):
        if name.endswith(".import"):
            targets = texture_ref.findall(entries[name])
            if name in unused:
                unused_textures.update(targets)
                del entries[name]
            else:
                retained_textures.update(targets)
    for target in unused_textures - retained_textures:
        entries.pop(target.decode("utf-8"), None)
    # Godot imports may map different GPU formats to identical portable textures.
    owners = {}
    aliases = {}
    for name, data in entries.items():
        if name.startswith(".godot/imported/") and name.endswith(".ctex"):
            owner = owners.setdefault(sha256(data).digest(), name)
            if owner != name:
                aliases[name] = owner
    output = work / "game.zip"
    with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as game:
        def add(name, data):
            # Stable timestamps keep identical resources from triggering a new engine link.
            game.writestr(zipfile.ZipInfo(name), data, zipfile.ZIP_DEFLATED, compresslevel=9)

        for name, data in entries.items():
            if name not in aliases:
                if name.endswith(".import"):
                    data = texture_ref.sub(lambda m: ("res://" + aliases.get(
                        m[1].decode("utf-8"), m[1].decode("utf-8"))).encode("utf-8"), data)
                add(name, data)
        for member in web.namelist():
            if "/champion-art/" in member:
                key = member.split("/champion-art/", 1)[1]
                unit, part = key.split("/")
                # Stage rigs, full-body illustrations and splashes are opened by the playable roster.
                # Every canyon creature still has its original movement and lighting atlases.
                if unit in models or part in ("atlas.webp", "normal.webp"):
                    add("champion_art/" + key, web.read(member))
    return output


def build(source):
    source = source.resolve()
    patch = SUPPORT / "godot-4.6.3.patch"
    if not (source / "SConstruct").is_file():
        raise ValueError("Expected a Godot 4.6.3 source tree")
    check = ["patch", "--dry-run", "--batch", "-p1", "-i", str(patch)]
    if subprocess.run(check + ["--reverse"], cwd=source, stdout=subprocess.DEVNULL).returncode:
        raise ValueError("Apply tools/web/offline/godot-4.6.3.patch to a separate Godot 4.6.3 source checkout first")
    destination = OUTPUT.parent / "Godot纯JavaScript"
    destination.mkdir(parents=True, exist_ok=True)
    (source / "bin").mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination) as temp, zipfile.ZipFile(OUTPUT / "压缩版" / ARCHIVE) as web:
        stage = Path(temp)
        game = project_archive(web, stage)
        digest = sha256(game.read_bytes()).hexdigest()
        embedded = Path("bin") / ("canyon-" + digest + ".zip")
        target = source / embedded
        if not target.is_file() or sha256(target.read_bytes()).hexdigest() != digest:
            with tempfile.NamedTemporaryFile(dir=target.parent, delete=False) as handle:
                pending = Path(handle.name)
            try:
                shutil.copyfile(game, pending)
                os.replace(pending, target)
            finally:
                pending.unlink(missing_ok=True)
        flags = ["platform=web", "target=template_release", "threads=no", "wasm_simd=no", "initial_memory=160",
                 "optimize=size_extra", "lto=full", "debug_symbols=no", "vulkan=no", "modules_enabled_by_default=no"]
        flags.extend("module_" + module + "_enabled=yes" for module in MODULES)
        binaryen = Path(subprocess.check_output(["em-config", "BINARYEN_ROOT"], text=True).strip())
        adapter = stage / "binaryen"
        (adapter / "bin").mkdir(parents=True)
        for tool in (binaryen / "bin").iterdir():
            target = SUPPORT / "wasm2js" if tool.name == "wasm2js" else tool
            (adapter / "bin" / tool.name).symlink_to(target.resolve())
        if (binaryen / "lib").is_dir():
            (adapter / "lib").symlink_to(binaryen / "lib", target_is_directory=True)
        environment = dict(os.environ, EM_BINARYEN_ROOT=str(adapter),
                           CANYON_WASM2JS=str(binaryen / "bin/wasm2js"))
        flags.append(f"linkflags=-sBINARYEN_EXTRA_PASSES=alignment-lowering --embed-file {embedded.as_posix()}@/game.zip")
        subprocess.run(["scons", "-j6", *flags, ENGINE_JS], cwd=source, env=environment, check=True)
        if b"EMSCRIPTEN_START_ASM" not in (source / ENGINE_JS).read_bytes():
            raise ValueError("Expected a statically compiled JavaScript engine")
        output = stage / "峡谷餐厅-离线JavaScript.zip"
        with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as release:
            for name in ("index.html", "boot.js"):
                release.write(SUPPORT / name, FOLDER + "/" + name)
            release.write(source / ENGINE_JS, FOLDER + "/engine.js")
            for name in ("LICENSE.txt", "COPYRIGHT.txt"):
                release.write(source / name, FOLDER + "/licenses/Godot-" + name)
            for name in web.namelist():
                if name.endswith((".worklet.js", ".canyon-audio.js", ".icon.png")) or "/licenses/" in name:
                    release.writestr(name, web.read(name))
        with zipfile.ZipFile(output) as release:
            if release.testzip():
                raise ValueError("Damaged offline JavaScript archive")
        output.replace(destination / output.name)
        shutil.copy2(ROOT / "tools/web" / LAUNCHER, destination / "启动纯JavaScript试玩.command")
        print(destination / output.name)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="Separate Godot 4.6.3 source checkout with the static-JS patch")
    build(parser.parse_args().source)
