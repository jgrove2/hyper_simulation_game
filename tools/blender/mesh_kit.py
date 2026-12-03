"""Shared mesh helpers for the headless Blender build scripts (build_*.py).

Every prop is low-poly and flat-shaded with one material per colour, so it
reads after PixelModel's toon shader and pixel capture. Run the build scripts
with `blender -b -P tools/blender/<script>.py -- <args>`; they put this folder
on sys.path so `from mesh_kit import ...` works.
"""
import math
import sys

import bmesh
import bpy
from mathutils import Vector


def script_args():
    """The arguments after `--` on the Blender command line (else all of them)."""
    return sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]


def mat(name, rgb, rough, metal=0.0):
    """A Principled material of colour rgb (roughness < 0.4 reads as glossy in game)."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    m.diffuse_color = (*rgb, 1)
    return m


def new_obj(name, bm, materials):
    """A flat-shaded object from bm (which is freed), linked to the scene."""
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    for m in materials:
        me.materials.append(m)
    for p in me.polygons:
        p.use_smooth = False
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def loft(bm, sections, mat_index=0, cap_bottom=True, tip=None):
    """sections: list of (z, [(x, y), ...]) rings with the same vert count, bottom to top.
    tip: optional (x, y, z) point closing the top; else the top ring is capped flat."""
    rings = [[bm.verts.new((x, y, z)) for x, y in ring] for z, ring in sections]
    n = len(rings[0])
    faces = []
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            j = (i + 1) % n
            faces.append(bm.faces.new((a[i], a[j], b[j], b[i])))
    if cap_bottom:
        faces.append(bm.faces.new(list(reversed(rings[0]))))
    if tip is not None:
        t = bm.verts.new(tip)
        for i in range(n):
            faces.append(bm.faces.new((rings[-1][i], rings[-1][(i + 1) % n], t)))
    else:
        faces.append(bm.faces.new(rings[-1]))
    for f in faces:
        f.material_index = mat_index
    return faces


def ngon(rx, ry, n, phase=0.0):
    """n points on an ellipse of radii rx, ry: a loft section."""
    return [(rx * math.cos(phase + 2 * math.pi * i / n), ry * math.sin(phase + 2 * math.pi * i / n)) for i in range(n)]


def diamond(hw, ht):
    """A four-point diamond section, hw wide and ht thick (half sizes)."""
    return [(hw, 0), (0, ht), (-hw, 0), (0, -ht)]


def box(bm, lo, hi, mat_index):
    """An axis-aligned box from corner lo to corner hi."""
    r = bmesh.ops.create_cube(bm, size=1.0)
    for v in r["verts"]:
        v.co = Vector(((lo[i] + hi[i]) / 2 + v.co[i] * (hi[i] - lo[i]) for i in range(3)))
    fs = {f for v in r["verts"] for f in v.link_faces}
    for f in fs:
        f.material_index = mat_index
    return r["verts"]


def blade_section(hw, ht, dip):
    """Lens section with a fuller groove on both flats. dip 0 = no groove (near the tip)."""
    fw, fd = hw * 0.22, ht * (1 - 0.6 * dip)
    front = [(hw, 0), (hw * 0.5, ht), (fw, ht), (fw * 0.5, fd), (-fw * 0.5, fd), (-fw, ht), (-hw * 0.5, ht)]
    back = [(-hw, 0), (-hw * 0.5, -ht), (-fw, -ht), (-fw * 0.5, -fd), (fw * 0.5, -fd), (fw, -ht), (hw * 0.5, -ht)]
    return front + back


def tube(bm, pts, r, mat_index, sides=4):
    """Square-ish tube along a polyline (for the curved guard)."""
    pts = [Vector(p) for p in pts]
    rings = []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        side = d.cross(Vector((0, 1, 0))).normalized()
        up = Vector((0, 1, 0))
        rings.append([bm.verts.new(p + (side * math.cos(a) + up * math.sin(a)) * r)
                      for a in (math.pi / 4 + k * 2 * math.pi / sides for k in range(sides))])
    fs = []
    for ra, rb in zip(rings, rings[1:]):
        for k in range(sides):
            fs.append(bm.faces.new((ra[k], ra[(k + 1) % sides], rb[(k + 1) % sides], rb[k])))
    fs.append(bm.faces.new(rings[0])); fs.append(bm.faces.new(rings[-1]))
    for f in fs:
        f.material_index = mat_index


def torus(bm, center, R, r, mat_index, seg=8, mseg=4):
    """Ring pommel in the XZ plane (the flat of the blade)."""
    c = Vector(center)
    rings = []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        radial = Vector((math.cos(a), 0, math.sin(a)))
        rings.append([bm.verts.new(c + radial * (R + r * math.cos(b)) + Vector((0, r * math.sin(b), 0)))
                      for b in (2 * math.pi * j / mseg for j in range(mseg))])
    for i in range(seg):
        A, B = rings[i], rings[(i + 1) % seg]
        for j in range(mseg):
            f = bm.faces.new((A[j], B[j], B[(j + 1) % mseg], A[(j + 1) % mseg]))
            f.material_index = mat_index


def export(obj, path):
    """Writes obj alone to path as a Y-up .glb with modifiers applied."""
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_yup=True,
                              export_apply=True)
