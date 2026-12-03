"""Build a HeyBox distribution from the tested offline Godot release."""
from pathlib import Path
import shutil
import subprocess
import tempfile
import zipfile

from build_godot_h5 import FOLDER, OUTPUT
from build_lan_web import ROOT


def build():
    release = OUTPUT.parent
    source = release / "Godot纯JavaScript/峡谷餐厅-离线JavaScript.zip"
    destination = release / "小黑盒"
    destination.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination) as temp:
        stage = Path(temp)
        project = stage / "project"
        shutil.copytree(ROOT / "tools/web/heybox", project,
                        ignore=shutil.ignore_patterns(".gdignore", "node_modules", "dist"))
        with zipfile.ZipFile(source) as game:
            for entry in game.infolist():
                name = Path(entry.filename)
                if name.is_absolute() or ".." in name.parts or name.parts[0] != FOLDER:
                    raise ValueError("Unexpected game archive path: " + entry.filename)
                if entry.is_dir():
                    continue
                relative = name.relative_to(FOLDER)
                target = (project if relative == Path("index.html") else project / "public") / relative
                target.parent.mkdir(parents=True, exist_ok=True)
                with game.open(entry) as src, target.open("wb") as dst:
                    shutil.copyfileobj(src, dst)
        subprocess.run(["npm", "ci", "--prefer-offline", "--no-audit", "--no-fund"], cwd=project, check=True)
        subprocess.run(["npm", "run", "build"], cwd=project, check=True)
        dist = project / "dist"
        if not (dist / "manifest.json").is_file():
            raise ValueError("HeyBox build did not produce a manifest")
        archive = stage / "峡谷餐厅-小黑盒工坊.zip"
        with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as output:
            for path in sorted(dist.rglob("*")):
                if path.is_file():
                    output.write(path, path.relative_to(dist).as_posix())
        archive.replace(destination / archive.name)
        print(destination / archive.name)


if __name__ == "__main__":
    build()
