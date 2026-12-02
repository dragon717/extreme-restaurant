"""Build the offline JavaScript/WebGL ten-hero edition for mobile containers."""
import argparse
import base64
import json
import math
from pathlib import Path
import re
import shutil
import struct
import subprocess
import tempfile
import zipfile
from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parents[1]
WEB = ROOT / "web/core"
OUT = ROOT / "build/release/H5核心版"


def read(name):
    return json.loads((ROOT / "data" / (name + ".json")).read_text(encoding="utf-8"))


def script(path, name, value):
    path.write_text("window." + name + " = " + json.dumps(value, ensure_ascii=False, separators=(",", ":")) + ";\n", encoding="utf-8")


def picture(source, dest, width, height):
    with Image.open(source) as img:
        img.thumbnail((width, height), Image.Resampling.LANCZOS)
        img.save(dest, "WEBP", quality=78, method=4)


def glb_mesh(path):
    data = path.read_bytes()
    length, = struct.unpack_from("<I", data, 12)
    doc = json.loads(data[20:20+length])
    blob = data[28+length:]
    def values(index):
        a = doc["accessors"][index]
        v = doc["bufferViews"][a["bufferView"]]
        fmt = "<" + {5121:"B",5123:"H",5125:"I",5126:"f"}[a["componentType"]] * {"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[a["type"]]
        return [struct.unpack_from(fmt, blob, v.get("byteOffset",0) + a.get("byteOffset",0) + i * v.get("byteStride",struct.calcsize(fmt))) for i in range(a["count"])]
    ident = [1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1]
    def product(a,b):
        return [sum(a[k*4+r]*b[c*4+k] for k in range(4)) for c in range(4) for r in range(4)]
    def matrix(n):
        if "matrix" in n: return n["matrix"]
        x,y,z,w=n.get("rotation",[0,0,0,1]); a,b,c=n.get("scale",[1,1,1]);tx,ty,tz=n.get("translation",[0,0,0])
        return [(1-2*y*y-2*z*z)*a,(2*x*y+2*z*w)*a,(2*x*z-2*y*w)*a,0,(2*x*y-2*z*w)*b,(1-2*x*x-2*z*z)*b,(2*y*z+2*x*w)*b,0,(2*x*z+2*y*w)*c,(2*y*z-2*x*w)*c,(1-2*x*x-2*y*y)*c,0,tx,ty,tz,1]
    vertices=[]
    def visit(i,parent):
        node=doc["nodes"][i];m=product(parent,matrix(node))
        if "mesh" in node:
            for p in doc["meshes"][node["mesh"]]["primitives"]:
                positions=values(p["attributes"]["POSITION"])
                coords=[tuple(m[r]*x+m[4+r]*y+m[8+r]*z+m[12+r] for r in range(3)) for x,y,z in positions]
                indices=[v[0] for v in values(p["indices"])] if "indices" in p else list(range(len(coords)))
                material=doc.get("materials",[{}])[p.get("material",0)]
                col=material.get("pbrMetallicRoughness",{}).get("baseColorFactor",[.55,.40,.23,1])[:3]
                if min(col)>.93:col=[.59,.43,.26]
                for t in range(0,len(indices),3):
                    a,b,c=[coords[j] for j in indices[t:t+3]]
                    u=[b[j]-a[j] for j in range(3)];v=[c[j]-a[j] for j in range(3)]
                    norm=[u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]]
                    mag=math.sqrt(sum(n*n for n in norm)) or 1
                    light=.71+.29*max(-.6,sum(n*d for n,d in zip(norm,[-.36,.83,.42]))/mag)
                    color=tuple(round(255*min(1,max(0,k**.65*light))) for k in col)
                    vertices.extend((pos,color) for pos in (a,b,c))
        for child in node.get("children",[]):visit(child,m)
    for i in doc["scenes"][doc.get("scene",0)]["nodes"]:visit(i,ident)
    lo=[min(p[d] for p,_ in vertices) for d in range(3)];hi=[max(p[d] for p,_ in vertices) for d in range(3)]
    packed=bytearray()
    for point,color in vertices:
        coords=[round(255*(point[d]-lo[d])/max(.001,hi[d]-lo[d])) for d in range(3)]
        packed.extend(bytes(coords+list(color)))
    return base64.b64encode(packed).decode("ascii")


def build(folder):
    folder.mkdir(parents=True,exist_ok=True)
    for path in WEB.iterdir():
        if path.suffix in (".js",".css",".html"): shutil.copyfile(path,folder/path.name)
    assets=folder/"assets";assets.mkdir(exist_ok=True)
    chapter=read("chapter"); ids=read("ten_heroes"); heroes=read("pc_heroes")
    pictures={"cover":ROOT/"assets/story_covers/rent_1.webp"}
    for id in ids:
        hero=heroes[id]; unit=hero["asset"]
        pictures[id]=ROOT/f"champion_art/{unit}/portrait.webp"
        picture(ROOT/f"champion_art/{unit}/atlas.webp",assets/f"{unit}-walk.webp",768,768)
    for unit in ["MeleeMinion","CasterMinion"]:
        picture(ROOT/f"champion_art/{unit}/atlas.webp",assets/f"{unit}-walk.webp",768,768)
    for key,src in pictures.items():picture(src,assets/(key+".webp"),1000 if key=="cover" else 320,560 if key=="cover" else 190)
    for src in (ROOT/"assets/story_covers").glob("*.webp"):picture(src,assets/src.name,960,540)
    for k,e in chapter["events"].items():
        if e.get("notice",{}).get("art"):picture(ROOT/e["notice"]["art"].removeprefix("res://"), assets/(k+"-notice.webp"),800,450)
    text=(ROOT/"scripts/core/story_covers.gd").read_text(encoding="utf-8")
    rent=json.loads(re.search(r'const RENT := (\[.*?\n\])',text,re.S).group(1).replace(",\n]","\n]"))
    stories=json.loads(re.search(r'const EVENT := (\{.*?\n\})',text,re.S).group(1).replace(",\n}","\n}"))
    stories.update({"rent_"+str(i+1):row for i,row in enumerate(rent)})
    layout=chapter["initial_layout"]; poses=read("hero_stage")
    units=[heroes[id]["asset"] for id in ids]+["MeleeMinion","CasterMinion"]
    config={"heroes":{id:heroes[id] for id in ids},"ids":ids,"calendar":chapter["calendar"],"events":chapter["events"],"rents":chapter["rent_schedule"],"stories":stories,"recipes":read("recipes"),"initialGold":chapter["initial_gold"],"guest":chapter["common_guest_template"],"movement":chapter["movement"],"duration":chapter["day_duration_seconds"],"baseCustomers":sum(chapter["base_customer_counts"].values()),"tables":[f["pos"] for f in layout["facilities"] if f["type"]=="table"],"frames":{u:[poses[u].get("map_columns",12),poses[u].get("map_frames",[12,12,12,12])] for u in units}}
    script(folder/"catalog.js","TavernCatalog",config)
    tav=ROOT/"assets/tavern"
    script(folder/"models.js","TavernModels",{name:glb_mesh(tav/file) for name,file in {"table":"round_table.glb","chair":"dining_chair.glb","stove":"hearth_stove.glb","order":"service/order.glb","pass":"service/pass.glb","cash":"service/cashier.glb","bell":"service/meal_bell.glb","plant":"service/herb_rack.glb","lamp":"service/gold_lantern.glb"}.items()})


def heybox(game, artwork):
    out = game.parent / "小黑盒-十英雄H5"
    with tempfile.TemporaryDirectory(dir=game.parent) as temp:
        project = Path(temp)
        for src in (ROOT / "web/heybox").iterdir():
            shutil.copyfile(src, project / src.name)
        public = project / "public"
        shutil.copytree(game, public)
        index = public / "index.html"
        (project / "index.html").write_text(index.read_text(encoding="utf-8").replace('<html lang="zh-CN">', '<html lang="zh-CN" data-platform="heybox">'), encoding="utf-8")
        index.unlink()
        media = project / "assets"
        media.mkdir()
        with Image.open(artwork) as img:
            ImageOps.fit(img, (200, 200)).save(media / "icon.png")
            img.save(media / "cover.png")
        subprocess.run(["npm", "ci", "--no-audit", "--no-fund"], cwd=project, check=True)
        subprocess.run(["npx", "--no-install", "hb-sdk", "build"], cwd=project, check=True)
        dist = project / "dist"
        if not (dist / "manifest.json").is_file() or not (dist / "assets/rent_4.webp").is_file():
            raise ValueError("Incomplete HeyBox distribution")
        shutil.copytree(dist, out, dirs_exist_ok=True)
    return out


def taptap(output):
    # TapTap extracts a single game directory with a relative-resource entry point.
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as temp:
        staging = Path(temp)
        game = staging / "canyon-tavern"
        build(game)
        package = staging / output.name
        with zipfile.ZipFile(package, "w", zipfile.ZIP_DEFLATED) as archive:
            for path in sorted(game.rglob("*")):
                if path.is_file():
                    archive.write(path, path.relative_to(staging).as_posix())
        with zipfile.ZipFile(package) as archive:
            entries = set(archive.namelist())
            if ("canyon-tavern/index.html" not in entries
                    or any(not name.startswith("canyon-tavern/") for name in entries)
                    or archive.testzip() is not None
                    or package.stat().st_size > 300_000_000):
                raise ValueError("Invalid TapTap H5 ZIP")
        package.replace(output)


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--heybox-cover", type=Path, help="Also build the HeyBox SDK directory using this promotional image")
    parser.add_argument("--taptap", type=Path, help="Build only the TapTap compatible ZIP at this path")
    args = parser.parse_args()
    if args.taptap:
        taptap(args.taptap)
        raise SystemExit(0)
    build(OUT)
    with zipfile.ZipFile(OUT.parent/"峡谷餐厅-小红书纯H5.zip","w",zipfile.ZIP_DEFLATED) as z:
        for p in sorted(OUT.rglob("*")):
            if p.name=="index.html":
                z.writestr("index.html",p.read_text(encoding="utf-8").replace('<html lang="zh-CN">','<html lang="zh-CN" data-platform="xhs">'))
            elif p.is_file():z.write(p,p.relative_to(OUT).as_posix())

    if args.heybox_cover:
        print(heybox(OUT, args.heybox_cover))
