"""Low-poly one-handed sword + scabbard for the void creatures (scripted, headless Blender).

Sword: origin at the middle of the grip, blade along +Z (glTF/Godot +Y), flat of the blade facing
+-Y (Godot +-Z), edges along +-X. Scabbard: origin at its mouth, body running down -Z.
Sheathed, the sword sits in the scabbard rotated 180 deg about Y with its origin at scabbard z=+GUARD_BOTTOM*SCALE.
All sizes below are before SCALE (0.81), which fits the 1.5 m in-game void creature.
Flat-shaded, one material per colour (PixelModel's toon shader keeps albedo; roughness < 0.4 = glossy).

python build_sword.py <out_dir>  ->  sword.glb, sword_sheath.glb, sword.blend
"""
import sys, os, math
import bpy, bmesh
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
OUT = argv[0]
os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)

GRIP_HALF = 0.09           # grip from -0.085 to +0.085
GUARD_BOTTOM = 0.09        # guard spans 0.09 .. 0.125
GUARD_TOP = 0.125
BLADE_HALF_W = 0.032       # a touch wider than real so the blade reads at ~53 px/m
BLADE_HALF_T = 0.008
TIP_Z = 0.80


def mat(name, rgb, rough, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    m.diffuse_color = (*rgb, 1)
    return m


STEEL = mat("steel", (0.50, 0.53, 0.58), 0.3)
IRON = mat("dark_iron", (0.13, 0.12, 0.15), 0.55)
GRIP = mat("grip_leather", (0.46, 0.14, 0.025), 0.75)      # warm orange-brown wrap
WRAP = mat("grip_wrap", (0.1, 0.04, 0.008), 0.8)
FULLER = mat("steel_fuller", (0.2, 0.21, 0.24), 0.35)
SHEATH = mat("sheath_leather", (0.055, 0.03, 0.012), 0.8)


def new_obj(name, bm, materials):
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
    return [(rx * math.cos(phase + 2 * math.pi * i / n), ry * math.sin(phase + 2 * math.pi * i / n)) for i in range(n)]


def diamond(hw, ht):
    return [(hw, 0), (0, ht), (-hw, 0), (0, -ht)]


def box(bm, lo, hi, mat_index):
    r = bmesh.ops.create_cube(bm, size=1.0)
    for v in r["verts"]:
        v.co = Vector(((lo[i] + hi[i]) / 2 + v.co[i] * (hi[i] - lo[i]) for i in range(3)))
    fs = {f for v in r["verts"] for f in v.link_faces}
    for f in fs:
        f.material_index = mat_index
    return r["verts"]


# ---------------------------------------------------------------- sword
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


bm = bmesh.new()
# blade (steel 0, fuller 3): long lens with a groove down ~75% of it, tapering to a point
loft(bm, [
    (GUARD_TOP - 0.005, blade_section(BLADE_HALF_W, BLADE_HALF_T, 1.0)),
    (0.50, blade_section(BLADE_HALF_W * 0.88, BLADE_HALF_T, 1.0)),
    (TIP_Z - 0.16, blade_section(BLADE_HALF_W * 0.74, BLADE_HALF_T * 0.95, 0.0)),
    (TIP_Z - 0.06, blade_section(BLADE_HALF_W * 0.38, BLADE_HALF_T * 0.8, 0.0)),
], 0, tip=(0, 0, TIP_Z))
for f in bm.faces:
    if all(abs(v.co.x) <= BLADE_HALF_W * 0.23 for v in f.verts) and f.calc_center_median().z < 0.6 \
            and all(abs(v.co.y) < BLADE_HALF_T * 0.999 for v in f.verts if abs(v.co.x) < BLADE_HALF_W * 0.15):
        f.material_index = 3
# guard (iron 1): thin bar, quillons sweeping toward the blade, small block in the middle
gz = (GUARD_BOTTOM + GUARD_TOP) / 2
tube(bm, [(-0.105, 0, gz + 0.04), (-0.095, 0, gz + 0.012), (-0.07, 0, gz), (0.07, 0, gz),
          (0.095, 0, gz + 0.012), (0.105, 0, gz + 0.04)], 0.009, 1)
box(bm, (-0.022, -0.013, GUARD_BOTTOM - 0.004), (0.022, 0.013, GUARD_TOP + 0.006), 1)
# grip (orange leather 2) with dark wrap rings (4)
loft(bm, [
    (-GRIP_HALF, ngon(0.016, 0.014, 6)),
    (0.0, ngon(0.018, 0.016, 6)),
    (GUARD_BOTTOM - 0.004, ngon(0.016, 0.014, 6)),
], 2)
for zc in (-0.05, 0.05):
    loft(bm, [(zc - 0.007, ngon(0.0195, 0.0175, 6)), (zc + 0.007, ngon(0.0195, 0.0175, 6))], 4)
loft(bm, [(-GRIP_HALF - 0.012, ngon(0.012, 0.012, 6)), (-GRIP_HALF + 0.004, ngon(0.017, 0.015, 6))], 1)
# ring pommel (iron 1)
torus(bm, (0, 0, -GRIP_HALF - 0.04), 0.024, 0.008, 1)
bm.normal_update()
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
sword = new_obj("Sword", bm, [STEEL, IRON, GRIP, FULLER, WRAP])

# ---------------------------------------------------------------- scabbard (origin at the mouth)
SHEATH_LEN = 0.74
bm = bmesh.new()
sec = lambda hw, ht: ngon(hw, ht, 6, math.pi / 6)
# throat band (iron, 1)
loft(bm, [(-0.05, sec(0.046, 0.019)), (0.0, sec(0.048, 0.02))], 1)
# body (leather, 0)
loft(bm, [(-SHEATH_LEN + 0.08, sec(0.034, 0.016)), (-0.05, sec(0.044, 0.018))], 0)
# chape (iron, 1): metal cap closing in to a blunt point
loft(bm, [(-SHEATH_LEN + 0.08, sec(0.037, 0.018))], 1, cap_bottom=False, tip=(0, 0, -SHEATH_LEN))
bm.normal_update()
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
sheath = new_obj("SwordSheath", bm, [SHEATH, IRON])

for o in (sword, sheath):
    print(o.name, "tris:", sum(len(p.vertices) - 2 for p in o.data.polygons),
          "dims:", tuple(round(v, 3) for v in o.dimensions))


# The void creature in game is 1.5 m tall (this was laid out against a 1.85 m mock-up), so the
# whole build is scaled to keep the same proportions on the body.
SCALE = 0.81
for o in (sword, sheath):
    o.data.transform(Matrix.Scale(SCALE, 4))
    print(o.name, "scaled dims:", tuple(round(v, 3) for v in o.dimensions))


def export(obj, path):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_yup=True,
                              export_apply=True)


export(sword, os.path.join(OUT, "sword.glb"))
export(sheath, os.path.join(OUT, "sword_sheath.glb"))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "sword.blend"))
print("done")
