"""Low-poly health potion and slice of bread (scripted, headless Blender).

Same style and conventions as build_sword.py: flat-shaded, one material per colour
(PixelModel's toon shader keeps albedo; roughness < 0.4 = glossy), sizes a touch bigger than
real so they read at ~53 px/m, then scaled by SCALE (0.81) for the 1.5 m void creature.

Potion: origin at the centre of its base, standing up along +Z (Godot +Y).
Bread: origin at the centre of the bottom crust, slice standing upright along +Z (Godot +Y),
crumb faces toward +-Y (Godot -+Z), so it reads as a slice when it spins on a pickup.
To lay it flat, rotate it -90 deg about Godot X.

python build_consumables.py <out_dir>  ->  health_potion.glb, bread.glb, consumables.blend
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


# potion
LIQUID = mat("potion_red", (0.42, 0.01, 0.025), 0.2)         # glossy, deep red
LIQUID_TOP = mat("potion_red_light", (0.95, 0.22, 0.2), 0.2)  # meniscus, a lighter red
GLASS = mat("glass", (0.55, 0.68, 0.72), 0.15)                # pale blue-grey glass, glossy
CORK = mat("cork", (0.42, 0.24, 0.09), 0.85)
TWINE = mat("twine", (0.1, 0.04, 0.008), 0.8)                 # same dark wrap as the sword grip
# bread
CRUST = mat("bread_crust", (0.42, 0.17, 0.035), 0.8)          # baked golden brown
CRUST_TOP = mat("bread_crust_top", (0.27, 0.095, 0.02), 0.75)  # darker top crust
CRUMB = mat("bread_crumb", (0.86, 0.68, 0.4), 0.9)            # soft cream crumb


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


def ngon(rx, ry, n, phase=0.0):
    return [(rx * math.cos(phase + 2 * math.pi * i / n), ry * math.sin(phase + 2 * math.pi * i / n)) for i in range(n)]


def loft(bm, sections, mats, cap_bottom=None, cap_top=None):
    """sections: (z, radius) rings of SIDES verts, bottom to top. mats[i] is the band i -> i+1.
    cap_bottom / cap_top: material index for a flat cap, or None for open."""
    rings = [[bm.verts.new((x, y, z)) for x, y in ngon(r, r, SIDES, math.pi / SIDES)] for z, r in sections]
    for k, (a, b) in enumerate(zip(rings, rings[1:])):
        for i in range(SIDES):
            j = (i + 1) % SIDES
            bm.faces.new((a[i], a[j], b[j], b[i])).material_index = mats[k]
    if cap_bottom is not None:
        bm.faces.new(list(reversed(rings[0]))).material_index = cap_bottom
    if cap_top is not None:
        bm.faces.new(rings[-1]).material_index = cap_top
    return rings


# ---------------------------------------------------------------- health potion
# Round-bottomed flask: a squat glass ball full of red, a short glass neck with a lip, cork on top
# with a dark twine wrap. The liquid is opaque (no glass transparency in the toon shader):
# the lower ball is red, a sliver of glass shows above the liquid line, so it reads as "filled".
SIDES = 10
R = 0.095           # ball radius
BALL_C = R * 0.92   # ball centre height (flat-ish base sits on the ground)
bm = bmesh.new()


def ball_ring(t):
    """t: 0 = base, 1 = top of the ball; returns (z, radius)."""
    a = -math.pi / 2 + t * math.pi
    return BALL_C + R * math.sin(a), R * math.cos(a)


LIQ = 0.72  # liquid line, fraction of the ball height
ts = [0.08, 0.22, 0.4, 0.58, LIQ]
rings = [ball_ring(t) for t in ts]
# lower ball: red (0); flat base slightly smaller than the ball, glass-coloured underside
loft(bm, rings, [0] * (len(rings) - 1), cap_bottom=2)
# meniscus: flat lighter-red disc just inside the glass at the liquid line
z_l, r_l = ball_ring(LIQ)
loft(bm, [(z_l, r_l * 0.999), (z_l + 0.002, r_l * 0.96)], [0], cap_top=1)
# upper ball: glass shoulder closing in to the neck (2)
NECK_R = 0.026
shoulder = [ball_ring(LIQ), ball_ring(0.86), (BALL_C + R * 0.985, NECK_R * 1.35)]
loft(bm, shoulder, [2, 2])
# neck (glass 2) with a flared lip
top_ball = shoulder[-1][0]
NECK_TOP = top_ball + 0.055
loft(bm, [(top_ball - 0.004, NECK_R), (NECK_TOP - 0.012, NECK_R * 0.92),
          (NECK_TOP - 0.008, NECK_R * 1.32), (NECK_TOP, NECK_R * 1.3)], [2, 2, 2], cap_top=2)
# twine wrap just under the lip (4)
loft(bm, [(NECK_TOP - 0.03, NECK_R * 1.12), (NECK_TOP - 0.018, NECK_R * 1.12)], [4], cap_bottom=4, cap_top=4)
# cork (3): tapers up out of the lip, rounded-ish top
CORK_TOP = NECK_TOP + 0.04
loft(bm, [(NECK_TOP - 0.004, NECK_R * 0.95), (NECK_TOP + 0.03, NECK_R * 1.18),
          (CORK_TOP, NECK_R * 1.02)], [3, 3], cap_top=3)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
potion = new_obj("HealthPotion", bm, [LIQUID, LIQUID_TOP, GLASS, CORK, TWINE])

# ---------------------------------------------------------------- slice of bread
# Classic sandwich-loaf slice: square bottom, a domed top that overhangs the sides a little.
# The outline is extruded through the slice's thickness; a crust band runs round both faces
# and the edge, the inside of each face is crumb.
W = 0.075            # half width of the square part
H_SIDE = 0.105       # height where the dome starts
OVER = 0.013         # dome overhang past the sides
DOME_H = 0.06        # dome rise above H_SIDE
T = 0.019            # half thickness (a touch thick so the slice reads edge-on)
CRUST_W = 0.011      # crust band width on the faces

outline = [(-W, 0.0), (W, 0.0), (W, H_SIDE - 0.012), (W + OVER, H_SIDE + 0.006)]
DOME_N = 7
for i in range(1, DOME_N):
    a = math.pi * i / DOME_N
    outline.append(((W + OVER) * math.cos(a), H_SIDE + 0.006 + DOME_H * math.sin(a) ** 0.8))
outline += [(-W - OVER, H_SIDE + 0.006), (-W, H_SIDE - 0.012)]
n = len(outline)


def inset(pts, d):
    """Offset a CCW polygon inward by d (miter joins)."""
    out = []
    for i in range(len(pts)):
        p0, p1, p2 = Vector(pts[i - 1]), Vector(pts[i]), Vector(pts[(i + 1) % len(pts)])
        e0 = (p1 - p0).normalized(); e1 = (p2 - p1).normalized()
        n0 = Vector((-e0.y, e0.x)); n1 = Vector((-e1.y, e1.x))
        m = (n0 + n1).normalized()
        out.append(p1 + m * (d / max(m.dot(n0), 0.3)))
    return [tuple(v) for v in out]


inner = inset(outline, CRUST_W)
bm = bmesh.new()
TOP_IDX = set(range(3, n - 1))   # edge segments on the dome get the darker top crust
faces = {}
for y, sgn in ((-T, -1), (T, 1)):
    o = [bm.verts.new((x, y, z)) for x, z in outline]
    i_ = [bm.verts.new((x, y + sgn * 0.0, z)) for x, z in inner]
    faces[sgn] = (o, i_)
    # crust band on this face
    for k in range(n):
        j = (k + 1) % n
        q = (o[k], o[j], i_[j], i_[k]) if sgn < 0 else (o[k], i_[k], i_[j], o[j])
        bm.faces.new(q).material_index = 0
    # crumb
    bm.faces.new(i_ if sgn < 0 else list(reversed(i_))).material_index = 2
# edge (crust): bottom and sides light crust, dome dark
of, ob = faces[-1][0], faces[1][0]
for k in range(n):
    j = (k + 1) % n
    bm.faces.new((of[k], ob[k], ob[j], of[j])).material_index = 1 if k in TOP_IDX else 0
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bread = new_obj("Bread", bm, [CRUST, CRUST_TOP, CRUMB])

for o in (potion, bread):
    print(o.name, "tris:", sum(len(p.vertices) - 2 for p in o.data.polygons),
          "dims:", tuple(round(v, 3) for v in o.dimensions))

SCALE = 0.81
for o in (potion, bread):
    o.data.transform(Matrix.Scale(SCALE, 4))
    print(o.name, "scaled dims:", tuple(round(v, 3) for v in o.dimensions))


def export(obj, path):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_yup=True,
                              export_apply=True)


export(potion, os.path.join(OUT, "health_potion.glb"))
export(bread, os.path.join(OUT, "bread.glb"))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "consumables.blend"))
print("done")
