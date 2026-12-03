"""Low-poly generic dagger (+ sheath) and round wooden shield for the void creatures (headless Blender).

Same style and materials as build_sword.py. Dagger: origin at the middle of the grip, blade along +Z
(Godot +Y), flats facing +-Y; sheath origin at its mouth, body down -Z. Shield: origin at the middle of
its handle on the back, face toward -Y (Godot +Z, the arm's front when held), handle along Z (Godot Y).
Built at mock-up size, then scaled by SCALE (0.81) to fit the 1.5 m in-game void creature.

python build_dagger_shield.py <out_dir>  ->  dagger.glb, dagger_sheath.glb, shield.glb, dagger_shield.blend
"""
import sys, os, math
import bpy, bmesh
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
OUT = argv[0]
os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)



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



SCALE = 0.81
WOOD_A = mat("wood_light", (0.36, 0.2, 0.08), 0.85)
WOOD_B = mat("wood_dark", (0.24, 0.12, 0.045), 0.85)

# ---------------------------------------------------------------- dagger
D_GRIP = 0.055
D_GUARD_BOTTOM, D_GUARD_TOP = 0.055, 0.075
D_TIP = 0.36
bm = bmesh.new()
# blade (steel 0): broad at the base, straight taper to a point, raised centre ridge
loft(bm, [
    (D_GUARD_TOP - 0.004, diamond(0.03, 0.009)),
    (0.2, diamond(0.024, 0.008)),
    (D_TIP - 0.05, diamond(0.016, 0.006)),
], 0, tip=(0, 0, D_TIP))
# guard (iron 1): short bar, ends drooping toward the hand
gz = (D_GUARD_BOTTOM + D_GUARD_TOP) / 2
tube(bm, [(-0.06, 0, gz - 0.012), (-0.045, 0, gz), (0.045, 0, gz), (0.06, 0, gz - 0.012)], 0.008, 1)
box(bm, (-0.016, -0.012, D_GUARD_BOTTOM - 0.003), (0.016, 0.012, D_GUARD_TOP + 0.003), 1)
# grip (leather 2) with one dark wrap (4)
loft(bm, [(-D_GRIP, ngon(0.014, 0.012, 6)), (0.0, ngon(0.016, 0.014, 6)), (D_GUARD_BOTTOM - 0.003, ngon(0.014, 0.012, 6))], 2)
loft(bm, [(-0.006, ngon(0.0175, 0.0155, 6)), (0.006, ngon(0.0175, 0.0155, 6))], 4)
# pommel (iron 1): faceted knob
loft(bm, [(-D_GRIP - 0.004, ngon(0.016, 0.014, 6)), (-D_GRIP - 0.016, ngon(0.022, 0.018, 6))], 1, tip=(0, 0, -D_GRIP - 0.034))
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
dagger = new_obj("Dagger", bm, [STEEL, IRON, GRIP, FULLER, WRAP])

# sheath (origin at the mouth)
D_SHEATH = 0.31
bm = bmesh.new()
sec = lambda hw, ht: ngon(hw, ht, 6, math.pi / 6)
loft(bm, [(-0.035, sec(0.04, 0.017)), (0.0, sec(0.042, 0.018))], 1)
loft(bm, [(-D_SHEATH + 0.05, sec(0.026, 0.013)), (-0.035, sec(0.038, 0.016))], 0)
loft(bm, [(-D_SHEATH + 0.05, sec(0.028, 0.014))], 1, cap_bottom=False, tip=(0, 0, -D_SHEATH))
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
dagger_sheath = new_obj("DaggerSheath", bm, [SHEATH, IRON])

# ---------------------------------------------------------------- round wooden shield
R = 0.31            # radius (mock-up size)
T = 0.028           # board thickness
FACE_Y = -0.055     # board's back face sits this far in front of the handle (toward -Y)
N = 20


def circle_strip(x0, x1, n=N):
    """Polygon (x, z) of the disc of radius R cut to x0 <= x <= x1, counter-clockwise."""
    pts = []
    for i in range(n * 4):
        a = 2 * math.pi * i / (n * 4)
        x, z = R * math.cos(a), R * math.sin(a)
        if x0 - 1e-6 <= x <= x1 + 1e-6:
            pts.append((x, z))
    # strip edges
    for xe in (x1, x0):
        if abs(xe) < R:
            zc = math.sqrt(R * R - xe * xe)
            pts.append((xe, zc)); pts.append((xe, -zc))
    cx = (x0 + x1) / 2
    pts.sort(key=lambda p: math.atan2(p[1], p[0] - cx))
    # drop near duplicates
    out = []
    for p in pts:
        if not out or (abs(out[-1][0] - p[0]) > 1e-4 or abs(out[-1][1] - p[1]) > 1e-4):
            out.append(p)
    return out


def slab(bm, poly, y_back, y_front, mat_index):
    back = [bm.verts.new((x, y_back, z)) for x, z in poly]
    front = [bm.verts.new((x, y_front, z)) for x, z in poly]
    fs = [bm.faces.new(back), bm.faces.new(list(reversed(front)))]
    n = len(poly)
    for i in range(n):
        j = (i + 1) % n
        fs.append(bm.faces.new((back[i], back[j], front[j], front[i])))
    for f in fs:
        f.material_index = mat_index


bm = bmesh.new()
planks = 5
edges = [-R + 2 * R * k / planks for k in range(planks + 1)]
for k in range(planks):
    gap = 0.002
    # outer planks are slightly thinner at the face so the seams read
    slab(bm, circle_strip(edges[k] + gap, edges[k + 1] - gap), FACE_Y, FACE_Y - T - (0.004 if k % 2 else 0.0), k % 2)
# iron rim (2): ring around the edge
rim = []
for i in range(N):
    a = 2 * math.pi * i / N
    rim.append((R * math.cos(a), R * math.sin(a)))
rings = []
for i in range(N):
    a = 2 * math.pi * i / N
    d = Vector((math.cos(a), 0, math.sin(a)))
    rings.append([bm.verts.new(d * (R + dr) + Vector((0, FACE_Y + dy, 0)))
                  for dr, dy in ((-0.012, 0.004), (0.012, 0.004), (0.012, -T - 0.008), (-0.012, -T - 0.008))])
for i in range(N):
    A, B = rings[i], rings[(i + 1) % N]
    for j in range(4):
        f = bm.faces.new((A[j], B[j], B[(j + 1) % 4], A[(j + 1) % 4]))
        f.material_index = 2
# boss (2): low dome in the middle of the face
loft_rings = [(0.0, 0.075), (0.02, 0.07), (0.045, 0.045)]
prev = None
fy = FACE_Y - T
verts_rings = []
for h_, r_ in loft_rings:
    verts_rings.append([bm.verts.new((r_ * math.cos(2 * math.pi * i / 10), fy - h_, r_ * math.sin(2 * math.pi * i / 10))) for i in range(10)])
tipv = bm.verts.new((0, fy - 0.06, 0))
for a, b in zip(verts_rings, verts_rings[1:]):
    for i in range(10):
        j = (i + 1) % 10
        bm.faces.new((a[i], a[j], b[j], b[i])).material_index = 2
for i in range(10):
    bm.faces.new((verts_rings[-1][i], verts_rings[-1][(i + 1) % 10], tipv)).material_index = 2
# two iron bands across the planks (2)
for zc in (0.17, -0.17):
    half = math.sqrt(R * R - zc * zc) - 0.01
    box(bm, (-half, FACE_Y - T - 0.006, zc - 0.018), (half, FACE_Y - T + 0.001, zc + 0.018), 2)
# handle on the back (3): leather-wrapped bar on two iron posts
box(bm, (-0.012, -0.012, -0.07), (0.012, 0.012, 0.07), 3)
for zc in (0.08, -0.08):
    box(bm, (-0.014, -0.012, zc - 0.012), (0.014, FACE_Y + 0.001, zc + 0.012), 2)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
shield = new_obj("Shield", bm, [WOOD_A, WOOD_B, IRON, GRIP])

for o in (dagger, dagger_sheath, shield):
    o.data.transform(Matrix.Scale(SCALE, 4))
    print(o.name, "tris:", sum(len(p.vertices) - 2 for p in o.data.polygons),
          "dims:", tuple(round(v, 3) for v in o.dimensions))


def export(obj, path):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_yup=True,
                              export_apply=True)


export(dagger, os.path.join(OUT, "dagger.glb"))
export(dagger_sheath, os.path.join(OUT, "dagger_sheath.glb"))
export(shield, os.path.join(OUT, "shield.glb"))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "dagger_shield.blend"))
print("done")
