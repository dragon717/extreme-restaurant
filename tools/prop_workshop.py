"""Shared small, bevelled game props built in Blender and batched by material in Godot."""
from pathlib import Path
from math import pi, sin, cos
import bpy
from mathutils import Vector

pieces=[]

def material(name, rgb, metal, roughness):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*rgb, 1)
    bsdf.inputs["Metallic"].default_value = metal
    bsdf.inputs["Roughness"].default_value = roughness
    return mat

gold = material("Burnished brass", (.65,.36,.105), .76,.29)
dark = material("Patinated bronze", (.13,.09,.057), .58,.46)
enamel = material("Enamel", (.19,.43,.46), .31,.22)

def finish(mat):
    obj = bpy.context.object
    obj.data.materials.append(mat)
    pieces.append(obj)
    return obj

def lathe(points, mat, sides=32):
    verts = [(r*cos(i*2*pi/sides), r*sin(i*2*pi/sides), z) for r,z in points for i in range(sides)]
    faces = [(j*sides+i,j*sides+(i+1)%sides,(j+1)*sides+(i+1)%sides,(j+1)*sides+i)
             for j in range(len(points)-1) for i in range(sides)]
    mesh = bpy.data.meshes.new("Turned metal")
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new("Turned metal",mesh)
    bpy.context.collection.objects.link(obj)
    mesh.materials.append(mat)
    for face in mesh.polygons: face.use_smooth = sides > 10
    pieces.append(obj)
    return obj

def orb(pos, scale, mat):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20,ring_count=12,location=pos)
    obj = finish(mat)
    obj.scale = scale
    for face in obj.data.polygons: face.use_smooth = True
    return obj

def rod(a,b,r,mat):
    delta = Vector(b)-Vector(a)
    bpy.ops.mesh.primitive_cylinder_add(vertices=14,radius=r,depth=delta.length,location=(Vector(b)+Vector(a))*.5)
    obj=finish(mat)
    obj.rotation_euler = delta.to_track_quat('Z','Y').to_euler()
    return obj

def block(pos,scale,mat):
    bpy.ops.mesh.primitive_cube_add(size=1,location=pos)
    obj=finish(mat)
    obj.dimensions=scale
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    bevel=obj.modifiers.new("Rounded edge","BEVEL")
    bevel.width=.012
    bevel.segments=2
    return obj

def ring(pos,r,thickness,mat,upright=False):
    bpy.ops.mesh.primitive_torus_add(major_segments=32,minor_segments=10,major_radius=r,minor_radius=thickness,location=pos)
    obj=finish(mat)
    if upright: obj.rotation_euler.x=pi/2
    return obj


def export_prop(output, name):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in pieces: obj.select_set(True)
    bpy.context.view_layer.objects.active=pieces[0]
    bpy.ops.object.convert(target="MESH")
    bpy.ops.object.join()
    obj=bpy.context.object
    # Bake the first component transform into its mesh; every prop's origin
    # is the gameplay anchor, independent of which component was made first.
    obj.data.transform(obj.matrix_world.copy())
    from mathutils import Matrix
    obj.matrix_world=Matrix.Identity(4)
    obj.name=name
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=1.15,island_margin=.014)
    bpy.ops.object.mode_set(mode='OBJECT')
    bpy.ops.export_scene.gltf(filepath=str(output/(name+".glb")),export_format="GLB",use_selection=True,export_tangents=True)
    bpy.data.objects.remove(obj,do_unlink=True)
    pieces.clear()
