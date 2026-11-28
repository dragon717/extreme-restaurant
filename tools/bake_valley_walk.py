"""Extract the rendered valley triangles into a CPU height lookup for walking actors."""
import json
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

def bake(glb, target):
    data = glb.read_bytes()
    size = struct.unpack_from("<I",data,12)[0]
    scene = json.loads(data[20:20+size].decode("utf-8"))
    binary = memoryview(data)[28+size:]
    primitive = scene["meshes"][0]["primitives"][0]

    def attribute(index):
        accessor = scene["accessors"][index]
        view = scene["bufferViews"][accessor["bufferView"]]
        code = {5123:"H",5125:"I",5126:"f"}[accessor["componentType"]]
        dimensions = {"SCALAR":1,"VEC2":2,"VEC3":3}[accessor["type"]]
        layout = struct.Struct("<"+code*dimensions)
        start = view.get("byteOffset",0)+accessor.get("byteOffset",0)
        stride = view.get("byteStride",layout.size)
        return [layout.unpack_from(binary,start+i*stride) for i in range(accessor["count"])]

    uv = attribute(primitive["attributes"]["TEXCOORD_0"])
    vertices = attribute(primitive["attributes"]["POSITION"])
    indices = [value for value, in attribute(primitive["indices"])]
    nx, ny = len({round(u,5) for u,v in uv})-1,len({round(v,5) for u,v in uv})-1
    grid = [(round(u*nx),round(v*ny)) for u,v in uv]
    heights = [[0]*(nx+1) for _ in range(ny+1)]
    diagonals = [[0]*nx for _ in range(ny)]
    for (x,y),vertex in zip(grid,vertices): heights[y][x] = round(vertex[1]*1000)
    for off in range(0,len(indices),3):
        corners = {grid[index] for index in indices[off:off+3]}
        x = min(q[0] for q in corners)
        y = min(q[1] for q in corners)
        diagonals[y][x] = int((x,y) in corners and (x+1,y+1) in corners)
    target.write_text(json.dumps({"height_mm":heights,"diagonal":["".join(map(str,row)) for row in diagonals]},separators=(",",":"))+"\n",encoding="utf-8")

if __name__ == "__main__":
    bake(ROOT/"assets/canyon_world/valley.glb",ROOT/"data/architecture/valley_walk.json")
